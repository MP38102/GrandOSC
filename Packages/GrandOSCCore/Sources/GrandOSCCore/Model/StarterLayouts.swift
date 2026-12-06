import Foundation

extension ConsoleLayout {
    /// Startlayout je Pult. Belegungen sind Beispiele und muessen am Pult angepasst werden.
    public static func starter(adapterID: String, compact: Bool) -> ConsoleLayout {
        let cols = compact ? 4 : 12
        let rows = compact ? 8 : 6
        var layout = ConsoleLayout(adapterID: adapterID, columns: cols, rows: rows, pages: [LayoutPage(name: "Playback")])
        let page = layout.pages[0].id

        func add(_ kind: WidgetKind, _ title: String, _ target: WidgetTarget, _ r: GridRect, status: Bool = false) {
            guard layout.canPlace(r, onPage: page), let pi = layout.pageIndex(page) else { return }
            layout.pages[pi].widgets.append(PanelWidget(kind: kind, title: title, rect: r, target: target, showsStatus: status))
        }

        let faderCount = compact ? 2 : 8
        for i in 0..<faderCount {
            let n = i + 1
            let t: WidgetTarget
            switch adapterID {
            case "grandma3": t = .fader(page: 1, number: 200 + n)
            case "eos": t = .fader(page: 1, number: n)
            default: t = .namedFader("fader/\(n)")
            }
            add(.fader, "Fader \(n)", t, GridRect(col: i, row: 0, cols: 1, rows: compact ? 5 : 6))
        }

        func key(_ n: Int) -> WidgetTarget {
            switch adapterID {
            case "grandma3": .key(page: 1, number: 100 + n)
            case "eos": .namedKey(n == 1 ? "go_0" : "stop_back_0")
            default: .namedKey(n == 1 ? "fader/1/go" : "fader/1/flash")
            }
        }
        let bx = compact ? 2 : faderCount
        add(.button, "Taste 1", key(1), GridRect(col: bx, row: 0, cols: 2, rows: 2))
        add(.button, "Taste 2", key(2), GridRect(col: bx, row: 2, cols: 2, rows: 2))
        let tgl: WidgetTarget = switch adapterID {
        case "grandma3": .key(page: 1, number: 105)
        case "eos": .namedKey("blind")
        default: .namedKey("programmer/blind/btn")
        }
        add(.toggle, "Blind", tgl, GridRect(col: bx, row: 4, cols: 2, rows: 1))
        let enc: WidgetTarget = switch adapterID {
        case "chimp": .encoderTurn(index: 1)
        case "grandma3": .fader(page: 1, number: 205)
        case "eos": .fader(page: 1, number: 5)
        default: .none
        }
        if compact {
            add(.encoder, "Encoder 1", enc, GridRect(col: 2, row: 5, cols: 2, rows: 2))
            add(.label, "Status", .none, GridRect(col: 0, row: 7, cols: 4, rows: 1), status: true)
        } else {
            let enc2: WidgetTarget = switch adapterID {
            case "chimp": .encoderTurn(index: 2)
            case "grandma3": .fader(page: 1, number: 206)
            case "eos": .fader(page: 1, number: 6)
            default: .none
            }
            add(.encoder, "Encoder 1", enc, GridRect(col: bx + 2, row: 0, cols: 2, rows: 2))
            add(.encoder, "Encoder 2", enc2, GridRect(col: bx + 2, row: 2, cols: 2, rows: 2))
            add(.label, "Status", .none, GridRect(col: bx + 2, row: 4, cols: 2, rows: 1), status: true)
        }
        return layout
    }
}
