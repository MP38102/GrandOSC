import Testing
import Foundation
#if canImport(Compression)
import Compression
#endif
@testable import GrandOSCCore

private func zip(name: String, content: Data, deflate: Bool) -> Data {
    var payload = content
    var method: UInt16 = 0
    if deflate {
        #if canImport(Compression)
        var dst = [UInt8](repeating: 0, count: content.count + 256)
        let n = content.withUnsafeBytes { s in dst.withUnsafeMutableBytes { d in
            compression_encode_buffer(d.bindMemory(to: UInt8.self).baseAddress!, d.count, s.bindMemory(to: UInt8.self).baseAddress!, s.count, nil, COMPRESSION_ZLIB) } }
        payload = Data(dst.prefix(n)); method = 8
        #endif
    }
    var out = Data()
    func u16(_ v: Int) { out.append(UInt8(v & 255)); out.append(UInt8((v >> 8) & 255)) }
    func u32(_ v: Int) { u16(v & 0xFFFF); u16((v >> 16) & 0xFFFF) }
    let nm = Data(name.utf8)
    u32(0x0403_4B50); u16(20); u16(0); u16(Int(method)); u16(0); u16(0); u32(0); u32(payload.count); u32(content.count); u16(nm.count); u16(0)
    out.append(nm); out.append(payload)
    let cdStart = out.count
    u32(0x0201_4B50); u16(20); u16(20); u16(0); u16(Int(method)); u16(0); u16(0); u32(0); u32(payload.count); u32(content.count); u16(nm.count); u16(0); u16(0); u16(0); u16(0); u32(0); u32(0)
    out.append(nm)
    let cdSize = out.count - cdStart
    u32(0x0605_4B50); u16(0); u16(0); u16(1); u16(1); u32(cdSize); u32(cdStart); u16(0)
    return out
}

private let xml = """
<?xml version="1.0"?><GDTF DataVersion="1.1"><FixtureType Name="Mini Beam" Manufacturer="Acme"><DMXModes>
<DMXMode Name="Standard"><DMXChannels>
<DMXChannel Offset="1,2" Geometry="Base"><LogicalChannel Attribute="Pan"/></DMXChannel>
<DMXChannel Offset="3,4" Geometry="Base"><LogicalChannel Attribute="Tilt"/></DMXChannel>
<DMXChannel Offset="5" Geometry="Base"><LogicalChannel Attribute="Dimmer"/></DMXChannel>
<DMXChannel Offset="6" Geometry="Base"><LogicalChannel Attribute="ColorAdd_R"/></DMXChannel>
<DMXChannel Offset="8" Geometry="Base"><LogicalChannel Attribute="Shutter1"/></DMXChannel>
</DMXChannels></DMXMode>
<DMXMode Name="Kurz"><DMXChannels><DMXChannel Offset="1"><LogicalChannel Attribute="Dimmer"/></DMXChannel></DMXChannels></DMXMode>
</DMXModes></FixtureType></GDTF>
""".data(using: .utf8)!

@Suite struct ShowGDTFTests {
    @Test func showRoundtripAndLoad() throws {
        var e = LightingDemo.makeEngine()
        e.clock.setBPM(100, at: 0)
        let show = e.makeShow(name: "Test")
        let data = try ShowFile.encode(show)
        let back = try ShowFile.decode(data)
        #expect(back == show)
        var other = LightingEngine()
        other.load(back, at: 1)
        #expect(other.scenes.count == e.scenes.count)
        #expect(other.patch.fixtures.count == 6)
        #expect(abs(other.clock.bpm - 100) < 1e-9)
        #expect(throws: ShowError.self) { try ShowFile.decode(Data("kaputt".utf8)) }
        var newer = back; newer.version = 99
        #expect(throws: ShowError.newerVersion(99)) { try ShowFile.decode(try ShowFile.encode(newer)) }
    }

    @Test func showFileSavesWithBackup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("show-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("a.json")
        let s = LightingDemo.makeEngine().makeShow(name: "A")
        try ShowFile.save(s, to: url)
        var s2 = s; s2.name = "B"
        try ShowFile.save(s2, to: url)
        #expect(try ShowFile.load(from: url).name == "B")
        #expect(try ShowFile.load(from: url.appendingPathExtension("bak")).name == "A")
    }

    @Test(arguments: [false, true]) func gdtfImportFromZip(deflate: Bool) throws {
        let z = zip(name: "description.xml", content: xml, deflate: deflate)
        let profiles = try GDTFImport.profiles(fromGDTF: z)
        #expect(profiles.count == 2)
        #expect(profiles[0].channels.map(\.function) == [.pan, .panFine, .tilt, .tiltFine, .dimmer, .red, .generic, .strobe])
        #expect(profiles[1].channels.map(\.function) == [.dimmer])
        #expect(profiles[0].manufacturer == "Acme")
        var patch = Patch(); patch.profiles += profiles
        try patch.add(PatchedFixture(name: "x", profileID: profiles[0].id, universe: 0, address: 1))
    }

    @Test func gdtfRejectsGarbage() {
        #expect(throws: GDTFImport.ImportError.noDescription) { try GDTFImport.profiles(fromGDTF: Data("nope".utf8)) }
        #expect(throws: GDTFImport.ImportError.invalidXML) { try GDTFImport.profiles(fromXML: Data("<a>".utf8)) }
        #expect(throws: GDTFImport.ImportError.noModes) { try GDTFImport.profiles(fromXML: Data("<GDTF/>".utf8)) }
    }
}
