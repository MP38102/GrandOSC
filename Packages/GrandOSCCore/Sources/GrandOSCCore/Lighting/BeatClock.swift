import Foundation

/// Taktgeber: manuell, Tap-Tempo oder MIDI-Clock (24 Impulse je Viertel). Zeiten sind Sekunden einer beliebigen, stetigen Uhr.
public struct BeatClock: Sendable, Equatable {
    public private(set) var bpm: Double = 120
    private var anchorTime: Double = 0
    private var anchorBeat: Double = 0
    private var taps: [Double] = []
    private var clockTicks: [Double] = []

    public init(bpm: Double = 120) { self.bpm = Self.clamp(bpm) }

    static func clamp(_ b: Double) -> Double { min(300, max(20, b)) }

    public func beat(at t: Double) -> Double { anchorBeat + (t - anchorTime) * bpm / 60 }

    public mutating func setBPM(_ b: Double, at t: Double) {
        anchorBeat = beat(at: t)
        anchorTime = t
        bpm = Self.clamp(b)
    }

    /// Tap: mindestens zwei Taps im Abstand unter 2 s. Danach Mittel der letzten Abstaende (bis 8 Taps).
    public mutating func tap(at t: Double) {
        if let last = taps.last, t - last > 2 { taps = [] }
        taps.append(t)
        if taps.count > 8 { taps.removeFirst() }
        guard taps.count >= 2 else { return }
        let intervals = zip(taps.dropFirst(), taps).map { $0 - $1 }
        setBPM(60 / (intervals.reduce(0, +) / Double(intervals.count)), at: t)
    }

    public mutating func midiClockTick(at t: Double) {
        clockTicks.append(t)
        if clockTicks.count > 25 { clockTicks.removeFirst() }
        guard clockTicks.count == 25, let first = clockTicks.first, t > first else { return }
        setBPM(60 / (t - first), at: t)
    }

    /// Setzt die Zaehlung auf den naechsten Takt (Beat-Go).
    public mutating func resync(at t: Double) {
        anchorBeat = 0
        anchorTime = t
    }
}
