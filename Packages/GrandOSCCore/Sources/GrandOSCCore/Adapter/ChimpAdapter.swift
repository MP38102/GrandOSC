import Foundation

public struct ChimpProfile: Codable, Equatable, Sendable {
    public enum NumberFormat: String, Codable, Sendable { case float, int }

    /// Datentyp der gesendeten Zahlen. Das Handbuch nennt ihn nicht. TouchOSC sendet ueblicherweise Floats.
    public var numberFormat: NumberFormat
    /// Obergrenze des Faderwertes. Das Handbuch nennt "0 < 1000".
    public var faderMax: Double
    /// Sendet `/ping` regelmaessig (TouchOSC-Einstellung "Send Ping", 60 s).
    /// Nicht mehr ausgewertet: der Ping ist jetzt der Verbindungstest und laeuft immer.
    public var sendPing: Bool
    /// Abstand der Pings (zugleich Wiederholung bei der Suche nach dem Pult).
    public var pingInterval: TimeInterval
    /// Sekunden ohne jede Nachricht vom Pult, bis die Verbindung als verloren gilt.
    public var lostAfter: TimeInterval
    /// Port, auf dem die Konsole Clients anspricht (TouchOSC "OSC Port (incoming)"). Nur Voreinstellung fuer den Empfang.
    public var listenPort: UInt16

    public init(numberFormat: NumberFormat = .float, faderMax: Double = 1000, sendPing: Bool = true,
                pingInterval: TimeInterval = 1.5, lostAfter: TimeInterval = 10, listenPort: UInt16 = 9000) {
        self.numberFormat = numberFormat
        self.faderMax = faderMax
        self.sendPing = sendPing
        self.pingInterval = pingInterval
        self.lostAfter = lostAfter
        self.listenPort = listenPort
    }

    public static let `default` = ChimpProfile()
}

/// Infinity Chimp (u. a. 300.G2) ueber OSC/UDP. Quelle: Handbuch V2-05, Kapitel 14.8, siehe docs/PROTOCOLS.md.
///
/// Senden an Konsolen-IP, Port 8000. Rueckmeldungen kommen an Port 9000 (laut TouchOSC-Konfigurationsbild).
/// Ehrlich zu den Faehigkeiten: Es gibt keine Kommandozeile als Text-Eingang, nur Tasten. Datentypen sind
/// im Handbuch nicht genannt (Profil `numberFormat`). Nicht gegen ein Pult geprueft.
///
/// Namen fuer `namedKey` und `namedFader` sind relativ zu `/chimp`, z. B. `fader/3/go`, `executor/2/flash`,
/// `programmer/keypad/record`, `programmer/blind/btn`; Fader: `fader/3`, `master/1`.
public struct ChimpAdapter: ConsoleAdapter {
    public let id = "chimp"
    public let displayName = "Infinity Chimp (OSC)"
    public let capabilities: ConsoleCapabilities = [.faders, .keys, .encoders, .feedback]
    public let defaultPort: UInt16? = 8000
    public var profile: ChimpProfile

    public init(profile: ChimpProfile = .default) {
        self.profile = profile
    }

    public var defaultTransport: TransportSpec { .udp(listenPort: profile.listenPort) }

    /// UDP kennt keine Verbindung. Verbunden gilt erst, wenn das Pult auf `/ping` geantwortet (oder sonst etwas
    /// gesendet) hat. Der Ping dient zugleich als Keep-alive fuer das Pult. Bleibt es `lostAfter` Sekunden still,
    /// gilt die Verbindung als verloren.
    public var liveness: LivenessPolicy {
        .ping(message: OSCMessage("/ping"), interval: profile.pingInterval, timeout: profile.lostAfter)
    }

    /// Der Ping aus `liveness` ersetzt das Keep-alive.
    public var keepAlive: KeepAlive? { nil }

    // MARK: Dokumentierte Pfade

    private static let keypadKeys: Set<String> = [
        "record", "edit", "delete", "copy", "move", "name", "open", "select", "link", "load", "off", "skip", "goto",
        "time", "fixture", "group", "preset", "cuelist", "cue", "effect", "minus", "plus", "thru", "full", "at",
        "fw_slash", "backspace", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "dot", "enter", "shift", "home", "set",
    ]
    private static let selectKeys: Set<String> = [
        "all_none", "next", "previous", "even_odd", "first_second_half", "random", "shuffle_selection", "invert",
    ]
    private static let featureKeys: Set<String> = [
        "intensity", "position", "color", "gobo", "beam", "shaper", "control", "special",
    ]
    private static let pageKeys: Set<String> = ["next", "previous", "template"]

    /// Prueft einen Tastennamen (relativ zu `/chimp`) gegen die dokumentierte Pfadliste.
    static func isDocumentedKey(_ name: String) -> Bool {
        let p = name.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        func number(_ s: String, _ r: ClosedRange<Int>) -> Bool { Int(s).map(r.contains) ?? false }
        switch (p.first ?? "", p.count) {
        case ("fader", 3):
            if p[1] == "page" { return Self.pageKeys.contains(p[2]) }
            return number(p[1], 1...30) && ["go", "pause", "flash"].contains(p[2])
        case ("executor", 3):
            if p[1] == "page" { return Self.pageKeys.contains(p[2]) }
            return number(p[1], 1...10) && p[2] == "flash"
        case ("master", 3): return number(p[1], 1...4) && p[2] == "flash"
        case ("virtual_executor", 3): return number(p[1], 1...128) && p[2] == "flash"
        case ("programmer", 3) where p[1] == "keypad": return Self.keypadKeys.contains(p[2])
        case ("programmer", 3) where ["blind", "highlight", "fan", "clear"].contains(p[1]): return p[2] == "btn"
        case ("programmer", 3) where p[1] == "select": return Self.selectKeys.contains(p[2])
        case ("programmer", 4) where p[1] == "feature" && p[2] == "select": return Self.featureKeys.contains(p[3])
        case ("programmer", 4) where p[1] == "encoder": return number(p[2], 1...4) && p[3] == "btn"
        case ("use_accel", 1), ("sync", 1): return true
        default: return false
        }
    }

    private func num(_ v: Double) -> OSCArgument {
        switch profile.numberFormat {
        case .float: .float(Float(v))
        case .int: .int(Int32(v.rounded()))
        }
    }

    public func messages(for action: ConsoleAction) throws -> [OSCMessage] {
        try checkSupport(action)
        switch action {
        case .namedKey(let name, let pressed):
            guard Self.isDocumentedKey(name) else { throw AdapterError.invalidArgument("Unbekannte Taste \(name)") }
            return [OSCMessage("/chimp/" + name, [num(pressed ? 1 : 0)])]
        case .namedFader(let name, let value):
            let p = name.split(separator: "/").map(String.init)
            guard p.count == 2, let n = Int(p[1]),
                  (p[0] == "fader" && (1...30).contains(n)) || (p[0] == "master" && (1...4).contains(n))
            else { throw AdapterError.invalidArgument("Unbekannter Fader \(name)") }
            let v = min(max(value, 0), 1) * profile.faderMax
            return [OSCMessage("/chimp/\(p[0])/\(n)/value", [num(v)])]
        case .encoder(let index, let delta):
            guard (1...4).contains(index) else { throw AdapterError.invalidArgument("Encoder 1 bis 4") }
            let d = Double(min(max(delta, -5), 5))
            return [OSCMessage("/chimp/programmer/encoder/\(index)/inc", [num(d)])]
        case .fader(let page, let number, let value):
            // Seite 1 = Playback-Fader, Seite 2 = Master. Die Chimp-Seite der Playbacks wird am Pult gewaehlt.
            switch page {
            case 1: return try messages(for: .namedFader(name: "fader/\(number)", value: value))
            case 2: return try messages(for: .namedFader(name: "master/\(number)", value: value))
            default: throw AdapterError.invalidArgument("Chimp: Seite 1 (Playbacks) oder 2 (Master)")
            }
        case .key(let page, let number, let pressed):
            // Seite 1 = Fader-Flash, Seite 2 = Executor-Flash, Seite 3 = Virtual Executor Flash
            switch page {
            case 1: return try messages(for: .namedKey(name: "fader/\(number)/flash", pressed: pressed))
            case 2: return try messages(for: .namedKey(name: "executor/\(number)/flash", pressed: pressed))
            case 3: return try messages(for: .namedKey(name: "virtual_executor/\(number)/flash", pressed: pressed))
            default: throw AdapterError.invalidArgument("Chimp: Seite 1 bis 3")
            }
        case .command, .playback, .selectFixtures, .recallGroup, .recallPreset, .runtime:
            throw AdapterError.unsupported
        case .tool(let t):
            switch t {
            case .feature(let f):
                guard Self.isDocumentedKey("programmer/feature/select/\(f)") else { throw AdapterError.invalidArgument("Unbekanntes Merkmal \(f)") }
                return [OSCMessage("/chimp/programmer/feature/select/\(f)", [num(1)])]
            case .panTilt(let pan, let tilt):
                // Pfad gesichert (Handbuch, "0 < 1" XY). Zwei Zahlen als Argumente ist eine Annahme, nicht belegt.
                return [OSCMessage("/chimp/programmer/pan_tilt", [num(min(max(pan, 0), 1)), num(min(max(tilt, 0), 1))])]
            case .tapTempo, .color:
                // Kein OSC-Pfad: Tempo nur per MIDI (Note 100 bis 102), Farbe nur als Merkmalwahl.
                throw AdapterError.unsupported
            }
        }
    }

    public func feedback(from message: OSCMessage) -> ConsoleFeedback {
        let a = message.address
        if a == "/ping" { return .heartbeat }
        guard a.hasPrefix("/chimp/") else { return .unrecognized(message) }
        let path = String(a.dropFirst("/chimp/".count))
        let parts = path.split(separator: "/").map(String.init)
        guard let leaf = parts.last, parts.count >= 2 else { return .unrecognized(message) }
        let control = parts.dropLast().joined(separator: "/")
        let first = message.arguments.first
        func asDouble() -> Double? {
            switch first {
            case .int(let i)?: Double(i)
            case .float(let f)?: Double(f)
            default: nil
            }
        }
        switch leaf {
        case "name", "text1", "text2":
            if case .string(let s)? = first { return .label(control: leaf == "name" ? control : path, text: s) }
        case "content":
            if control == "programmer/commandline", case .string(let s)? = first { return .consoleText(s) }
        case "led":
            if let v = asDouble() { return .led(control: control, on: v != 0) }
        case "error_led":
            if let v = asDouble() { return .led(control: control + "/error", on: v != 0) }
        case "value":
            if let v = asDouble() { return .value(control: control, value: min(max(v / profile.faderMax, 0), 1)) }
        default:
            break
        }
        return .unrecognized(message)
    }
}
