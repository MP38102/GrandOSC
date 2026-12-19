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
        // Instrument: kuehles Schwarzgruen, flache matte Flaechen, Haarlinien, Signal-Limette als einzige Leitfarbe.
        DeskPalette(id: "instrument", name: "Instrument", background: rgb(0x080B0A), panel: rgb(0x0F1412), key: rgb(0x172019),
                    groove: rgb(0x050706), legend: rgb(0xE4EDE8), accent: rgb(0xC4F04D),
                    groups: [rgb(0xC4F04D), rgb(0x4FD3E6), rgb(0xFF7B5C)]),
        DeskPalette(id: "grandosc", name: "Orange", background: rgb(0x0E1013), panel: rgb(0x171A1F), key: rgb(0x262A31),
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

extension DeskPalette {
    func with(legend: UInt32?, accent: UInt32?) -> DeskPalette {
        DeskPalette(id: id, name: name, background: background, panel: panel, key: key, groove: groove,
                    legend: legend.map(Self.rgb) ?? self.legend, accent: accent.map(Self.rgb) ?? self.accent,
                    groups: groups)
    }
}

@MainActor
@Observable
final class ThemeStore {
    private static let key = "deskTheme2"
    private static let legendKey = "deskThemeLegend"
    private static let accentKey = "deskThemeAccent"
    private var base: DeskPalette = DeskPalette.all.first { $0.id == UserDefaults.standard.string(forKey: key) } ?? DeskPalette.all[0]
    /// Eigene Farben (0xRRGGBB), nil = Farbe des Schemas.
    var legendOverride: UInt32? = UserDefaults.standard.object(forKey: legendKey) as? UInt32
    var accentOverride: UInt32? = UserDefaults.standard.object(forKey: accentKey) as? UInt32

    /// Gewaehltes Schema mit eigenen Farben darueber. Ein anderes Schema setzt die eigenen Farben zurueck.
    var palette: DeskPalette {
        get { base.with(legend: legendOverride, accent: accentOverride) }
        set {
            base = DeskPalette.all.first { $0.id == newValue.id } ?? base
            UserDefaults.standard.set(base.id, forKey: Self.key)
            setOverrides(legend: nil, accent: nil)
        }
    }

    /// Dauer eines Farbumlaufs der Ansichtsleiste in Sekunden, 0 = aus.
    var accentCycle: Double = UserDefaults.standard.double(forKey: "deskThemeCycle") {
        didSet { UserDefaults.standard.set(accentCycle, forKey: "deskThemeCycle") }
    }

    func setOverrides(legend: UInt32?, accent: UInt32?) {
        legendOverride = legend; accentOverride = accent
        let d = UserDefaults.standard
        if let legend { d.set(legend, forKey: Self.legendKey) } else { d.removeObject(forKey: Self.legendKey) }
        if let accent { d.set(accent, forKey: Self.accentKey) } else { d.removeObject(forKey: Self.accentKey) }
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

/// Eigene Farben fuer Beschriftung und Akzent. Zuruecksetzen gibt die Farben des Schemas zurueck.
struct ThemeColorsEditor: View {
    @Environment(ThemeStore.self) private var theme

    var body: some View {
        ColorPicker("Beschriftungsfarbe", selection: binding(\.legend, current: theme.legendOverride) { theme.setOverrides(legend: $0, accent: theme.accentOverride) },
                    supportsOpacity: false)
        ColorPicker("Akzentfarbe", selection: binding(\.accent, current: theme.accentOverride) { theme.setOverrides(legend: theme.legendOverride, accent: $0) },
                    supportsOpacity: false)
        Picker("Farbwechsel", selection: Binding(get: { theme.accentCycle }, set: { theme.accentCycle = $0 })) {
            Text("Aus").tag(0.0)
            Text("Langsam").tag(40.0)
            Text("Mittel").tag(15.0)
        }
        if theme.legendOverride != nil || theme.accentOverride != nil {
            Button("Farben zurücksetzen") { theme.setOverrides(legend: nil, accent: nil) }
        }
    }

    private func binding(_ path: KeyPath<DeskPalette, Color>, current: UInt32?, set: @escaping (UInt32) -> Void) -> Binding<Color> {
        Binding(get: { theme.palette[keyPath: path] }, set: { color in
            if let v = Self.rgb(of: color) { set(v) }
        })
    }

    private static func rgb(of color: Color) -> UInt32? {
        let resolved = color.resolve(in: EnvironmentValues())
        func byte(_ f: Float) -> UInt32 { UInt32((min(max(f, 0), 1) * 255).rounded()) }
        return byte(resolved.red) << 16 | byte(resolved.green) << 8 | byte(resolved.blue)
    }
}
