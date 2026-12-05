import Foundation

/// SIMULATION: Dies ist KEIN Lichtpult. Der Server nimmt OSC ueber UDP an, protokolliert alles und
/// spiegelt Fader- und Tastenwerte als Rueckmeldung zurueck. Das Rueckmeldeformat ist eine Annahme
/// und beweist nichts ueber das Verhalten eines echten grandMA3.
public actor MockConsoleServer {
    public static let banner = "SIMULATION: Mock-Pult, kein echtes Geraet"

    public private(set) var received: [OSCMessage] = []
    public private(set) var port: UInt16 = 0
    private let echoFeedback: Bool
    private let loopbackOnly: Bool
    private let listener = UDPListener()
    private var task: Task<Void, Never>?

    public init(echoFeedback: Bool = true, loopbackOnly: Bool = true) {
        self.echoFeedback = echoFeedback
        self.loopbackOnly = loopbackOnly
    }

    @discardableResult
    public func start(port requested: UInt16 = 0) async throws -> UInt16 {
        port = try await listener.start(port: requested, loopbackOnly: loopbackOnly)
        let echo = echoFeedback
        let datagrams = listener.datagrams
        task = Task { [weak self] in
            for await d in datagrams {
                guard let msg = try? OSCCodec.decode(d.data) else { continue }
                await self?.record(msg)
                if echo, msg.address != "/cmd" { d.reply(d.data) }
            }
        }
        return port
    }

    public func stop() {
        task?.cancel(); task = nil
        listener.stop()
    }

    private func record(_ m: OSCMessage) { received.append(m) }

    public func clear() { received.removeAll() }
}
