import Foundation

public struct RunningScene: Sendable, Equatable {
    public var sceneID: UUID
    public var elapsed: Double = 0
    public var level: Double = 1
    public var speed: Double = 1
    public var paused = false
    var order = 0
}

/// Rechnet Szenen, Effekte und Mischpult-Zustand zu DMX-Frames. Reine Logik, die Zeit kommt von aussen (Sekunden).
public struct LightingEngine: Sendable {
    public var patch: Patch
    public var scenes: [UUID: LightScene] = [:]
    public var supers: [UUID: SuperScene] = [:]
    public var clock = BeatClock()
    public var master = 1.0
    public var blackout = false
    public var flashing: Set<UUID> = []
    public var solo: Set<UUID> = []
    /// Dimmer-Regler je Geraetegruppe (Live-Mixer).
    public var groupLevels: [UUID: Double] = [:]
    public private(set) var running: [RunningScene] = []
    public private(set) var timelineID: UUID?
    private var timelineBeat = 0.0
    private var lastTime: Double?
    private var counter = 0

    public init(patch: Patch = Patch()) { self.patch = patch }

    public mutating func add(_ s: LightScene) { scenes[s.id] = s }
    public mutating func add(_ s: SuperScene) { supers[s.id] = s }

    // MARK: Steuerung

    public mutating func start(_ id: UUID) {
        guard scenes[id] != nil else { return }
        running.removeAll { $0.sceneID == id }
        counter += 1
        var r = RunningScene(sceneID: id)
        r.order = counter
        running.append(r)
    }

    public mutating func stop(_ id: UUID) { running.removeAll { $0.sceneID == id } }
    public mutating func stopAll() { running = []; timelineID = nil }
    public func isRunning(_ id: UUID) -> Bool { running.contains { $0.sceneID == id } }

    public mutating func toggle(_ id: UUID) { isRunning(id) ? stop(id) : start(id) }

    public mutating func update(_ id: UUID, _ change: (inout RunningScene) -> Void) {
        if let i = running.firstIndex(where: { $0.sceneID == id }) { change(&running[i]) }
    }

    public mutating func startTimeline(_ id: UUID) {
        guard supers[id] != nil else { return }
        timelineID = id
        timelineBeat = 0
    }
    public mutating func stopTimeline() { timelineID = nil }
    public var timelinePosition: Double { timelineBeat }

    // MARK: Rechnen

    public mutating func render(at now: Double) -> DMXFrame {
        let dt = lastTime.map { max(0, now - $0) } ?? 0
        lastTime = now
        let bpm = clock.bpm
        let beat = clock.beat(at: now)

        var looks: [(order: Int, priority: Int, level: Double, look: Look)] = []
        var finished: [UUID] = []
        for i in running.indices {
            if !running[i].paused { running[i].elapsed += dt * running[i].speed }
            let r = running[i]
            guard let scene = scenes[r.sceneID] else { continue }
            let ev = Self.evaluate(scene, elapsed: r.elapsed, bpm: bpm, beat: beat)
            looks.append((r.order, scene.priority, r.level, ev.look))
            if ev.finished { finished.append(r.sceneID) }
        }
        for id in finished {
            stop(id)
            if let next = scenes[id]?.jumpTo { start(next) }
        }

        if let tid = timelineID, let sup = supers[tid] {
            timelineBeat += dt * bpm / 60
            if timelineBeat >= sup.lengthBeats {
                if sup.loop, sup.lengthBeats > 0 { timelineBeat = timelineBeat.truncatingRemainder(dividingBy: sup.lengthBeats) } else { timelineID = nil }
            }
            if timelineID != nil {
                let lvl = sup.level(atBeat: timelineBeat)
                for clip in sup.clips where timelineBeat >= clip.startBeat && timelineBeat < clip.startBeat + clip.lengthBeats {
                    guard let scene = scenes[clip.sceneID] else { continue }
                    let el = (timelineBeat - clip.startBeat) * 60 / bpm
                    looks.append((0, scene.priority, lvl, Self.evaluate(scene, elapsed: el, bpm: bpm, beat: beat).look))
                }
            }
        }

        looks.sort { ($0.priority, $0.order) < ($1.priority, $1.order) }
        var out: Look = [:]
        for entry in looks {
            for (fid, values) in entry.look {
                let hasDimmer = patch.fixture(fid).flatMap { patch.profile(for: $0) }?.hasDimmer ?? true
                for (fn, raw) in values {
                    let intensity = fn == .dimmer || (fn.isEmitter && !hasDimmer)
                    let v = intensity ? raw * entry.level : raw
                    if intensity || fn.isEmitter {
                        out[fid, default: [:]][fn] = max(out[fid]?[fn] ?? 0, v)
                    } else {
                        out[fid, default: [:]][fn] = v
                    }
                }
            }
        }
        return frame(from: out)
    }

    /// Wertet eine Szene zum Zeitpunkt `elapsed` (Sekunden) aus. `finished` wird true, wenn die Wiederholungen durch sind.
    static func evaluate(_ scene: LightScene, elapsed: Double, bpm: Double, beat: Double) -> (look: Look, finished: Bool) {
        let order = scene.order()
        guard !order.isEmpty else { return ([:], false) }
        let spb = 60 / bpm
        func dur(_ s: SceneStep) -> Double { max(0.001, (s.fadeIn + s.hold) * (scene.beatSynced ? spb : 1)) }
        let cycle = order.reduce(0.0) { $0 + dur(scene.steps[$1]) }
        var finished = false
        var t = elapsed
        var cycleIndex = 0
        if let rc = scene.repeatCount, elapsed >= Double(rc) * cycle {
            finished = true
            t = cycle - 0.0001
            cycleIndex = rc - 1
        } else {
            cycleIndex = Int(elapsed / cycle)
            t = elapsed.truncatingRemainder(dividingBy: cycle)
        }
        var pos = 0
        var acc = 0.0
        for (i, idx) in order.enumerated() {
            let d = dur(scene.steps[idx])
            if t < acc + d || i == order.count - 1 { pos = i; t -= acc; break }
            acc += d
        }
        let cur = scene.steps[order[pos]]
        let prev: Look? = (pos == 0 && cycleIndex == 0) ? nil : scene.steps[order[(pos + order.count - 1) % order.count]].look
        let fade = min(cur.fadeIn * (scene.beatSynced ? spb : 1), dur(cur))
        let k = fade <= 0 ? 1 : min(1, max(0, t / fade))
        var look: Look = [:]
        for (fid, values) in cur.look {
            for (fn, to) in values {
                let from = prev.flatMap { $0[fid]?[fn] } ?? (prev == nil && (fn == .dimmer || fn.isEmitter) ? 0 : to)
                look[fid, default: [:]][fn] = from + (to - from) * k
            }
        }
        for e in scene.effects {
            let n = Double(max(1, e.fixtureIDs.count))
            for (i, fid) in e.fixtureIDs.enumerated() {
                let phase = beat * e.cyclesPerBeat + e.phaseOffset + e.phasing * Double(i) / n
                let w = Effect.wave(e.waveform, phase: phase)
                switch e.mode {
                case .absolute: look[fid, default: [:]][e.function] = w * e.size
                case .relative:
                    let base = look[fid]?[e.function] ?? 0
                    look[fid, default: [:]][e.function] = min(1, max(0, base + (w - 0.5) * 2 * e.size))
                }
            }
        }
        return (look, finished)
    }

    // MARK: Ausgabe

    func frame(from merged: Look) -> DMXFrame {
        var frame = DMXFrame()
        var groupsOf: [UUID: [Double]] = [:]
        for g in patch.groups { if let l = groupLevels[g.id] { for f in g.fixtureIDs { groupsOf[f, default: []].append(l) } } }
        for f in patch.fixtures {
            guard let p = patch.profile(for: f) else { continue }
            var values = merged[f.id] ?? [:]
            let hasDimmer = p.hasDimmer
            let intensityKeys: [ChannelFunction] = hasDimmer ? [.dimmer] : ChannelFunction.allCases.filter(\.isEmitter)
            let muted = !solo.isEmpty && !solo.contains(f.id)
            var scale = muted ? 0 : master
            for l in groupsOf[f.id] ?? [] { scale *= l }
            for k in intensityKeys { if let v = values[k] { values[k] = v * scale } }
            if flashing.contains(f.id) && !muted {
                for k in intensityKeys where p.index(of: k) != nil { values[k] = 1 }
            }
            if blackout { for k in intensityKeys { values[k] = 0 } }
            // Grenzen und Korrekturen
            let lim = f.limits
            if var pan = values[.pan], var tilt = values[.tilt] {
                if lim.swapPanTilt { swap(&pan, &tilt) }
                values[.pan] = pan; values[.tilt] = tilt
            }
            if let v = values[.pan] { values[.pan] = lim.panMin + (lim.invertPan ? 1 - v : v) * (lim.panMax - lim.panMin) }
            if let v = values[.tilt] { values[.tilt] = lim.tiltMin + (lim.invertTilt ? 1 - v : v) * (lim.tiltMax - lim.tiltMin) }
            if hasDimmer, let v = values[.dimmer], !blackout { values[.dimmer] = v == 0 ? 0 : lim.dimmerMin + v * (lim.dimmerMax - lim.dimmerMin) }

            for (i, ch) in p.channels.enumerated() {
                let addr = f.address + i
                var byte = ch.defaultValue
                switch ch.function {
                case .panFine, .tiltFine:
                    let base: ChannelFunction = ch.function == .panFine ? .pan : .tilt
                    if let v = values[base] { byte = UInt8(Self.sixteen(v) & 0xFF) }
                default:
                    if let v = values[ch.function] {
                        let hasFine = (ch.function == .pan && p.index(of: .panFine) != nil) || (ch.function == .tilt && p.index(of: .tiltFine) != nil)
                        byte = hasFine ? UInt8(Self.sixteen(v) >> 8) : UInt8((min(1, max(0, v)) * 255).rounded())
                    }
                }
                frame[f.universe, addr] = byte
            }
        }
        // Universen, die zwar gepatcht sind, aber keine Werte haben, tauchen trotzdem auf (Nullen)
        for f in patch.fixtures where frame.universes[f.universe] == nil { frame.universes[f.universe] = [UInt8](repeating: 0, count: 512) }
        return frame
    }

    static func sixteen(_ v: Double) -> Int { Int((min(1, max(0, v)) * 65535).rounded()) }
}
