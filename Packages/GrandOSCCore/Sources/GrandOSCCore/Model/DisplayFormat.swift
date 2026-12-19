import Foundation

/// Kurze Darstellung fuer Zaehler und Farben in der Oberflaeche. Reine Logik, ohne Hersteller.
public enum DisplayFormat {
    /// 0...999 unveraendert, danach "1.3K", "12K", "1.2M". Negative Werte gelten als 0.
    public static func shortCount(_ value: Int) -> String {
        let n = max(value, 0)
        func scaled(_ divisor: Double, _ suffix: String) -> String {
            let v = Double(n) / divisor
            let text = v < 10 ? String(format: "%.1f", (v * 10).rounded(.down) / 10) : String(Int(v))
            return text + suffix
        }
        switch n {
        case ..<1000: return String(n)
        case ..<1_000_000: return scaled(1000, "K")
        default: return scaled(1_000_000, "M")
        }
    }

    /// "#RRGGBB" oder "RRGGBB" -> 0xRRGGBB. nil bei allem anderen.
    public static func parseHex(_ text: String) -> UInt32? {
        var s = text.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        return v
    }

    public static func hex(_ rgb: UInt32) -> String {
        String(format: "#%06X", rgb & 0xFFFFFF)
    }
}
