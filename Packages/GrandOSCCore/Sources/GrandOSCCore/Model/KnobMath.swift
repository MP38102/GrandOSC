import Foundation

/// Rechnung fuer Drehregler: Winkelaenderung um einen Mittelpunkt mit Sprung ueber 180 Grad.
public enum KnobMath {
    /// Kleinste Winkeldifferenz von `old` nach `new` in Radiant, im Bereich -pi...pi.
    public static func wrappedDelta(from old: Double, to new: Double) -> Double {
        var d = new - old
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        return d
    }

    /// Winkel eines Punktes relativ zum Mittelpunkt (Bildschirm: y nach unten), Radiant.
    public static func angle(x: Double, y: Double, centerX: Double, centerY: Double) -> Double {
        atan2(y - centerY, x - centerX)
    }

    /// Ganze Rasten zwischen bereits ausgegebenen Schritten und dem Gesamtwinkel (zur Null hin gerundet).
    public static func newSteps(totalAngle: Double, stepAngle: Double, alreadySent: Int) -> Int {
        guard stepAngle > 0 else { return 0 }
        let steps = Int((totalAngle / stepAngle).rounded(.towardZero))
        return steps - alreadySent
    }

    /// Stellung eines Rings 0..<1 aus aufsummierten Schritten, auch bei negativen Schritten.
    public static func ringFraction(steps: Int, perRevolution: Int) -> Double {
        guard perRevolution > 0 else { return 0 }
        let r = ((steps % perRevolution) + perRevolution) % perRevolution
        return Double(r) / Double(perRevolution)
    }
}
