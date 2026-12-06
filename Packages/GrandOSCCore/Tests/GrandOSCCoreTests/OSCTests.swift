import Testing
import Foundation
@testable import GrandOSCCore

@Test func roundTrip() throws {
    let m = OSCMessage("/Page1/Fader201", [.int(100), .float(0.5), .string("Go+ Exec 402"), .bool(true)])
    #expect(try OSCCodec.decode(OSCCodec.encode(m)) == m)
}

@Test func knownBytes() {
    // "/a" ",i" 1 -> 2f 61 00 00 | 2c 69 00 00 | 00 00 00 01
    let d = OSCCodec.encode(OSCMessage("/a", [.int(1)]))
    #expect([UInt8](d) == [0x2f,0x61,0,0, 0x2c,0x69,0,0, 0,0,0,1])
}

@Test func rejectsGarbage() {
    #expect(throws: OSCError.self) { try OSCCodec.decode(Data([1,2,3])) }
}

@Test func rejectsTruncatedPackets() {
    // Adresse ohne Terminator, abgeschnittene Argumente, Typ-Tag ohne Daten
    let bad: [[UInt8]] = [
        [0x2f, 0x61, 0x61, 0x61],
        [0x2f, 0x61, 0, 0, 0x2c, 0x69, 0, 0],
        [0x2f, 0x61, 0, 0, 0x2c, 0x69, 0, 0, 0, 0],
        [0x2f, 0x61, 0, 0, 0x2c, 0x78, 0, 0],
        [],
    ]
    for b in bad {
        #expect(throws: OSCError.self) { try OSCCodec.decode(Data(b)) }
    }
}

@Test func addressOnlyMessageDecodes() throws {
    let m = try OSCCodec.decode(Data([0x2f, 0x61, 0, 0]))
    #expect(m == OSCMessage("/a"))
}
