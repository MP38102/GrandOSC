import Testing
import Foundation
@testable import GrandOSCCore

private let packetA = OSCCodec.encode(OSCMessage("/a", [.int(1)]))
private let packetB = OSCCodec.encode(OSCMessage("/eos/cmd", [.string("Chan 1 At 50#")]))
// Enthaelt die SLIP-Sonderbytes END und ESC im Nutzdatenstrom
private let specialPacket = Data([0x2f, 0x61, 0, 0, 0xC0, 0xDB, 0xC0, 0xDB, 0xDC, 0xDD])

@Test(arguments: [OSCFraming.lengthPrefixed, .slip])
func framingRoundTripsSingleAndMultiple(framing: OSCFraming) throws {
    var d = framing.makeDeframer()
    #expect(try d.push(framing.frame(packetA)) == [packetA])
    let both = framing.frame(packetA) + framing.frame(packetB)
    #expect(try d.push(both) == [packetA, packetB])
}

@Test(arguments: [OSCFraming.lengthPrefixed, .slip])
func framingHandlesByteWiseDelivery(framing: OSCFraming) throws {
    var d = framing.makeDeframer()
    var got: [Data] = []
    for b in framing.frame(packetA) + framing.frame(packetB) {
        got += try d.push(Data([b]))
    }
    #expect(got == [packetA, packetB])
}

@Test func lengthPrefixKnownBytes() {
    #expect([UInt8](OSCFraming.lengthPrefixed.frame(Data([1, 2, 3]))) == [0, 0, 0, 3, 1, 2, 3])
}

@Test func slipKnownBytesAndEscaping() throws {
    #expect([UInt8](OSCFraming.slip.frame(Data([1, 0xC0, 2, 0xDB]))) == [0xC0, 1, 0xDB, 0xDC, 2, 0xDB, 0xDD, 0xC0])
    var d = OSCFraming.slip.makeDeframer()
    #expect(try d.push(OSCFraming.slip.frame(specialPacket)) == [specialPacket])
}

@Test func slipIgnoresEmptyFramesAndAcceptsMissingLeadingEnd() throws {
    var d = OSCFraming.slip.makeDeframer()
    #expect(try d.push(Data([0xC0, 0xC0, 0xC0])) == [])
    #expect(try d.push(Data([1, 2, 3, 0xC0])) == [Data([1, 2, 3])])
}

@Test func lengthPrefixWaitsForCompleteFrame() throws {
    var d = OSCFraming.lengthPrefixed.makeDeframer()
    #expect(try d.push(Data([0, 0])) == [])
    #expect(try d.push(Data([0, 4, 9, 9])) == [])
    #expect(try d.push(Data([9, 9])) == [Data([9, 9, 9, 9])])
}

@Test func oversizedFramesAreRejected() {
    var d = OSCFraming.lengthPrefixed.makeDeframer()
    #expect(throws: FramingError.frameTooLarge) { try d.push(Data([0xFF, 0xFF, 0xFF, 0xFF])) }
    var s = OSCFraming.slip.makeDeframer()
    #expect(throws: FramingError.frameTooLarge) {
        _ = try s.push(Data(repeating: 1, count: StreamDeframer.maxFrameSize + 1))
    }
}

@Test func deframedPacketsDecodeAsOSC() throws {
    var d = OSCFraming.slip.makeDeframer()
    let frames = try d.push(OSCFraming.slip.frame(packetB))
    #expect(try OSCCodec.decode(frames[0]) == OSCMessage("/eos/cmd", [.string("Chan 1 At 50#")]))
}
