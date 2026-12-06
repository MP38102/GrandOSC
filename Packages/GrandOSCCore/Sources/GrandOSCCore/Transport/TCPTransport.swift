import Foundation
import Network

/// Gemeinsame Schnittstelle fuer Listener (UDP und TCP), vor allem fuer das Mock-Pult.
public protocol PacketListener: AnyObject, Sendable {
    var datagrams: AsyncStream<UDPDatagram> { get }
    @discardableResult
    func start(port: UInt16, loopbackOnly: Bool) async throws -> UInt16
    func stop()
}

extension UDPListener: PacketListener {}

/// OSC ueber TCP (Network.framework) mit Laengenpraefix oder SLIP.
public final class TCPTransport: OSCTransport, @unchecked Sendable {
    public let events: AsyncStream<TransportEvent>
    private let continuation: AsyncStream<TransportEvent>.Continuation
    private let host: String
    private let port: UInt16
    private let framing: OSCFraming
    private let queue = DispatchQueue(label: "grandosc.tcp.transport")
    private var connection: NWConnection?
    private var deframer: StreamDeframer

    public init(host: String, port: UInt16, framing: OSCFraming = .lengthPrefixed) {
        self.host = host
        self.port = port
        self.framing = framing
        deframer = framing.makeDeframer()
        let (stream, cont) = AsyncStream<TransportEvent>.makeStream(bufferingPolicy: .bufferingNewest(256))
        events = stream
        continuation = cont
    }

    public func start() async throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw TransportError.failed("Ungueltiger Port \(port)")
        }
        let conn = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        queue.sync { connection = conn }
        let cont = continuation
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            let once = OnceFlag()
            conn.stateUpdateHandler = { [self] state in
                switch state {
                case .ready:
                    if once.fire() { c.resume(); readNext(conn) }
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
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                do {
                    for packet in try deframer.push(data) { continuation.yield(.received(packet)) }
                } catch {
                    continuation.yield(.failed("Framing: \(error)"))
                    conn.cancel()
                    return
                }
            }
            if let error {
                continuation.yield(.failed("\(error)"))
            } else if isComplete {
                continuation.yield(.failed("Gegenstelle hat die Verbindung geschlossen"))
            } else {
                readNext(conn)
            }
        }
    }

    public func send(_ data: Data) async throws {
        guard let conn = queue.sync(execute: { connection }) else { throw TransportError.notStarted }
        let framed = framing.frame(data)
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            conn.send(content: framed, completion: .contentProcessed { error in
                if let error { c.resume(throwing: TransportError.failed("\(error)")) } else { c.resume() }
            })
        }
    }

    public func stop() {
        queue.sync {
            connection?.cancel()
            connection = nil
        }
        continuation.finish()
    }
}

/// TCP-Server fuer das Mock-Pult. Antworten gehen ueber `reply` an die jeweilige Verbindung.
public final class TCPListener: PacketListener, @unchecked Sendable {
    public let datagrams: AsyncStream<UDPDatagram>
    private let continuation: AsyncStream<UDPDatagram>.Continuation
    private let framing: OSCFraming
    private let queue = DispatchQueue(label: "grandosc.tcp.listener")
    private var listener: NWListener?
    private var peers: [ObjectIdentifier: Peer] = [:]

    private final class Peer: @unchecked Sendable {
        let connection: NWConnection
        var deframer: StreamDeframer
        init(_ c: NWConnection, _ d: StreamDeframer) { connection = c; deframer = d }
    }

    public init(framing: OSCFraming = .lengthPrefixed) {
        self.framing = framing
        let (s, c) = AsyncStream<UDPDatagram>.makeStream(bufferingPolicy: .bufferingNewest(256))
        datagrams = s
        continuation = c
    }

    @discardableResult
    public func start(port: UInt16 = 0, loopbackOnly: Bool = false) async throws -> UInt16 {
        let params = NWParameters.tcp
        if loopbackOnly { params.requiredInterfaceType = .loopback }
        let nwPort: NWEndpoint.Port = port == 0 ? .any : NWEndpoint.Port(rawValue: port)!
        let l = try NWListener(using: params, on: nwPort)
        queue.sync { listener = l }
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<UInt16, Error>) in
            let once = OnceFlag()
            l.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if once.fire() { cont.resume(returning: l.port?.rawValue ?? port) }
                case .failed(let e):
                    if once.fire() { cont.resume(throwing: TransportError.failed("\(e)")) }
                case .cancelled:
                    if once.fire() { cont.resume(throwing: TransportError.notStarted) }
                default:
                    break
                }
            }
            l.start(queue: queue)
        }
    }

    public func stop() {
        queue.async { [self] in
            listener?.cancel()
            listener = nil
            for p in peers.values { p.connection.cancel() }
            peers.removeAll()
            continuation.finish()
        }
    }

    private func accept(_ conn: NWConnection) {
        let id = ObjectIdentifier(conn)
        let peer = Peer(conn, framing.makeDeframer())
        peers[id] = peer
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                guard let self else { return }
                queue.async { [self] in peers[id] = nil }
            default:
                break
            }
        }
        conn.start(queue: queue)
        receive(peer)
    }

    private func receive(_ peer: Peer) {
        let conn = peer.connection
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                guard let packets = try? peer.deframer.push(data) else { conn.cancel(); return }
                let fr = framing
                for p in packets {
                    continuation.yield(UDPDatagram(data: p, reply: { reply in
                        conn.send(content: fr.frame(reply), completion: .idempotent)
                    }))
                }
            }
            if error == nil, !isComplete { receive(peer) } else { conn.cancel() }
        }
    }
}
