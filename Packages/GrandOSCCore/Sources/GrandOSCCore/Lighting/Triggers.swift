import Foundation

/// Was ein Taster, Regler, MIDI-Controller oder DMX-Eingangskanal in der Lichtengine ausloest (Daslight: Mapping-Modus, MIDI, Tastatur, DMX-In).
public enum LightingAction: Codable, Hashable, Sendable {
    case toggleScene(UUID)
    case flashScene(UUID)       // laeuft nur solange gedrueckt
    case sceneLevel(UUID)       // Regler
    case sceneSpeed(UUID)       // Regler 0...2
    case stopAll
    case blackoutToggle
    case master                 // Regler
    case groupLevel(UUID)       // Regler
    case flashGroup(UUID)       // gedrueckt halten
    case tap
    case toggleTimeline(UUID)

    public var isContinuous: Bool {
        switch self {
        case .sceneLevel, .sceneSpeed, .master, .groupLevel: true
        default: false
        }
    }

    public var title: String {
        switch self {
        case .toggleScene: "Szene an/aus"
        case .flashScene: "Szene Flash"
        case .sceneLevel: "Szene Pegel"
        case .sceneSpeed: "Szene Tempo"
        case .stopAll: "Alle aus"
        case .blackoutToggle: "Blackout"
        case .master: "Master"
        case .groupLevel: "Gruppen-Pegel"
        case .flashGroup: "Gruppe Flash"
        case .tap: "Tap"
        case .toggleTimeline: "Super Scene"
        }
    }
}

public enum TriggerSource: Codable, Hashable, Sendable {
    case midi(MIDIKey)
    case key(String)
    case dmx(universe: Int, channel: Int)

    public var displayText: String {
        switch self {
        case .midi(let k): k.displayText
        case .key(let s): "Taste \(s.uppercased())"
        case .dmx(let u, let c): "DMX \(u + 1)/\(c)"
        }
    }
}

public struct TriggerBinding: Codable, Hashable, Sendable {
    public var source: TriggerSource
    public var action: LightingAction
    public init(source: TriggerSource, action: LightingAction) { self.source = source; self.action = action }
}

/// Wert 0...1 und ob "gedrueckt" (Flanke ueber 0,5).
public struct TriggerEvent: Equatable, Sendable {
    public var value: Double
    public var pressed: Bool
}

public struct TriggerMap: Codable, Equatable, Sendable {
    public var bindings: [TriggerBinding] = []
    public init() {}

    public mutating func bind(_ source: TriggerSource, to action: LightingAction) {
        bindings.removeAll { $0.source == source }
        bindings.append(TriggerBinding(source: source, action: action))
    }
    public mutating func unbind(_ source: TriggerSource) { bindings.removeAll { $0.source == source } }

    public static func event(for msg: MIDIMessage) -> TriggerEvent {
        switch msg {
        case .noteOn(_, _, let v): TriggerEvent(value: Double(v) / 127, pressed: true)
        case .noteOff: TriggerEvent(value: 0, pressed: false)
        case .controlChange(_, _, let v): TriggerEvent(value: Double(v) / 127, pressed: v >= 64)
        }
    }

    public func actions(for msg: MIDIMessage) -> [(LightingAction, TriggerEvent)] {
        let ev = Self.event(for: msg)
        return bindings.filter { $0.source == .midi(msg.key) }.map { ($0.action, ev) }
    }

    public func actions(forKey k: String, down: Bool) -> [(LightingAction, TriggerEvent)] {
        bindings.filter { $0.source == .key(k.lowercased()) }.map { ($0.action, TriggerEvent(value: down ? 1 : 0, pressed: down)) }
    }
}

/// Wertet eingehende DMX-Universen (Art-Net-Eingang) gegen die Belegung aus. Meldet nur Aenderungen.
public struct DMXInputMapper: Sendable {
    private var last: [Int: [UInt8]] = [:]
    public init() {}

    public mutating func process(universe: Int, data: [UInt8], map: TriggerMap) -> [(LightingAction, TriggerEvent)] {
        let prev = last[universe] ?? []
        last[universe] = data
        var out: [(LightingAction, TriggerEvent)] = []
        for b in map.bindings {
            guard case .dmx(let u, let ch) = b.source, u == universe, ch >= 1, ch <= data.count else { continue }
            let v = data[ch - 1]
            let old = ch <= prev.count ? prev[ch - 1] : 0
            guard v != old else { continue }
            let value = Double(v) / 255
            let pressed = v >= 128
            if b.action.isContinuous { out.append((b.action, TriggerEvent(value: value, pressed: pressed))) }
            else if pressed != (old >= 128) { out.append((b.action, TriggerEvent(value: value, pressed: pressed))) }
        }
        return out
    }
}

extension LightingEngine {
    /// Fuehrt eine Aktion aus. Tasten-Aktionen reagieren nur auf die Flanke, Regler auf jeden Wert.
    public mutating func apply(_ action: LightingAction, _ ev: TriggerEvent, at now: Double) {
        switch action {
        case .toggleScene(let id): if ev.pressed { toggle(id) }
        case .flashScene(let id):
            if ev.pressed { start(id) } else { stop(id) }
        case .sceneLevel(let id): update(id) { $0.level = ev.value }
        case .sceneSpeed(let id): update(id) { $0.speed = ev.value * 2 }
        case .stopAll: if ev.pressed { stopAll() }
        case .blackoutToggle: if ev.pressed { blackout.toggle() }
        case .master: master = ev.value
        case .groupLevel(let id): groupLevels[id] = ev.value
        case .flashGroup(let id):
            let ids = Set(patch.groups.first { $0.id == id }?.fixtureIDs ?? [])
            if ev.pressed { flashing.formUnion(ids) } else { flashing.subtract(ids) }
        case .tap: if ev.pressed { clock.tap(at: now) }
        case .toggleTimeline(let id): if ev.pressed { timelineID == id ? stopTimeline() : startTimeline(id) }
        }
    }
}

public extension DMXPackets {
    /// Liest ein ArtDmx-Paket. nil bei anderem OpCode, falscher Kennung oder abgeschnittenen Daten.
    static func parseArtDmx(_ data: Data) -> (universe: Int, data: [UInt8])? {
        let b = [UInt8](data)
        guard b.count >= 18, Array(b[0..<8]) == Array("Art-Net".utf8) + [0], b[8] == 0x00, b[9] == 0x50 else { return nil }
        let len = Int(b[16]) << 8 | Int(b[17])
        guard b.count >= 18 + len else { return nil }
        return (Int(b[14]) | Int(b[15] & 0x7F) << 8, Array(b[18..<(18 + len)]))
    }
}

/// Empfaengt Art-Net auf UDP 6454 und gibt (Universum, Daten) weiter. Nicht gegen einen echten Sender getestet.
public final class ArtNetInput: @unchecked Sendable {
    public let packets: AsyncStream<(universe: Int, data: [UInt8])>
    private let continuation: AsyncStream<(universe: Int, data: [UInt8])>.Continuation
    private let listener = UDPListener()
    private var task: Task<Void, Never>?

    public init() {
        (packets, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(64))
    }

    @discardableResult
    public func start(port: UInt16 = 6454) async throws -> UInt16 {
        let p = try await listener.start(port: port)
        let d = listener.datagrams
        let c = continuation
        task = Task { for await dg in d { if let x = DMXPackets.parseArtDmx(dg.data) { c.yield(x) } } }
        return p
    }

    public func stop() { task?.cancel(); listener.stop(); continuation.finish() }
}
