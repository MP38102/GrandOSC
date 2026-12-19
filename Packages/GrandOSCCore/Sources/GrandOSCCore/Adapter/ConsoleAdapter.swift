import Foundation

public struct ConsoleCapabilities: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let commandLine = ConsoleCapabilities(rawValue: 1 << 0)
    public static let faders = ConsoleCapabilities(rawValue: 1 << 1)
    public static let keys = ConsoleCapabilities(rawValue: 1 << 2)
    public static let encoders = ConsoleCapabilities(rawValue: 1 << 3)
    public static let feedback = ConsoleCapabilities(rawValue: 1 << 4)
    /// Pult liefert eine echte Antwort auf Ping (Protokoll-Liveness).
    public static let ping = ConsoleCapabilities(rawValue: 1 << 5)
    /// Ein Plugin auf dem Pult liefert Namen, Farben, Pegel und Layouts.
    public static let runtime = ConsoleCapabilities(rawValue: 1 << 6)
}

/// Herstelleruebergreifende Aktionen der Oberflaeche. Werte der Fader sind normiert 0...1.
public enum ConsoleAction: Equatable, Sendable {
    case command(String)
    case fader(page: Int, number: Int, value: Double)
    case key(page: Int, number: Int, pressed: Bool)
    /// Taste mit Namen (z. B. Eos "Go_0"), fuer Pulte ohne Seite/Nummer-Schema.
    case namedKey(name: String, pressed: Bool)
    /// Fader mit Namen statt Seite/Nummer (z. B. Chimp "fader/3", "master/1"). Wert 0...1.
    case namedFader(name: String, value: Double)
    /// Drehgeber, relative Drehung in Rasterschritten (negativ = links).
    case encoder(index: Int, delta: Int)
    /// Programmer-Werkzeuge. Jeder Adapter entscheidet je Werkzeug, ob es einen belegten Pfad gibt (sonst `unsupported`).
    case tool(ToolAction)
    /// Wiedergabetaste eines Executors (Go+, Go-, Pause).
    case playback(page: Int, number: Int, command: PlaybackCommand)
    /// Fixtures nach Kennung auswaehlen (z. B. "201" oder "1.4.1").
    case selectFixtures([String])
    case recallGroup(Int)
    /// Phaser-Preset nach Platz.
    case recallPreset(Int)
    /// Anfrage an das Runtime-Plugin.
    case runtime(RuntimeRequest)

    var requiredCapability: ConsoleCapabilities {
        switch self {
        case .command: .commandLine
        case .fader, .namedFader: .faders
        case .key, .namedKey: .keys
        case .encoder: .encoders
        case .tool: []
        case .playback, .selectFixtures, .recallGroup, .recallPreset: .commandLine
        case .runtime: .runtime
        }
    }
}

public enum PlaybackCommand: Equatable, Sendable { case go, goBack, pause }

public enum RuntimeRequest: Equatable, Sendable {
    /// Momentaufnahme neu anfordern.
    case refresh
    /// Executor-Seite wechseln. 0 = der Seite des Pults folgen.
    case setPage(Int)
    case loadLayout(slot: Int)
    case goodbye
}

/// Framing-Achsen eines Fixtures (Blendenschieber, "Shaper"): Messer 1 bis 4 mit je zwei Enden A und B, Drehung je Messer, Gesamtdrehung.
public enum FramingAxis: Equatable, Sendable {
    case bladeA(Int), bladeB(Int), bladeRotation(Int), shaperRotation
}

/// Programmer-Werkzeuge der App. Werte normiert 0...1, Merkmalnamen wie in der Chimp-Anleitung (intensity, position, color, gobo ...).
public enum ToolAction: Equatable, Sendable {
    case tapTempo(bpm: Double)
    case color(red: Double, green: Double, blue: Double)
    case panTilt(pan: Double, tilt: Double)
    case feature(String)
    case framing(FramingAxis, Double)

    public enum Kind: String, CaseIterable, Sendable { case tapTempo, color, panTilt, feature, framing }
    public var kind: Kind {
        switch self {
        case .tapTempo: .tapTempo
        case .color: .color
        case .panTilt: .panTilt
        case .feature: .feature
        case .framing: .framing
        }
    }
    /// Beispielaktion zum Pruefen, ob ein Adapter das Werkzeug kennt.
    public static func sample(_ k: Kind) -> ToolAction {
        switch k {
        case .tapTempo: .tapTempo(bpm: 120)
        case .color: .color(red: 1, green: 0, blue: 0)
        case .panTilt: .panTilt(pan: 0.5, tilt: 0.5)
        case .feature: .feature("gobo")
        case .framing: .framing(.bladeA(1), 0.5)
        }
    }
}

public enum ConsoleFeedback: Equatable, Sendable {
    case fader(page: Int, number: Int, value: Double)
    case key(page: Int, number: Int, pressed: Bool)
    /// Rohmeldung eines Playback-Objekts ohne Bindung an einen Fader der Oberflaeche. `value` normiert 0...1.
    case playbackFader(object: String, function: String, handle: Int, value: Double)
    case playbackState(object: String, function: String, active: Bool, label: String)
    case encoderDelta(object: String, function: String, handle: Int, delta: Int)
    /// Beschriftung eines Bedienelements (Chimp `/name`, `/text1`).
    case label(control: String, text: String)
    /// LED eines Bedienelements.
    case led(control: String, on: Bool)
    /// Wert eines benannten Faders.
    case value(control: String, value: Double)
    /// Antwort auf Ping.
    case heartbeat
    case consoleText(String)
    // Daten eines Runtime-Plugins.
    /// Antwort der Runtime. `session` aendert sich bei jedem Neustart des Plugins.
    case runtimeReady(session: Int, version: String)
    case executorPage(number: Int, name: String)
    case executor(ExecutorState)
    /// Zeile des Befehlsverlaufs.
    case history(String)
    case prompt(String)
    case slot(SlotKind, SlotInfo)
    case layoutBegin(LayoutInfo)
    case layoutCells([LayoutCell])
    case layoutEnd(slot: Int)
    case cellStates([CellState])
    case snapshotBegin(id: Int)
    case snapshotEnd(id: Int, count: Int)
    case runtimeError(String)
    case unrecognized(OSCMessage)

    /// Stammt die Meldung vom Runtime-Plugin?
    public var isFromRuntime: Bool {
        switch self {
        case .runtimeReady, .executorPage, .executor, .prompt, .slot, .layoutBegin, .layoutCells, .layoutEnd,
             .cellStates, .snapshotBegin, .snapshotEnd, .runtimeError: true
        default: false
        }
    }

    /// Zaehlt die Meldung zur Vollstaendigkeit einer Momentaufnahme?
    var countsForSnapshot: Bool {
        switch self {
        case .executorPage, .executor, .slot, .layoutBegin, .layoutCells, .layoutEnd: true
        default: false
        }
    }
}

public enum AdapterError: Error, Equatable {
    case unsupported
    case invalidArgument(String)
}

/// Wie ein Adapter erkennt, ob das Pult noch da ist.
public enum LivenessPolicy: Equatable, Sendable {
    /// Keine Pruefung. Verbunden heisst nur "Transport bereit".
    case none
    /// Nur Anzeige: Wann kam zuletzt etwas vom Pult? Der Zustand wechselt nie von allein auf `lost`.
    /// Fuer Pulte ohne Ping (grandMA3), die nur bei Aenderungen senden.
    case lastReceived(staleAfter: TimeInterval)
    /// Kommt `timeout` lang nichts, gilt die Verbindung als verloren. Nur sinnvoll, wenn das Pult regelmaessig sendet.
    case silenceIsLoss(timeout: TimeInterval)
    /// Aktiver Ping. Kommt nach `timeout` keine Meldung, gilt die Verbindung als verloren.
    case ping(message: OSCMessage, interval: TimeInterval, timeout: TimeInterval)
}

/// Nachricht, die der Client regelmaessig sendet, damit das Pult ihn als verbunden fuehrt (Chimp `/ping`).
/// Unabhaengig von `LivenessPolicy`: das Pult muss nicht antworten.
public struct KeepAlive: Equatable, Sendable {
    public var message: OSCMessage
    public var interval: TimeInterval
    /// Ohne Argumente auch ohne Typ-Tag senden.
    public var omitEmptyTypeTag: Bool
    public init(message: OSCMessage, interval: TimeInterval, omitEmptyTypeTag: Bool = false) {
        self.message = message
        self.interval = interval
        self.omitEmptyTypeTag = omitEmptyTypeTag
    }
}

/// Mit welchem Transport ein Adapter standardmaessig spricht.
public enum TransportSpec: Equatable, Sendable {
    case udp(listenPort: UInt16?)
    case tcp(framing: OSCFraming)
    /// Zwei UDP-Ziele: OSC des Pults auf dem gewaehlten Port, Nachrichten unter `/gosc/` an `runtimePort`.
    case udpRuntime(listenPort: UInt16?, runtimePort: UInt16)
    /// Ein Socket: von `localPort` senden und dort empfangen (0 = beliebiger Port).
    case udpSharedPort(localPort: UInt16)

    public func makeTransport(host: String, port: UInt16) -> any OSCTransport {
        switch self {
        case .udp(let listen): UDPTransport(host: host, port: port, listenPort: listen)
        case .udpSharedPort(let local): SharedPortUDPTransport(host: host, port: port, localPort: local)
        case .tcp(let framing): TCPTransport(host: host, port: port, framing: framing)
        case .udpRuntime(let listen, let runtime):
            UDPTransport(host: host, port: port, listenPort: listen,
                         side: .init(port: runtime, addressPrefix: "/gosc/"))
        }
    }
}

/// Textkanal fuer Pulte ohne OSC (grandMA2 per Telnet, Avolites Titan per HTTP).
/// Nur der Vertrag. Es gibt noch keine Implementierung und keinen Adapter dafuer.
public enum TextChannelKind: Equatable, Sendable {
    case telnet(defaultPort: UInt16)
    case http(defaultPort: UInt16)
}

public protocol TextChannelTransport: Sendable {
    var lines: AsyncStream<String> { get }
    func start() async throws
    func send(line: String) async throws
    func stop()
}

/// Herstellerlogik lebt nur hier: Aktion -> OSC und OSC -> Rueckmeldung. Kein I/O.
public protocol ConsoleAdapter: Sendable {
    var id: String { get }
    var displayName: String { get }
    var capabilities: ConsoleCapabilities { get }
    var defaultTransport: TransportSpec { get }
    var defaultPort: UInt16? { get }
    var liveness: LivenessPolicy { get }
    var keepAlive: KeepAlive? { get }
    /// Nachrichten, die nach jedem (Wieder-)Verbinden gesendet werden.
    func handshakeMessages() -> [OSCMessage]
    /// Nur fuer Adapter ohne OSC.
    var textChannel: TextChannelKind? { get }
    func messages(for action: ConsoleAction) throws -> [OSCMessage]
    func feedback(from message: OSCMessage) -> ConsoleFeedback
}

extension ConsoleAdapter {
    public var liveness: LivenessPolicy { .none }
    public var keepAlive: KeepAlive? { nil }
    public func handshakeMessages() -> [OSCMessage] { [] }
    public var textChannel: TextChannelKind? { nil }
    public var defaultPort: UInt16? { nil }

    /// Hat der Adapter fuer dieses Werkzeug einen Pfad?
    public func supports(tool kind: ToolAction.Kind) -> Bool {
        (try? messages(for: .tool(.sample(kind)))) != nil
    }

    func checkSupport(_ action: ConsoleAction) throws {
        guard capabilities.contains(action.requiredCapability) else { throw AdapterError.unsupported }
    }
}
