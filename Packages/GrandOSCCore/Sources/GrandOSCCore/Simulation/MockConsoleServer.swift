import Foundation

public enum MockTransportKind: Equatable, Sendable {
    case udp
    case tcp(framing: OSCFraming)
}

/// Wie das Mock-Pult auf eine Eingangsnachricht antwortet. Reine Funktion.
public typealias MockResponder = @Sendable (OSCMessage) -> [OSCMessage]

/// SIMULATION: Antwortverhalten der Mock-Pulte. Das sind Annahmen aus docs/PROTOCOLS.md,
/// keine Messungen an echten Pulten.
public enum MockResponders {
    /// Wandelt Fader und Tasten in Playback-Objekt-Feedback um (sif, sis), sofern das Profil eine Bindung hat.
    public static func grandMA3(profile: GrandMA3Profile = .simulationDemo) -> MockResponder {
        let adapter = GrandMA3Adapter(profile: profile)
        return { message in
            guard let action = adapter.parseInput(message) else { return [] }
            switch action {
            case .fader(let page, let number, let value):
                guard let object = profile.bindings.first(where: { $0.value == .fader(page: page, number: number) })?.key
                else { return [] }
                return [OSCMessage(object, [.string("Fader"), .int(3), .float(Float(value * 100))])]
            case .key(let page, let number, let pressed):
                guard let object = profile.bindings.first(where: { $0.value == .key(page: page, number: number) })?.key
                else { return [] }
                return [OSCMessage(object, [.string("Key"), .int(pressed ? 1 : 0), .string("Simulierter Cue")])]
            default:
                return []
            }
        }
    }

    /// Beantwortet `/eos/ping` mit `/eos/out/ping` und spiegelt `/eos/cmd` als `/eos/out/cmd`.
    public static func eos() -> MockResponder {
        { message in
            switch message.address {
            case "/eos/ping": return [OSCMessage("/eos/out/ping", message.arguments)]
            case "/eos/cmd": return [OSCMessage("/eos/out/cmd", message.arguments)]
            default: return []
            }
        }
    }
}

/// SIMULATION: Dies ist KEIN Lichtpult. Der Server nimmt OSC ueber UDP oder TCP an, protokolliert alles und
/// antwortet nach `responder`. Das Antwortverhalten ist eine Annahme und beweist nichts ueber ein echtes Pult.
public actor MockConsoleServer {
    public static let banner = "SIMULATION: Mock-Pult, kein echtes Geraet"

    public private(set) var received: [OSCMessage] = []
    public private(set) var port: UInt16 = 0
    private var responding = true
    private let kind: MockTransportKind
    private let responder: MockResponder
    private let loopbackOnly: Bool
    private let listener: any PacketListener
    private var task: Task<Void, Never>?

    public init(kind: MockTransportKind = .udp,
                responder: @escaping MockResponder = MockResponders.grandMA3(),
                loopbackOnly: Bool = true) {
        self.kind = kind
        self.responder = responder
        self.loopbackOnly = loopbackOnly
        switch kind {
        case .udp: listener = UDPListener()
        case .tcp(let framing): listener = TCPListener(framing: framing)
        }
    }

    @discardableResult
    public func start(port requested: UInt16 = 0) async throws -> UInt16 {
        port = try await listener.start(port: requested, loopbackOnly: loopbackOnly)
        let datagrams = listener.datagrams
        task = Task { [weak self] in
            for await d in datagrams {
                guard let msg = try? OSCCodec.decode(d.data) else { continue }
                guard let self else { return }
                for reply in await handle(msg) { d.reply(OSCCodec.encode(reply)) }
            }
        }
        return port
    }

    public func stop() {
        task?.cancel(); task = nil
        listener.stop()
    }

    /// Schaltet Antworten ab, um ein stummes Pult zu simulieren.
    public func setResponding(_ on: Bool) { responding = on }

    public func clear() { received.removeAll() }

    private func handle(_ m: OSCMessage) -> [OSCMessage] {
        received.append(m)
        return responding ? responder(m) : []
    }
}
