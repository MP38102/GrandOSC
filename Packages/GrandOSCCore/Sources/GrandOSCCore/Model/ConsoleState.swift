import Foundation

/// Farbe, wie das Pult sie meldet. Auf der Leitung 0xRRGGBB, -1 = keine Farbe.
public struct ConsoleColor: Equatable, Hashable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8
    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red; self.green = green; self.blue = blue
    }
    public init?(rgb: Int32) {
        guard rgb >= 0, rgb <= 0xFFFFFF else { return nil }
        self.init(red: UInt8(rgb >> 16 & 0xFF), green: UInt8(rgb >> 8 & 0xFF), blue: UInt8(rgb & 0xFF))
    }
    public var rgb: Int32 { Int32(red) << 16 | Int32(green) << 8 | Int32(blue) }
}

public struct ExecutorID: Hashable, Sendable {
    public var page: Int
    public var number: Int
    public init(page: Int, number: Int) { self.page = page; self.number = number }
}

public struct ExecutorState: Equatable, Sendable {
    public var id: ExecutorID
    public var assigned: Bool
    public var active: Bool
    public var name: String
    public var color: ConsoleColor?
    /// Master-Pegel 0...1.
    public var level: Double
    public var cue: String
    public init(id: ExecutorID, assigned: Bool, active: Bool = false, name: String = "",
                color: ConsoleColor? = nil, level: Double = 0, cue: String = "") {
        self.id = id; self.assigned = assigned; self.active = active
        self.name = name; self.color = color; self.level = level; self.cue = cue
    }
}

/// Feste Plaetze, die das Pult benennt: Layouts, Gruppen, Phaser-Presets.
public enum SlotKind: String, CaseIterable, Sendable { case layout, group, preset }

public struct SlotInfo: Equatable, Sendable {
    public var slot: Int
    public var name: String
    public var color: ConsoleColor?
    public init(slot: Int, name: String, color: ConsoleColor? = nil) {
        self.slot = slot; self.name = name; self.color = color
    }
}

public struct LayoutInfo: Equatable, Sendable {
    public var slot: Int
    public var number: Int
    public var name: String
    public var cellCount: Int
    public init(slot: Int, number: Int, name: String, cellCount: Int) {
        self.slot = slot; self.number = number; self.name = name; self.cellCount = cellCount
    }
}

/// Zelle eines Pult-Layouts. Koordinaten in den Einheiten des Pults.
public struct LayoutCell: Equatable, Sendable {
    public var index: Int
    public var label: String
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int
    public var color: ConsoleColor?
    /// 0...1, nil = nicht bekannt.
    public var dimmer: Double?
    public var selected: Bool
    public init(index: Int, label: String, x: Int, y: Int, width: Int, height: Int,
                color: ConsoleColor? = nil, dimmer: Double? = nil, selected: Bool = false) {
        self.index = index; self.label = label; self.x = x; self.y = y
        self.width = width; self.height = height
        self.color = color; self.dimmer = dimmer; self.selected = selected
    }
}

public struct CellState: Equatable, Sendable {
    public var index: Int
    public var color: ConsoleColor?
    public var dimmer: Double?
    public var selected: Bool
    public init(index: Int, color: ConsoleColor?, dimmer: Double?, selected: Bool) {
        self.index = index; self.color = color; self.dimmer = dimmer; self.selected = selected
    }
}

public struct LayoutGrid: Equatable, Sendable {
    public var info: LayoutInfo
    public var cells: [Int: LayoutCell]
    public var complete: Bool
}

/// Verbindungsfolge mit Runtime-Plugin, unabhaengig vom Transportzustand.
public enum RuntimePhase: Equatable, Sendable {
    /// Gesendet, aber noch nichts vom Pult gehoert.
    case waitingForRuntime
    /// Das Pult sendet (z. B. Befehlsecho), die Runtime hat noch nicht geantwortet.
    case feedbackReceived
    /// Die Runtime hat geantwortet.
    case connected
}

public enum StateChange: Hashable, Sendable {
    case phase, page, history, prompt, layout
    case executor(ExecutorID)
    case slots(SlotKind)
    case cell(Int)
    /// Eine Momentaufnahme kam unvollstaendig an. Die App soll `refresh` anfordern.
    case needsRefresh
}

/// Alles, was die Oberflaeche ueber das Pult weiss. Reine Werte, herstellerneutral.
/// `apply` sagt, was sich geaendert hat, damit nur betroffene Elemente neu gezeichnet werden.
public struct ConsoleState: Equatable, Sendable {
    public static let historyLimit = 200

    public private(set) var phase: RuntimePhase = .waitingForRuntime
    public private(set) var runtimeVersion = ""
    public private(set) var runtimeSession: Int?
    public private(set) var lastRuntimeSeen: Date?
    public private(set) var page = 1
    public private(set) var pageName = ""
    public private(set) var executors: [ExecutorID: ExecutorState] = [:]
    public private(set) var history: [String] = []
    public private(set) var prompt = ""
    public private(set) var slots: [SlotKind: [Int: SlotInfo]] = [:]
    public private(set) var layout: LayoutGrid?
    public private(set) var lastError: String?

    private var snapshot: (id: Int, count: Int)?

    public init() {}

    public static func == (a: ConsoleState, b: ConsoleState) -> Bool {
        a.phase == b.phase && a.runtimeVersion == b.runtimeVersion && a.runtimeSession == b.runtimeSession
            && a.page == b.page && a.pageName == b.pageName && a.executors == b.executors && a.history == b.history
            && a.prompt == b.prompt && a.slots == b.slots && a.layout == b.layout && a.lastError == b.lastError
    }

    /// Kam die Runtime innerhalb von `timeout` zu Wort?
    public func runtimeAlive(now: Date = Date(), timeout: TimeInterval = 8) -> Bool {
        guard let seen = lastRuntimeSeen else { return false }
        return now.timeIntervalSince(seen) <= timeout
    }

    @discardableResult
    public mutating func apply(_ feedback: ConsoleFeedback, now: Date = Date()) -> Set<StateChange> {
        var changes: Set<StateChange> = []
        func seen(_ new: RuntimePhase) {
            if new == .connected { lastRuntimeSeen = now }
            if phase != new, phase != .connected { phase = new; changes.insert(.phase) }
        }
        if feedback.isFromRuntime { seen(.connected) } else { seen(.feedbackReceived) }
        if snapshot != nil, feedback.countsForSnapshot { snapshot?.count += 1 }

        switch feedback {
        case .runtimeReady(let session, let version):
            // Neue Sitzung (Plugin neu gestartet): alte Daten verwerfen.
            if let old = runtimeSession, old != session {
                executors = [:]; slots = [:]; layout = nil
                changes.formUnion([.layout, .page])
                changes.formUnion(SlotKind.allCases.map { .slots($0) })
            }
            runtimeSession = session
            runtimeVersion = version
        case .executorPage(let number, let name):
            if page != number || pageName != name { page = number; pageName = name; changes.insert(.page) }
        case .executor(let e):
            if executors[e.id] != e { executors[e.id] = e; changes.insert(.executor(e.id)) }
        case .history(let line):
            history.append(line)
            if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
            changes.insert(.history)
        case .prompt(let text):
            if prompt != text { prompt = text; changes.insert(.prompt) }
        case .slot(let kind, let info):
            let new: SlotInfo? = info.name.isEmpty ? nil : info
            if slots[kind]?[info.slot] != new { slots[kind, default: [:]][info.slot] = new; changes.insert(.slots(kind)) }
        case .layoutBegin(let info):
            layout = LayoutGrid(info: info, cells: [:], complete: false)
            changes.insert(.layout)
        case .layoutCells(let cells):
            for c in cells { layout?.cells[c.index] = c; changes.insert(.cell(c.index)) }
        case .layoutEnd(let slot):
            guard let l = layout, l.info.slot == slot else { break }
            if l.cells.count >= l.info.cellCount { layout?.complete = true; changes.insert(.layout) }
            else { changes.insert(.needsRefresh) }
        case .cellStates(let states):
            for s in states {
                guard var c = layout?.cells[s.index] else { continue }
                c.color = s.color; c.dimmer = s.dimmer; c.selected = s.selected
                if c != layout?.cells[s.index] { layout?.cells[s.index] = c; changes.insert(.cell(s.index)) }
            }
        case .snapshotBegin(let id):
            snapshot = (id, 0)
        case .snapshotEnd(let id, let count):
            if let s = snapshot, s.id == id, s.count < count { changes.insert(.needsRefresh) }
            snapshot = nil
        case .runtimeError(let message):
            lastError = message
        default:
            break
        }
        return changes
    }
}
