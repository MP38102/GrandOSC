import SwiftUI
import GrandOSCCore

/// Farbschema der Pult-Oberflaeche.
struct DeskPalette: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let background: Color
    let panel: Color
    let key: Color
    let groove: Color
    let legend: Color
    let accent: Color
    /// Farben der Fadergruppen, der Reihe nach je fuenf Fader.
    let groups: [Color]

    static func == (a: DeskPalette, b: DeskPalette) -> Bool { a.id == b.id }

    static func rgb(_ v: UInt32) -> Color {
        Color(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    static let all: [DeskPalette] = [
        DeskPalette(id: "grandosc", name: "GrandOSC", background: rgb(0x0E1013), panel: rgb(0x171A1F), key: rgb(0x262A31),
                    groove: rgb(0x08090B), legend: rgb(0xE8EAED), accent: rgb(0xFF9F1C),
                    groups: [rgb(0xFF9F1C), rgb(0x3DA5FF), rgb(0x34C759)]),
        DeskPalette(id: "neon", name: "Neon", background: rgb(0x0A0A10), panel: rgb(0x14141D), key: rgb(0x23232F),
                    groove: rgb(0x050509), legend: rgb(0xF2F0FF), accent: rgb(0xC15CFF),
                    groups: [rgb(0x2FE0D0), rgb(0x9B6CFF), rgb(0xFF4FA3)]),
        DeskPalette(id: "stage", name: "Bühne", background: rgb(0x000000), panel: rgb(0x0F0B0B), key: rgb(0x1C1414),
                    groove: rgb(0x000000), legend: rgb(0xFF8A80), accent: rgb(0xFF453A),
                    groups: [rgb(0xB0302A), rgb(0x8A4A20), rgb(0x7A2048)]),
    ]
}

@MainActor
@Observable
final class ThemeStore {
    private static let key = "deskTheme"
    var palette: DeskPalette = DeskPalette.all.first { $0.id == UserDefaults.standard.string(forKey: key) } ?? DeskPalette.all[0] {
        didSet { UserDefaults.standard.set(palette.id, forKey: Self.key) }
    }
}

struct ThemePicker: View {
    @Environment(ThemeStore.self) private var theme
    var body: some View {
        Picker("Farbschema", selection: Binding(
            get: { theme.palette.id },
            set: { id in if let p = DeskPalette.all.first(where: { $0.id == id }) { theme.palette = p } })) {
            ForEach(DeskPalette.all) { Text(LocalizedStringKey($0.name)).tag($0.id) }
        }
    }
}
