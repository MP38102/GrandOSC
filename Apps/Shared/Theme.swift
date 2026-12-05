import SwiftUI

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
}
