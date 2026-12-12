import Foundation
import Network

public struct UDPDatagram: Sendable {
    public let data: Data
    /// Antwortet an den Absender dieses Datagramms.
    public let reply: @Sendable (Data) -> Void
    /// Absenderadresse ohne Port und Schnittstelle (z. B. "192.168.0.10"), falls bekannt.
    public let remoteHost: String?

    public init(data: Data, reply: @escaping @Sendable (Data) -> Void, remoteHost: String? = nil) {
        self.data = data
        self.reply = reply
        self.remoteHost = remoteHost
    }

    /// Gleicht eine Absenderadresse mit einem Ziel ab. `::ffff:` und Schnittstellenzusatz (`%en0`) werden ignoriert.
    static func normalizeHost(_ s: String) -> String {
        var h = s.lowercased()
        if let i = h.firstIndex(of: "%") { h = String(h[..<i]) }
        if h.hasPrefix("::ffff:") { h = String(h.dropFirst(7)) }
        return h
    }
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
        let (stream, cont) = AsyncStream<UDPDatagram>.makeStream(bufferingPolicy: .bufferingNewest(8192))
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
                var remote: String?
                if case .hostPort(let host, _) = conn.endpoint {
                    switch host {
                    case .ipv4(let a): remote = "\(a)"
                    case .ipv6(let a): remote = "\(a)"
                    default: break
                    }
                }
                continuation.yield(UDPDatagram(data: data, reply: { reply in
                    conn.send(content: reply, completion: .idempotent)
                }, remoteHost: remote))
            }
            if error == nil {
                receive(on: conn)
            } else {
                conn.cancel()
            }
        }
    }
}
