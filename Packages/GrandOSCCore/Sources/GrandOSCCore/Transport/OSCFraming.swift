import Foundation

/// Framing fuer OSC ueber Stream-Transporte (TCP). UDP braucht keines.
public enum OSCFraming: String, Codable, Equatable, Sendable {
    /// OSC 1.0: 4 Byte Laenge (Big Endian), dann das Paket.
    case lengthPrefixed
    /// OSC 1.1: SLIP (RFC 1055), Paket zwischen END-Bytes.
    case slip

    public func frame(_ packet: Data) -> Data {
        switch self {
        case .lengthPrefixed:
            var d = Data()
            let n = UInt32(packet.count)
            d.append(UInt8(n >> 24 & 0xFF)); d.append(UInt8(n >> 16 & 0xFF))
            d.append(UInt8(n >> 8 & 0xFF)); d.append(UInt8(n & 0xFF))
            d.append(packet)
            return d
        case .slip:
            var d = Data([StreamDeframer.end])
            for b in packet {
                switch b {
                case StreamDeframer.end: d.append(contentsOf: [StreamDeframer.esc, StreamDeframer.escEnd])
                case StreamDeframer.esc: d.append(contentsOf: [StreamDeframer.esc, StreamDeframer.escEsc])
                default: d.append(b)
                }
            }
            d.append(StreamDeframer.end)
            return d
        }
    }

    public func makeDeframer() -> StreamDeframer { StreamDeframer(framing: self) }
}

public enum FramingError: Error, Equatable {
    case frameTooLarge
}

/// Zerlegt einen Byte-Strom in OSC-Pakete. Zustandsbehaftet, pro Verbindung eine Instanz.
public struct StreamDeframer: Sendable {
    static let end: UInt8 = 0xC0
    static let esc: UInt8 = 0xDB
    static let escEnd: UInt8 = 0xDC
    static let escEsc: UInt8 = 0xDD

    public static let maxFrameSize = 1 << 20

    public let framing: OSCFraming
    private var buffer: [UInt8] = []
    private var escaped = false

    init(framing: OSCFraming) {
        self.framing = framing
    }

    public mutating func push(_ data: Data) throws -> [Data] {
        switch framing {
        case .lengthPrefixed: return try pushLengthPrefixed(data)
        case .slip: return try pushSLIP(data)
        }
    }

    private mutating func pushLengthPrefixed(_ data: Data) throws -> [Data] {
        buffer.append(contentsOf: data)
        var out: [Data] = []
        while buffer.count >= 4 {
            let len = Int(UInt32(buffer[0]) << 24 | UInt32(buffer[1]) << 16 | UInt32(buffer[2]) << 8 | UInt32(buffer[3]))
            guard len <= Self.maxFrameSize else {
                buffer.removeAll()
                throw FramingError.frameTooLarge
            }
            guard buffer.count >= 4 + len else { break }
            if len > 0 { out.append(Data(buffer[4..<(4 + len)])) }
            buffer.removeFirst(4 + len)
        }
        return out
    }

    private mutating func pushSLIP(_ data: Data) throws -> [Data] {
        var out: [Data] = []
        for b in data {
            if escaped {
                escaped = false
                switch b {
                case Self.escEnd: buffer.append(Self.end)
                case Self.escEsc: buffer.append(Self.esc)
                default: buffer.append(b)   // Protokollverstoss, Byte unveraendert uebernehmen
                }
            } else if b == Self.end {
                if !buffer.isEmpty { out.append(Data(buffer)); buffer.removeAll() }
            } else if b == Self.esc {
                escaped = true
            } else {
                buffer.append(b)
            }
            if buffer.count > Self.maxFrameSize {
                buffer.removeAll(); escaped = false
                throw FramingError.frameTooLarge
            }
        }
        return out
    }
}
