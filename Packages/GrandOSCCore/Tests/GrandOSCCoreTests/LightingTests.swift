import Testing
import Foundation
@testable import GrandOSCCore

private func rig() -> (LightingEngine, [UUID]) {
    var patch = Patch()
    var ids: [UUID] = []
    for i in 0..<4 {
        let f = PatchedFixture(name: "PAR \(i + 1)", profileID: "generic.rgbd", universe: 0, address: 1 + i * 4)
        try! patch.add(f)
        ids.append(f.id)
    }
    return (LightingEngine(patch: patch), ids)
}

@Suite struct LightingTests {
    @Test func patchRejectsOverlapAndRange() {
        var p = Patch()
        try! p.add(PatchedFixture(name: "A", profileID: "generic.rgb", universe: 0, address: 1))
        #expect(throws: PatchError.overlap(with: "A")) { try p.add(PatchedFixture(name: "B", profileID: "generic.rgb", universe: 0, address: 3)) }
        #expect(throws: PatchError.outOfRange) { try p.add(PatchedFixture(name: "C", profileID: "generic.rgb", universe: 0, address: 511)) }
        #expect(throws: PatchError.outOfRange) { try p.add(PatchedFixture(name: "D", profileID: "generic.rgb", universe: 100, address: 1)) }
        #expect(throws: PatchError.unknownProfile("x")) { try p.add(PatchedFixture(name: "E", profileID: "x", universe: 0, address: 1)) }
        #expect(p.nextFreeAddress(universe: 0, channels: 3) == 4)
        try! p.add(PatchedFixture(name: "F", profileID: "generic.rgb", universe: 0, address: 4))
        #expect(p.fixtures.count == 2)
    }

    @Test func artDmxBytes() {
        let d = [UInt8](DMXPackets.artDmx(universe: 0x0102, sequence: 7, data: [1, 2, 3]))
        #expect(Array(d[0..<8]) == Array("Art-Net".utf8) + [0])
        #expect(Array(d[8..<10]) == [0x00, 0x50])
        #expect(Array(d[10..<12]) == [0x00, 0x0E])
        #expect(d[12] == 7)
        #expect(d[14] == 0x02 && d[15] == 0x01)
        #expect(d[16] == 0 && d[17] == 4) // auf gerade Laenge aufgefuellt
        #expect(Array(d[18...]) == [1, 2, 3, 0])
    }

    @Test func sacnLayout() {
        let d = [UInt8](DMXPackets.sacn(universe: 0, sequence: 3, cid: [UInt8](repeating: 9, count: 16), sourceName: "T", data: [UInt8](repeating: 5, count: 512)))
        #expect(d.count == 638)
        #expect(Array(d[0..<2]) == [0x00, 0x10])
        #expect(Array(d[4..<16]) == Array("ASC-E1.17".utf8) + [0, 0, 0])
        #expect(Array(d[16..<18]) == [0x72, 0x6E]) // 0x7000 | 622
        #expect(Array(d[38..<40]) == [0x72, 0x58]) // 0x7000 | 600
        #expect(Array(d[115..<117]) == [0x72, 0x0B]) // 0x7000 | 523
        #expect(d[111] == 3)
        #expect(Array(d[113..<115]) == [0, 1]) // Universum 1
        #expect(Array(d[123..<125]) == [0x02, 0x01]) // 513 Werte
        #expect(d[125] == 0 && d[126] == 5)
        #expect(DMXPackets.sacnMulticastHost(universe: 0) == "239.255.0.1")
    }

    @Test func staticSceneWritesFrame() {
        var (e, ids) = rig()
        let s = LightScene(name: "Rot", steps: [SceneStep(look: [ids[0]: [.dimmer: 1, .red: 1, .green: 0.5]], fadeIn: 0, hold: 1)])
        e.add(s); e.start(s.id)
        _ = e.render(at: 0)
        let f = e.render(at: 0.1)
        #expect(f[0, 1] == 255 && f[0, 2] == 255 && f[0, 3] == 128 && f[0, 4] == 0)
        e.master = 0.5
        #expect(e.render(at: 0.2)[0, 1] == 128)
        e.blackout = true
        #expect(e.render(at: 0.3)[0, 1] == 0)
    }

    @Test func fadeFromBlack() {
        var (e, ids) = rig()
        let s = LightScene(name: "Fade", steps: [SceneStep(look: [ids[0]: [.dimmer: 1]], fadeIn: 2, hold: 10)])
        e.add(s); e.start(s.id)
        _ = e.render(at: 0)
        #expect(e.render(at: 1)[0, 1] == 128)
        #expect(e.render(at: 3)[0, 1] == 255)
    }

    @Test func chaserDirectionsAndRepeat() {
        var (e, ids) = rig()
        func look(_ i: Int) -> SceneStep { SceneStep(look: [ids[i]: [.dimmer: 1]], fadeIn: 0, hold: 1) }
        let s = LightScene(name: "Lauf", steps: [look(0), look(1), look(2)], direction: .forward)
        #expect(s.order() == [0, 1, 2])
        #expect(LightScene(name: "r", steps: s.steps, direction: .backward).order() == [2, 1, 0])
        #expect(LightScene(name: "p", steps: s.steps, direction: .pingPong).order() == [0, 1, 2, 1])
        var c = s; c.repeatCount = 1
        e.add(c); e.start(c.id)
        _ = e.render(at: 0)
        #expect(e.render(at: 1.5)[0, 5] == 255)
        #expect(e.render(at: 1.6)[0, 1] == 0)
        _ = e.render(at: 5)
        #expect(!e.isRunning(c.id))
    }

    @Test func jumpToNextSceneAfterFinish() {
        var (e, ids) = rig()
        let b = LightScene(name: "B", steps: [SceneStep(look: [ids[1]: [.dimmer: 1]], hold: 1)])
        let a = LightScene(name: "A", steps: [SceneStep(look: [ids[0]: [.dimmer: 1]], hold: 1)], repeatCount: 1, jumpTo: b.id)
        e.add(a); e.add(b); e.start(a.id)
        _ = e.render(at: 0); _ = e.render(at: 2)
        #expect(!e.isRunning(a.id) && e.isRunning(b.id))
    }

    @Test func beatSyncedChaserFollowsBPM() {
        var (e, ids) = rig()
        e.clock.setBPM(120, at: 0)
        let s = LightScene(name: "Beat", steps: [SceneStep(look: [ids[0]: [.dimmer: 1]], fadeIn: 0, hold: 1), SceneStep(look: [ids[1]: [.dimmer: 1]], fadeIn: 0, hold: 1)], beatSynced: true)
        e.add(s); e.start(s.id)
        _ = e.render(at: 0)
        #expect(e.render(at: 0.25)[0, 1] == 255) // 1 Beat = 0.5 s
        #expect(e.render(at: 0.75)[0, 5] == 255)
    }

    @Test func htpAndPriority() {
        var (e, ids) = rig()
        let a = LightScene(name: "A", steps: [SceneStep(look: [ids[0]: [.dimmer: 0.4, .red: 1]], hold: 1)], priority: 0)
        let b = LightScene(name: "B", steps: [SceneStep(look: [ids[0]: [.dimmer: 0.8, .red: 0.2]], hold: 1)], priority: 1)
        e.add(a); e.add(b); e.start(a.id); e.start(b.id)
        _ = e.render(at: 0)
        let f = e.render(at: 0.1)
        #expect(f[0, 1] == 204) // HTP Dimmer
        #expect(f[0, 2] == 255) // Farbe Emitter ebenfalls HTP
    }

    @Test func sceneLevelPauseSpeed() {
        var (e, ids) = rig()
        let s = LightScene(name: "S", steps: [SceneStep(look: [ids[0]: [.dimmer: 1]], hold: 1)])
        e.add(s); e.start(s.id); e.update(s.id) { $0.level = 0.5 }
        _ = e.render(at: 0)
        #expect(e.render(at: 0.1)[0, 1] == 128)
        e.update(s.id) { $0.paused = true }
        _ = e.render(at: 1)
        #expect(e.running[0].elapsed < 0.2)
    }

    @Test func effectsSineAbsoluteAndRelative() {
        var (e, ids) = rig()
        e.clock.setBPM(60, at: 0)
        let eff = Effect(function: .dimmer, fixtureIDs: [ids[0]], waveform: .square, size: 1, cyclesPerBeat: 1, mode: .absolute)
        let s = LightScene(name: "FX", steps: [SceneStep(look: [:], hold: 1)], effects: [eff])
        e.add(s); e.start(s.id)
        _ = e.render(at: 0)
        #expect(e.render(at: 0.7)[0, 1] == 0)   // Phase 0.7 -> Rechteck unten
        #expect(e.render(at: 1.25)[0, 1] == 255) // Phase 0.25 -> oben
        #expect(Effect.wave(.triangle, phase: 0.25) == 0.5)
        #expect(Effect.wave(.sine, phase: 0.5) > 0.999)
        #expect(Effect.wave(.random, phase: 3.2) == Effect.wave(.random, phase: 3.9))
        #expect(Effect.colorCycle(fixtureIDs: ids).count == 3)
    }

    @Test func moverLimitsAndSixteenBit() {
        var patch = Patch()
        var m = PatchedFixture(name: "M", profileID: "generic.mover8", universe: 1, address: 10)
        m.limits.panMin = 0.25; m.limits.panMax = 0.75; m.limits.invertTilt = true
        try! patch.add(m)
        var e = LightingEngine(patch: patch)
        let s = LightScene(name: "Pos", steps: [SceneStep(look: [m.id: [.pan: 1, .tilt: 0.25, .dimmer: 1]], hold: 1)])
        e.add(s); e.start(s.id)
        _ = e.render(at: 0)
        let f = e.render(at: 0.1)
        // pan 1 -> 0.75 -> 16 bit 49151 = 0xBFFF
        #expect(f[1, 10] == 0xBF && f[1, 11] == 0xFF)
        // tilt 0.25 invertiert -> 0.75
        #expect(f[1, 12] == 0xBF)
        #expect(f[1, 14] == 255)
    }

    @Test func flashSoloGroupLevel() {
        var (e, ids) = rig()
        let g = FixtureGroup(name: "G", fixtureIDs: [ids[0], ids[1]])
        e.patch.groups = [g]
        let s = LightScene(name: "All", steps: [SceneStep(look: Dictionary(uniqueKeysWithValues: ids.map { ($0, [ChannelFunction.dimmer: 1.0]) }), hold: 1)])
        e.add(s); e.start(s.id)
        e.groupLevels[g.id] = 0.5
        _ = e.render(at: 0)
        var f = e.render(at: 0.1)
        #expect(f[0, 1] == 128 && f[0, 9] == 255)
        e.solo = [ids[2]]
        f = e.render(at: 0.2)
        #expect(f[0, 1] == 0 && f[0, 9] == 255)
        e.solo = []; e.stopAll()
        e.flashing = [ids[3]]
        #expect(e.render(at: 0.3)[0, 13] == 255)
        e.blackout = true
        #expect(e.render(at: 0.4)[0, 13] == 0)
    }

    @Test func superSceneTimelineAndAutomation() {
        var (e, ids) = rig()
        e.clock.setBPM(60, at: 0)
        let a = LightScene(name: "A", steps: [SceneStep(look: [ids[0]: [.dimmer: 1]], hold: 100)])
        let b = LightScene(name: "B", steps: [SceneStep(look: [ids[1]: [.dimmer: 1]], hold: 100)])
        let sup = SuperScene(name: "T", clips: [TimelineClip(sceneID: a.id, startBeat: 0, lengthBeats: 4), TimelineClip(sceneID: b.id, startBeat: 4, lengthBeats: 4)], dimmer: [AutomationPoint(beat: 0, level: 1), AutomationPoint(beat: 8, level: 0)], lengthBeats: 8)
        e.add(a); e.add(b); e.add(sup)
        e.startTimeline(sup.id)
        _ = e.render(at: 0)
        var f = e.render(at: 2)
        #expect(f[0, 1] == 191 && f[0, 5] == 0) // Level bei Beat 2 = 0.75
        f = e.render(at: 6)
        #expect(f[0, 1] == 0 && f[0, 5] == 64) // Level bei Beat 6 = 0.25
        _ = e.render(at: 9)
        #expect(e.timelineID == nil)
    }

    @Test func tapTempoAndMidiClock() {
        var c = BeatClock()
        c.tap(at: 10); c.tap(at: 10.5); c.tap(at: 11)
        #expect(abs(c.bpm - 120) < 0.01)
        c.tap(at: 20) // Pause > 2 s startet neu
        #expect(abs(c.bpm - 120) < 0.01)
        var m = BeatClock()
        for i in 0...24 { m.midiClockTick(at: Double(i) * 0.5 / 24) }
        #expect(abs(m.bpm - 120) < 0.01)
        var b = BeatClock(bpm: 60)
        b.setBPM(120, at: 4)
        #expect(abs(b.beat(at: 5) - 6) < 1e-9)
        #expect(BeatClock(bpm: 5).bpm == 20)
    }

    @Test func jsonRoundtrip() throws {
        let (e, ids) = rig()
        let s = LightScene(name: "J", steps: [SceneStep(look: [ids[0]: [.dimmer: 1]])], effects: Effect.colorCycle(fixtureIDs: ids))
        let d = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(LightScene.self, from: d) == s)
        let p = try JSONEncoder().encode(e.patch)
        #expect(try JSONDecoder().decode(Patch.self, from: p) == e.patch)
    }

    @Test func networkOutputSendsArtNetLoopback() async throws {
        let l = UDPListener()
        let port = try await l.start(port: 0, loopbackOnly: true)
        _ = port // Art-Net-Port ist fest 6454, daher hier nur Paket ueber UDPTransport geprueft
        let t = UDPTransport(host: "127.0.0.1", port: port)
        try await t.start()
        try await t.send(DMXPackets.artDmx(universe: 0, sequence: 1, data: [255]))
        var got: Data?
        for await d in l.datagrams { got = d.data; break }
        #expect(got?.prefix(7) == Data("Art-Net".utf8))
        t.stop(); l.stop()
    }

    @Test func runnerProducesFrames() async {
        let (e, ids) = rig()
        var eng = e
        let s = LightScene(name: "R", steps: [SceneStep(look: [ids[0]: [.dimmer: 1]], hold: 1)])
        eng.add(s); eng.start(s.id)
        let r = LightingRunner(engine: eng, rate: 100)
        await r.start()
        try? await Task.sleep(for: .milliseconds(150))
        let f = await r.latest
        await r.stop()
        #expect(f[0, 1] == 255)
    }
}
