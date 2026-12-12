import Foundation

/// grandMA3 mit den GrandOSC-Plugins (Plugins/MA3). Eigenes Protokoll unter `/gosc/`, siehe docs/PROTOCOLS.md.
/// Befehle, Fader und Tasten laufen wie beim `GrandMA3Adapter` ueber das OSC des Pults,
/// Anfragen an die Runtime ueber deren eigenen UDP-Port. Nicht an MA3 geprueft, siehe TESTING.md.
public struct GrandMA3RuntimeAdapter: ConsoleAdapter {
    public static let protocolVersion: Int32 = 1
    public static let defaultSendPort: UInt16 = 8005
    public static let defaultReceivePort: UInt16 = 8009
    public static let defaultRuntimePort: UInt16 = 8006

    public let id = "grandma3-runtime"
    public let displayName = "grandMA3 (Runtime-Plugin)"
    public let capabilities: ConsoleCapabilities = [.commandLine, .faders, .keys, .feedback, .ping, .runtime]
    public var base: GrandMA3Adapter
    /// Port, auf dem die App empfaengt. nil = die Runtime antwortet an den Absenderport.
    public var receivePort: UInt16?
    public var runtimePort: UInt16

    public init(base: GrandMA3Adapter = GrandMA3Adapter(),
                receivePort: UInt16? = GrandMA3RuntimeAdapter.defaultReceivePort,
                runtimePort: UInt16 = GrandMA3RuntimeAdapter.defaultRuntimePort) {
        self.base = base
        self.receivePort = receivePort
        self.runtimePort = runtimePort
    }

    public var defaultTransport: TransportSpec { .udpRuntime(listenPort: receivePort, runtimePort: runtimePort) }
    public var defaultPort: UInt16? { Self.defaultSendPort }

    private var hello: OSCMessage {
        OSCMessage("/gosc/hello", [.int(Self.protocolVersion), .int(Int32(receivePort ?? 0))])
    }

    /// Ein Gruss ist zugleich der Ping: die Runtime antwortet mit `/gosc/pong`.
    public var liveness: LivenessPolicy { .ping(message: hello, interval: 2, timeout: 8) }

    public func handshakeMessages() -> [OSCMessage] { [hello, OSCMessage("/gosc/refresh")] }

    public func messages(for action: ConsoleAction) throws -> [OSCMessage] {
        guard case .runtime(let request) = action else { return try base.messages(for: action) }
        switch request {
        case .refresh:
            return [OSCMessage("/gosc/refresh")]
        case .setPage(let page):
            guard (0...9999).contains(page) else { throw AdapterError.invalidArgument("Seite 0 bis 9999") }
            return [OSCMessage("/gosc/page", [.int(Int32(page))])]
        case .loadLayout(let slot):
            guard (1...8).contains(slot) else { throw AdapterError.invalidArgument("Layout-Platz 1 bis 8") }
            return [OSCMessage("/gosc/layout", [.int(Int32(slot))])]
        case .goodbye:
            return [OSCMessage("/gosc/bye")]
        }
    }

    public func feedback(from message: OSCMessage) -> ConsoleFeedback {
        var args = Reader(message.arguments)
        guard message.address.hasPrefix("/gosc/") else {
            // Annahme: Das Befehlsecho des Pults ("Send Command") kommt als `/cmd` mit Text. Nicht am Pult geprueft.
            if message.address == "/cmd" || message.address == "/\(base.profile.prefix)/cmd",
               let line = args.string() { return .history(line) }
            return base.feedback(from: message)
        }
        return parse(String(message.address.dropFirst("/gosc/".count)), &args) ?? .unrecognized(message)
    }

    private func parse(_ name: String, _ a: inout Reader) -> ConsoleFeedback? {
        switch name {
        case "pong":
            guard a.int() == Int(Self.protocolVersion), let session = a.int(), let version = a.string() else { return nil }
            return .runtimeReady(session: session, version: version)
        case "page":
            guard let n = a.int(), let label = a.string() else { return nil }
            return .executorPage(number: n, name: label)
        case "exec":
            guard let page = a.int(), let number = a.int(), let flags = a.int(), let label = a.string(),
                  let color = a.int(), let level = a.float(), let cue = a.string() else { return nil }
            return .executor(ExecutorState(id: ExecutorID(page: page, number: number), assigned: flags & 1 != 0,
                                           active: flags & 2 != 0, name: label,
                                           color: ConsoleColor(rgb: Int32(clamping: color)),
                                           level: min(max(level, 0), 1), cue: cue))
        case "history": return a.string().map { .history($0) }
        case "prompt": return a.string().map { .prompt($0) }
        case "layoutslot", "group", "preset":
            guard let slot = a.int(), let label = a.string(), let color = a.int() else { return nil }
            let kind: SlotKind = name == "group" ? .group : name == "preset" ? .preset : .layout
            return .slot(kind, SlotInfo(slot: slot, name: label, color: ConsoleColor(rgb: Int32(clamping: color))))
        case "grid/begin":
            guard let slot = a.int(), let number = a.int(), let label = a.string(), let count = a.int(),
                  count >= 0 else { return nil }
            return .layoutBegin(LayoutInfo(slot: slot, number: number, name: label, cellCount: count))
        case "grid/cells":
            var cells: [LayoutCell] = []
            while !a.isAtEnd {
                guard let index = a.int(), let label = a.string(), let x = a.int(), let y = a.int(),
                      let w = a.int(), let h = a.int() else { return nil }
                cells.append(LayoutCell(index: index, label: label, x: x, y: y, width: w, height: h))
            }
            return .layoutCells(cells)
        case "grid/end": return a.int().map { .layoutEnd(slot: $0) }
        case "cells":
            var states: [CellState] = []
            while !a.isAtEnd {
                guard let index = a.int(), let color = a.int(), let dimmer = a.float(), let flags = a.int()
                else { return nil }
                states.append(CellState(index: index, color: ConsoleColor(rgb: Int32(clamping: color)),
                                        dimmer: dimmer < 0 ? nil : min(dimmer, 1), selected: flags & 1 != 0))
            }
            return .cellStates(states)
        case "snapshot/begin": return a.int().map { .snapshotBegin(id: $0) }
        case "snapshot/end":
            guard let id = a.int(), let count = a.int() else { return nil }
            return .snapshotEnd(id: id, count: count)
        case "error": return a.string().map { .runtimeError($0) }
        default: return nil
        }
    }

    /// Liest Argumente der Reihe nach, nil bei falschem Typ.
    private struct Reader {
        private let args: [OSCArgument]
        private var index = 0
        init(_ args: [OSCArgument]) { self.args = args }
        var isAtEnd: Bool { index >= args.count }
        private mutating func next() -> OSCArgument? {
            guard index < args.count else { return nil }
            defer { index += 1 }
            return args[index]
        }
        mutating func int() -> Int? { if case .int(let v)? = next() { Int(v) } else { nil } }
        mutating func float() -> Double? {
            if case .float(let v)? = next(), v.isFinite { Double(v) } else { nil }
        }
        mutating func string() -> String? { if case .string(let v)? = next() { v } else { nil } }
    }
}
