import Testing
import Foundation
@testable import GrandOSCCore

@Suite struct LightingRound2Tests {
    private func engine() -> (LightingEngine, LightScene, FixtureGroup) {
        var e = LightingDemo.makeEngine()
        let s = e.scenes.values.first { $0.name == "Rot" }!
        _ = e.render(at: 0)
        return (e, s, e.patch.groups[0])
    }

    @Test func midiBindingTriggersScene() {
        var (e, s, _) = engine()
        var map = TriggerMap()
        map.bind(.midi(MIDIKey(kind: .note, channel: 0, number: 36)), to: .toggleScene(s.id))
        for (a, ev) in map.actions(for: .noteOn(channel: 0, note: 36, velocity: 100)) { e.apply(a, ev, at: 0) }
        #expect(e.isRunning(s.id))
        for (a, ev) in map.actions(for: .noteOff(channel: 0, note: 36)) { e.apply(a, ev, at: 0) }
        #expect(e.isRunning(s.id)) // Taste reagiert nur auf Druck
        for (a, ev) in map.actions(for: .noteOn(channel: 0, note: 36, velocity: 100)) { e.apply(a, ev, at: 0) }
        #expect(!e.isRunning(s.id))
        #expect(map.actions(for: .noteOn(channel: 1, note: 36, velocity: 1)).isEmpty)
    }

    @Test func ccControlsMasterAndGroup() {
        var (e, _, g) = engine()
        var map = TriggerMap()
        map.bind(.midi(MIDIKey(kind: .cc, channel: 0, number: 7)), to: .master)
        map.bind(.midi(MIDIKey(kind: .cc, channel: 0, number: 8)), to: .groupLevel(g.id))
        for (a, ev) in map.actions(for: .controlChange(channel: 0, controller: 7, value: 127)) { e.apply(a, ev, at: 0) }
        #expect(e.master == 1)
        for (a, ev) in map.actions(for: .controlChange(channel: 0, controller: 7, value: 0)) { e.apply(a, ev, at: 0) }
        #expect(e.master == 0)
        for (a, ev) in map.actions(for: .controlChange(channel: 0, controller: 8, value: 64)) { e.apply(a, ev, at: 0) }
        #expect(abs((e.groupLevels[g.id] ?? 0) - 64.0 / 127) < 1e-9)
    }

    @Test func keyFlashBlackoutTap() {
        var (e, _, g) = engine()
        var map = TriggerMap()
        map.bind(.key("f"), to: .flashGroup(g.id))
        map.bind(.key("b"), to: .blackoutToggle)
        map.bind(.key("t"), to: .tap)
        for (a, ev) in map.actions(forKey: "F", down: true) { e.apply(a, ev, at: 0) }
        #expect(e.flashing.count == 4)
        for (a, ev) in map.actions(forKey: "f", down: false) { e.apply(a, ev, at: 0) }
        #expect(e.flashing.isEmpty)
        for (a, ev) in map.actions(forKey: "b", down: true) { e.apply(a, ev, at: 0) }
        #expect(e.blackout)
        for t in [0.0, 0.5, 1.0] { for (a, ev) in map.actions(forKey: "t", down: true) { e.apply(a, ev, at: t) } }
        #expect(abs(e.clock.bpm - 120) < 0.01)
        map.unbind(.key("t"))
        #expect(map.actions(forKey: "t", down: true).isEmpty)
    }

    @Test func artNetParseRoundtripAndDMXInputMapper() {
        let pkt = DMXPackets.artDmx(universe: 3, sequence: 1, data: [10, 200, 0, 0])
        let p = DMXPackets.parseArtDmx(pkt)
        #expect(p?.universe == 3 && p?.data == [10, 200, 0, 0])
        #expect(DMXPackets.parseArtDmx(Data([1, 2, 3])) == nil)
        #expect(DMXPackets.parseArtDmx(pkt.prefix(20)) == nil)

        var map = TriggerMap()
        let id = UUID()
        map.bind(.dmx(universe: 3, channel: 2), to: .toggleScene(id))
        map.bind(.dmx(universe: 3, channel: 1), to: .master)
        var m = DMXInputMapper()
        var out = m.process(universe: 3, data: [10, 200, 0, 0], map: map)
        #expect(out.count == 2)
        out = m.process(universe: 3, data: [10, 220, 0, 0], map: map) // gleiche Flanke: nichts
        #expect(out.isEmpty)
        out = m.process(universe: 3, data: [20, 0, 0, 0], map: map)
        #expect(out.count == 2 && out.contains { $0.0 == .master })
        #expect(m.process(universe: 4, data: [1], map: map).isEmpty)
    }

    @Test func beatDetectorFindsTempo() {
        var d = BeatDetector()
        var beats = 0
        // 100 Frames/s, Impuls alle 0,5 s (120 BPM)
        for i in 0..<1000 {
            let t = Double(i) / 100
            let pulse = i % 50 == 0 ? 1.0 : 0.05
            if d.feed(energy: pulse, at: t) { beats += 1 }
        }
        #expect(beats >= 15)
        #expect(abs((d.bpm ?? 0) - 120) < 1)
    }

    @Test func oflImportMapsChannels() throws {
        let json = """
        {"name":"Mini Mover","availableChannels":{
          "Pan":{"fineChannelAliases":["Pan fine"],"capability":{"type":"Pan"}},
          "Tilt":{"capability":{"type":"Tilt"}},
          "Dimmer":{"capability":{"type":"Intensity"}},
          "Red":{"capability":{"type":"ColorIntensity","color":"Red"}},
          "Gobo Wheel":{"capability":{"type":"WheelSlot"}},
          "Shutter":{"capabilities":[{"type":"ShutterStrobe"}]}
        },"modes":[{"name":"6ch","channels":["Pan","Pan fine","Tilt","Dimmer","Red","Shutter"]},{"name":"7ch","channels":["Pan","Tilt","Dimmer","Red","Gobo Wheel",null,"Shutter"]}]}
        """.data(using: .utf8)!
        let p = try OFLImport.profile(from: json, manufacturer: "Test")
        #expect(p.channels.map(\.function) == [.pan, .panFine, .tilt, .dimmer, .red, .strobe])
        let q = try OFLImport.profile(from: json, manufacturer: "Test", mode: "7ch")
        #expect(q.channels.map(\.function) == [.pan, .tilt, .dimmer, .red, .gobo, .generic, .strobe])
        #expect(throws: OFLImport.ImportError.modeNotFound("x")) { try OFLImport.profile(from: json, mode: "x") }
        #expect(throws: OFLImport.ImportError.invalidJSON) { try OFLImport.profile(from: Data("x".utf8)) }
        var patch = Patch(); patch.profiles.append(p)
        try patch.add(PatchedFixture(name: "M", profileID: p.id, universe: 0, address: 1))
        #expect(patch.fixtures.count == 1)
    }

    @Test func triggerMapJSONRoundtrip() throws {
        var m = TriggerMap()
        m.bind(.midi(MIDIKey(kind: .cc, channel: 2, number: 9)), to: .sceneLevel(UUID()))
        m.bind(.dmx(universe: 0, channel: 5), to: .stopAll)
        let d = try JSONEncoder().encode(m)
        #expect(try JSONDecoder().decode(TriggerMap.self, from: d) == m)
    }
}
