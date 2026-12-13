import Darwin
import Foundation

/// IPv4-Adressen dieses Geraets, fuer den Diagnose-Hinweis "gleiches Netz".
public enum LocalNetwork {
    public struct Interface: Equatable, Sendable {
        public var address: String
        public var netmask: String
        public init(address: String, netmask: String) { self.address = address; self.netmask = netmask }
    }

    public static func interfaces() -> [Interface] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var out: [Interface] = []
        var next = list
        while let p = next {
            next = p.pointee.ifa_next
            let flags = Int32(p.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0, let a = p.pointee.ifa_addr,
                  let m = p.pointee.ifa_netmask, a.pointee.sa_family == UInt8(AF_INET) else { continue }
            out.append(Interface(address: text(a), netmask: text(m)))
        }
        return out
    }

    /// Liegt `host` in einem der Netze? nil, wenn `host` keine IPv4-Adresse ist oder keine Netze bekannt sind.
    public static func reachesDirectly(_ host: String, from interfaces: [Interface]) -> Bool? {
        guard let target = value(host), !interfaces.isEmpty else { return nil }
        // Dieses Geraet selbst (onPC auf demselben Rechner).
        if host.hasPrefix("127.") { return true }
        return interfaces.contains {
            guard let a = value($0.address), let m = value($0.netmask) else { return false }
            return a & m == target & m
        }
    }

    private static func value(_ s: String) -> UInt32? {
        var a = in_addr()
        return inet_pton(AF_INET, s, &a) == 1 ? a.s_addr : nil
    }

    private static func text(_ p: UnsafeMutablePointer<sockaddr>) -> String {
        p.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
            var address = $0.pointee.sin_addr
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &address, &buffer, socklen_t(INET_ADDRSTRLEN))
            return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
    }
}
