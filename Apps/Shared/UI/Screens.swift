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
    @Environment(\.padCompact) private var compact

    var body: some View {
        HStack(spacing: Metric.gap * 2) {
            BankedRow(count: 10, trailing: model.choice == .grandma3 ? 1 : 0) { column($0) }
            // Der Chimp hat keinen Grand Master. Seine Master 1 bis 4 stehen in der Fader-Ansicht.
            if model.choice == .grandma3 {
                VStack(spacing: Metric.gap) {
                    TapeLabel(id: "m:1", fallback: "Master", tint: theme.palette.legend)
                    LevelFader(id: "m:1", tint: theme.palette.accent)
                }
                .frame(width: 64)
            }
        }
    }

    private func column(_ i: Int) -> some View {
        let n = model.choice == .chimp ? i + 1 : 201 + i
        let color = groupColor(i, theme)
        return VStack(spacing: Metric.gap) {
            TapeLabel(id: "f:\(n)", fallback: "\(n)", tint: color)
            PadKey(title: "Go", tint: color, lit: model.lit.contains("g:\(n)"),
                   onDown: { if model.learning { model.learn("g:\(n)") } else { model.transport(.go, number: n) } })
                .overlay { LearnMark(id: "g:\(n)") }
                .frame(height: compact ? 40 : 56)
            HStack(spacing: 4) {
                if model.choice == .grandma3 {
                    PadKey(title: String(localized: "Go zurück"), symbol: "backward.fill", tint: color, onDown: { model.transport(.back, number: n) })
                }
                PadKey(title: String(localized: "Pause"), symbol: "pause.fill", tint: color, onDown: { model.transport(.pause, number: n) })
            }
            .frame(height: compact ? 36 : Metric.touch)
            LevelFader(id: "f:\(n)", tint: color)
            // grandMA3: Taste des Executors darunter (101 bis 110), Funktion wie am Pult belegt. Chimp: Flash.
            PadKey(title: model.choice == .grandma3 ? "\(n - 100)" : "Flash", tint: color,
                   onDown: { if model.learning { model.learn("k:\(n)") } else { model.flash(number: n, down: true) } },
                   onUp: { if !model.learning { model.flash(number: n, down: false) } })
                .overlay { LearnMark(id: "k:\(n)") }
                .frame(height: compact ? 40 : 64)
        }
    }
}

/// Nur Fader: zwei Reihen (MA3: 201 bis 215 und 301 bis 315, Chimp: 1 bis 30).
struct FaderScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme

    var body: some View {
        VStack(spacing: Metric.gap * 2) {
            row(first: model.choice == .chimp ? 1 : 201)
            row(first: model.choice == .chimp ? 16 : 301)
            // Chimp: die vier Master laut OSC-Liste (Rolle der Master am Pult ist nicht belegt).
            if model.choice == .chimp { masters }
        }
    }

    private var masters: some View {
        HStack(spacing: Metric.gap) {
            ForEach(1...4, id: \.self) { i in
                VStack(spacing: 6) {
                    TapeLabel(id: "m:\(i)", fallback: "Master \(i)", tint: theme.palette.legend)
                    LevelFader(id: "m:\(i)", tint: theme.palette.accent)
                }
            }
        }
        .frame(maxHeight: 150)
    }

    private func row(first: Int) -> some View {
        BankedRow(count: 15, trailing: 0, minWidth: 46) { i in
            VStack(spacing: 6) {
                TapeLabel(id: "f:\(first + i)", fallback: "\(first + i)", tint: groupColor(i, theme))
                LevelFader(id: "f:\(first + i)", tint: groupColor(i, theme))
            }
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

    /// Tasten des Chimp, Pfade laut Handbuch. Jede Taste mit Symbol und Namen.
    @ViewBuilder private var chimp: some View {
        VStack(spacing: Metric.gap) {
            KeyGrid(rows: [["record", "edit", "delete", "name"], ["copy", "move", "open", "load"],
                           ["fixture", "group", "preset", "effect"], ["cue", "cuelist", "link", "off"],
                           ["select", "goto", "time", "skip"]]) { k in chimpKey(k) }
            // Auswahlwerkzeuge der Konsole (Pfade programmer/select/...).
            KeyGrid(rows: [["all_none", "next", "previous", "invert"], ["even_odd", "first_second_half", "random", "shuffle_selection"]]) { k in
                let i = ChimpKey.info[k]
                return PadKey(title: i?.title ?? k, symbol: i?.symbol, tint: theme.palette.groups[1], labeled: true,
                              onDown: { model.selectTool(k) })
            }
        }
        VStack(spacing: Metric.gap) {
            KeyGrid(rows: [["7", "8", "9", "thru"], ["4", "5", "6", "plus"], ["1", "2", "3", "minus"], ["dot", "0", "at", "full"]]) { k in chimpKey(k) }
            // Loeschen wie am Pult: Zurueck (halten wiederholt), ganzer letzter Abschnitt, Clear, Enter.
            HStack(spacing: Metric.gap) {
                chimpKey("backspace")
                PadKey(title: String(localized: "Wort"), symbol: "text.badge.xmark", tint: Theme.error, labeled: true,
                       onDown: { model.deleteSegment() })
                chimpKey("clear")
                chimpKey("enter")
            }
            .frame(maxHeight: .infinity)
            KeyGrid(rows: [["shift", "set", "home", "fan"], ["blind", "highlight"]]) { k in chimpKey(k) }
        }
    }

    private func chimpKey(_ k: String) -> PadKey {
        let plain = ["dot": ".", "0": "0"]
        let info = ChimpKey.info[k]
        let number = k.first?.isNumber == true || k == "dot"
        let led = ChimpKey.ledID(k).map { model.lit.contains($0) } ?? false
        let path = ChimpKey.path(k)
        let isBack = k == "backspace"
        let isEnter = k == "enter"
        return PadKey(title: plain[k] ?? (number ? k : info?.title ?? k.capitalized),
                      symbol: number ? nil : info?.symbol, tint: color(k), lit: led, strong: k == "enter", labeled: !number,
                      onDown: { if isBack { model.holdBackspace(true) } else if isEnter { model.pressEnter(down: true) } else { model.press(path, down: true) } },
                      onUp: { if isBack { model.holdBackspace(false) } else if isEnter { model.pressEnter(down: false) } else { model.press(path, down: false) } })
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
        let name = model.displayName(id)
        let color = theme.palette.groups[pool % theme.palette.groups.count]
        return PadKey(title: name.map { "\(n)  \($0)" } ?? "\(n)", tint: color,
                      onDown: { activate(n, id: id, down: true) }, onUp: { activate(n, id: id, down: false) })
    }

    private func activate(_ n: Int, id: String, down: Bool) {
        if naming {
            if down { draft = model.displayName(id) ?? ""; renameID = id; naming = false }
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
    @Environment(\.padCompact) private var compact
    @State private var coarse = false
    @State private var padArmed = false
    @State private var jog = false
    @State private var jogTarget = 0

    private static let features = ["intensity", "position", "color", "gobo", "beam", "shaper", "control", "special"]

    var body: some View {
        let chimp = model.choice == .chimp
        let titles = chimp ? ["Encoder 1", "Encoder 2", "Encoder 3", "Encoder 4"] : ["Dimmer", "Pan", "Tilt", "Zoom", "Iris", "Focus"]
        VStack(spacing: compact ? 8 : 16) {
            if chimp {
                HStack(spacing: Metric.gap) {
                    ForEach(Self.features, id: \.self) { f in
                        let i = ChimpKey.info[f]
                        PadKey(title: i?.title ?? f, symbol: i?.symbol, labeled: true, onDown: { model.feature(f) })
                    }
                }
                .frame(height: compact ? 40 : 56)
            }
            HStack(spacing: Metric.gap) {
                PadKey(title: String(localized: "Fein"), lit: !coarse, onDown: { coarse = false })
                PadKey(title: String(localized: "Grob x5"), lit: coarse, onDown: { coarse = true })
                PadKey(title: String(localized: "Jog"), symbol: "arrow.triangle.2.circlepath", lit: jog, onDown: { jog.toggle() })
                if chimp {
                    PadKey(title: String(localized: "Pan/Tilt"), symbol: "scope", lit: padArmed, onDown: { padArmed.toggle() })
                }
            }
            .frame(maxWidth: chimp ? 480 : 320).frame(height: compact ? 40 : Metric.touch)
            GeometryReader { g in
                let wide = g.size.width > g.size.height
                let columns = wide ? (titles.count + 1) / 2 : 2
                let rows = (titles.count + columns - 1) / columns
                HStack(spacing: 20) {
                    VStack(spacing: 20) {
                        ForEach(0..<rows, id: \.self) { r in
                            HStack(spacing: 20) {
                                ForEach(r * columns..<min((r + 1) * columns, titles.count), id: \.self) { i in knob(i, titles: titles, chimp: chimp) }
                            }
                        }
                    }
                    // Pan/Tilt als XY-Flaeche, nur wenn freigegeben (absoluter Wert, wirkt sofort).
                    if chimp, wide {
                        XYPad(armed: padArmed) { model.panTilt($0, $1) }.frame(maxWidth: g.size.width * 0.3)
                    }
                    if jog { jogPanel(titles: titles, chimp: chimp).frame(maxWidth: wide ? g.size.width * 0.34 : g.size.width * 0.45) }
                }
            }
        }
    }

    /// Jog-Rad mit Wahl des Encoders, den es dreht.
    private func jogPanel(titles: [String], chimp: Bool) -> some View {
        let i = min(jogTarget, titles.count - 1)
        return VStack(spacing: 8) {
            Picker("Jog dreht", selection: $jogTarget) {
                ForEach(titles.indices, id: \.self) { Text(verbatim: titles[$0]).tag($0) }
            }
            .pickerStyle(.menu)
            JogWheel(tint: theme.palette.groups[i % theme.palette.groups.count]) {
                model.turnEncoder(chimp: i + 1, attribute: titles[i], steps: $0 * (coarse ? 5 : 1))
            }
        }
    }

    private func knob(_ i: Int, titles: [String], chimp: Bool) -> some View {
        let t1 = model.consoleNames["programmer/encoder/\(i + 1)/text1"], t2 = model.consoleNames["programmer/encoder/\(i + 1)/text2"]
        return Knob(title: chimp ? (t1 ?? titles[i]) : titles[i], subtitle: chimp ? t2 : nil,
                    tint: theme.palette.groups[i % theme.palette.groups.count],
                    onStep: { model.turnEncoder(chimp: i + 1, attribute: titles[i], steps: $0 * (coarse ? 5 : 1)) },
                    onTap: chimp ? { model.pressEncoder(i + 1) } : nil,
                    ticks: model.encoderTicks[i + 1] ?? 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Chimp auf einen Blick: Kommandozeile, Programmer-Zustand, alle zehn Fader mit Namen und Pegel,
/// Master, Executoren, Encoder-Texte. Alles, was das Pult ueber OSC meldet, steht hier.
struct OverviewScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @Environment(\.padCompact) private var compact

    var body: some View {
        VStack(spacing: Metric.gap) {
            status
            HStack(spacing: Metric.gap) {
                faders
                masters.frame(width: 4 * 44 + 3 * 4)
            }
            executors.frame(height: compact ? 40 : 56)
            encoders
        }
    }

    private var status: some View {
        HStack(spacing: Metric.gap) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: model.consoleLine.isEmpty ? "-" : model.consoleLine)
                    .font(.system(.callout, design: .monospaced, weight: .semibold)).lineLimit(1)
                    .foregroundStyle(model.consoleLineError ? Theme.error : theme.palette.legend)
                Text(verbatim: pageText).font(.pad(.caption2)).foregroundStyle(theme.palette.legend.opacity(0.7)).lineLimit(1)
            }
            .padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Metric.touch)
            .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: Metric.radius))
            ForEach(["blind", "highlight", "fan", "clear"], id: \.self) { k in
                let on = model.lit.contains("programmer/\(k)")
                Text(verbatim: ChimpKey.info[k]?.title ?? k).font(.pad(.caption)).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(on ? Color.black.opacity(0.85) : theme.palette.legend.opacity(0.6))
                    .padding(.horizontal, 8).frame(minWidth: 56, minHeight: 32)
                    .background(on ? theme.palette.accent : theme.palette.key, in: Capsule())
            }
            PadKey(title: String(localized: "Abgleich"), symbol: "arrow.triangle.2.circlepath", labeled: !compact,
                   onDown: { model.syncConsole() })
                .frame(width: 72, height: Metric.touch)
        }
    }

    private var pageText: String {
        let page = String(localized: "Fader-Seite \(model.page)")
        let name = model.currentPageName.map { ": \($0)" } ?? ""
        let exec = model.executorPageName.map { "  |  " + String(localized: "Executor-Seite: \($0)") } ?? ""
        return page + name + exec
    }

    private var faders: some View {
        HStack(spacing: Metric.gap) {
            ForEach(1...10, id: \.self) { n in
                let color = theme.palette.groups[((n - 1) / 5) % theme.palette.groups.count]
                VStack(spacing: 4) {
                    TapeLabel(id: "f:\(n)", fallback: "\(n)", tint: color)
                    LevelMeter(id: "f:\(n)", tint: color)
                    PadKey(title: "Flash", tint: color, lit: model.lit.contains("k:\(n)"),
                           onDown: { model.flash(number: n, down: true) }, onUp: { model.flash(number: n, down: false) })
                        .frame(height: compact ? 32 : 44)
                }
            }
        }
    }

    private var masters: some View {
        HStack(spacing: 4) {
            ForEach(1...4, id: \.self) { i in
                VStack(spacing: 4) {
                    TapeLabel(id: "m:\(i)", fallback: "M\(i)", tint: theme.palette.legend)
                    LevelMeter(id: "m:\(i)", tint: theme.palette.accent)
                    PadKey(title: "Flash", tint: theme.palette.accent,
                           onDown: { model.press("master/\(i)/flash", down: true) }, onUp: { model.press("master/\(i)/flash", down: false) })
                        .frame(height: compact ? 32 : 44)
                }
            }
        }
    }

    private var executors: some View {
        HStack(spacing: 4) {
            PadKey(title: "", symbol: "chevron.left", onDown: { model.tap("executor/page/previous") }).frame(width: 40)
            ForEach(1...10, id: \.self) { n in
                PadKey(title: model.displayName("e:\(n)") ?? "E\(n)", tint: theme.palette.groups[2 % theme.palette.groups.count],
                       onDown: { model.press("executor/\(n)/flash", down: true) }, onUp: { model.press("executor/\(n)/flash", down: false) })
            }
            PadKey(title: "", symbol: "chevron.right", onDown: { model.tap("executor/page/next") }).frame(width: 40)
        }
    }

    private var encoders: some View {
        HStack(spacing: Metric.gap) {
            ForEach(1...4, id: \.self) { i in
                VStack(spacing: 0) {
                    Text(verbatim: model.consoleNames["programmer/encoder/\(i)/text1"] ?? "Encoder \(i)")
                        .font(.pad(.caption)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(verbatim: model.consoleNames["programmer/encoder/\(i)/text2"] ?? "-")
                        .font(.system(.caption2, design: .monospaced)).lineLimit(1)
                        .foregroundStyle(theme.palette.groups[(i - 1) % theme.palette.groups.count])
                }
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: Metric.radius))
            }
        }
    }
}
