import SwiftUI
import GrandOSCCore

/// Die feste Pultflaeche aus dem Kern (`ConsoleLayout.surface`): Anordnung wie am echten Chimp 300.G2 bzw. grandMA3,
/// in den Farben der App. Alles auf einmal bedienbar. Nur Elemente mit Ziel senden, die uebrigen sind gedaempfte Anordnung.
struct DeskScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme

    /// Flaeche je Pult einmal bauen.
    @MainActor private static var cache: [String: ConsoleLayout] = [:]
    @MainActor private static func layout(_ choice: AdapterChoice) -> ConsoleLayout {
        if let l = cache[choice.rawValue] { return l }
        let l = ConsoleLayout.surface(adapterID: choice.rawValue, compact: false)
        cache[choice.rawValue] = l
        return l
    }

    var body: some View {
        let layout = Self.layout(model.choice)
        let page = layout.pages[0]
        let cols = CGFloat(page.columns ?? layout.columns), rows = CGFloat(page.rows ?? layout.rows)
        GeometryReader { g in
            let fit = min(g.size.width / cols, g.size.height / rows)
            // Zu schmal (iPhone hoch): feste, lesbare Groesse und seitlich wischen statt winzig verkleinern.
            let scrolls = fit < Self.minUnit * 0.7
            // Sonst die ganze Flaeche nutzen: das Raster darf je Richtung bis 1,12-fach gestreckt (nichts langgezogen) werden, damit kein Platz verfallen bleibt.
            let ux = scrolls ? min(g.size.height / rows, Self.minUnit) : min(g.size.width / cols, g.size.height / rows * 1.12)
            let uy = scrolls ? ux : min(g.size.height / rows, ux * 1.12)
            let unit = min(ux, uy)
            let w = ux * cols, h = uy * rows
            let canvas = ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14).fill(theme.palette.panel).frame(width: w, height: h)
                ForEach(page.widgets) { widget in
                    cell(widget, unit: unit)
                        .frame(width: CGFloat(widget.rect.cols) * ux, height: CGFloat(widget.rect.rows) * uy)
                        .offset(x: CGFloat(widget.rect.col) * ux, y: CGFloat(widget.rect.row) * uy)
                }
                // Fein/Grob der Drehgeber: Grob (Standard) dreht deutlich schneller.
                PadKey(title: String(localized: model.coarseEncoders ? "Grob" : "Fein"), lit: model.coarseEncoders,
                       onDown: { model.coarseEncoders.toggle() })
                    .frame(width: 92, height: 30)
                    .offset(x: w * 0.546 - 46, y: 5)
            }
            .frame(width: w, height: h)
            if scrolls {
                ScrollView(.horizontal, showsIndicators: true) { canvas.padding(.vertical, max((g.size.height - h) / 2, 0)) }
                    .scrollIndicators(.visible)
            } else {
                canvas.position(x: g.size.width / 2, y: g.size.height / 2)
            }
        }
    }

    /// Kleinste lesbare Rastergroesse in Punkten.
    private static let minUnit: CGFloat = 6

    // MARK: Elemente

    @ViewBuilder private func cell(_ w: PanelWidget, unit: CGFloat) -> some View {
        switch w.kind {
        case .label: label(w, unit: unit)
        // Luft zwischen den Elementen: jede Zelle bekommt einen Rand, damit nichts an der Nachbarzelle klebt.
        case .button: key(w, unit: unit).padding(gap(unit))
        case .toggle: key(w, unit: unit).padding(gap(unit))
        case .fader: fader(w).padding(.horizontal, gap(unit) * 1.4).padding(.vertical, gap(unit))
        case .encoder: encoder(w, unit: unit).padding(gap(unit) * 1.5)
        }
    }

    private func gap(_ unit: CGFloat) -> CGFloat { min(max(unit * 0.55, 2), 9) }

    private func clean(_ title: String) -> String {
        var t = title
        if t.hasPrefix("~") { t.removeFirst() }
        t = t.replacingOccurrences(of: "*", with: "")
        // Sonderzeichen der alten Anordnung: kein Text
        return t
    }

    private func label(_ w: PanelWidget, unit: CGFloat) -> some View {
        Group {
            if w.title == "@cmdline" {
                HStack(spacing: 6) {
                    Text(verbatim: model.command.text.isEmpty ? String(localized: "Befehl") : model.command.text)
                        .font(.system(size: max(unit * 8, 11), weight: .semibold, design: .monospaced))
                        .foregroundStyle(model.command.text.isEmpty ? theme.palette.legend.opacity(0.4) : theme.palette.legend)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .background(theme.palette.groove, in: RoundedRectangle(cornerRadius: 6))
            } else {
                let text = w.title == "Chimp 300.G2"
                    ? ["Chimp 300.G2", model.currentPageName].compactMap { $0 }.joined(separator: "  |  ")
                    : w.title
                Text(verbatim: text.uppercased())
                    .font(.system(size: max(unit * 2.6, 8), weight: .bold, design: .rounded)).kerning(1)
                    .foregroundStyle(theme.palette.legend.opacity(0.5)).lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: w.title == "Power" ? .trailing : .leading)
            }
        }
    }

    private func keyColor(_ w: PanelWidget) -> Color {
        let t = clean(w.title)
        if t.first?.isNumber == true || ["+", "-", ".", "/", "/*", "Thru", "If"].contains(t) { return theme.palette.legend }
        if ["Delete", "Off", "Esc"].contains(t) { return Theme.error }
        return theme.palette.accent
    }

    private func key(_ w: PanelWidget, unit: CGFloat) -> some View {
        let bound = w.target != .none
        let size = max(min(CGFloat(w.rect.rows), CGFloat(w.rect.cols)) * unit * 0.36, 7)
        var title = clean(w.title)
        var symbol: String?
        if title == "≡" { symbol = "line.3.horizontal"; title = "Taste" }
        if title == "▬" { symbol = "minus"; title = "Taste" }
        // Fader-Flash-Taste: Name vom Pult oder eigener Name statt der Nummer
        if case .namedKey(let n) = w.target, n.hasSuffix("/flash"), n.hasPrefix("fader/"),
           let num = Int(n.split(separator: "/")[1]), let name = model.displayName("f:\(num)") { title = name }
        let lit: Bool = {
            if case .namedKey(let n) = w.target {
                return model.lit.contains(n.hasSuffix("/btn") ? String(n.dropLast(4)) : n)
            }
            return false
        }()
        let isEnter = title == "Enter" || title == "Please"
        return PadKey(title: title, symbol: symbol, tint: bound ? keyColor(w) : theme.palette.legend, lit: lit, strong: isEnter,
                      fontSize: size,
                      onDown: { model.deskPress(w.target, down: true) },
                      onUp: { model.deskPress(w.target, down: false) })
            .opacity(bound ? 1 : 0.4)
            .allowsHitTesting(bound)
    }

    /// Kennung des Faders in der App (`f:` Playback, `m:` Master), nil = ohne Ziel.
    private func faderID(_ w: PanelWidget) -> String? {
        switch w.target {
        case .namedFader(let s):
            let p = s.split(separator: "/")
            guard p.count == 2 else { return nil }
            return (p[0] == "master" ? "m:" : "f:") + p[1]
        case .fader(_, let n): return "f:\(n)"
        default:
            // grandMA3: der linke Master der Anordnung ist der Grand Master (Master 2.1)
            if model.choice == .grandma3, clean(w.title) == "M1" { return "m:1" }
            return nil
        }
    }

    private func fader(_ w: PanelWidget) -> some View {
        Group {
            if let id = faderID(w) {
                let n = Int(id.dropFirst(2)) ?? 1
                let index = id.hasPrefix("m:") ? 0 : (model.choice == .grandma3 ? (n - 201) : (n - 1))
                let tint = id.hasPrefix("m:") ? theme.palette.accent : theme.palette.groups[max(index / 5, 0) % theme.palette.groups.count]
                LevelFader(id: id, tint: tint)
            } else {
                RoundedRectangle(cornerRadius: Metric.radius).fill(theme.palette.groove).opacity(0.6)
            }
        }
    }

    @ViewBuilder private func encoder(_ w: PanelWidget, unit: CGFloat) -> some View {
        let color: Color = theme.palette.groups[abs(w.title.hashValue) % theme.palette.groups.count]
        switch w.target {
        case .encoderTurn(let i):
            JogWheel(tint: theme.palette.groups[(i - 1) % theme.palette.groups.count],
                     onTap: { model.pressEncoder(i) },
                     onStep: { model.turnEncoder(chimp: i, attribute: "", steps: $0) })
        case .attribute(let name, _):
            JogWheel(tint: theme.palette.accent, onStep: { model.turnEncoder(chimp: 0, attribute: name, steps: $0) })
        default:
            // Nur Anordnung (Drehknoepfe ohne OSC-Pfad)
            Circle().strokeBorder(color.opacity(0.35), lineWidth: max(unit * 0.5, 1.5)).padding(unit * 0.5)
        }
    }
}
