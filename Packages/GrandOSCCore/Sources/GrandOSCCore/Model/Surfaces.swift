import Foundation

/// Feste Bedienflaechen je Pult. Die Anordnung orientiert sich an der Bedienflaeche des echten Pults
/// (Playback-Fader in Reihen, Encoder, Master, Befehlstasten). Es ist keine Nachbildung einer fremden App.
///
/// Wichtig: Nur Elemente mit Ziel (`target != .none`) sind ueber das Protokoll belegt.
/// Elemente ohne Ziel sind reine Anordnung und werden in der App gedaempft gezeigt.
/// Die konkreten Adressen und Tastennamen sind Beispiele und noch nicht an echter Hardware geprueft.
extension ConsoleLayout {
    public static func surface(adapterID: String, compact: Bool) -> ConsoleLayout {
        var b = SurfaceBuilder(adapterID: adapterID, compact: compact)
        b.playback()
        b.programmer()
        b.commands()
        return ConsoleLayout(adapterID: adapterID, columns: 12, rows: 8, pages: b.pages)
    }

    /// Anzahl der Elemente mit und ohne Protokollziel (fuer Doku und Tests). Labels zaehlen nicht.
    public var surfaceBindingCounts: (bound: Int, arrangementOnly: Int) {
        let all = pages.flatMap(\.widgets).filter { $0.kind != .label }
        let bound = all.filter { $0.target != .none }.count
        return (bound, all.count - bound)
    }
}

/// Stabile UUID aus einem Namen, damit Zustand und Fenster eine neu erzeugte Flaeche wiederfinden.
func stableUUID(_ s: String) -> UUID {
    var h1: UInt64 = 0xcbf29ce484222325, h2: UInt64 = 0x84222325cbf29ce4
    for b in s.utf8 {
        h1 = (h1 ^ UInt64(b)) &* 0x100000001b3
        h2 = (h2 &+ UInt64(b)) &* 0x9E3779B97F4A7C15
    }
    var bytes = [UInt8](repeating: 0, count: 16)
    for i in 0..<8 {
        bytes[i] = UInt8(truncatingIfNeeded: h1 >> (8 * UInt64(i)))
        bytes[8 + i] = UInt8(truncatingIfNeeded: h2 >> (8 * UInt64(i)))
    }
    return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                       bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
}

private struct SurfaceBuilder {
    let adapterID: String
    let compact: Bool
    var pages: [LayoutPage] = []
    private var current = 0

    init(adapterID: String, compact: Bool) {
        self.adapterID = adapterID
        self.compact = compact
    }

    private mutating func newPage(_ name: String, cols: Int, rows: Int) {
        pages.append(LayoutPage(id: stableUUID("\(adapterID).\(compact).page.\(name)"), name: name, columns: cols, rows: rows))
        current = pages.count - 1
    }

    private mutating func add(_ kind: WidgetKind, _ title: String, _ target: WidgetTarget,
                              _ col: Int, _ row: Int, _ cols: Int, _ rows: Int,
                              status: Bool = false, offCommand: String? = nil) {
        let id = stableUUID("\(adapterID).\(compact).\(pages[current].name).\(kind.rawValue).\(col).\(row).\(title)")
        var w = PanelWidget(id: id, kind: kind, title: title, rect: GridRect(col: col, row: row, cols: cols, rows: rows),
                            target: target, showsStatus: status)
        w.offCommand = offCommand
        pages[current].widgets.append(w)
    }

    // MARK: Playback

    mutating func playback() {
        let n = compact ? 5 : 10
        let extra = compact ? 0 : 1           // Spalte fuer Seitentasten (nur Chimp belegt)
        let rows = compact ? 8 : 9
        newPage("Playback", cols: n + extra, rows: rows)
        for i in 0..<n {
            let k = i + 1
            let fader: WidgetTarget
            let top: WidgetTarget
            let second: WidgetTarget
            switch adapterID {
            case "grandma3":
                fader = .fader(page: 1, number: 200 + k)
                top = .key(page: 1, number: 100 + k)
                second = .key(page: 1, number: 300 + k)
            case "eos":
                fader = .fader(page: 1, number: k)
                top = .none; second = .none
            default:
                fader = .namedFader("fader/\(k)")
                top = .namedKey("fader/\(k)/flash")
                second = .namedKey("fader/\(k)/go")
            }
            add(.button, adapterID == "chimp" ? "Flash \(k)" : "Taste \(k)", top, i, 0, 1, 1)
            add(.button, adapterID == "chimp" ? "Go \(k)" : "Taste \(k)b", second, i, 1, 1, 1)
            add(.fader, "\(k)", fader, i, 2, 1, rows - 2)
        }
        if !compact {
            let ch = adapterID == "chimp"
            add(.button, "Seite -", ch ? .namedKey("fader/page/previous") : .none, n, 0, 1, 2)
            add(.button, "Seite +", ch ? .namedKey("fader/page/next") : .none, n, 2, 1, 2)
            add(.button, "Vorlage", ch ? .namedKey("fader/page/template") : .none, n, 4, 1, 2)
            add(.label, "Status", .none, n, 6, 1, 3, status: true)
        }
    }

    // MARK: Programmer

    mutating func programmer() {
        let isMA = adapterID == "grandma3"
        let encCount = isMA ? 5 : 4
        if compact {
            newPage("Programmer", cols: 4, rows: 8)
            for i in 0..<4 {
                add(.encoder, "Enc \(i + 1)", encoderTarget(i + 1), (i % 2) * 2, (i / 2) * 2, 2, 2)
            }
            let keys = programmerKeys()
            for (i, k) in keys.prefix(4).enumerated() { add(.button, k.0, k.1, i, 4, 1, 1) }
            for i in 0..<3 {
                add(.fader, "Master \(i + 1)", masterTarget(i + 1), i, 5, 1, 3)
            }
            add(.label, "Status", .none, 3, 5, 1, 3, status: true)
            return
        }
        let cols = isMA ? 13 : 12
        newPage("Programmer", cols: cols, rows: 8)
        let encW = 2
        for i in 0..<encCount {
            add(.encoder, "Encoder \(i + 1)", encoderTarget(i + 1), i * encW, 0, encW, 4)
        }
        let keys = programmerKeys()
        let keyW = max(1, (encCount * encW) / keys.count)
        for (i, k) in keys.enumerated() { add(.button, k.0, k.1, i * keyW, 4, keyW, 2) }
        // Mastergruppe rechts
        let masters = isMA ? 3 : 4
        for i in 0..<masters {
            add(.fader, "Master \(i + 1)", masterTarget(i + 1), encCount * encW + i, 0, 1, 6)
        }
        add(.label, "Status", .none, 0, 6, encCount * encW, 2, status: true)
    }

    private func encoderTarget(_ i: Int) -> WidgetTarget {
        adapterID == "chimp" ? .encoderTurn(index: i) : .none
    }

    private func masterTarget(_ i: Int) -> WidgetTarget {
        switch adapterID {
        case "chimp": .namedFader("master/\(i)")
        case "eos": i <= 2 ? .fader(page: 0, number: i) : .none
        default: .none
        }
    }

    private func programmerKeys() -> [(String, WidgetTarget)] {
        switch adapterID {
        case "chimp":
            [("Blind", .namedKey("programmer/blind/btn")), ("Highlight", .namedKey("programmer/highlight/btn")),
             ("Fan", .namedKey("programmer/fan/btn")), ("Clear", .namedKey("programmer/clear/btn"))]
        case "eos":
            [("Blind", .namedKey("blind")), ("Live", .namedKey("live")),
             ("Clear", .namedKey("clear_cmd")), ("Highlight", .none)]
        default:
            [("Blind", .command("Blind")), ("Highlight", .command("Highlight")),
             ("Freeze", .command("Freeze")), ("Clear", .command("Clear")), ("Preview", .none)]
        }
    }

    // MARK: Befehle

    mutating func commands() {
        switch adapterID {
        case "chimp": chimpCommands()
        case "eos": gridKeys(["Go", "Stop", "Blind", "Live", "Record", "Update", "Delete", "Label", "Copy", "At", "Enter", "Clear"],
                             names: ["go_0", "stop_back_0", "blind", "live", "record", "update", "delete", "label", "copy_to", "at", "enter", "clear_cmd"],
                             asCommands: false)
        default: gridKeys(["Go+", "Go-", "Pause", "Clear", "Store", "Update", "Delete", "Copy", "Move", "Label", "Edit", "Assign"],
                          names: ["Go+", "Go-", "Pause", "ClearAll", "Store", "Update", "Delete", "Copy", "Move", "Label", "Edit", "Assign"],
                          asCommands: true)
        }
    }

    private mutating func gridKeys(_ titles: [String], names: [String], asCommands: Bool) {
        let perRow = compact ? 3 : 6
        let w = compact ? 2 : 2, h = 2
        let rowsNeeded = (titles.count + perRow - 1) / perRow
        newPage("Befehle", cols: perRow * w, rows: rowsNeeded * h)
        for (i, t) in titles.enumerated() {
            let target: WidgetTarget = asCommands ? .command(names[i]) : .namedKey(names[i])
            add(.button, t, target, (i % perRow) * w, (i / perRow) * h, w, h)
        }
    }

    private mutating func chimpCommands() {
        let k = { (n: String) in WidgetTarget.namedKey("programmer/keypad/\(n)") }
        if compact {
            newPage("Befehle", cols: 6, rows: 8)
            let top: [(String, String)] = [("Record", "record"), ("Edit", "edit"), ("Delete", "delete"), ("Copy", "copy"), ("Move", "move"), ("Name", "name"),
                                           ("Group", "group"), ("Preset", "preset"), ("Cue", "cue"), ("Effect", "effect"), ("At", "at"), ("Thru", "thru")]
            for (i, t) in top.enumerated() { add(.button, t.0, k(t.1), i % 6, i / 6, 1, 1) }
            numpad(col: 0, row: 2, k)
            let right: [(String, String)] = [("Set", "set"), ("Home", "home"), ("Shift", "shift"), ("Enter", "enter")]
            for (i, t) in right.enumerated() { add(.button, t.0, k(t.1), 3, 2 + i, 3, 1) }
            return
        }
        newPage("Befehle", cols: 12, rows: 7)
        let row0 = ["record", "edit", "delete", "copy", "move", "name", "open", "select", "link", "load", "off", "skip"]
        let row1 = ["goto", "time", "fixture", "group", "preset", "cuelist", "cue", "effect", "minus", "plus", "thru", "full"]
        for (i, n) in row0.enumerated() { add(.button, n.capitalized, k(n), i, 0, 1, 1) }
        for (i, n) in row1.enumerated() { add(.button, n.capitalized, k(n), i, 1, 1, 1) }
        let row2: [(String, String)] = [("At", "at"), ("/", "fw_slash"), ("Back", "backspace"), ("Shift", "shift"), ("Home", "home"), ("Set", "set")]
        for (i, t) in row2.enumerated() { add(.button, t.0, k(t.1), i, 2, 1, 1) }
        let sel: [(String, String)] = [("Alle", "all_none"), ("Next", "next"), ("Prev", "previous"), ("Even", "even_odd"),
                                       ("Haelfte", "first_second_half"), ("Random", "random"), ("Shuffle", "shuffle_selection"), ("Invert", "invert")]
        for (i, t) in sel.enumerated() { add(.button, t.0, .namedKey("programmer/select/\(t.1)"), i, 3, 1, 1) }
        let feat = ["intensity", "position", "color", "gobo", "beam", "shaper", "control", "special"]
        for (i, n) in feat.enumerated() { add(.button, n.capitalized, .namedKey("programmer/feature/select/\(n)"), i, 4, 1, 1) }
        numpad(col: 9, row: 2, k)
        add(.label, "Status", .none, 0, 5, 8, 2, status: true)
    }

    private mutating func numpad(col: Int, row: Int, _ k: (String) -> WidgetTarget) {
        let keys: [[(String, String)]] = [[("7", "7"), ("8", "8"), ("9", "9")], [("4", "4"), ("5", "5"), ("6", "6")],
                                          [("1", "1"), ("2", "2"), ("3", "3")], [("0", "0"), (".", "dot"), ("Enter", "enter")]]
        for (r, line) in keys.enumerated() {
            for (c, t) in line.enumerated() { add(.button, t.0, k(t.1), col + c, row + r, 1, 1) }
        }
    }
}
