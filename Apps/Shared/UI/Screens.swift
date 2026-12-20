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
            // Der Chimp hat keinen Grand Master. Seine vier Special Faders (s1 bis s4) stehen in der Fader-Ansicht.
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
        HStack(spacing: Metric.gap * 2) {
            VStack(spacing: Metric.gap * 2) {
                row(first: model.choice == .chimp ? 1 : 201)
                row(first: model.choice == .chimp ? 16 : 301)
            }
            // Chimp: die vier Special Faders ganz rechts am Pult (Tasten s1 bis s4), OSC-Pfade master/1 bis 4.
            if model.choice == .chimp { specials.frame(width: 4 * 52 + 3 * 4) }
        }
    }

    private var specials: some View {
        HStack(spacing: 4) {
            ForEach(1...4, id: \.self) { i in
                VStack(spacing: 6) {
                    TapeLabel(id: "m:\(i)", fallback: "S\(i)", tint: theme.palette.legend)
                    LevelFader(id: "m:\(i)", tint: theme.palette.accent)
                }
            }
        }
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

/// Fader und Drehgeber zusammen (grandMA3): oben sechs Jog-Raeder, darunter eine Faderreihe.
struct FaderKnobScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    private let titles = ["Dimmer", "Pan", "Tilt", "Zoom", "Iris", "Focus"]

    var body: some View {
        if model.choice == .chimp { chimp } else { ma3 }
    }

    /// Chimp: die vier Encoder (Texte vom Pult) mit Fein/Grob, darunter die Playback-Fader der Seite und die Special Faders.
    private var chimp: some View {
        VStack(spacing: Metric.gap * 2) {
            HStack(spacing: Metric.gap) {
                PadKey(title: String(localized: "Fein"), lit: !model.coarseEncoders, onDown: { model.coarseEncoders = false })
                PadKey(title: String(localized: "Grob"), lit: model.coarseEncoders, onDown: { model.coarseEncoders = true })
            }
            .frame(maxWidth: 320).frame(height: Metric.touch)
            HStack(spacing: 12) {
                ForEach(0..<4, id: \.self) { i in
                    JogWheel(tint: theme.palette.groups[i % theme.palette.groups.count],
                             title: model.consoleNames["programmer/encoder/\(i + 1)/text1"] ?? "Encoder \(i + 1)",
                             subtitle: model.consoleNames["programmer/encoder/\(i + 1)/text2"], onTap: { model.pressEncoder(i + 1) },
                             onStep: { model.turnEncoder(chimp: i + 1, attribute: "", steps: $0) })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: Metric.gap * 2) {
                BankedRow(count: 30, trailing: 0, minWidth: 46) { i in
                    VStack(spacing: 6) {
                        TapeLabel(id: "f:\(1 + i)", fallback: "\(1 + i)", tint: groupColor(i, theme))
                        LevelFader(id: "f:\(1 + i)", tint: groupColor(i, theme))
                    }
                }
                HStack(spacing: 4) {
                    ForEach(1...4, id: \.self) { i in
                        VStack(spacing: 6) {
                            TapeLabel(id: "m:\(i)", fallback: "S\(i)", tint: theme.palette.legend)
                            LevelFader(id: "m:\(i)", tint: theme.palette.accent)
                        }
                    }
                }
                .frame(width: 4 * 52 + 3 * 4)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var ma3: some View {
        VStack(spacing: Metric.gap * 2) {
            HStack(spacing: 12) {
                ForEach(titles.indices, id: \.self) { i in
                    JogWheel(tint: theme.palette.groups[i % theme.palette.groups.count], title: titles[i], subtitle: nil, onTap: nil,
                             onStep: { model.turnEncoder(chimp: i + 1, attribute: titles[i], steps: $0) })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                // Grand Master: Wert wird wie am Master-Fader gesendet (FaderMaster Master 2.1). Ohne bekannten Stand bleibt das Rad stumm.
                JogWheel(tint: theme.palette.legend, title: String(localized: "Grand Master"),
                         subtitle: model.levels["m:1"].map { "\(Int(($0 * 100).rounded())) %" } ?? "?", onTap: nil,
                         onStep: { steps in
                             guard let v = model.levels["m:1"] else { return }
                             model.setLevel("m:1", min(max(v + Double(steps) * 0.02, 0), 1))
                         })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
            BankedRow(count: 15, trailing: 0, minWidth: 46) { i in
                VStack(spacing: 6) {
                    TapeLabel(id: "f:\(201 + i)", fallback: "\(201 + i)", tint: groupColor(i, theme))
                    LevelFader(id: "f:\(201 + i)", tint: groupColor(i, theme))
                }
            }
            .frame(maxHeight: .infinity)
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

    // MARK: grandMA3, Reihenfolge wie die Tastenblöcke des Pults (Funktionen, Objekte, Ziffernblock)

    private static let ma3Symbols: [String: String] = [
        "Highlight": "sun.max", "Solo": "1.circle", "Preview": "eye", "Blind": "eye.slash", "Freeze": "snowflake",
        "On": "bolt", "Off": "power", "Move": "arrow.up.and.down.and.arrow.left.and.right", "Copy": "doc.on.doc", "Delete": "trash",
        "Align": "align.horizontal.center", "Help": "questionmark.circle", "Select": "checkmark.circle", "Goto": "arrow.right.to.line",
        "Oops": "arrow.uturn.backward", "Fixture": "lightbulb", "Channel": "number", "Group": "rectangle.3.group",
        "Preset": "slider.horizontal.3", "Sequence": "list.number", "Cue": "play.rectangle", "Edit": "pencil", "Assign": "square.and.pencil",
        "Time": "clock", "Update": "arrow.triangle.2.circlepath", "Store": "record.circle", "Esc": "escape", "Clear": "xmark.circle",
        "Please": "return", "Full": "sun.max.fill", "At": "at", "Thru": "arrow.left.and.right", "<-": "delete.left",
    ]

    private func ma3Pad(_ title: String, _ cmd: String) -> PadKey {
        let immediate: Set<String> = ["Highlight", "Solo", "Freeze", "Preview", "Blind", "Oops"]
        let digit = cmd.first?.isNumber == true && cmd.count == 1
        let plain = digit || ["+", "-", ".", "If"].contains(cmd)
        return PadKey(title: title, symbol: plain ? nil : Self.ma3Symbols[cmd], tint: color(cmd), strong: cmd == "Please", labeled: !plain, onDown: {
            switch cmd {
            case "Please": model.please()
            case "<-": model.command.backspace()
            case "Esc": model.command.clear()
            case "Clear": if model.command.isEmpty { model.run("Clear") } else { model.command.clear() }
            default: if immediate.contains(cmd) { model.run(cmd) } else { model.command.append(cmd) }
            }
        })
    }

    @ViewBuilder private var ma3: some View {
        VStack(spacing: Metric.gap) {
            PairGrid(rows: [[("Hightl", "Highlight"), ("Solo", "Solo"), ("Prvw", "Preview"), ("Blind", "Blind")],
                            [("On", "On"), ("Off", "Off"), ("Move", "Move"), ("Copy", "Copy")],
                            [("Delete", "Delete"), ("Align", "Align"), ("Select", "Select"), ("Goto", "Goto")],
                            [("Freeze", "Freeze"), ("Help", "Help"), ("Oops", "Oops"), ("Esc", "Esc")]], key: ma3Pad)
        }
        VStack(spacing: Metric.gap) {
            PairGrid(rows: [[("Fixture", "Fixture"), ("Channel", "Channel"), ("Group", "Group")],
                            [("Preset", "Preset"), ("Sequ", "Sequence"), ("Cue", "Cue")],
                            [("Edit", "Edit"), ("Assign", "Assign"), ("Time", "Time")],
                            [("Update", "Update"), ("Store", "Store"), ("Clear", "Clear")]], key: ma3Pad)
        }
        VStack(spacing: Metric.gap) {
            PairGrid(rows: [[("7", "7"), ("8", "8"), ("9", "9"), ("+", "+")], [("4", "4"), ("5", "5"), ("6", "6"), ("Thru", "Thru")],
                            [("1", "1"), ("2", "2"), ("3", "3"), ("-", "-")], [("0", "0"), (".", "."), ("If", "If"), ("At", "At")],
                            [("Full", "Full"), ("<-", "<-"), ("Please", "Please")]], key: ma3Pad)
        }
    }

    // MARK: Chimp 300.G2, Anordnung wie am Pult

    private func chimpPad(_ title: String, _ k: String) -> PadKey {
        let number = title.first?.isNumber == true && title.count == 1 || title == "."
        let info = ChimpKey.info[k]
        let led = ChimpKey.ledID(k).map { model.lit.contains($0) } ?? false
        let isBack = k == "backspace"
        let path = k == "pause" ? "fader/1/pause" : k == "pgprev" ? "fader/page/previous" : k == "pgnext" ? "fader/page/next" : ChimpKey.path(k)
        return PadKey(title: title, symbol: number || k == "fw_slash" ? nil : info?.symbol, tint: color(k), lit: led, strong: k == "enter",
                      labeled: !(number || k == "fw_slash"),
                      onDown: { if isBack { model.holdBackspace(true) } else { model.press(path, down: true) } },
                      onUp: { if isBack { model.holdBackspace(false) } else { model.press(path, down: false) } })
    }

    /// Anordnung wie das Tastenfeld des Pults: links drei Bloecke (Objekte, Speichern/Bearbeiten, Ablauf), rechts Clear und der Ziffernblock.
    /// Alle Tasten gleich gross, enge Abstaende, Gruppen durch etwas mehr Luft getrennt.
    @ViewBuilder private var chimp: some View {
        VStack(spacing: Metric.gap * 2.5) {
            KeyBlock(rows: [[("Fixt.", "fixture", 1), ("Group", "group", 1), ("Preset", "preset", 1), ("Effect", "effect", 1), ("Cue", "cue", 1)]], key: chimpPad).frame(maxHeight: 96)
            KeyBlock(rows: [[("Rec", "record", 1), ("Edit", "edit", 1), ("Delete", "delete", 1), ("Copy", "copy", 1), ("Move", "move", 1)],
                            [("Name", "name", 1), ("Select", "select", 1), ("Link", "link", 1), ("Load", "load", 1), ("Open", "open", 1)]], key: chimpPad)
            KeyBlock(rows: [[("Goto", "goto", 1), ("Time", "time", 1), ("Cue L.", "cuelist", 1), ("Set", "set", 1), ("Shift", "shift", 1)],
                            [("Off", "off", 1), ("Skip", "skip", 1), ("Pause", "pause", 1), ("Pg -", "pgprev", 1), ("Pg +", "pgnext", 1)]], key: chimpPad)
            // Zusaetzlich zum Pult: Auswahlwerkzeuge.
            KeyBlock(rows: [[("All/None", "all_none", 1), ("Next", "next", 1), ("Prev", "previous", 1), ("Invert", "invert", 1), ("Even/Odd", "even_odd", 1), ("Random", "random", 1)]]) { t, k in
                PadKey(title: t, symbol: ChimpKey.info[k]?.symbol, tint: theme.palette.groups[1], labeled: true, onDown: { model.selectTool(k) })
            }
            .frame(maxHeight: 64)
        }
        VStack(spacing: Metric.gap * 2.5) {
            KeyBlock(rows: [[("Hlt", "highlight", 1), ("Fan", "fan", 1), ("Clear", "clear", 2)]], key: chimpPad).frame(maxHeight: 96)
            KeyBlock(rows: [[("Back", "backspace", 1), ("/", "fw_slash", 1), ("-", "minus", 1), ("+", "plus", 1)],
                            [("7", "7", 1), ("8", "8", 1), ("9", "9", 1), ("Thru", "thru", 1)],
                            [("4", "4", 1), ("5", "5", 1), ("6", "6", 1), ("Full", "full", 1)],
                            [("1", "1", 1), ("2", "2", 1), ("3", "3", 1), ("At", "at", 1)],
                            [("0", "0", 1), (".", "dot", 1), ("Enter", "enter", 2)]], key: chimpPad)
        }
        .frame(maxWidth: 420)
    }
}

/// Tastenblock: Reihen aus (Beschriftung, Name, Breite). Alle Tasten einer Reihe teilen die Breite nach Gewicht.
private struct KeyBlock: View {
    let rows: [[(String, String, Int)]]
    let key: (String, String) -> PadKey
    init(rows: [[(String, String, Int)]], key: @escaping (String, String) -> PadKey) {
        self.rows = rows
        self.key = key
    }
    var body: some View {
        VStack(spacing: Metric.gap) {
            ForEach(rows.indices, id: \.self) { r in
                GeometryReader { g in
                    let total = rows[r].reduce(0) { $0 + $1.2 }
                    // Die Breite einer Taste bleibt in jeder Reihe gleich (5 Spalten als Mass), eine breite Taste nimmt den Rest.
                    let unit = (g.size.width - Metric.gap * CGFloat(total - 1)) / CGFloat(total)
                    HStack(spacing: Metric.gap) {
                        ForEach(rows[r].indices, id: \.self) { c in
                            key(rows[r][c].0, rows[r][c].1).frame(width: unit * CGFloat(rows[r][c].2) + (rows[r][c].2 > 1 ? Metric.gap * CGFloat(rows[r][c].2 - 1) : 0))
                        }
                    }
                }
            }
        }
    }
}

/// Tasten als (Beschriftung, Name)-Paare in Reihen, jede Reihe teilt die Breite.
private struct PairGrid: View {
    let rows: [[(String, String)]]
    let key: (String, String) -> PadKey
    var body: some View {
        VStack(spacing: Metric.gap) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: Metric.gap) {
                    ForEach(rows[r].indices, id: \.self) { c in key(rows[r][c].0, rows[r][c].1) }
                }
            }
        }
    }
}

/// Grosse Kacheln. MA3: Gruppen, Presets, Macros per Befehl. Chimp: virtuelle Executoren.
struct PoolScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var pool = 0
    /// Chimp: 0 Fixtures, 1 Groups, 2 Cuelists.
    @State private var chimpPool = 0
    @State private var store = false
    @State private var naming = false
    @State private var renameID: String?
    @State private var draft = ""

    private static let chimpPools: [(title: String, key: String)] = [("Fixtures", "fixture"), ("Groups", "group"), ("Presets", "preset"), ("Effects", "effect"), ("Cuelists", "cuelist")]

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
                // Chimp wie grandMA3: Pool-Reiter, Kacheln, darunter At-Leiste mit Clear, Record und Name. Antippen tippt Taste, Nummer und Enter wie am Pult.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Metric.gap) {
                        ForEach(Self.chimpPools.indices, id: \.self) { i in
                            PadKey(title: Self.chimpPools[i].title, symbol: ChimpKey.info[Self.chimpPools[i].key]?.symbol, lit: chimpPool == i,
                                   labeled: true, onDown: { chimpPool = i })
                                .frame(width: 124)
                        }
                    }
                }
                .frame(height: Metric.touch)
                tiles
                HStack(spacing: Metric.gap) {
                    ForEach([0, 25, 50, 75, 100], id: \.self) { v in
                        PadKey(title: v == 100 ? "Full" : "\(v)", onDown: { model.chimpAt(v) })
                    }
                    PadKey(title: "Clear", onDown: { model.tap("programmer/keypad/clear") })
                    PadKey(title: "Record", tint: Theme.error, lit: store, onDown: { store.toggle(); naming = false })
                    nameKey
                }
                .frame(height: 52)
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
        let id = model.choice == .chimp ? "c\(chimpPool):\(n)" : "p\(pool):\(n)"
        let name = model.displayName(id)
        let color = theme.palette.groups[(model.choice == .chimp ? chimpPool : pool) % theme.palette.groups.count]
        return PadKey(title: name.map { "\(n)  \($0)" } ?? "\(n)", tint: color,
                      onDown: { activate(n, id: id, down: true) }, onUp: { activate(n, id: id, down: false) })
    }

    private func activate(_ n: Int, id: String, down: Bool) {
        if naming {
            if down { draft = model.displayName(id) ?? ""; renameID = id; naming = false }
            return
        }
        guard model.choice == .grandma3 else {
            if down {
                model.chimpSelect(Self.chimpPools[chimpPool].key, n, prefix: store ? "record" : nil)
                store = false
            }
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

/// Grosse Drehgeber fuer die ausgewaehlten Fixtures. Daneben je nach Merkmalseite das Pan/Tilt-Feld (Position) oder das Farbfeld (Color).
struct EncoderScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @Environment(\.padCompact) private var compact

    private static let features = ["intensity", "position", "color", "gobo", "beam", "shaper", "control", "special"]

    private enum Side { case none, pan, color }

    var body: some View {
        let chimp = model.choice == .chimp
        let titles = chimp ? ["Encoder 1", "Encoder 2", "Encoder 3", "Encoder 4"] : ["Dimmer", "Pan", "Tilt", "Zoom", "Iris", "Focus"]
        // Chimp: Position -> Pan/Tilt-Feld, Color -> Farbfeld. MA3 hat keine Merkmalseiten, dort steht das Farbfeld immer daneben.
        let side: Side = chimp ? (model.activeFeature == "position" ? .pan : model.activeFeature == "color" ? .color : .none) : .color
        VStack(spacing: compact ? 6 : 12) {
            if chimp {
                HStack(spacing: Metric.gap) {
                    ForEach(Self.features, id: \.self) { f in
                        let i = ChimpKey.info[f]
                        PadKey(title: i?.title ?? f, symbol: i?.symbol, lit: model.activeFeature == f, labeled: true, onDown: { model.feature(f) })
                    }
                    Color.clear.frame(width: 12)
                    PadKey(title: String(localized: "Fein"), lit: !model.coarseEncoders, onDown: { model.coarseEncoders = false })
                    PadKey(title: String(localized: "Grob"), lit: model.coarseEncoders, onDown: { model.coarseEncoders = true })
                }
                .frame(height: compact ? 40 : 52)
                // Der Chimp meldet die Merkmalseite nicht per OSC. Gezeigt wird, was hier zuletzt gewaehlt wurde.
                Text(model.activeFeature.map { String(localized: "Merkmalseite: \(ChimpKey.info[$0]?.title ?? $0) (zuletzt hier gewählt)") }
                     ?? String(localized: "Merkmalseite unbekannt, am Pult umgeschaltet. Die Encoder-Texte darunter zeigen, was gerade wirkt."))
                    .font(.pad(.caption2)).foregroundStyle(theme.palette.legend.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.8)
            } else {
                HStack(spacing: Metric.gap) {
                    PadKey(title: String(localized: "Fein"), lit: !model.coarseEncoders, onDown: { model.coarseEncoders = false })
                    PadKey(title: String(localized: "Grob"), lit: model.coarseEncoders, onDown: { model.coarseEncoders = true })
                }
                .frame(maxWidth: 320).frame(height: compact ? 40 : Metric.touch)
            }
            GeometryReader { g in
                let wide = g.size.width > g.size.height
                // Position beim Chimp: Pan/Tilt-Feld daneben, die vier Encoder in zwei Reihen zu je zwei.
                let columns = wide ? (chimp ? (side != .none ? 2 : titles.count) : (titles.count + 1) / 2) : 2
                let rows = (titles.count + columns - 1) / columns
                let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 12))
                layout {
                    VStack(spacing: 12) {
                        ForEach(0..<rows, id: \.self) { r in
                            HStack(spacing: 12) {
                                ForEach(r * columns..<min((r + 1) * columns, titles.count), id: \.self) { i in knob(i, titles: titles, chimp: chimp) }
                            }
                        }
                    }
                    switch side {
                    case .pan: XYPad { model.panTilt($0, $1) }.frame(width: wide ? g.size.width * 0.32 : nil, height: wide ? nil : g.size.height * 0.34)
                    case .color: ColorField { model.pickColor($0) }.frame(width: wide ? g.size.width * 0.34 : nil, height: wide ? nil : g.size.height * 0.34)
                    case .none: EmptyView()
                    }
                }
            }
        }
        .padding(compact ? 4 : 8)
    }

    /// Encoder als Jog-Rad: im Kreis ziehen dreht, je 12 Grad eine Raste. Antippen = Encoder-Taste (Chimp).
    private func knob(_ i: Int, titles: [String], chimp: Bool) -> some View {
        let t1 = model.consoleNames["programmer/encoder/\(i + 1)/text1"], t2 = model.consoleNames["programmer/encoder/\(i + 1)/text2"]
        return JogWheel(tint: theme.palette.groups[i % theme.palette.groups.count],
                        title: chimp ? (t1 ?? titles[i]) : titles[i], subtitle: chimp ? t2 : nil,
                        onTap: chimp ? { model.pressEncoder(i + 1) } : nil,
                        onStep: { model.turnEncoder(chimp: i + 1, attribute: titles[i], steps: $0) })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

