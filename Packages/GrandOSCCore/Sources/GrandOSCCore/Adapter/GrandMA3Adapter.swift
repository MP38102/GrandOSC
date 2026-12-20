import Foundation

/// Bindung eines Playback-Objekts (Feedback-Adresse) an ein Element der Oberflaeche.
public enum MA3Binding: Codable, Equatable, Sendable {
    case fader(page: Int, number: Int)
    case key(page: Int, number: Int)
}

/// Alles Pult- und Versionsabhaengige. Nichts davon ist fest im Adapter kodiert.
/// Defaults stammen aus docs/PROTOCOLS.md (Herstellerdoku), nicht gegen ein Pult geprueft.
public struct GrandMA3Profile: Codable, Equatable, Sendable {
    /// OSC-Prefix aus der Pult-Zeile, ohne Schraegstriche (z. B. "gma3"). Leer = keiner.
    public var prefix: String
    public var pageName: String
    public var faderName: String
    public var keyName: String
    /// FaderRange der OSCData-Zeile, Standard 100 (0 bis 100).
    public var faderRange: Int
    /// Anfaenge der Playback-Objektadressen fuer Feedback. Versionsabhaengig.
    public var feedbackObjectBases: [String]
    /// Feedback-Adresse des Grand Master (onPC 2.5.1.1).
    public var grandMasterAddress: String
    /// Feedback-Adresse -> Element der Oberflaeche.
    public var bindings: [String: MA3Binding]

    public init(prefix: String = "",
                pageName: String = "Page",
                faderName: String = "Fader",
                keyName: String = "Key",
                faderRange: Int = 100,
                feedbackObjectBases: [String] = ["/14.14.1.7", "/13.13.1.6", "/13.12"],
                grandMasterAddress: String = "/14.13.2.1",
                bindings: [String: MA3Binding] = [:]) {
        self.prefix = prefix.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.pageName = pageName
        self.faderName = faderName
        self.keyName = keyName
        self.faderRange = max(faderRange, 1)
        self.feedbackObjectBases = feedbackObjectBases
        self.grandMasterAddress = grandMasterAddress
        self.bindings = bindings
    }

    public static let `default` = GrandMA3Profile()

    /// SIMULATION: Bindungen, die das Mock-Pult fuer die Demo nutzt. Kein Hinweis auf ein echtes Pult.
    public static let simulationDemo = GrandMA3Profile(bindings: [
        "/13.13.1.6.1": .fader(page: 1, number: 201),
        "/13.13.1.6.2": .key(page: 1, number: 101),
    ])
}

/// grandMA3 ueber OSC (docs/PROTOCOLS.md, Herstellerdoku, nicht gegen ein Pult geprueft).
///
/// Eingang: `/cmd` String, `/Page{p}/Fader{n}` Int 0...FaderRange, `/Page{p}/Key{n}` Int 0 oder groesser 0.
/// Feedback (an onPC 2.5.1.1 gesehen): `/14.14.1.7.{Sequenz}` mit `sis` und `sifs`, Grand Master `/14.13.2.1` mit `sif`.
/// Aeltere Adressen aus der Herstellerdoku bleiben bekannt. Es gibt kein Echo der Eingangsadressen.
/// Es werden keine Bundles gesendet. Keine Ping-Funktion, daher nur "Zuletzt empfangen" als Heuristik.
public struct GrandMA3Adapter: ConsoleAdapter {
    /// Preset-Pool der Phaser-Presets ("All 1"). Gleicher Wert wie im Runtime-Plugin.
    public static let phaserPresetPool = 21
    public let id = "grandma3"
    public let displayName = "grandMA3 (OSC)"
    public let capabilities: ConsoleCapabilities = [.commandLine, .faders, .keys, .feedback]
    public let defaultTransport: TransportSpec = .udp(listenPort: nil)
    public let liveness: LivenessPolicy = .lastReceived(staleAfter: 10)
    public var profile: GrandMA3Profile

    public init(profile: GrandMA3Profile = .default) {
        self.profile = profile
    }

    private var root: String { profile.prefix.isEmpty ? "" : "/" + profile.prefix }

    public func messages(for action: ConsoleAction) throws -> [OSCMessage] {
        try checkSupport(action)
        switch action {
        case .command(let text):
            guard !text.isEmpty else { throw AdapterError.invalidArgument("Leerer Befehl") }
            return [OSCMessage(root + "/cmd", [.string(text)])]
        case .fader(let page, let number, let value):
            try validate(page: page, number: number)
            let v = Int32((min(max(value, 0), 1) * Double(profile.faderRange)).rounded())
            return [OSCMessage("\(root)/\(profile.pageName)\(page)/\(profile.faderName)\(number)", [.int(v)])]
        case .key(let page, let number, let pressed):
            try validate(page: page, number: number)
            return [OSCMessage("\(root)/\(profile.pageName)\(page)/\(profile.keyName)\(number)", [.int(pressed ? 1 : 0)])]
        case .tool(let t):
            // Ueber `/cmd`. Attributnamen (ColorRGB_R/G/B, Pan, Tilt) haengen vom Fixture-Typ ab: Annahme, nicht am Pult geprueft.
            func pct(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 100).rounded()) }
            switch t {
            case .color(let r, let g, let b):
                return try ["R": r, "G": g, "B": b].sorted { $0.key > $1.key }.flatMap {
                    try messages(for: .command("Attribute \"ColorRGB_\($0.key)\" At \(pct($0.value))"))
                }
            case .panTilt(let pan, let tilt):
                // Pan und Tilt sind am onPC physisch (Grad, geprueft). Bereich Annahme: Pan 540, Tilt 270 Grad um die Mitte.
                func deg(_ v: Double, _ range: Double) -> String { String(format: "%.1f", (min(max(v, 0), 1) - 0.5) * range) }
                return try messages(for: .command("Attribute \"Pan\" At \(deg(pan, 540))"))
                    + messages(for: .command("Attribute \"Tilt\" At \(deg(tilt, 270))"))
            case .framing(let axis, let value):
                // Am onPC 2.5.1.1 geprueft: Blade1A bis Blade4B und ShaperRot gibt es, Blade<n>Rot nicht an jedem Fixture.
                // Werte sind physisch (Readout Natural): Messer 0 bis 1 (je Fixture nach oben begrenzt), Drehung in Grad. Prozent gibt es nicht.
                let c = min(max(value, 0), 1)
                let natural: String
                let name: String
                switch axis {
                case .bladeA(let n) where (1...4).contains(n): name = "Blade\(n)A"; natural = String(format: "%.2f", c)
                case .bladeB(let n) where (1...4).contains(n): name = "Blade\(n)B"; natural = String(format: "%.2f", c)
                case .bladeRotation(let n) where (1...4).contains(n): name = "Blade\(n)Rot"; natural = String(format: "%.1f", (c - 0.5) * 90)
                case .shaperRotation: name = "ShaperRot"; natural = String(format: "%.1f", (c - 0.5) * 90)
                default: throw AdapterError.invalidArgument("Messer 1 bis 4")
                }
                return try messages(for: .command("Attribute \"\(name)\" At \(natural)"))
            case .tapTempo, .feature:
                throw AdapterError.unsupported
            }
        case .playback(let page, let number, let command):
            try validate(page: page, number: number)
            let keyword = switch command {
            case .go: "Go+"
            case .goBack: "Go-"
            case .pause: "Pause"
            }
            return try messages(for: .command("\(keyword) Page \(page).\(number)"))
        case .selectFixtures(let ids):
            // Nur Ziffern und Punkte, damit nichts anderes in die Kommandozeile gelangt.
            guard !ids.isEmpty, ids.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && ($0.isNumber || $0 == ".") } })
            else { throw AdapterError.invalidArgument("Ungueltige Fixture-Kennung") }
            return try stride(from: 0, to: ids.count, by: 20).flatMap { start in
                let chunk = ids[start..<min(start + 20, ids.count)].map { "Fixture " + $0 }.joined(separator: " + ")
                return try messages(for: .command("SelectFixtures " + chunk))
            }
        case .recallGroup(let n):
            guard n >= 1 else { throw AdapterError.invalidArgument("Gruppe muss >= 1 sein") }
            return try messages(for: .command("SelectFixtures Group \(n)"))
        case .recallPreset(let slot):
            guard slot >= 1 else { throw AdapterError.invalidArgument("Preset muss >= 1 sein") }
            return try messages(for: .command("At Preset \(Self.phaserPresetPool).\(slot)"))
        case .namedKey, .namedFader, .encoder, .runtime:
            throw AdapterError.unsupported
        }
    }

    /// Umkehrung von `messages(for:)`. Wird vom Mock-Pult genutzt, um Eingaenge zu verstehen.
    func parseInput(_ message: OSCMessage) -> ConsoleAction? {
        var address = message.address
        if !root.isEmpty, address.hasPrefix(root + "/") { address.removeFirst(root.count) }
        if address == "/cmd", case .string(let s)? = message.arguments.first { return .command(s) }
        let parts = address.split(separator: "/").map(String.init)
        guard parts.count == 2, parts[0].hasPrefix(profile.pageName),
              let page = Int(parts[0].dropFirst(profile.pageName.count)),
              case .int(let v)? = message.arguments.first else { return nil }
        if parts[1].hasPrefix(profile.faderName), let n = Int(parts[1].dropFirst(profile.faderName.count)) {
            return .fader(page: page, number: n, value: min(max(Double(v) / Double(profile.faderRange), 0), 1))
        }
        if parts[1].hasPrefix(profile.keyName), let n = Int(parts[1].dropFirst(profile.keyName.count)) {
            return .key(page: page, number: n, pressed: v != 0)
        }
        return nil
    }

    public func feedback(from message: OSCMessage) -> ConsoleFeedback {
        var address = message.address
        if !root.isEmpty, address.hasPrefix(root + "/") { address.removeFirst(root.count) }
        if address == profile.grandMasterAddress, message.arguments.count == 3, case .float(let f) = message.arguments[2] {
            return .value(control: "master/1", value: min(max(Double(f) / 100, 0), 1))
        }
        guard profile.feedbackObjectBases.contains(where: { address.hasPrefix($0 + ".") }) else {
            return .unrecognized(message)
        }
        let args = message.arguments
        guard case .string(let function)? = args.first, args.count >= 2, case .int(let second) = args[1] else {
            return .unrecognized(message)
        }
        let binding = profile.bindings[address]
        switch args.count {
        case 2:
            return state(address, function, second != 0, "", binding)
        case 3:
            switch args[2] {
            case .string(let label):
                return state(address, function, second != 0, label, binding)
            case .float(let f):
                let v = min(max(Double(f) / 100, 0), 1)
                if case .fader(let p, let n)? = binding { return .fader(page: p, number: n, value: v) }
                return .playbackFader(object: address, function: function, handle: Int(second), value: v)
            case .int(let delta):
                return .encoderDelta(object: address, function: function, handle: Int(second), delta: Int(delta))
            default:
                return .unrecognized(message)
            }
        case 4:
            // Sequenz-Fader: Funktion, 1, Prozent, Sequenzname.
            guard case .float(let f) = args[2], case .string = args[3] else { return .unrecognized(message) }
            return .playbackFader(object: address, function: function, handle: Int(second), value: min(max(Double(f) / 100, 0), 1))
        default:
            return .unrecognized(message)
        }
    }

    private func state(_ object: String, _ function: String, _ active: Bool, _ label: String,
                       _ binding: MA3Binding?) -> ConsoleFeedback {
        if case .key(let p, let n)? = binding { return .key(page: p, number: n, pressed: active) }
        return .playbackState(object: object, function: function, active: active, label: label)
    }

    private func validate(page: Int, number: Int) throws {
        guard page >= 1, number >= 1 else { throw AdapterError.invalidArgument("Seite und Nummer muessen >= 1 sein") }
    }
}
