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
        if !compact && adapterID == "chimp" {
            b.chimpDesk()
            return ConsoleLayout(adapterID: adapterID, columns: 132, rows: 96, pages: b.pages)
        }
        if !compact && adapterID == "eos" {
            b.eosDesk()
            return ConsoleLayout(adapterID: adapterID, columns: 132, rows: 88, pages: b.pages)
        }
        if !compact {
            b.ma3Console()
            return ConsoleLayout(adapterID: adapterID, columns: 132, rows: 88, pages: b.pages)
        }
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

    // MARK: grandMA3 (Regular): zwei Panels Executors und Programmer, Raster 132 x 88

    /// Anordnung nach dem Prinzip eines MA3-Pults: 15 Executor-Spalten in drei 5er-Gruppen, Programmer mit
    /// 5 Encodern, Tastenclustern und Level-Wheel. Titel mit "~" davor: kompakt (ohne Display).
    /// Alle Tasten sind Beispiele der Anordnung, nur Elemente mit Ziel sind belegt.
    // Ziele je Pult fuer die gemeinsame Gesamtoberflaeche. Nur belegt, was der Adapter kennt.
    func execFader(_ k: Int) -> WidgetTarget {
        switch adapterID {
        case "grandma3": .fader(page: 1, number: 200 + k)
        case "eos": .fader(page: 1, number: k)
        default: .namedFader("fader/\(k)")
        }
    }

    /// Zeile 0 und 1: obere Tasten ueber dem Fader (Flash, Go), Zeile 2 und 3: Tasten darunter.
    func execKey(_ row: Int, _ k: Int) -> WidgetTarget {
        switch adapterID {
        case "grandma3": .key(page: 1, number: (row + 1) * 100 + k)
        case "chimp": row == 0 ? .namedKey("fader/\(k)/flash") : (row == 1 ? .namedKey("fader/\(k)/go") : .none)
        default: .none
        }
    }

    /// MA3 nimmt per OSC keine einzelnen Tasten fuer die Kommandozeile an, nur `/cmd` mit ganzem Text.
    /// Ziffern und Schluesselwoerter wandern deshalb in eine lokale Kommandozeile, "Please" sendet sie.
    /// Direktbefehle (Go, Blind, Highlight ...) gehen sofort.
    private func ma3Key(_ title: String, _ cmd: String?) -> WidgetTarget {
        let immediate: Set<String> = ["Highlight", "Solo", "Freeze", "Preview", "Blind", "Prev", "Next", "Pause", "GoBack", "Go+", "Oops"]
        switch title {
        case "Please": return .cmdEnter
        case "Clear": return .cmdClear("Clear")
        case "Esc": return .cmdClear("")
        case "Thru", "If", "At", "Full", "+", "-", ".": return .cmdToken(title)
        default: break
        }
        if title.count == 1, title.first!.isNumber { return .cmdToken(title) }
        guard let cmd else { return .none }
        return immediate.contains(cmd) ? .command(cmd) : .cmdToken(cmd)
    }

    func keyTarget(_ title: String, _ ma3: String?) -> WidgetTarget {
        switch adapterID {
        case "grandma3": return ma3Key(title, ma3)
        case "chimp":
            let pad: [String: String] = ["Move": "move", "Copy": "copy", "Delete": "delete", "Goto": "goto", "Select": "select",
                "Fixture": "fixture", "Group": "group", "Preset": "preset", "Sequ": "cuelist", "Cue": "cue", "Edit": "edit",
                "Time": "time", "Store": "record", "At": "at", "Set": "set", "Shift": "shift", "Thru": "thru", "+": "plus",
                "-": "minus", "Full": "full", "Off": "off", ".": "dot", "/*": "fw_slash"]
            if let n = pad[title] ?? (title.count == 1 && title.first!.isNumber ? title : nil) { return .namedKey("programmer/keypad/\(n)") }
            switch title {
            case "Blind": return .namedKey("programmer/blind/btn")
            case "Highlight", "Hightl": return .namedKey("programmer/highlight/btn")
            case "Clear": return .namedKey("programmer/clear/btn")
            case "Next": return .namedKey("programmer/select/next")
            case "Prev": return .namedKey("programmer/select/previous")
            case "Page+": return .namedKey("fader/page/next")
            case "Page-": return .namedKey("fader/page/previous")
            default: return .none
            }
        case "eos":
            let n: [String: String] = ["Blind": "blind", "Clear": "clear_cmd", "Store": "record", "Update": "update",
                                       "Delete": "delete", "Copy": "copy_to", "At": "at", "Esc": "clear_cmd"]
            return n[title].map { WidgetTarget.namedKey($0) } ?? .none
        default: return .none
        }
    }

    private mutating func keyRow(_ items: [(String, WidgetTarget)], x: Int, y: Int, step: Int = 8, w: Int = 8, h: Int = 6) {
        for (i, it) in items.enumerated() { add(.button, it.0, it.1, x + i * step, y, w, h) }
    }

    /// Infinity Chimp 300.G2, Draufsicht. Kein Info-Display: Status zeigt die Leiste oben in der App.
    /// Links 10 Executor-Spalten (Go, Fader, Flash), in der Mitte vier grosse Encoder, Funktionsblock 3 x 5 und
    /// Ziffernblock 4 x 5, darunter eine durchgehende Tastenreihe. Rechts Blind/Hlt/Fan, Off/Clear/Home und vier Master.
    /// Pfade laut docs/PROTOCOLS.md. Pause ist eine eigene Taste (Executor 1), die Merkmal-/Auswahltasten sind hier nicht abgebildet.
    mutating func chimpDesk() {
        newPage("Pult", cols: 132, rows: 66)
        add(.label, "Chimp 300.G2", .none, 1, 0, 24, 2)
        add(.label, "Power", .none, 107, 0, 23, 2)
        let k = { (n: String) in WidgetTarget.namedKey("programmer/keypad/\(n)") }
        // Links: Go-Reihe, lange Fader mit Skala, Flash-Reihe
        for i in 0..<10 {
            let n = i + 1, x = 1 + i * 5
            add(.button, "Go", .namedKey("fader/\(n)/go"), x, 3, 5, 7)
            add(.fader, "~\(n)" + (i == 0 ? "*" : ""), .namedFader("fader/\(n)"), x, 11, 5, 47)
            add(.button, "\(n)", .namedKey("fader/\(n)/flash"), x, 59, 5, 7)
        }
        // Mitte: vier grosse Encoder ohne Textfeld, Funktionsblock 3 x 5, Ziffernblock 4 x 5
        for i in 0..<4 { add(.encoder, "~Enc \(i + 1)", .encoderTurn(index: i + 1), 54 + i * 12, 3, 12, 14) }
        let fn: [[(String, String)]] = [[("Rec", "record"), ("Edit", "edit"), ("Delete", "delete")],
            [("Copy", "copy"), ("Move", "move"), ("Name", "name")], [("Fixt.", "fixture"), ("Group", "group"), ("Preset", "preset")],
            [("Cue", "cue"), ("Cue L.", "cuelist"), ("Effect", "effect")], [("Link", "link"), ("Load", "load"), ("Open", "open")]]
        for (r, line) in fn.enumerated() { keyRow(line.map { ($0.0, k($0.1)) }, x: 54, y: 18 + r * 8, step: 7, w: 7, h: 8) }
        let num: [[(String, String)]] = [[("7", "7"), ("8", "8"), ("9", "9"), ("Thru", "thru")], [("4", "4"), ("5", "5"), ("6", "6"), ("+", "plus")],
            [("1", "1"), ("2", "2"), ("3", "3"), ("-", "minus")], [("0", "0"), (".", "dot"), ("At", "at"), ("Enter", "enter")],
            [("Full", "full"), ("Back", "backspace"), ("/", "fw_slash"), ("Skip", "skip")]]
        for (r, line) in num.enumerated() { keyRow(line.map { ($0.0, k($0.1)) }, x: 76, y: 18 + r * 8, step: 7, w: 7, h: 8) }
        // Rechts: Tastenblock 3 x 2 und vier Master mit Skala auf gleicher Hoehe wie die Playback-Fader
        keyRow([("Blind", .namedKey("programmer/blind/btn")), ("Hlt", .namedKey("programmer/highlight/btn")), ("Fan", .namedKey("programmer/fan/btn"))],
               x: 107, y: 3, step: 7, w: 7, h: 7)
        keyRow([("Off", k("off")), ("Clear", .namedKey("programmer/clear/btn")), ("Home", k("home"))], x: 107, y: 10, step: 7, w: 7, h: 7)
        for i in 0..<4 {
            add(.fader, "~M\(i + 1)" + (i == 0 ? "*" : ""), .namedFader("master/\(i + 1)"), 107 + i * 6, 18, 5, 40)
            add(.button, "\(i + 11)", .namedKey("master/\(i + 1)/flash"), 107 + i * 6, 59, 5, 7)
        }
        // Durchgehende untere Reihe unter dem Mittelblock, Pause gehoert zu Executor 1
        keyRow([("Shift", k("shift")), ("Set", k("set")), ("Goto", k("goto")), ("Time", k("time")), ("Select", k("select")),
                ("Pg -", .namedKey("fader/page/previous")), ("Pg +", .namedKey("fader/page/next")), ("Pause", .namedKey("fader/1/pause"))],
               x: 54, y: 59, step: 6, w: 6, h: 7)
    }

    /// ETC Eos: Tastennamen nach der OSC-Doku, nicht am Pult geprueft. Encoder hat Eos nicht per OSC, deshalb nicht gezeigt.
    mutating func eosDesk() {
        newPage("Executors", cols: 132, rows: 88)
        for i in 0..<10 {
            let k = i + 1
            let x = 4 + i * 11 + (i / 5) * 6
            add(.fader, "\(k)" + (i % 5 == 2 ? "*" : ""), .fader(page: 1, number: k), x, 8, 9, 76)
        }
        add(.button, "Go", .namedKey("go_0"), 121, 8, 10, 14)
        add(.button, "Stop/Back", .namedKey("stop_back_0"), 121, 24, 10, 14)

        newPage("Programmer", cols: 132, rows: 88)
        let k = { (n: String) in WidgetTarget.namedKey(n) }
        let r1: [(String, String)] = [("Live", "live"), ("Blind", "blind"), ("Record", "record"), ("Update", "update"), ("Delete", "delete"),
                                      ("Label", "label"), ("Copy To", "copy_to"), ("Recall", "recall_from"), ("Group", "group"), ("Cue", "cue"), ("Macro", "macro"), ("Sub", "sub")]
        let r2: [(String, String)] = [("Select", "select"), ("Next", "next"), ("Last", "last"), ("Thru", "thru"), ("+", "plus"), ("-", "minus"),
                                      ("Full", "full"), ("Level", "level"), ("Out", "out"), ("Home", "home"), ("At", "at"), ("Enter", "enter")]
        keyRow(r1.map { ($0.0, k($0.1)) }, x: 4, y: 8)
        keyRow(r2.map { ($0.0, k($0.1)) }, x: 4, y: 16)
        keyRow([("Clear", k("clear_cmd")), ("Go", k("go_0")), ("Stop/Back", k("stop_back_0"))], x: 4, y: 28, step: 14, w: 13, h: 9)
        add(.fader, "Master 1", .fader(page: 0, number: 1), 102, 4, 8, 40)
        add(.fader, "Master 2", .fader(page: 0, number: 2), 114, 4, 8, 40)
        let num: [[(String, String)]] = [[("7", "7"), ("8", "8"), ("9", "9")], [("4", "4"), ("5", "5"), ("6", "6")],
                                         [("1", "1"), ("2", "2"), ("3", "3")], [("0", "0"), (".", "point"), ("Enter", "enter")]]
        for (r, line) in num.enumerated() { keyRow(line.map { ($0.0, k($0.1)) }, x: 102, y: 50 + r * 8, step: 9, w: 8) }
    }

    /// MA3-Pult in einem Stueck wie im Zielbild: links 10 Executor-Spalten, Mitte Master, rechts Encoder und Programmer.
    /// Raster 470 x 234, eine Zelle entspricht 5 Pixeln des Zielbilds (2350 x 1170). Mittelpunkte in Bildpixeln,
    /// Groessen in 10-Pixel-Einheiten (6 = 65 Pixel breite Taste).
    mutating func ma3Console() {
        newPage("Pult", cols: 470, rows: 234)
        func put(_ kind: WidgetKind, _ title: String, _ target: WidgetTarget, _ cx: Double, _ cy: Double, _ w: Int, _ h: Int) {
            let cw = w * 2 + (w >= 6 ? 1 : 0), ch = h * 2 + (h >= 6 ? 1 : 0)
            let col = Int((cx / 5 - 1 - Double(cw) / 2).rounded())
            let row = Int(((cy - 50) / 5 - Double(ch) / 2).rounded())
            add(kind, title, target, col, row, cw, ch)
        }
        func key(_ t: String, _ c: String?, _ cx: Double, _ cy: Double, _ w: Int = 6, _ h: Int = 6) {
            put(.button, t, keyTarget(t, c), cx, cy, w, h)
        }
        func knob(_ n: String, _ cx: Double, _ cy: Double, _ t: WidgetTarget = .none, _ d: Int = 5) {
            put(.encoder, "~Knob \(n)", t, cx, cy, d, d)
        }
        // Kommandozeile oben
        add(.label, "@cmdline", .none, 60, 2, 200, 16)
        // Executoren: 10 Spalten in zwei Fuenfergruppen
        let ex: [Double] = [97, 180, 263, 347, 431, 533, 617, 700, 784, 867]
        for (i, cx) in ex.enumerated() {
            let k = i + 1
            knob("A\(k)", cx, 263)
            put(.button, "≡", execKey(0, k), cx, 337, 6, 6)
            knob("B\(k)", cx, 444)
            put(.button, "≡", execKey(1, k), cx, 518, 6, 6)
            put(.fader, "~\(k)" + (k == 5 ? "*" : ""), execFader(k), cx, 776, 6, 29)
            put(.button, "▬", execKey(2, k), cx, 1037, 6, 6)
            put(.button, "▬", execKey(3, k), cx, 1137, 6, 6)
        }
        // Mitte links
        key("Prev", "Prev", 1007, 210, 7); key("Next", "Next", 1088, 210, 7)
        key("Set", nil, 1007, 277, 7); key("Up", nil, 1088, 277, 7)
        key("SelFix", nil, 1007, 343, 7); key("Down", nil, 1088, 343, 7)
        knob("L1", 1017, 444, .none, 4); knob("L2", 1078, 444, .none, 4)
        key("I", nil, 1017, 524, 5, 5); key("I", nil, 1078, 524, 5, 5)
        put(.fader, "~M1*", masterTarget(1), 1018, 757, 5, 31)
        put(.fader, "~M2", masterTarget(2), 1078, 757, 5, 31)
        key("Pause", "Pause", 1048, 1002, 15, 6); key("Go -", "GoBack", 1048, 1073, 15, 6); key("Go +", "Go+", 1048, 1144, 15, 6)
        // Encoder oben rechts
        let ec: [Double] = [1271, 1497, 1722, 1948, 2173]
        for (i, cx) in ec.enumerated() {
            put(.encoder, "~Enc \(i + 1)", encoderTarget(i + 1), cx, 262, 16, 16)
            put(.encoder, "~Knob E\(i + 1)", ma3Attribute(i + 1, step: 1), cx - 100, 368, 4, 4)
        }
        // Programmer: linke Spalte und Zweierblock
        for (i, t) in ["Hightl", "Solo", "Freeze", "Prvw", "Blind"].enumerated() {
            let cmd = ["Highlight", "Solo", "Freeze", "Preview", "Blind"][i]
            key(t, cmd, 1233, [478.0, 546, 612, 680, 747][i], 6, 6)
        }
        let pairs: [(String, String?)] = [("On", "On"), ("Off", "Off"), ("Move", "Move"), ("Copy", "Copy"), ("Delete", "Delete"),
                                          ("Align", "Align"), ("Stomp", nil), ("Help", "Help"), ("Select", "Select"), ("Goto", "Goto")]
        let rowY: [Double] = [478, 546, 612, 680, 747]
        for (i, k) in pairs.enumerated() { key(k.0, k.1, i % 2 == 0 ? 1346 : 1413, rowY[i / 2], 6, 6) }
        // X-Tasten und Knopfreihe
        let xc: [Double] = [1527, 1594, 1660, 1729, 1816, 1883, 1950, 2018]
        let xs = ["X1\nClone", "X2\nLink", "X3\nGrid", "X4\nLayout", "X5\nStep", "X6\nTC", "X7\nView", "X8\nDMX"]
        let xs2 = ["X9", "X10", "X11", "X12", "X13\nPhaser", "X14\nMacro", "X15\nPage", "X16\nExec"]
        for i in 0..<8 {
            knob("K\(i + 1)", xc[i], 468, .none, 4)
            key(xs[i], nil, xc[i], 546); key(xs2[i], nil, xc[i], 634)
        }
        knob("K9", 2220, 468, .none, 4)
        key("Xkeys", nil, 2106, 546); key("Menu", nil, 2220, 546); key("List", nil, 2106, 634)
        key("Pause\nFix", nil, 1527, 747); key("Go-\nTop", nil, 1594, 747); key("Go+\nTemp", nil, 1660, 747)
        key("Shift", nil, 1773, 747)
        key("Learn\nRate1", nil, 2037, 747); key("<<<\nBlack", nil, 2124, 747); key(">>>\nFlash", nil, 2210, 747)
        // unten
        key("U1", nil, 1233, 860); key("U2", nil, 1233, 928)
        key("Page+", nil, 1233, 1062); key("Page-", nil, 1233, 1129)
        key("Fixture", "Fixture", 1343, 860); key("Channel", "Channel", 1433, 860); key("Group", "Group", 1524, 860)
        key("Preset", "Preset", 1343, 950); key("Sequ", "Sequence", 1433, 950); key("Cue", "Cue", 1524, 950)
        key("Edit", "Edit", 1343, 1041); key("Assign", "Assign", 1433, 1041); key("Time", "Time", 1524, 1041)
        key("Update", "Update", 1343, 1129); key("Store", "Store", 1516, 1129)
        let num: [[String]] = [["7", "8", "9", "+"], ["4", "5", "6", "Thru"], ["1", "2", "3", "-"], ["0", ".", "If", "At"]]
        let nx: [Double] = [1637, 1706, 1772, 1839], ny: [Double] = [860, 928, 995, 1062]
        for (r, line) in num.enumerated() { for (c, t) in line.enumerated() { key(t, nil, nx[c], ny[r]) } }
        key("Shift", nil, 1637, 1129); key("/*", nil, 1706, 1129); key("Please", nil, 1839, 1129)
        key("Oops", "Oops", 1951, 860); key("Esc", nil, 1951, 1041); key("Clear", "Clear", 1951, 1129); key("Full", nil, 2057, 1129)
        put(.fader, "~Level*", adapterID == "grandma3" ? .attribute("", step: 2) : .none, 2232, 980, 8, 25)
    }

    // MARK: Playback

    mutating func playback() {
        let n = compact ? 5 : 10
        let extra = compact ? 0 : 1           // Spalte fuer Seitentasten (nur Chimp belegt)
        let rows = compact ? 11 : 14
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
            let names: (String, String) = switch adapterID {
            case "grandma3": ("Flash", "Go+")
            case "eos": ("Load", "Go")
            default: ("Flash", "Go")
            }
            add(.button, names.0, top, i, 0, 1, 1)
            add(.button, names.1, second, i, 1, 1, 1)
            add(.fader, "\(k)", fader, i, 2, 1, rows - 2)
        }
        if !compact {
            let ch = adapterID == "chimp"
            add(.button, "Page -", ch ? .namedKey("fader/page/previous") : .none, n, 0, 1, 2)
            add(.button, "Page +", ch ? .namedKey("fader/page/next") : .none, n, 2, 1, 2)
            add(.button, "Template", ch ? .namedKey("fader/page/template") : .none, n, 4, 1, 2)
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
        newPage("Programmer", cols: cols, rows: 7)
        let encW = 2
        for i in 0..<encCount {
            add(.encoder, "Encoder \(i + 1)", encoderTarget(i + 1), i * encW, 0, encW, 5)
        }
        let keys = programmerKeys()
        let keyW = max(1, (encCount * encW) / keys.count)
        for (i, k) in keys.enumerated() { add(.button, k.0, k.1, i * keyW, 5, keyW, 1) }
        // Mastergruppe rechts
        let masters = isMA ? 3 : 4
        for i in 0..<masters {
            add(.fader, "Master \(i + 1)", masterTarget(i + 1), encCount * encW + i, 0, 1, 7)
        }
        add(.label, "Status", .none, 0, 6, encCount * encW, 1, status: true)
    }

    private func encoderTarget(_ i: Int) -> WidgetTarget {
        switch adapterID {
        case "chimp": .encoderTurn(index: i)
        case "grandma3": ma3Attribute(i, step: 5)
        default: .none
        }
    }

    /// MA3: Encoder wirken ueber Befehl auf die gewaehlten Geraete (relativ, in Prozent).
    private func ma3Attribute(_ i: Int, step: Int) -> WidgetTarget {
        let names = ["Dimmer", "Pan", "Tilt", "Zoom", "Focus"]
        guard adapterID == "grandma3", i >= 1, i <= names.count else { return .none }
        return .attribute(names[i - 1], step: step)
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
        let w = 2, h = 1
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
        let sel: [(String, String)] = [("All/None", "all_none"), ("Next", "next"), ("Prev", "previous"), ("Even", "even_odd"),
                                       ("Half", "first_second_half"), ("Random", "random"), ("Shuffle", "shuffle_selection"), ("Invert", "invert")]
        for (i, t) in sel.enumerated() { add(.button, t.0, .namedKey("programmer/select/\(t.1)"), i, 3, 1, 1) }
        let feat = ["intensity", "position", "color", "gobo", "beam", "shaper", "control", "special"]
        for (i, n) in feat.enumerated() { add(.button, n.capitalized, .namedKey("programmer/feature/select/\(n)"), i, 4, 1, 1) }
        numpad(col: 9, row: 2, k)
    }

    private mutating func numpad(col: Int, row: Int, _ k: (String) -> WidgetTarget) {
        let keys: [[(String, String)]] = [[("7", "7"), ("8", "8"), ("9", "9")], [("4", "4"), ("5", "5"), ("6", "6")],
                                          [("1", "1"), ("2", "2"), ("3", "3")], [("0", "0"), (".", "dot"), ("Enter", "enter")]]
        for (r, line) in keys.enumerated() {
            for (c, t) in line.enumerated() { add(.button, t.0, k(t.1), col + c, row + r, 1, 1) }
        }
    }
}
