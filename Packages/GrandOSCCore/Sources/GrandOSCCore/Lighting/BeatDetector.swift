import Foundation

/// Beat-Erkennung aus Pegelwerten (z.B. Mikrofonenergie je Block). Einfach: Pegel gegen gleitenden Mittelwert,
/// Abstaende der Spitzen als Tempo. Die Qualitaet bei echter Musik ist ungeprueft.
public struct BeatDetector: Sendable {
    public private(set) var bpm: Double?
    private var history: [Double] = []
    private var onsets: [Double] = []
    private let window: Int
    private let sensitivity: Double
    private let minGap: Double

    public init(window: Int = 43, sensitivity: Double = 1.5, minGap: Double = 0.25) {
        self.window = window
        self.sensitivity = sensitivity
        self.minGap = minGap
    }

    /// Gibt true zurueck, wenn bei `time` ein Beat erkannt wurde.
    @discardableResult
    public mutating func feed(energy: Double, at time: Double) -> Bool {
        defer {
            history.append(energy)
            if history.count > window { history.removeFirst() }
        }
        guard history.count >= window / 2 else { return false }
        let mean = history.reduce(0, +) / Double(history.count)
        guard energy > mean * sensitivity, energy > 0.01 else { return false }
        if let last = onsets.last, time - last < minGap { return false }
        onsets.append(time)
        if onsets.count > 16 { onsets.removeFirst() }
        estimate()
        return true
    }

    private mutating func estimate() {
        guard onsets.count >= 4 else { return }
        var gaps = zip(onsets.dropFirst(), onsets).map { $0 - $1 }.filter { $0 < 2 }
        guard !gaps.isEmpty else { return }
        gaps.sort()
        var b = 60 / gaps[gaps.count / 2]
        while b > 180 { b /= 2 }
        while b < 70 { b *= 2 }
        bpm = b
    }
}
