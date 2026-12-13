import SwiftUI
import GrandOSCCore

@MainActor private func groupColor(_ index: Int, _ theme: ThemeStore) -> Color {
    theme.palette.groups[(index / 5) % theme.palette.groups.count]
}

/// Fader-Spalten, so viele wie bequem passen. Weitere ueber die Bank-Tasten, nie seitliches Scrollen.
private struct BankedRow<Column: View>: View {
    @Environment(ThemeStore.self) private var theme
    let count: Int
    let trailing: Int
    var minWidth: CGFloat = 64
    @ViewBuilder let column: (Int) -> Column
    @State private var bank = 0

    var body: some View {
        GeometryReader { g in
            let fit = max(min(Int((g.size.width + Metric.gap) / (minWidth + Metric.gap)) - trailing, count), 1)
            // Volle Zehner- oder Fuenfergruppen, damit die Nummern merkbar bleiben.
            let per = fit >= count ? count : fit >= 10 ? 10 : fit >= 5 ? 5 : fit
            let banks = (count + per - 1) / per
            let current = min(bank, banks - 1)
            VStack(spacing: Metric.gap) {
                HStack(spacing: Metric.gap) {
                    ForEach(current * per..<min(current * per + per, count), id: \.self) { column($0) }
                }
                if banks > 1 {
                    HStack(spacing: Metric.gap) {
                        ForEach(0..<banks, id: \.self) { b in
                            let from = b * per + 1, to = min((b + 1) * per, count)
                            PadKey(title: from == to ? "\(from)" : "\(from) - \(to)", lit: b == current, onDown: { bank = b })
                        }
                    }
                    .frame(height: Metric.touch)
                }
            }
        }
    }
}

/// Go, Go zurueck, Pause, Fader, Flash je Executor, dazu der Grand Master.
struct PlaybackScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme

    var body: some View {
        GeometryReader { g in
            // Flach (iPhone quer, kleines Fenster): Tasten neben den Fader statt darueber, sonst bliebe kein Faderweg.
            let flat = g.size.height < Metric.flat
            HStack(spacing: Metric.gap * 2) {
                BankedRow(count: 10, trailing: 1, minWidth: flat ? 112 : 64) { column($0, flat: flat) }
                VStack(spacing: Metric.gap) {
                    TapeLabel(id: "m:1", fallback: "Master", tint: theme.palette.legend)
                    LevelFader(id: "m:1", tint: theme.palette.accent)
                }
                .frame(width: 64)
            }
        }
    }

    private func column(_ i: Int, flat: Bool) -> some View {
        let n = model.choice == .chimp ? i + 1 : 201 + i
        let color = groupColor(i, theme)
        return VStack(spacing: Metric.gap) {
            TapeLabel(id: "f:\(n)", fallback: "\(n)", tint: color)
            if flat {
                HStack(spacing: 4) {
                    LevelFader(id: "f:\(n)", tint: color)
                    VStack(spacing: 4) {
                        go(n, color)
                        transport(n, color)
                        key(n, color)
                    }
                }
            } else {
                go(n, color).frame(height: 56)
                transport(n, color).frame(height: Metric.touch)
                LevelFader(id: "f:\(n)", tint: color)
                key(n, color).frame(height: 64)
            }
        }
    }

    private func go(_ n: Int, _ color: Color) -> some View {
        PadKey(title: "Go", tint: color, lit: model.lit.contains("g:\(n)"),
               onDown: { if model.learning { model.learn("g:\(n)") } else { model.transport(.go, number: n) } })
            .overlay { LearnMark(id: "g:\(n)") }
    }

    private func transport(_ n: Int, _ color: Color) -> some View {
        HStack(spacing: 4) {
            if model.choice == .grandma3 {
                PadKey(title: String(localized: "Go zurück"), symbol: "backward.fill", tint: color, onDown: { model.transport(.back, number: n) })
            }
            PadKey(title: String(localized: "Pause"), symbol: "pause.fill", tint: color, onDown: { model.transport(.pause, number: n) })
        }
    }

    /// grandMA3: Taste des Executors darunter (101 bis 110), Funktion wie am Pult belegt. Chimp: Flash.
    private func key(_ n: Int, _ color: Color) -> some View {
        PadKey(title: model.choice == .grandma3 ? "\(n - 100)" : "Flash", tint: color,
               onDown: { if model.learning { model.learn("k:\(n)") } else { model.flash(number: n, down: true) } },
               onUp: { if !model.learning { model.flash(number: n, down: false) } })
            .overlay { LearnMark(id: "k:\(n)") }
    }
}

/// Nur Fader: zwei Reihen (MA3: 201 bis 215 und 301 bis 315, Chimp: 1 bis 30).
struct FaderScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme

    private var starts: [Int] { model.choice == .chimp ? [1, 16] : [201, 301] }

    var body: some View {
        GeometryReader { g in
            if g.size.height < Metric.flat {
                // Flach: eine Reihe, die zweite ueber die Bank-Tasten.
                BankedRow(count: 30, trailing: 0, minWidth: 46) { i in column(starts[i / 15] + i % 15, i % 15) }
            } else {
                VStack(spacing: Metric.gap * 2) {
                    ForEach(starts, id: \.self) { first in
                        BankedRow(count: 15, trailing: 0, minWidth: 46) { i in column(first + i, i) }
                    }
                }
            }
        }
    }

    private func column(_ number: Int, _ index: Int) -> some View {
        VStack(spacing: 6) {
            TapeLabel(id: "f:\(number)", fallback: "\(number)", tint: groupColor(index, theme))
            LevelFader(id: "f:\(number)", tint: groupColor(index, theme))
        }
    }
}

private struct KeyGrid: View {
    let rows: [[String]]
    let key: (String) -> PadKey
    var body: some View {
        VStack(spacing: Metric.gap) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: Metric.gap) {
                    ForEach(row, id: \.self) { key($0) }
                }
            }
        }
    }
}

/// Befehlstasten und Ziffernblock.
struct KeypadScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme

    /// Ziffern neutral, Loeschendes rot, Befehlswoerter in der Akzentfarbe.
    private func color(_ key: String) -> Color {
        if key.first?.isNumber == true || key == "." || key == "dot" { return theme.palette.legend }
        return ["delete", "off"].contains(key.lowercased()) ? Theme.error : theme.palette.accent
    }

    var body: some View {
        GeometryReader { g in
            let layout = g.size.width < g.size.height ? AnyLayout(VStackLayout(spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))
            layout {
                switch model.choice {
                case .grandma3: ma3
                case .chimp: chimp
                }
            }
        }
    }

    @ViewBuilder private var ma3: some View {
        KeyGrid(rows: [["Fixture", "Group", "Preset", "Sequence"], ["Store", "Update", "Edit", "Delete"],
                       ["Copy", "Move", "Assign", "Label"], ["Highlight", "Blind", "Off", "Oops"]]) { k in
            PadKey(title: k, tint: color(k), onDown: {
                // Sofort wirkende Befehle senden, alles andere sammelt die Zeile.
                if ["Highlight", "Blind", "Off", "Oops"].contains(k) { model.run(k) } else { model.command.append(k) }
            })
        }
        KeyGrid(rows: [["7", "8", "9", "+"], ["4", "5", "6", "Thru"], ["1", "2", "3", "-"], [".", "0", "At", "Full"],
                       ["<-", "Clear", "Please"]]) { k in
            PadKey(title: k, symbol: k == "<-" ? "delete.left" : nil, tint: color(k), strong: k == "Please", onDown: {
                switch k {
                case "Please": model.please()
                case "<-": model.command.backspace()
                case "Clear": if model.command.isEmpty { model.run("Clear") } else { model.command.clear() }
                default: model.command.append(k)
                }
            })
        }
    }

    /// Tasten des Chimp, Pfade laut Handbuch.
    @ViewBuilder private var chimp: some View {
        KeyGrid(rows: [["record", "edit", "delete", "name"], ["copy", "move", "open", "load"],
                       ["fixture", "group", "preset", "effect"], ["cue", "cuelist", "link", "off"],
                       ["select", "goto", "time", "skip"]]) { k in chimpKey(k) }
        KeyGrid(rows: [["7", "8", "9", "thru"], ["4", "5", "6", "plus"], ["1", "2", "3", "minus"], ["dot", "0", "at", "full"],
                       ["backspace", "clear", "shift", "enter"], ["blind", "highlight", "fan", "home"]]) { k in chimpKey(k) }
    }

    private func chimpKey(_ k: String) -> PadKey {
        let names = ["thru": "Thru", "plus": "+", "minus": "-", "dot": ".", "full": "Full", "at": "At"]
        let path = ["clear", "blind", "highlight", "fan"].contains(k) ? "programmer/\(k)/btn" : "programmer/keypad/\(k)"
        return PadKey(title: names[k] ?? k.capitalized, symbol: k == "backspace" ? "delete.left" : nil, tint: color(k), strong: k == "enter",
                      onDown: { model.press(path, down: true) }, onUp: { model.press(path, down: false) })
    }
}

/// Grosse Kacheln. MA3: Gruppen, Presets, Macros per Befehl. Chimp: virtuelle Executoren.
struct PoolScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var pool = 0
    @State private var store = false
    @State private var naming = false
    @State private var renameID: String?
    @State private var draft = ""

    /// Titel, MA3-Poolnummer der Presets (0 = kein Preset-Pool).
    private static let pools: [(name: String, preset: Int)] =
        [("Gruppen", 0), ("Dimmer", 1), ("Position", 2), ("Gobo", 3), ("Farbe", 4), ("Beam", 5), ("Macros", 0)]

    var body: some View {
        VStack(spacing: Metric.gap) {
            if model.choice == .grandma3 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Metric.gap) {
                        ForEach(Self.pools.indices, id: \.self) { i in
                            PadKey(title: String(localized: String.LocalizationValue(Self.pools[i].name)), lit: pool == i, onDown: { pool = i })
                                .frame(width: 104)
                        }
                    }
                }
                .frame(height: Metric.touch)
                tiles
                HStack(spacing: Metric.gap) {
                    ForEach([0, 25, 50, 75, 100], id: \.self) { v in
                        PadKey(title: v == 100 ? "Full" : "\(v)", onDown: { model.run("At \(v)") })
                    }
                    PadKey(title: "Clear", onDown: { model.run("Clear") })
                    PadKey(title: "Store", tint: Theme.error, lit: store, onDown: { store.toggle(); naming = false })
                    nameKey
                }
                .frame(height: 52)
            } else {
                tiles
                nameKey.frame(height: 52)
            }
        }
        .alert("Name", isPresented: Binding(get: { renameID != nil }, set: { if !$0 { renameID = nil } })) {
            TextField("Name", text: $draft)
            Button("Sichern") { if let id = renameID { model.rename(id, to: draft) } }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    /// Kachel benennen: Taste "Name", dann die Kachel antippen. Sendet nichts ans Pult.
    private var nameKey: some View {
        PadKey(title: String(localized: "Name"), tint: Theme.edit, lit: naming, onDown: { naming.toggle(); store = false })
    }

    private var tiles: some View {
        GeometryReader { g in
            let columns = max(Int(g.size.width / 112), 3)
            let rows = max(Int(g.size.height / 96), 2)
            VStack(spacing: Metric.gap) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: Metric.gap) {
                        ForEach(0..<columns, id: \.self) { c in tile(r * columns + c + 1) }
                    }
                }
            }
        }
    }

    private func tile(_ n: Int) -> some View {
        let id = model.choice == .chimp ? "v:\(n)" : "p\(pool):\(n)"
        let name = model.names[id]
        let color = theme.palette.groups[pool % theme.palette.groups.count]
        return PadKey(title: name.map { "\(n)  \($0)" } ?? "\(n)", tint: color,
                      onDown: { activate(n, id: id, down: true) }, onUp: { activate(n, id: id, down: false) })
    }

    private func activate(_ n: Int, id: String, down: Bool) {
        if naming {
            if down { draft = model.names[id] ?? ""; renameID = id; naming = false }
            return
        }
        guard model.choice == .grandma3 else {
            if n <= 128 { model.press("virtual_executor/\(n)/flash", down: down) }
            return
        }
        guard down else { return }
        let p = Self.pools[pool]
        let object = pool == 0 ? "Group \(n)" : p.preset == 0 ? "Macro \(n)" : "Preset \(p.preset).\(n)"
        if store { model.run("Store \(object)"); store = false }
        // "Preset x.y" allein waehlt nur dessen Fixtures aus, erst "At" wendet es an (an onPC 2.5.1.1 belegt).
        else { model.run(p.name == "Macros" ? "Go+ \(object)" : p.preset == 0 ? object : "At \(object)") }
    }
}

/// Grosse Drehgeber fuer die ausgewaehlten Fixtures.
struct EncoderScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var coarse = false

    var body: some View {
        let chimp = model.choice == .chimp
        let titles = chimp ? ["Encoder 1", "Encoder 2", "Encoder 3", "Encoder 4"] : ["Dimmer", "Pan", "Tilt", "Zoom", "Iris", "Focus"]
        VStack(spacing: 16) {
            if chimp {
                HStack(spacing: Metric.gap) {
                    ForEach(["intensity", "position", "color", "gobo", "beam", "shaper"], id: \.self) { f in
                        PadKey(title: f.capitalized, onDown: { model.feature(f) })
                    }
                }
                .frame(height: 52)
            }
            HStack(spacing: Metric.gap) {
                PadKey(title: String(localized: "Fein"), lit: !coarse, onDown: { coarse = false })
                PadKey(title: String(localized: "Grob x5"), lit: coarse, onDown: { coarse = true })
            }
            .frame(maxWidth: 320).frame(height: Metric.touch)
            GeometryReader { g in
                let columns = g.size.width > g.size.height ? (titles.count + 1) / 2 : 2
                let rows = (titles.count + columns - 1) / columns
                VStack(spacing: 20) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: 20) {
                            ForEach(r * columns..<min((r + 1) * columns, titles.count), id: \.self) { i in
                                Knob(title: titles[i], tint: theme.palette.groups[i % theme.palette.groups.count]) {
                                    model.turnEncoder(chimp: i + 1, attribute: titles[i], steps: $0 * (coarse ? 5 : 1))
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                }
            }
        }
    }
}
