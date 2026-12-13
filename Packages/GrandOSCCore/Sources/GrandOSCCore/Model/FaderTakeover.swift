import Foundation

/// Wie ein Finger einen Fader uebernimmt, dessen Stand am Pult bekannt ist.
public enum FaderMode: String, CaseIterable, Sendable {
    /// Der Fader greift erst, wenn der Finger den Pultwert erreicht.
    case pickup
    /// Der Finger zieht relativ zum Pultwert.
    case relative
}

/// Eine Beruehrung eines Faders. Werte 0...1, `finger` ist die absolute Lage des Fingers im Fader.
/// Ist der Stand unbekannt (`known == nil`), liefert `move` nie einen Wert: nichts darf am Pult springen.
public struct FaderTouch: Sendable {
    /// So nah am Pultwert gilt er als erreicht.
    public static let tolerance = 0.03
    public let mode: FaderMode
    public let known: Double?
    public let start: Double
    public private(set) var grabbed = false

    public init(mode: FaderMode, known: Double?, start: Double) {
        self.mode = mode
        self.known = known
        self.start = start
    }

    /// Neuer Pegel, oder nil, wenn nichts gesendet werden soll.
    public mutating func move(to finger: Double) -> Double? {
        guard let known else { return nil }
        switch mode {
        case .relative:
            guard grabbed || finger != start else { return nil }
            grabbed = true
            return min(max(known + finger - start, 0), 1)
        case .pickup:
            if !grabbed { grabbed = Self.reaches(from: start, to: finger, target: known) }
            return grabbed ? min(max(finger, 0), 1) : nil
        }
    }

    /// Hat eine Bewegung von `from` nach `to` den Zielwert erreicht oder ueberquert?
    public static func reaches(from: Double, to: Double, target: Double) -> Bool {
        abs(to - target) <= tolerance || (from - target) * (to - target) <= 0
    }
}

/// Zwischenschritte einer Rampe von `from` nach `to`, das Ziel ist der letzte Wert.
public func faderRamp(from: Double, to: Double, step: Double = 0.05) -> [Double] {
    let count = max(Int((abs(to - from) / step).rounded(.up)), 1)
    return (1...count).map { $0 == count ? to : from + (to - from) * Double($0) / Double(count) }
}
