import Foundation

public typealias Look = [UUID: [ChannelFunction: Double]]

public enum PlayDirection: String, Codable, Sendable, CaseIterable { case forward, backward, pingPong }

public struct SceneStep: Codable, Sendable, Equatable {
    public var look: Look
    /// Einblendzeit in Sekunden (oder Beats bei beatSynced).
    public var fadeIn: Double
    /// Haltezeit in Sekunden (oder Beats bei beatSynced).
    public var hold: Double
    public init(look: Look, fadeIn: Double = 0, hold: Double = 1) {
        self.look = look
        self.fadeIn = fadeIn
        self.hold = hold
    }
}

public enum Waveform: String, Codable, Sendable, CaseIterable { case sine, triangle, ramp, square, random }

public enum EffectMode: String, Codable, Sendable { case absolute, relative }

/// Wellen-Effekt auf eine Funktion einer Geraetegruppe (Daslight-FX: Value, Curve, Color ...). Mappings in 2D sind offen.
public struct Effect: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var function: ChannelFunction
    public var fixtureIDs: [UUID]
    public var waveform: Waveform
    public var size: Double
    public var cyclesPerBeat: Double
    /// 0 bis 1: Phasenverteilung ueber die Geraete der Liste.
    public var phasing: Double
    public var phaseOffset: Double
    public var mode: EffectMode
    public init(id: UUID = UUID(), function: ChannelFunction, fixtureIDs: [UUID], waveform: Waveform = .sine, size: Double = 1, cyclesPerBeat: Double = 0.25, phasing: Double = 0, phaseOffset: Double = 0, mode: EffectMode = .absolute) {
        self.id = id
        self.function = function
        self.fixtureIDs = fixtureIDs
        self.waveform = waveform
        self.size = size
        self.cyclesPerBeat = cyclesPerBeat
        self.phasing = phasing
        self.phaseOffset = phaseOffset
        self.mode = mode
    }

    /// Farbzyklus: drei Sinus auf R, G, B mit je einem Drittel Versatz.
    public static func colorCycle(fixtureIDs: [UUID], cyclesPerBeat: Double = 0.125, phasing: Double = 0) -> [Effect] {
        [(ChannelFunction.red, 0.0), (.green, 1.0 / 3), (.blue, 2.0 / 3)].map {
            Effect(function: $0.0, fixtureIDs: fixtureIDs, waveform: .sine, size: 1, cyclesPerBeat: cyclesPerBeat, phasing: phasing, phaseOffset: $0.1)
        }
    }

    public static func wave(_ w: Waveform, phase p: Double) -> Double {
        let f = p - floor(p)
        switch w {
        case .sine: return 0.5 - 0.5 * cos(2 * .pi * f)
        case .triangle: return f < 0.5 ? f * 2 : 2 - f * 2
        case .ramp: return f
        case .square: return f < 0.5 ? 1 : 0
        case .random:
            var x = UInt64(floor(p)) &* 0x9E37_79B9_7F4A_7C15
            x ^= x >> 29; x = x &* 0xBF58_476D_1CE4_E5B9; x ^= x >> 32
            return Double(x % 10_000) / 10_000
        }
    }
}

public struct LightScene: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    /// Bank 0 bis 999 (Daslight: bis 1000 Baenke).
    public var bank: Int
    public var steps: [SceneStep]
    public var effects: [Effect]
    public var direction: PlayDirection
    /// nil = endlos
    public var repeatCount: Int?
    /// Szene, die nach dem letzten Durchlauf startet ("Springe zu").
    public var jumpTo: UUID?
    public var priority: Int
    /// Zeiten der Steps sind Beats statt Sekunden (Chaser im Takt).
    public var beatSynced: Bool

    public init(id: UUID = UUID(), name: String, bank: Int = 0, steps: [SceneStep], effects: [Effect] = [], direction: PlayDirection = .forward, repeatCount: Int? = nil, jumpTo: UUID? = nil, priority: Int = 0, beatSynced: Bool = false) {
        self.id = id
        self.name = name
        self.bank = bank
        self.steps = steps
        self.effects = effects
        self.direction = direction
        self.repeatCount = repeatCount
        self.jumpTo = jumpTo
        self.priority = priority
        self.beatSynced = beatSynced
    }

    /// Reihenfolge der Step-Indizes fuer einen Durchlauf.
    func order() -> [Int] {
        let n = steps.count
        guard n > 0 else { return [] }
        switch direction {
        case .forward: return Array(0..<n)
        case .backward: return Array((0..<n).reversed())
        case .pingPong: return n < 3 ? Array(0..<n) : Array(0..<n) + Array((1..<(n - 1)).reversed())
        }
    }
}

public struct TimelineClip: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var sceneID: UUID
    public var startBeat: Double
    public var lengthBeats: Double
    public init(id: UUID = UUID(), sceneID: UUID, startBeat: Double, lengthBeats: Double) {
        self.id = id
        self.sceneID = sceneID
        self.startBeat = startBeat
        self.lengthBeats = lengthBeats
    }
}

public struct AutomationPoint: Codable, Sendable, Equatable {
    public var beat: Double
    public var level: Double
    public init(beat: Double, level: Double) { self.beat = beat; self.level = level }
}

/// Super Scene: Szenen auf einer Zeitleiste in Beats, mit Dimmer-Automation.
public struct SuperScene: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var clips: [TimelineClip]
    public var dimmer: [AutomationPoint]
    public var lengthBeats: Double
    public var loop: Bool
    public init(id: UUID = UUID(), name: String, clips: [TimelineClip], dimmer: [AutomationPoint] = [], lengthBeats: Double, loop: Bool = false) {
        self.id = id
        self.name = name
        self.clips = clips
        self.dimmer = dimmer
        self.lengthBeats = lengthBeats
        self.loop = loop
    }

    public func level(atBeat b: Double) -> Double {
        let pts = dimmer.sorted { $0.beat < $1.beat }
        guard let first = pts.first, let last = pts.last else { return 1 }
        if b <= first.beat { return first.level }
        if b >= last.beat { return last.level }
        for (a, c) in zip(pts, pts.dropFirst()) where b >= a.beat && b <= c.beat {
            let span = c.beat - a.beat
            return span <= 0 ? c.level : a.level + (c.level - a.level) * (b - a.beat) / span
        }
        return last.level
    }
}
