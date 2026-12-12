import Foundation
import Network

public enum TransportEvent: Sendable, Equatable {
    case failed(String)
    case received(Data)
}

public protocol OSCTransport: Sendable {
    var events: AsyncStream<TransportEvent> { get }
    /// Kehrt zurueck, sobald der Transport sendebereit ist; wirft sonst.
    func start() async throws
    func send(_ data: Data) async throws
    func stop()
}

/// UDP-Client auf Network.framework: sendet an `host:port`, empfaengt optional auf `listenPort`.
public final class UDPTransport: OSCTransport, @unchecked Sendable {
    /// Zweites Ziel am selben Rechner: Pakete, die mit `addressPrefix` beginnen, gehen an diesen Port.
    public struct Side: Sendable {
        public var port: UInt16
        public var addressPrefix: String
        public init(port: UInt16, addressPrefix: String) {
            self.port = port; self.addressPrefix = addressPrefix
        }
    }

    private let side: Side?
    private var sideConnection: NWConnection?
    public let events: AsyncStream<TransportEvent>
    private let continuation: AsyncStream<TransportEvent>.Continuation
    private let host: String
    private let port: UInt16
    private let listenPort: UInt16?
    private let queue = DispatchQueue(label: "grandosc.udp.transport")
    private var connection: NWConnection?
    private let listener = UDPListener()
    private var forwardTask: Task<Void, Never>?
    public private(set) var actualListenPort: UInt16?

    public init(host: String, port: UInt16, listenPort: UInt16? = nil, side: Side? = nil) {
        self.side = side
        self.host = host
        self.port = port
        self.listenPort = listenPort
        let (stream, cont) = AsyncStream<TransportEvent>.makeStream(bufferingPolicy: .bufferingNewest(8192))
        events = stream
        continuation = cont
    }

    public func start() async throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw TransportError.failed("Ungueltiger Port \(port)")
        }
        if let listenPort {
            actualListenPort = try await listener.start(port: listenPort)
            let datagrams = listener.datagrams
            let cont = continuation
            // Nur Pakete vom Pult zaehlen. Ist das Ziel keine IP-Adresse oder der Absender unbekannt, wird nicht gefiltert.
            let expected: String? = (IPv4Address(host) != nil || IPv6Address(host) != nil)
                ? UDPDatagram.normalizeHost(host) : nil
            forwardTask = Task {
                for await d in datagrams {
                    if let expected, let from = d.remoteHost, UDPDatagram.normalizeHost(from) != expected { continue }
                    cont.yield(.received(d.data))
                }
            }
        }

        let conn = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .udp)
        queue.sync { connection = conn }
        try await open(conn)
        if let side {
            guard let sidePort = NWEndpoint.Port(rawValue: side.port) else {
                throw TransportError.failed("Ungueltiger Port \(side.port)")
            }
            let second = NWConnection(host: NWEndpoint.Host(host), port: sidePort, using: .udp)
            queue.sync { sideConnection = second }
            try await open(second)
        }
    }

    private func open(_ conn: NWConnection) async throws {
        let cont = continuation
        // Antworten gehen an den Quellport der sendenden Verbindung, daher hier ebenfalls empfangen.
        let receiving = OnceFlag()
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            let once = OnceFlag()
            conn.stateUpdateHandler = { [self] state in
                switch state {
                case .ready:
                    if once.fire() { c.resume() }
                    if receiving.fire() { self.readNext(conn) }
                case .failed(let e):
                    if once.fire() { c.resume(throwing: TransportError.failed("\(e)")) } else { cont.yield(.failed("\(e)")) }
                case .waiting(let e):
                    if once.fire() { c.resume(throwing: TransportError.failed("Kein Weg zum Ziel: \(e)")) } else { cont.yield(.failed("\(e)")) }
                case .cancelled:
                    if once.fire() { c.resume(throwing: TransportError.notStarted) }
                default:
                    break
                }
            }
            conn.start(queue: queue)
        }
    }

    private func readNext(_ conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, !data.isEmpty { continuation.yield(.received(data)) }
            if error == nil { readNext(conn) }
        }
    }

    public func send(_ data: Data) async throws {
        let toSide = side.map { data.starts(with: Data($0.addressPrefix.utf8)) } ?? false
        guard let conn = queue.sync(execute: { toSide ? sideConnection : connection }) else {
            throw TransportError.notStarted
        }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            conn.send(content: data, completion: .contentProcessed { error in
                if let error { c.resume(throwing: TransportError.failed("\(error)")) } else { c.resume() }
            })
        }
    }

    public func stop() {
        forwardTask?.cancel()
        listener.stop()
        queue.sync {
            connection?.cancel()
            connection = nil
            sideConnection?.cancel()
            sideConnection = nil
        }
        continuation.finish()
    }
}
