import Foundation

public enum OSCArgument: Equatable, Sendable {
    case int(Int32)
    case float(Float)
    case string(String)
    case bool(Bool)
}

public struct OSCMessage: Equatable, Sendable {
    public var address: String
    public var arguments: [OSCArgument]
    public init(_ address: String, _ arguments: [OSCArgument] = []) {
        self.address = address
        self.arguments = arguments
    }
}

public enum OSCError: Error, Equatable {
    case malformed
}

public enum OSCCodec {
    // MARK: Encode
    /// - Parameter omitEmptyTypeTag: Bei Nachrichten ohne Argumente auch das leere Typ-Tag "," weglassen.
    public static func encode(_ m: OSCMessage, omitEmptyTypeTag: Bool = false) -> Data {
        var d = Data()
        appendString(m.address, to: &d)
        var tags = ","
        for a in m.arguments {
            switch a {
            case .int: tags += "i"
            case .float: tags += "f"
            case .string: tags += "s"
            case .bool(let b): tags += b ? "T" : "F"
            }
        }
        if omitEmptyTypeTag && m.arguments.isEmpty { return d }
        appendString(tags, to: &d)
        for a in m.arguments {
            switch a {
            case .int(let v): append32(UInt32(bitPattern: v), to: &d)
            case .float(let v): append32(v.bitPattern, to: &d)
            case .string(let s): appendString(s, to: &d)
            case .bool: break
            }
        }
        return d
    }

    private static func appendString(_ s: String, to d: inout Data) {
        d.append(contentsOf: Array(s.utf8))
        d.append(0)
        while d.count % 4 != 0 { d.append(0) }
    }

    private static func append32(_ v: UInt32, to d: inout Data) {
        d.append(UInt8(v >> 24 & 0xFF)); d.append(UInt8(v >> 16 & 0xFF))
        d.append(UInt8(v >> 8 & 0xFF)); d.append(UInt8(v & 0xFF))
    }

    // MARK: Decode
    /// Ein Datagramm: eine Nachricht oder ein `#bundle` (auch verschachtelt). Zeitstempel werden ignoriert.
    public static func decodePacket(_ data: Data) throws -> [OSCMessage] {
        try decodePacket(data, depth: 0)
    }

    private static func decodePacket(_ data: Data, depth: Int) throws -> [OSCMessage] {
        let header = Data("#bundle\0".utf8)
        guard data.starts(with: header) else { return [try decode(data)] }
        let b = [UInt8](data)
        guard depth < 4, b.count >= 16 else { throw OSCError.malformed }
        var i = 16
        var out: [OSCMessage] = []
        while i < b.count {
            let size = Int(try read32(b, &i))
            guard size > 0, size <= b.count - i else { throw OSCError.malformed }
            out += try decodePacket(Data(b[i..<i + size]), depth: depth + 1)
            i += size
        }
        return out
    }

    public static func decode(_ data: Data) throws -> OSCMessage {
        let b = [UInt8](data)
        var i = 0
        let address = try readString(b, &i)
        guard address.hasPrefix("/") else { throw OSCError.malformed }
        var args: [OSCArgument] = []
        if i < b.count {
            let tags = try readString(b, &i)
            guard tags.hasPrefix(",") else { throw OSCError.malformed }
            for t in tags.dropFirst() {
                switch t {
                case "i": args.append(.int(Int32(bitPattern: try read32(b, &i))))
                case "f": args.append(.float(Float(bitPattern: try read32(b, &i))))
                case "s": args.append(.string(try readString(b, &i)))
                case "T": args.append(.bool(true))
                case "F": args.append(.bool(false))
                // Typen, die das Pult senden kann, die die App aber nicht braucht: ueberspringen.
                case "N", "I": break
                case "t", "h", "d": _ = try read32(b, &i); _ = try read32(b, &i)
                case "b":
                    let size = Int(try read32(b, &i))
                    guard size >= 0, size <= b.count - i else { throw OSCError.malformed }
                    i = min(i + (size + 3) & ~3, b.count)
                default: throw OSCError.malformed
                }
            }
        }
        return OSCMessage(address, args)
    }

    private static func readString(_ b: [UInt8], _ i: inout Int) throws -> String {
        guard i < b.count, let end = b[i...].firstIndex(of: 0) else { throw OSCError.malformed }
        guard let s = String(bytes: b[i..<end], encoding: .utf8) else { throw OSCError.malformed }
        i = (end + 4) & ~3
        guard i <= b.count else { throw OSCError.malformed }
        return s
    }

    private static func read32(_ b: [UInt8], _ i: inout Int) throws -> UInt32 {
        guard i + 4 <= b.count else { throw OSCError.malformed }
        let v = UInt32(b[i]) << 24 | UInt32(b[i+1]) << 16 | UInt32(b[i+2]) << 8 | UInt32(b[i+3])
        i += 4
        return v
    }
}
