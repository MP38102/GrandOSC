import SwiftUI
import GrandOSCCore

private extension ConsoleColor {
    var color: Color { Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255) }
}

/// Wird gezeigt, solange das Runtime-Plugin nichts geliefert hat. Ohne Plugin bleibt die Ansicht leer.
private struct WaitingForRuntime: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "puzzlepiece.extension").font(.system(size: 34)).opacity(0.5)
            Text("Warte auf das Runtime-Plugin").font(.pad(.headline))
            Text("Diese Ansicht füllt sich nur, wenn die GrandOSC-Plugins am Pult laufen. Ohne Plugin bleibt sie leer, alles andere funktioniert wie sonst.")
                .font(.footnote).multilineTextAlignment(.center).opacity(0.7).frame(maxWidth: 380)
            PadKey(title: String(localized: "Neu abfragen"), onDown: { model.refreshRuntime() }).frame(width: 160, height: Metric.touch)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Executor-Kacheln der aktuellen Pult-Seite mit Name, Cue und Pegel aus dem Runtime-Plugin.
struct ExecutorScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme

    var body: some View {
        let state = model.runtimeState
        let items = state.executors.values.filter { $0.id.page == state.page }.sorted { $0.id.number < $1.id.number }
        if items.isEmpty {
            WaitingForRuntime()
        } else {
            VStack(spacing: Metric.gap) {
                Text(verbatim: "\(state.pageName.isEmpty ? String(localized: "Seite \(state.page)") : state.pageName)")
                    .font(.pad(.footnote)).opacity(0.7)
                ScrollView {
                    // Eine Gruppe je Hunderterreihe (101..115, 201..215 ...), nicht belegte Felder bleiben weg.
                    ForEach(Dictionary(grouping: items.filter(\.assigned), by: { $0.id.number / 100 }).keys.sorted(), id: \.self) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: "\(row)01 - \(row)15").font(.pad(.caption2)).opacity(0.5)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: Metric.gap)], spacing: Metric.gap) {
                                ForEach(items.filter { $0.assigned && $0.id.number / 100 == row }, id: \.id) { tile($0) }
                            }
                        }
                        .padding(.bottom, 8)
                    }
                }
            }
        }
    }

    private func tile(_ e: ExecutorState) -> some View {
        let tint = e.color?.color ?? theme.palette.accent
        return Button { model.goExecutor(page: e.id.page, number: e.id.number, down: true) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "\(e.id.number)").font(.pad(.caption2)).opacity(0.6)
                Text(verbatim: e.assigned ? e.name : "").font(.pad(.footnote)).lineLimit(1).minimumScaleFactor(0.7)
                Text(verbatim: e.cue).font(.system(.caption2, design: .monospaced)).lineLimit(1).opacity(0.7)
                Spacer(minLength: 0)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.palette.groove)
                        Capsule().fill(tint).frame(width: g.size.width * min(max(e.level, 0), 1))
                    }
                }
                .frame(height: 6)
            }
            .padding(8).frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            .background(e.assigned ? theme.palette.key : theme.palette.panel, in: RoundedRectangle(cornerRadius: Metric.radius))
            .overlay(RoundedRectangle(cornerRadius: Metric.radius).strokeBorder(e.active ? tint : .clear, lineWidth: 2))
            .opacity(e.assigned ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!e.assigned)
        .accessibilityLabel(Text(verbatim: "\(e.id.number) \(e.name)"))
    }
}

/// Layout des Pults: Zellen mit Live-Farbe und Dimmer, Auswahl per Antippen oder Gummiband,
/// Gruppen und Phaser-Presets als Tasten.
struct LayoutScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var additive = false
    @State private var rubber: LayoutSelection.Rect?

    var body: some View {
        let state = model.runtimeState
        if state.layout == nil, state.slots.isEmpty {
            WaitingForRuntime()
        } else {
            VStack(spacing: Metric.gap) {
                slotRow(.layout, title: "Layout", state: state) { model.loadLayout($0) }
                if let grid = state.layout {
                    if !grid.complete { ProgressView(value: Double(grid.cells.count), total: Double(max(grid.info.cellCount, 1))) }
                    HStack(spacing: Metric.gap) {
                        PadKey(title: String(localized: "Hinzufügen"), lit: additive, onDown: { additive.toggle() })
                        PadKey(title: "Clear", onDown: { model.run("Clear") })
                        Text(verbatim: "\(grid.cells.values.filter(\.selected).count) / \(grid.cells.count)")
                            .font(.system(.footnote, design: .monospaced)).opacity(0.7)
                    }
                    .frame(height: 44)
                    cells(grid)
                } else {
                    Spacer()
                }
                slotRow(.group, title: "Gruppen", state: state) { model.recallGroup($0) }
                slotRow(.preset, title: "Presets", state: state) { model.recallPreset($0) }
            }
        }
    }

    private func slotRow(_ kind: SlotKind, title: LocalizedStringKey, state: ConsoleState, action: @escaping (Int) -> Void) -> some View {
        let slots = (state.slots[kind] ?? [:]).values.sorted { $0.slot < $1.slot }
        return Group {
            if !slots.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Metric.gap) {
                        ForEach(slots, id: \.slot) { s in
                            PadKey(title: s.name, tint: s.color?.color, lit: kind == .layout && state.layout?.info.slot == s.slot,
                                   onDown: { action(s.slot) })
                                .frame(width: 104)
                        }
                    }
                }
                .frame(height: Metric.touch)
            }
        }
    }

    private func cells(_ grid: LayoutGrid) -> some View {
        let all = Array(grid.cells.values)
        let maxX = all.map { $0.x + $0.width }.max() ?? 1, maxY = all.map { $0.y + $0.height }.max() ?? 1
        return GeometryReader { g in
            let scale = min(g.size.width / CGFloat(max(maxX, 1)), g.size.height / CGFloat(max(maxY, 1)))
            let inRubber = Set(rubber.map { LayoutSelection.hits(in: $0, cells: all).map(\.index) } ?? [])
            ZStack(alignment: .topLeading) {
                ForEach(all, id: \.index) { c in
                    let tint = c.color?.color ?? theme.palette.key
                    let marked = c.selected || inRubber.contains(c.index)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(tint.opacity(0.25 + 0.75 * (c.dimmer ?? 0.4)))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(marked ? theme.palette.accent : .clear, lineWidth: 3))
                        .overlay(Text(verbatim: c.label).font(.system(size: max(8, scale * 22), weight: .medium)).minimumScaleFactor(0.5).lineLimit(1))
                        .frame(width: CGFloat(c.width) * scale - 2, height: CGFloat(c.height) * scale - 2)
                        .offset(x: CGFloat(c.x) * scale, y: CGFloat(c.y) * scale)
                }
                if let r = rubber {
                    Rectangle().fill(theme.palette.accent.opacity(0.15))
                        .overlay(Rectangle().strokeBorder(theme.palette.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        .frame(width: r.width * scale, height: r.height * scale)
                        .offset(x: r.x * scale, y: r.y * scale)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    guard scale > 0 else { return }
                    let moved = hypot(v.translation.width, v.translation.height)
                    guard moved >= 6 else { return }
                    rubber = LayoutSelection.Rect(from: (Double(v.startLocation.x / scale), Double(v.startLocation.y / scale)),
                                                  to: (Double(v.location.x / scale), Double(v.location.y / scale)))
                }
                .onEnded { v in
                    guard scale > 0 else { return }
                    let hits: [LayoutCell]
                    if let r = rubber { hits = LayoutSelection.hits(in: r, cells: all) }
                    else if let c = LayoutSelection.cell(at: (Double(v.location.x / scale), Double(v.location.y / scale)), cells: all) { hits = [c] }
                    else { hits = [] }
                    rubber = nil
                    guard !hits.isEmpty else { return }
                    let current = all.filter(\.selected).sorted { $0.index < $1.index }.map(\.label)
                    let next = LayoutSelection.merged(current: current, hits: hits.map(\.label), additive: additive)
                    if next.isEmpty { model.run("Clear") } else { model.selectFixtures(next) }
                })
        }
    }
}
