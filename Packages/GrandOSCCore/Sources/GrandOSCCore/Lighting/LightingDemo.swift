import Foundation

/// Vorgefuehrter Beispielaufbau: vier RGB-Dimmer-PARs, zwei Mover. Nur zum Ausprobieren, kein Showfile.
public enum LightingDemo {
    public static func makeEngine() -> LightingEngine {
        var patch = Patch()
        var pars: [UUID] = []
        for i in 0..<4 {
            let f = PatchedFixture(name: "PAR \(i + 1)", profileID: "generic.rgbd", universe: 0, address: 1 + i * 4)
            try? patch.add(f)
            pars.append(f.id)
        }
        var movers: [UUID] = []
        for i in 0..<2 {
            let f = PatchedFixture(name: "Mover \(i + 1)", profileID: "generic.mover8", universe: 0, address: 33 + i * 8)
            try? patch.add(f)
            movers.append(f.id)
        }
        patch.groups = [FixtureGroup(name: "PARs", fixtureIDs: pars), FixtureGroup(name: "Mover", fixtureIDs: movers)]
        var e = LightingEngine(patch: patch)

        func parLook(_ r: Double, _ g: Double, _ b: Double) -> Look {
            Dictionary(uniqueKeysWithValues: pars.map { ($0, [ChannelFunction.dimmer: 1, .red: r, .green: g, .blue: b]) })
        }
        func solo(_ i: Int, _ r: Double, _ g: Double, _ b: Double) -> Look { [pars[i]: [.dimmer: 1, .red: r, .green: g, .blue: b]] }

        let scenes: [LightScene] = [
            LightScene(name: "Rot", bank: 0, steps: [SceneStep(look: parLook(1, 0, 0), fadeIn: 1, hold: 1)]),
            LightScene(name: "Blau", bank: 0, steps: [SceneStep(look: parLook(0, 0.2, 1), fadeIn: 1, hold: 1)]),
            LightScene(name: "Warmweiss", bank: 0, steps: [SceneStep(look: parLook(1, 0.7, 0.35), fadeIn: 2, hold: 1)]),
            LightScene(name: "Lauflicht", bank: 0, steps: (0..<4).map { SceneStep(look: solo($0, 1, 0.3, 0), fadeIn: 0.25, hold: 0.75) }, direction: .pingPong, beatSynced: true),
            LightScene(name: "Regenbogen", bank: 0, steps: [SceneStep(look: parLook(0, 0, 0), hold: 1)], effects: Effect.colorCycle(fixtureIDs: pars, cyclesPerBeat: 0.0625, phasing: 0.75) + [Effect(function: .dimmer, fixtureIDs: pars, waveform: .square, size: 0, cyclesPerBeat: 1)]),
            LightScene(name: "Puls", bank: 0, steps: [SceneStep(look: parLook(0.9, 0.2, 1), hold: 1)], effects: [Effect(function: .dimmer, fixtureIDs: pars, waveform: .triangle, size: 0.5, cyclesPerBeat: 1, mode: .relative)]),
            LightScene(name: "Mover Kreis", bank: 0, steps: [SceneStep(look: Dictionary(uniqueKeysWithValues: movers.map { ($0, [ChannelFunction.dimmer: 1, .pan: 0.5, .tilt: 0.5]) }), hold: 1)], effects: movers.flatMap { m in
                [Effect(function: .pan, fixtureIDs: [m], waveform: .sine, size: 0.5, cyclesPerBeat: 0.125, mode: .relative), Effect(function: .tilt, fixtureIDs: [m], waveform: .sine, size: 0.3, cyclesPerBeat: 0.125, phaseOffset: 0.25, mode: .relative)]
            }),
            LightScene(name: "Strobe", bank: 0, steps: [SceneStep(look: parLook(1, 1, 1), hold: 1)], effects: [Effect(function: .dimmer, fixtureIDs: pars, waveform: .square, size: 1, cyclesPerBeat: 2)], priority: 5),
        ]
        for s in scenes { e.add(s) }
        e.add(SuperScene(name: "Ablauf", clips: [
            TimelineClip(sceneID: scenes[0].id, startBeat: 0, lengthBeats: 8),
            TimelineClip(sceneID: scenes[1].id, startBeat: 8, lengthBeats: 8),
            TimelineClip(sceneID: scenes[4].id, startBeat: 16, lengthBeats: 16),
        ], dimmer: [AutomationPoint(beat: 0, level: 0), AutomationPoint(beat: 2, level: 1), AutomationPoint(beat: 30, level: 1), AutomationPoint(beat: 32, level: 0)], lengthBeats: 32, loop: true))
        return e
    }
}
