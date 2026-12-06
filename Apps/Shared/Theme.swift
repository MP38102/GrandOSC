import SwiftUI
import GrandOSCCore

/// Farben aus DESIGN.md.
enum Theme {
    static let background = Color(red: 0x0E / 255, green: 0x10 / 255, blue: 0x13 / 255)
    static let surface = Color(red: 0x17 / 255, green: 0x1A / 255, blue: 0x1F / 255)
    static let surfaceRaised = Color(red: 0x20 / 255, green: 0x24 / 255, blue: 0x2B / 255)
    static let line = Color(red: 0x2B / 255, green: 0x30 / 255, blue: 0x38 / 255)
    static let text = Color(red: 0xE8 / 255, green: 0xEA / 255, blue: 0xED / 255)
    static let textMuted = Color(red: 0x8B / 255, green: 0x92 / 255, blue: 0x9C / 255)
    static let accent = Color(red: 0xFF / 255, green: 0x9F / 255, blue: 0x1C / 255)
    static let edit = Color(red: 0x3D / 255, green: 0xA5 / 255, blue: 0xFF / 255)
    static let ok = Color(red: 0x34 / 255, green: 0xC7 / 255, blue: 0x59 / 255)
    static let warning = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0x0A / 255)
    static let error = Color(red: 0xFF / 255, green: 0x45 / 255, blue: 0x3A / 255)

    // Pult-Look
    static let chassis = Color(red: 0x1C / 255, green: 0x1D / 255, blue: 0x20 / 255)
    static let groove = Color(red: 0x11 / 255, green: 0x12 / 255, blue: 0x14 / 255)
    static let silk = Color(red: 0x8B / 255, green: 0x92 / 255, blue: 0x9C / 255)
    static let keyTop = Color(red: 0x2B / 255, green: 0x2C / 255, blue: 0x30 / 255)
    static let keyBottom = Color(red: 0x1F / 255, green: 0x20 / 255, blue: 0x23 / 255)
    /// Executor-Farben fuer Pegelstreifen und Displays.
    static let executor: [Color] = [
        Color(red: 0x3B / 255, green: 0x5B / 255, blue: 1.0), Color(red: 0x2F / 255, green: 0xD3 / 255, blue: 0xB5 / 255),
        Color(red: 0x9C / 255, green: 0x8C / 255, blue: 1.0), Color(red: 0.36, green: 0.78, blue: 0.35),
        Color(red: 1.0, green: 0.62, blue: 0.11),
    ]

    // MARK: Pult-Palette (zentral)
    private static func hex(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
    /// Tastenkappe: Verlauf von oben nach unten.
    static let keyFaceTop = hex(0x303135)
    static let keyFaceBottom = hex(0x242528)
    static let keyEdgeLight = Color.white.opacity(0.22)
    static let keyEdgeDark = Color.black.opacity(0.6)
    /// Leuchtende Unterkante aktiver Tasten (lila/pink).
    static let keyGlow = hex(0x8A6CF0)
    static let keyGlowPink = hex(0xA68BFF)
    /// Grosse Encoder: rot, blau, lila, tuerkis.
    static let encoderColors: [Color] = [hex(0xFF3B4E), hex(0x3B7BFF), hex(0xA45CFF), hex(0x2FD3C8)]
    /// Fader-Streifen je Executor: gelb, gruen, orange, blau, rot, lila.
    static let faderColors: [Color] = [hex(0x4C8DFF), hex(0x35B8C4), hex(0x9B72F2), hex(0x4C8DFF), hex(0x35B8C4), hex(0x9B72F2)]
    static let faderCap = hex(0x3A3C42)
    /// Farbindex aus der Zahl im Titel (1-basiert), sonst aus der Spalte.
    static func paletteIndex(_ w: PanelWidget, fallbackDivisor: Int) -> Int {
        let digits = w.title.filter(\.isNumber)
        if let n = Int(digits), n > 0 { return n - 1 }
        return max(0, w.rect.col / max(1, fallbackDivisor))
    }
    /// Kleine Knoepfe: Verlauf ueber die Reihe rot -> pink -> lila -> blau (t von 0 bis 1).
    static func knobGradient(_ t: Double) -> Color {
        let stops: [(Double, Double, Double)] = [(1.0, 0.23, 0.31), (1.0, 0.31, 0.66), (0.64, 0.36, 1.0), (0.23, 0.48, 1.0)]
        let x = min(max(t, 0), 1) * Double(stops.count - 1)
        let i = min(Int(x), stops.count - 2)
        let f = x - Double(i)
        let a = stops[i], b = stops[i + 1]
        return Color(red: a.0 + (b.0 - a.0) * f, green: a.1 + (b.1 - a.1) * f, blue: a.2 + (b.2 - a.2) * f)
    }
}
