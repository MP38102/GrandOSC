import SwiftUI
import GrandOSCCore

/// Chimp: Fixtures als Raster (Magic-Sheet-Stil). Der Chimp meldet seinen Patch nicht per OSC, deshalb stellt man Anzahl und Spalten selbst ein.
/// Antippen waehlt, Ziehen spannt ein Gummiband, "Hinzufuegen" haengt an die Auswahl an. Gewaehlt wird per Tastenfolge (Fixture 1 Thru 5 + 8 Enter).
struct FixtureGridScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var selected: Set<Int> = []
    @State private var additive = false
    @State private var rubber: CGRect?

    var body: some View {
        VStack(spacing: Metric.gap * 1.5) {
            toolbar
            grid
            groups
        }
        .padding(4)
    }

    private var toolbar: some View {
        HStack(spacing: Metric.gap) {
            PadKey(title: String(localized: "Hinzufügen"), lit: additive, onDown: { additive.toggle() })
            PadKey(title: String(localized: "Alle"), onDown: { apply(Set(1...model.fixtureCount)) })
            PadKey(title: "Clear", tint: Theme.error, onDown: { apply([]) })
            Spacer(minLength: 12)
            stepper(String(localized: "Fixtures"), value: Binding(get: { model.fixtureCount }, set: { model.fixtureCount = $0 }), range: 1...200, step: 5)
            stepper(String(localized: "Spalten"), value: Binding(get: { model.fixtureColumns }, set: { model.fixtureColumns = $0 }), range: 1...30, step: 1)
        }
        .frame(height: 52)
    }

    private func stepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: title).font(.pad(.caption)).foregroundStyle(theme.palette.legend.opacity(0.6))
            Button { value.wrappedValue = max(range.lowerBound, value.wrappedValue - step) } label: { Image(systemName: "minus.circle") }
            Text(verbatim: "\(value.wrappedValue)").font(.pad(.headline).monospacedDigit()).frame(minWidth: 34)
            Button { value.wrappedValue = min(range.upperBound, value.wrappedValue + step) } label: { Image(systemName: "plus.circle") }
        }
        .buttonStyle(.plain).font(.title3)
        .padding(.horizontal, 10).frame(maxHeight: .infinity)
        .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: Metric.radius))
        .accessibilityElement(children: .contain)
    }

    private var grid: some View {
        GeometryReader { g in
            let cols = max(model.fixtureColumns, 1), n = model.fixtureCount
            let rows = (n + cols - 1) / cols
            let gap: CGFloat = 6
            let cell = max(min((g.size.width - gap * CGFloat(cols - 1)) / CGFloat(cols),
                               (g.size.height - gap * CGFloat(max(rows - 1, 0))) / CGFloat(max(rows, 1)), 170), 20)
            let step = cell + gap
            let w = step * CGFloat(cols) - gap, h = step * CGFloat(rows) - gap
            let x0 = (g.size.width - w) / 2
            let rect: (Int) -> CGRect = { i in CGRect(x: CGFloat((i - 1) % cols) * step, y: CGFloat((i - 1) / cols) * step, width: cell, height: cell) }
            let inRubber: Set<Int> = rubber.map { r in Set((1...max(n, 1)).filter { $0 <= n && rect($0).intersects(r) }) } ?? []
            ZStack(alignment: .topLeading) {
                ForEach(1...max(n, 1), id: \.self) { i in
                    let on = selected.contains(i) || inRubber.contains(i)
                    let tint = theme.palette.groups[((i - 1) / 10) % theme.palette.groups.count]
                    RoundedRectangle(cornerRadius: 8)
                        .fill(on ? tint.opacity(0.85) : theme.palette.key)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? .white.opacity(0.9) : tint.opacity(0.35), lineWidth: on ? 3 : 1.5))
                        .overlay(Text(verbatim: model.displayName("fx:\(i)").map { "\(i)\n\($0)" } ?? "\(i)")
                            .font(.system(size: max(cell * 0.28, 10), weight: .semibold, design: .rounded)).multilineTextAlignment(.center)
                            .minimumScaleFactor(0.5).foregroundStyle(on ? Color.black : theme.palette.legend))
                        .frame(width: cell, height: cell)
                        .offset(x: rect(i).minX, y: rect(i).minY)
                }
                if let r = rubber {
                    Rectangle().fill(theme.palette.accent.opacity(0.15))
                        .overlay(Rectangle().strokeBorder(theme.palette.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY).allowsHitTesting(false)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { v in
                    guard hypot(v.translation.width, v.translation.height) >= 8 else { return }
                    rubber = CGRect(x: min(v.startLocation.x, v.location.x), y: min(v.startLocation.y, v.location.y),
                                    width: abs(v.translation.width), height: abs(v.translation.height))
                }
                .onEnded { v in
                    var hits: Set<Int>
                    if let r = rubber { hits = Set((1...max(n, 1)).filter { $0 <= n && rect($0).intersects(r) }) }
                    else { hits = Set((1...max(n, 1)).filter { $0 <= n && rect($0).insetBy(dx: -gap / 2, dy: -gap / 2).contains(v.location) }) }
                    rubber = nil
                    guard !hits.isEmpty else { return }
                    // Tippen auf eine schon gewaehlte Kachel nimmt sie aus der Auswahl.
                    if rubber == nil, hits.count == 1, selected.contains(hits.first!), additive { apply(selected.subtracting(hits)) }
                    else { apply(additive ? selected.union(hits) : hits) }
                })
            .offset(x: x0, y: max((g.size.height - h) / 2, 0))
        }
        .accessibilityLabel(Text("Fixture-Raster"))
    }

    private var groups: some View {
        HStack(spacing: Metric.gap) {
            ForEach(1...8, id: \.self) { n in
                PadKey(title: model.displayName("c1:\(n)") ?? "Group \(n)", tint: theme.palette.groups[n % theme.palette.groups.count], labeled: false,
                       onDown: { selected = []; model.chimpSelect("group", n) })
            }
        }
        .frame(height: 56)
    }

    private func apply(_ set: Set<Int>) {
        selected = set
        model.chimpSelectFixtures(Array(set))
    }
}
