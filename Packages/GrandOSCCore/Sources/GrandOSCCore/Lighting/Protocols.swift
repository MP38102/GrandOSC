import Foundation

/// DMX-Ausgabe aller Universen eines Taktes. Universen sind 0-basiert.
public struct DMXFrame: Sendable, Equatable {
    public var universes: [Int: [UInt8]] = [:]
    public init() {}
    public subscript(universe: Int, channel: Int) -> UInt8 {
        get { universes[universe]?[channel - 1] ?? 0 }
        set {
            var u = universes[universe] ?? [UInt8](repeating: 0, count: 512)
            u[channel - 1] = newValue
            universes[universe] = u
        }
    }
}

/// Paketbau fuer Art-Net und sACN. Gegen die Spezifikation aus dem Gedaechtnis geschrieben, an keinem Node getestet.
public enum DMXPackets {
    /// ArtDmx: "Art-Net\0", OpCode 0x5000 (little endian), Protokoll 14, Sequenz, Physical, SubUni, Net, Laenge (big endian), Daten.
    public static func artDmx(universe: Int, sequence: UInt8, data: [UInt8]) -> Data {
        var d = Data("Art-Net".utf8)
        d.append(0)
        d.append(contentsOf: [0x00, 0x50, 0x00, 0x0E, sequence, 0x00])
        d.append(UInt8(universe & 0xFF))
        d.append(UInt8((universe >> 8) & 0x7F))
        var payload = Array(data.prefix(512))
        if payload.count % 2 == 1 { payload.append(0) }
        if payload.count < 2 { payload = [0, 0] }
        d.append(UInt8(payload.count >> 8))
        d.append(UInt8(payload.count & 0xFF))
        d.append(contentsOf: payload)
        return d
    }

    /// sACN (ANSI E1.31) Datenpaket. `universe` ist hier 0-basiert und wird als 1-basiert gesendet.
    public static func sacn(universe: Int, sequence: UInt8, cid: [UInt8], sourceName: String, priority: UInt8 = 100, data: [UInt8]) -> Data {
        let payload = Array(data.prefix(512))
        let count = payload.count + 1
        let total = 125 + count
        var d = Data()
        func u16(_ v: Int) { d.append(UInt8((v >> 8) & 0xFF)); d.append(UInt8(v & 0xFF)) }
        func u32(_ v: UInt32) { for s in [24, 16, 8, 0] { d.append(UInt8((v >> UInt32(s)) & 0xFF)) } }
        u16(0x0010); u16(0x0000)
        d.append(Data("ASC-E1.17".utf8)); d.append(contentsOf: [0, 0, 0])
        u16(0x7000 | (total - 16))
        u32(0x0000_0004)
        var c = Array(cid.prefix(16)); while c.count < 16 { c.append(0) }
        d.append(contentsOf: c)
        u16(0x7000 | (total - 38))
        u32(0x0000_0002)
        var name = Array(sourceName.utf8.prefix(63)); while name.count < 64 { name.append(0) }
        d.append(contentsOf: name)
        d.append(priority)
        u16(0)
        d.append(sequence)
        d.append(0)
        u16(universe + 1)
        u16(0x7000 | (total - 115))
        d.append(0x02); d.append(0xA1)
        u16(0); u16(1); u16(count)
        d.append(0) // Startcode
        d.append(contentsOf: payload)
        return d
    }

    public static func sacnMulticastHost(universe: Int) -> String { "239.255.\((universe + 1) >> 8).\((universe + 1) & 0xFF)" }
}

public protocol DMXOutput: Sendable {
    func send(_ frame: DMXFrame) async
    func stop() async
}

public enum DMXProtocol: String, Codable, Sendable, CaseIterable { case artNet = "Art-Net", sacn = "sACN" }

/// Sendet Frames per UDP (Art-Net Port 6454, sACN Port 5568). Fehler werden nur gezaehlt, nicht gemeldet.
public actor NetworkDMXOutput: DMXOutput {
    public let proto: DMXProtocol
    public let host: String
    public private(set) var sentPackets = 0
    public private(set) var failures = 0
    private var transports: [Int: UDPTransport] = [:]
    private var sequence: UInt8 = 0
    private let cid: [UInt8]

    public init(proto: DMXProtocol, host: String) {
        self.proto = proto
        self.host = host
        cid = (0..<16).map { _ in UInt8.random(in: 0...255) }
    }

    public func send(_ frame: DMXFrame) async {
        sequence = sequence == 255 ? 1 : sequence + 1
        for (u, data) in frame.universes.sorted(by: { $0.key < $1.key }) {
            let packet: Data
            let target: String
            let port: UInt16
            switch proto {
            case .artNet:
                packet = DMXPackets.artDmx(universe: u, sequence: sequence, data: data)
                target = host; port = 6454
            case .sacn:
                packet = DMXPackets.sacn(universe: u, sequence: sequence, cid: cid, sourceName: "GrandOSC", data: data)
                target = host.isEmpty ? DMXPackets.sacnMulticastHost(universe: u) : host; port = 5568
            }
            do {
                let t: UDPTransport
                if let e = transports[u] { t = e } else {
                    t = UDPTransport(host: target, port: port)
                    try await t.start()
                    transports[u] = t
                }
                try await t.send(packet)
                sentPackets += 1
            } catch {
                failures += 1
                transports[u]?.stop()
                transports[u] = nil
            }
        }
    }

    public func stop() {
        for t in transports.values { t.stop() }
        transports = [:]
    }
}
