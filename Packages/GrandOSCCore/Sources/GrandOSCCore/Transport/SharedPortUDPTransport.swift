import Darwin
import Foundation

/// UDP ueber genau einen Socket: an den lokalen Port gebunden, von dort gesendet und dort empfangen.
/// So sieht die Gegenstelle als Absenderport denselben Port, auf dem die App zuhoert. Network.framework
/// kann das nicht sauber mit getrenntem Listener, deshalb BSD-Sockets. Nur IPv4.
/// Der Socket ist nicht verbunden, ein ICMP "Port nicht erreichbar" fuehrt also nicht zum Abbruch.
public final class SharedPortUDPTransport: OSCTransport, @unchecked Sendable {
    public let events: AsyncStream<TransportEvent>
    private let continuation: AsyncStream<TransportEvent>.Continuation
    private let host: String
    private let port: UInt16
    private let localPort: UInt16
    private let queue = DispatchQueue(label: "grandosc.udp.shared")
    private var descriptor: Int32 = -1
    private let closed = DispatchGroup()
    private var source: DispatchSourceRead?
    private var target = sockaddr_in()

    /// - Parameter localPort: Quell- und Empfangsport. 0 = beliebiger freier Port.
    public init(host: String, port: UInt16, localPort: UInt16) {
        self.host = host
        self.port = port
        self.localPort = localPort
        let (stream, cont) = AsyncStream<TransportEvent>.makeStream(bufferingPolicy: .bufferingNewest(8192))
        events = stream
        continuation = cont
    }

    public func start() async throws {
        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_DGRAM
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &result) == 0, let info = result else {
            throw TransportError.failed("Adresse nicht gefunden: \(host)")
        }
        defer { freeaddrinfo(result) }
        let resolved = info.pointee.ai_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }

        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { throw TransportError.failed("Socket: \(errno)") }
        var local = sockaddr_in()
        local.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        local.sin_family = sa_family_t(AF_INET)
        local.sin_port = localPort.bigEndian
        local.sin_addr.s_addr = INADDR_ANY
        let bound = withUnsafePointer(to: &local) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0 else {
            let code = errno
            close(fd)
            let why = code == EADDRINUSE ? "ist belegt, vermutlich durch eine andere App (zum Beispiel TouchOSC)"
                                         : String(cString: strerror(code))
            throw TransportError.failed("Port \(localPort) \(why)")
        }
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)

        let cont = continuation
        let expected = resolved.sin_addr.s_addr
        let reader = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        reader.setEventHandler {
            var buffer = [UInt8](repeating: 0, count: 65536)
            while true {
                var from = sockaddr_in()
                var length = socklen_t(MemoryLayout<sockaddr_in>.size)
                let count = withUnsafeMutablePointer(to: &from) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        recvfrom(fd, &buffer, buffer.count, 0, $0, &length)
                    }
                }
                if count <= 0 { break }
                // Nur Pakete vom Pult zaehlen.
                if from.sin_addr.s_addr == expected { cont.yield(.received(Data(buffer[0..<count]))) }
            }
        }
        let closed = closed
        closed.enter()
        reader.setCancelHandler { close(fd); closed.leave() }
        queue.sync {
            target = resolved
            descriptor = fd
            source = reader
        }
        reader.resume()
    }

    public func send(_ data: Data) async throws {
        try queue.sync {
            guard descriptor >= 0 else { throw TransportError.notStarted }
            var to = target
            let sent = data.withUnsafeBytes { bytes in
                withUnsafePointer(to: &to) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        sendto(descriptor, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
            guard sent == data.count else {
                throw TransportError.failed("Senden fehlgeschlagen: \(String(cString: strerror(errno)))")
            }
        }
    }

    public func stop() {
        queue.sync {
            descriptor = -1
            source?.cancel()
            source = nil
        }
        // Erst zurueckkehren, wenn der Port wirklich frei ist, damit ein neuer Versuch ihn binden kann.
        _ = closed.wait(timeout: .now() + 1)
        continuation.finish()
    }
}
