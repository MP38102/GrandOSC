import Foundation
import Network

public struct UDPDatagram: Sendable {
    public let data: Data
    /// Antwortet an den Absender dieses Datagramms.
    public let reply: @Sendable (Data) -> Void
}

public enum TransportError: Error, Equatable {
    case failed(String)
    case notStarted
}

/// Einmal-Schalter, damit eine Continuation genau einmal fortgesetzt wird.
final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false
    func fire() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if fired { return false }
        fired = true
        return true
    }
}

/// Empfaengt UDP-Datagramme auf einem lokalen Port (Network.framework).
public final class UDPListener: @unchecked Sendable {
    public let datagrams: AsyncStream<UDPDatagram>
    private let continuation: AsyncStream<UDPDatagram>.Continuation
    private let queue = DispatchQueue(label: "grandosc.udp.listener")
    private var listener: NWListener?
    private var peers: [ObjectIdentifier: NWConnection] = [:]

    public init() {
        let (stream, cont) = AsyncStream<UDPDatagram>.makeStream(bufferingPolicy: .bufferingNewest(256))
        datagrams = stream
        continuation = cont
    }

    /// Startet den Listener. `port` 0 waehlt einen freien Port. Gibt den tatsaechlichen Port zurueck.
    @discardableResult
    public func start(port: UInt16 = 0, loopbackOnly: Bool = false) async throws -> UInt16 {
        let params = NWParameters.udp
        if loopbackOnly {
            params.requiredInterfaceType = .loopback
        }
        let nwPort: NWEndpoint.Port = port == 0 ? .any : NWEndpoint.Port(rawValue: port)!
        let l = try NWListener(using: params, on: nwPort)
        queue.sync { listener = l }

        l.newConnectionHandler = { [weak self] conn in
            self?.accept(conn)
        }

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
            for c in peers.values { c.cancel() }
            peers.removeAll()
            continuation.finish()
        }
    }

    private func accept(_ conn: NWConnection) {
        let id = ObjectIdentifier(conn)
        peers[id] = conn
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
        receive(on: conn)
    }

    private func receive(on conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                continuation.yield(UDPDatagram(data: data, reply: { reply in
                    conn.send(content: reply, completion: .idempotent)
                }))
            }
            if error == nil {
                receive(on: conn)
            } else {
                conn.cancel()
            }
        }
    }
}
