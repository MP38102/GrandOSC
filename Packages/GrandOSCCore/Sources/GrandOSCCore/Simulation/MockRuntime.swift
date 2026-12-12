import Foundation

/// SIMULATION: ahmt die GrandOSC-Plugins nach. Alle Namen, Farben und Reaktionen sind erfunden und
/// beweisen nichts ueber ein echtes Pult. Nutzbar als Antworter fuer `MockConsoleServer`.
public final class MockRuntime: @unchecked Sendable {
    public static let version = "SIM 1.0"
    public static let cellsPerPacket = 25

    private let lock = NSLock()
    private let input = GrandMA3Adapter()
    private var session: Int32
    private var page = 1
    private var layoutSlot = 1
    private var active: Set<Int> = []
    private var levels: [Int: Float] = [:]
    private var selected: Set<Int> = []
    private var snapshotID: Int32 = 0

    public init(session: Int32 = 1) { self.session = session }

    public var responder: MockResponder { { [self] in handle($0) } }

    public func handle(_ m: OSCMessage) -> [OSCMessage] {
        lock.lock(); defer { lock.unlock() }
        switch m.address {
        case "/gosc/hello":
            return [OSCMessage("/gosc/pong", [.int(GrandMA3RuntimeAdapter.protocolVersion), .int(session),
                                              .string(Self.version)])]
        case "/gosc/refresh":
            return snapshot()
        case "/gosc/page":
            guard case .int(let p)? = m.arguments.first else { return [] }
            page = max(Int(p), 1)
            return snapshot()
        case "/gosc/layout":
            guard case .int(let s)? = m.arguments.first else { return [] }
            layoutSlot = Int(s)
            return grid()
        default:
            return console(m)
        }
    }

    // MARK: Befehle wie am Pult

    private func console(_ m: OSCMessage) -> [OSCMessage] {
        guard let action = input.parseInput(m) else { return [] }
        switch action {
        case .fader(let p, let n, let v):
            guard p == page, Self.numbers.contains(n) else { return [] }
            levels[n] = Float(v)
            return [executor(n)]
        case .key(let p, let n, let pressed):
            // Taste 1xx/2xx gehoert zum Executor derselben Nummer.
            guard p == page, Self.numbers.contains(n) else { return [] }
            if pressed { active.insert(n) } else { active.remove(n) }
            return [executor(n)]
        case .command(let line):
            return [OSCMessage("/gosc/history", [.string("SIM: " + line)])] + execute(line)
        default:
            return []
        }
    }

    private func execute(_ line: String) -> [OSCMessage] {
        let words = line.split(separator: " ").map(String.init)
        if words.count == 3, words[1] == "Page", let n = words[2].split(separator: ".").last.flatMap({ Int($0) }),
           Self.numbers.contains(n) {
            if words[0] == "Go+" || words[0] == "Go-" { active.insert(n) }
            if words[0] == "Pause" { active.remove(n) }
            return [executor(n)]
        }
        if words.first == "SelectFixtures" {
            let ids = line.components(separatedBy: "Fixture ").dropFirst().compactMap {
                Int($0.prefix { $0.isNumber })
            }
            if words.contains("Group"), let g = words.last.flatMap({ Int($0) }) {
                selected = Set((0..<10).map { g * 10 + $0 + 1 })
            } else {
                selected.formUnion(ids.map { $0 - 200 })
            }
            return cellStates(Array(1...100))
        }
        if line == "Clear" {
            selected = []
            return cellStates(Array(1...100))
        }
        return []
    }

    // MARK: Erfundene Show

    static let numbers: [Int] = [101, 201, 301, 401].flatMap { Array($0..<($0 + 15)) }
    private static let colors: [Int32] = [0x2060E0, 0x20C0B0, 0xE04040, 0x8040E0]

    private func executor(_ n: Int) -> OSCMessage {
        let row = n / 100
        let assigned = (n % 100) <= 10
        let flags: Int32 = (assigned ? 1 : 0) | (active.contains(n) ? 2 : 0)
        return OSCMessage("/gosc/exec", [
            .int(Int32(page)), .int(Int32(n)), .int(flags),
            .string(assigned ? "SIM Szene \(n)" : ""), .int(assigned ? Self.colors[(row - 1) % 4] : -1),
            .float(levels[n] ?? 0), .string(active.contains(n) ? "Cue 1" : ""),
        ])
    }

    private func pools() -> [OSCMessage] {
        var out: [OSCMessage] = []
        for slot in 1...8 {
            out.append(OSCMessage("/gosc/layoutslot", [.int(Int32(slot)), .string(slot <= 2 ? "SIM Layout \(slot)" : ""), .int(-1)]))
            out.append(OSCMessage("/gosc/group", [.int(Int32(slot)), .string("SIM Gruppe \(slot)"), .int(Self.colors[slot % 4])]))
            out.append(OSCMessage("/gosc/preset", [.int(Int32(slot)), .string("SIM Phaser \(slot)"), .int(-1)]))
        }
        return out
    }

    /// Layout 1: 10 x 10 Zellen, Fixtures 201 bis 300. Layout 2: eine Reihe mit 8 Zellen. Sonst leer.
    private func grid() -> [OSCMessage] {
        let count = layoutSlot == 1 ? 100 : layoutSlot == 2 ? 8 : 0
        var out = [OSCMessage("/gosc/grid/begin", [.int(Int32(layoutSlot)), .int(Int32(layoutSlot)),
                                                   .string("SIM Layout \(layoutSlot)"), .int(Int32(count))])]
        for start in stride(from: 0, to: count, by: Self.cellsPerPacket) {
            var args: [OSCArgument] = []
            for i in start..<min(start + Self.cellsPerPacket, count) {
                args += [.int(Int32(i + 1)), .string("\(201 + i)"), .int(Int32(i % 10 * 100)),
                         .int(Int32(i / 10 * 100)), .int(90), .int(90)]
            }
            out.append(OSCMessage("/gosc/grid/cells", args))
        }
        out.append(OSCMessage("/gosc/grid/end", [.int(Int32(layoutSlot))]))
        return out + cellStates(count > 0 ? Array(1...count) : [])
    }

    private func cellStates(_ indices: [Int]) -> [OSCMessage] {
        stride(from: 0, to: indices.count, by: Self.cellsPerPacket).map { start in
            OSCMessage("/gosc/cells", indices[start..<min(start + Self.cellsPerPacket, indices.count)].flatMap {
                [.int(Int32($0)), .int(Self.colors[($0 - 1) / 10 % 4]), .float(Float($0 % 11) / 10),
                 .int(selected.contains($0) ? 1 : 0)] as [OSCArgument]
            })
        }
    }

    private func snapshot() -> [OSCMessage] {
        snapshotID += 1
        var body = [OSCMessage("/gosc/page", [.int(Int32(page)), .string("SIM Seite \(page)")])]
        body += Self.numbers.map(executor)
        body += pools()
        let layout = grid()
        // Gezaehlt wird wie in `ConsoleState`: alles ausser Zellzustaenden.
        let count = body.count + layout.filter { $0.address != "/gosc/cells" }.count
        return [OSCMessage("/gosc/snapshot/begin", [.int(snapshotID)])] + body + layout
            + [OSCMessage("/gosc/prompt", [.string("Admin[SIM]>")]),
               OSCMessage("/gosc/snapshot/end", [.int(snapshotID), .int(Int32(count))])]
    }
}
