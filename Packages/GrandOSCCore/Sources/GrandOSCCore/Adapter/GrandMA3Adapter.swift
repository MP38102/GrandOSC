import Foundation

/// grandMA3 ueber OSC (Doku help.malighting.com 2.2, nicht gegen ein echtes Pult geprueft).
///
/// - `/cmd` mit String sendet eine Kommandozeile (am Pult: Receive Command = Yes).
/// - Fader: `/Page{p}/Fader{n}` mit Integer 0...100.
/// - Tasten: `/Page{p}/Key{n}` mit Integer 1 (gedrueckt) oder 0 (losgelassen).
/// - Rueckmeldung: Format laut Doku nicht beschrieben. Annahme: gleiches Schema wie beim Senden.
///   Muss per Mitschnitt am echten Pult bestaetigt werden.
public struct GrandMA3Adapter: ConsoleAdapter {
    public let id = "grandma3"
    public let displayName = "grandMA3 (OSC)"
    public let capabilities: ConsoleCapabilities = [.commandLine, .faders, .keys, .feedback]
    public let prefix: String

    /// - Parameter prefix: optionaler OSC-Prefix aus der Pult-Konfiguration, z. B. "/ma3".
    public init(prefix: String = "") {
        self.prefix = prefix
    }

    public func messages(for action: ConsoleAction) throws -> [OSCMessage] {
        try checkSupport(action)
        switch action {
        case .command(let text):
            guard !text.isEmpty else { throw AdapterError.invalidArgument("Leerer Befehl") }
            return [OSCMessage(prefix + "/cmd", [.string(text)])]
        case .fader(let page, let number, let value):
            try validate(page: page, number: number)
            let v = Int32((min(max(value, 0), 1) * 100).rounded())
            return [OSCMessage("\(prefix)/Page\(page)/Fader\(number)", [.int(v)])]
        case .key(let page, let number, let pressed):
            try validate(page: page, number: number)
            return [OSCMessage("\(prefix)/Page\(page)/Key\(number)", [.int(pressed ? 1 : 0)])]
        }
    }

    public func feedback(from message: OSCMessage) -> ConsoleFeedback {
        var address = message.address
        if !prefix.isEmpty, address.hasPrefix(prefix) { address.removeFirst(prefix.count) }
        let parts = address.split(separator: "/").map(String.init)
        guard parts.count == 2, parts[0].hasPrefix("Page"),
              let page = Int(parts[0].dropFirst(4)),
              let arg = message.arguments.first else { return .unrecognized(message) }
        let value: Double?
        switch arg {
        case .int(let i): value = Double(i)
        case .float(let f): value = Double(f)
        default: value = nil
        }
        guard let value else { return .unrecognized(message) }
        if parts[1].hasPrefix("Fader"), let n = Int(parts[1].dropFirst(5)) {
            return .fader(page: page, number: n, value: min(max(value / 100, 0), 1))
        }
        if parts[1].hasPrefix("Key"), let n = Int(parts[1].dropFirst(3)) {
            return .key(page: page, number: n, pressed: value != 0)
        }
        return .unrecognized(message)
    }

    private func validate(page: Int, number: Int) throws {
        guard page >= 1, number >= 1 else { throw AdapterError.invalidArgument("Seite und Nummer muessen >= 1 sein") }
    }
}
