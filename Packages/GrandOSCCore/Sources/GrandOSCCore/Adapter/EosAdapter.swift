import Foundation

public struct EosProfile: Codable, Equatable, Sendable {
    /// OSC-Benutzer (`/eos/user/<n>/...`). nil = Standardbenutzer des Pults.
    public var userNumber: Int?
    /// Faderbaenke, die beim Verbinden mit `/eos/fader/<bank>/config/<anzahl>` angelegt werden. Bank 0 ist der Master.
    public var faderBanks: [Int: Int]
    /// Parameter, die beim Verbinden mit `/eos/subscribe/param/<name>` abonniert werden.
    public var subscribedParameters: [String]
    /// Haengt bei Kommandozeilen ein `#` an, falls keins am Ende steht (Eos schliesst den Befehl damit ab).
    public var terminateCommands: Bool
    public var pingInterval: TimeInterval
    public var pingTimeout: TimeInterval

    public init(userNumber: Int? = nil,
                faderBanks: [Int: Int] = [:],
                subscribedParameters: [String] = [],
                terminateCommands: Bool = true,
                pingInterval: TimeInterval = 5,
                pingTimeout: TimeInterval = 12) {
        self.userNumber = userNumber
        self.faderBanks = faderBanks
        self.subscribedParameters = subscribedParameters
        self.terminateCommands = terminateCommands
        self.pingInterval = pingInterval
        self.pingTimeout = pingTimeout
    }

    public static let `default` = EosProfile()
}

/// ETC Eos ueber OSC/TCP, Port 3032 (docs/PROTOCOLS.md, Herstellerdoku, nicht gegen ein Pult geprueft).
/// Eingang: `/eos/cmd`, `/eos/key/<name>` (1.0/0.0), `/eos/fader/<bank>/<index>` (0.0 bis 1.0).
/// Verbindungstest: `/eos/ping`, Antwort `/eos/out/ping`.
public struct EosAdapter: ConsoleAdapter {
    public let id = "eos"
    public let displayName = "ETC Eos (OSC)"
    public let capabilities: ConsoleCapabilities = [.commandLine, .faders, .keys, .feedback, .ping]
    public let defaultTransport: TransportSpec
    public let defaultPort: UInt16? = 3032
    public var profile: EosProfile

    public init(profile: EosProfile = .default, framing: OSCFraming = .lengthPrefixed) {
        self.profile = profile
        self.defaultTransport = .tcp(framing: framing)
    }

    public var liveness: LivenessPolicy {
        .ping(message: OSCMessage(root + "/ping", [.string("grandosc")]),
              interval: profile.pingInterval, timeout: profile.pingTimeout)
    }

    private var root: String {
        if let u = profile.userNumber { return "/eos/user/\(u)" }
        return "/eos"
    }

    public func handshakeMessages() -> [OSCMessage] {
        var out: [OSCMessage] = []
        for (bank, count) in profile.faderBanks.sorted(by: { $0.key < $1.key }) {
            out.append(OSCMessage("\(root)/fader/\(bank)/config/\(count)"))
        }
        for p in profile.subscribedParameters {
            out.append(OSCMessage("\(root)/subscribe/param/\(p)", [.int(1)]))
        }
        return out
    }

    public func messages(for action: ConsoleAction) throws -> [OSCMessage] {
        try checkSupport(action)
        switch action {
        case .command(let text):
            guard !text.isEmpty else { throw AdapterError.invalidArgument("Leerer Befehl") }
            let t = profile.terminateCommands && !text.hasSuffix("#") ? text + "#" : text
            return [OSCMessage(root + "/cmd", [.string(t)])]
        case .fader(let bank, let index, let value):
            guard bank >= 0, index >= 1 else { throw AdapterError.invalidArgument("Bank >= 0 und Index >= 1") }
            return [OSCMessage("\(root)/fader/\(bank)/\(index)", [.float(Float(min(max(value, 0), 1)))])]
        case .namedKey(let name, let pressed):
            guard !name.isEmpty, !name.contains("/") else { throw AdapterError.invalidArgument("Ungueltiger Tastenname") }
            return [OSCMessage("\(root)/key/\(name)", [.float(pressed ? 1 : 0)])]
        case .tool(let t):
            // Alles ueber die Kommandozeile `/eos/cmd` auf die aktuelle Auswahl. Syntax der Befehle ist Annahme, nicht am Pult geprueft.
            func pct(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 100).rounded()) }
            switch t {
            case .color(let r, let g, let b):
                let (h, sat) = Self.hueSaturation(r, g, b)
                return try messages(for: .command("Hue \(Int(h.rounded())) Saturation \(Int(sat.rounded()))"))
            case .panTilt(let pan, let tilt):
                return try messages(for: .command("Pan At \(pct(pan)) Tilt At \(pct(tilt))"))
            case .tapTempo, .feature, .framing:
                throw AdapterError.unsupported
            }
        case .key, .namedFader, .encoder, .playback, .selectFixtures, .recallGroup, .recallPreset, .runtime:
            throw AdapterError.unsupported   // Eos: Tasten nur ueber Namen, Fader ueber Bank/Index
        }
    }

    public func feedback(from message: OSCMessage) -> ConsoleFeedback {
        let out = root + "/out"
        guard message.address.hasPrefix(out + "/") || message.address.hasPrefix("/eos/out/") else {
            return .unrecognized(message)
        }
        let rest = message.address.hasPrefix(out + "/") ? String(message.address.dropFirst(out.count)) :
            String(message.address.dropFirst("/eos/out".count))
        if rest == "/ping" { return .heartbeat }
        if rest == "/cmd", case .string(let s)? = message.arguments.first { return .consoleText(s) }
        return .unrecognized(message)
    }

    /// RGB (0...1) nach Hue 0...360 und Saturation 0...100.
    static func hueSaturation(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double) {
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        guard d > 0 else { return (0, 0) }
        var h: Double
        if mx == r { h = (g - b) / d + (g < b ? 6 : 0) } else if mx == g { h = (b - r) / d + 2 } else { h = (r - g) / d + 4 }
        h *= 60
        return (h, d / mx * 100)
    }
}
