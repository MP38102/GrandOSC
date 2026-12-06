import SwiftUI
import GrandOSCCore

/// Haelt die eigene Lichtengine (Daslight-Funktionen). Getrennt vom Pult-Adapter: sendet nie an den Chimp.
@MainActor
@Observable
final class LightingModel {
    private let runner: LightingRunner
    private(set) var scenes: [LightScene]
    private(set) var supers: [SuperScene]
    private(set) var groups: [FixtureGroup]
    private(set) var running: Set<UUID> = []
    private(set) var timelineRunning = false
    private(set) var frame = DMXFrame()
    private(set) var bpm = 120.0
    var master = 1.0 { didSet { let v = master; push { $0.master = v } } }
    var blackout = false { didSet { let v = blackout; push { $0.blackout = v } } }
    var groupLevels: [UUID: Double] = [:]
    var outputEnabled = false { didSet { applyOutput() } }
    var host = "127.0.0.1" { didSet { if outputEnabled { applyOutput() } } }
    var proto: DMXProtocol = .artNet { didSet { if outputEnabled { applyOutput() } } }
    var universe = 0
    @ObservationIgnored private var poll: Task<Void, Never>?

    init(engine: LightingEngine = LightingDemo.makeEngine()) {
        runner = LightingRunner(engine: engine)
        scenes = engine.scenes.values.sorted { ($0.bank, $0.name) < ($1.bank, $1.name) }
        supers = Array(engine.supers.values)
        groups = engine.patch.groups
        let r = runner
        Task { await r.start() }
        poll = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func push(_ change: @escaping @Sendable (inout LightingEngine) -> Void) {
        let r = runner
        Task { await r.mutate { e, _ in change(&e) } }
    }

    private func refresh() async {
        let e = await runner.engine
        frame = await runner.latest
        running = Set(e.running.map(\.sceneID))
        timelineRunning = e.timelineID != nil
        bpm = e.clock.bpm
    }

    func toggle(_ scene: LightScene) { let id = scene.id; push { $0.toggle(id) } }
    func stopAll() { push { $0.stopAll() } }
    func toggleTimeline(_ s: SuperScene) {
        let id = s.id, on = timelineRunning
        push { on ? $0.stopTimeline() : $0.startTimeline(id) }
    }
    func flash(_ g: FixtureGroup, _ on: Bool) {
        let ids = Set(g.fixtureIDs)
        push { on ? $0.flashing.formUnion(ids) : $0.flashing.subtract(ids) }
    }
    func setGroup(_ g: FixtureGroup, _ v: Double) {
        groupLevels[g.id] = v
        let id = g.id
        push { $0.groupLevels[id] = v }
    }
    func tap() {
        let r = runner
        Task { await r.mutate { e, now in e.clock.tap(at: now) } }
    }
    func setBPM(_ b: Double) {
        let r = runner
        Task { await r.mutate { e, now in e.clock.setBPM(b, at: now) } }
    }

    private func applyOutput() {
        let r = runner
        let on = outputEnabled, h = host, p = proto
        Task {
            await r.setOutputs(on ? [NetworkDMXOutput(proto: p, host: h)] : [])
        }
    }
}
