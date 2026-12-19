import SwiftUI
import GrandOSCCore

/// Framing-Shaper: Lichtkegel als Kreis, vier Messer als Linien mit Griffpunkten 1A/1B bis 4A/4B und Mittelpunkt 1 bis 4,
/// dazu je ein Fader fuer Ende A und B des gewaehlten Messers. Fuer beide Pulte gleich. Es gibt keine Rueckmeldung,
/// die Ansicht zeigt nur, was hier eingestellt wurde. Gesetzt wird auf die am Pult gewaehlten Fixtures.
struct ShaperScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    /// Eindringtiefe 0 (offen) bis 1 (bis zur Mitte) je Messer und Ende.
    @State private var a = [0.0, 0.0, 0.0, 0.0]
    @State private var b = [0.0, 0.0, 0.0, 0.0]
    @State private var rot = [0.5, 0.5, 0.5, 0.5]
    @State private var total = 0.5
    @State private var blade = 0
    @State private var together = true
    @State private var lastSend = Date.distantPast
    @State private var latest: [String: (FramingAxis, Double)] = [:]
    @State private var flushing = false

    private static let presets: [(String, [Double], [Double])] = [
        ("Offen", [0, 0, 0, 0], [0, 0, 0, 0]),
        ("Schlitz", [0.7, 0, 0.7, 0], [0.7, 0, 0.7, 0]),
        ("Quadrat", [0.35, 0.35, 0.35, 0.35], [0.35, 0.35, 0.35, 0.35]),
        ("Kegel", [0.15, 0.15, 0.15, 0.15], [0.15, 0.15, 0.15, 0.15]),
        ("Keil", [0.5, 0.1, 0, 0.1], [0, 0.1, 0.5, 0.1]),
        ("Trapez", [0.45, 0.1, 0, 0.1], [0.1, 0.1, 0.45, 0.1]),
        ("Dreieck", [0.8, 0.45, 0, 0.45], [0, 0.45, 0.8, 0.45]),
    ]

    var body: some View {
        GeometryReader { g in
            let wide = g.size.width > g.size.height
            VStack(spacing: Metric.gap * 1.5) {
                topBar
                let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 12))
                layout {
                    HStack(spacing: 14) {
                        endFader("Ende A", Binding(get: { a[blade] }, set: { set(blade, 0, $0) }), commit: { commitBlade(blade) })
                        preview.aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity)
                        endFader("Ende B", Binding(get: { b[blade] }, set: { set(blade, 1, $0) }), commit: { commitBlade(blade) })
                    }
                    side.frame(maxWidth: wide ? 360 : .infinity)
                }
            }
        }
        .padding(8)
        .onAppear { if model.choice == .chimp { model.feature("shaper") } }
    }

    // MARK: Leiste und Seitenfeld

    private var topBar: some View {
        HStack(spacing: Metric.gap) {
            ForEach(0..<4, id: \.self) { i in
                PadKey(title: "\(String(localized: "Messer")) \(i + 1)", tint: blade == i ? theme.palette.accent : nil, onDown: { blade = i }).frame(height: 48)
            }
            PadKey(title: "A + B", tint: together ? theme.palette.accent : nil, onDown: { together.toggle() }).frame(height: 48)
            PadKey(title: String(localized: "Zurücksetzen"), tint: Theme.error, onDown: reset).frame(height: 48)
        }
    }

    private var side: some View {
        VStack(spacing: Metric.gap * 1.5) {
            slider("Messer drehen", Binding(get: { rot[blade] }, set: { rot[blade] = $0; push(.bladeRotation(blade + 1), $0) }), release: { model.framing(.bladeRotation(blade + 1), rot[blade]) })
                .disabled(model.choice == .chimp)
            slider("Gesamtdrehung", $total, release: { model.framing(.shaperRotation, total) }, onChange: { push(.shaperRotation, $0) })
            Divider()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: Metric.gap)], spacing: Metric.gap) {
                ForEach(Self.presets.indices, id: \.self) { i in
                    PadKey(title: String(localized: String.LocalizationValue(Self.presets[i].0)), onDown: { apply(Self.presets[i]) }).frame(height: 52)
                }
            }
            if model.choice == .chimp, model.framingQueue > 0 {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Chimp setzt Werte, noch \(model.framingQueue) (je etwa 2 s)").font(.pad(.footnote)).foregroundStyle(theme.palette.accent)
                }
                .accessibilityElement(children: .combine)
            }
            Text(model.choice == .chimp
                 ? "Chimp: Der Wert wird beim Loslassen gesetzt, nicht live (Wertedialog, etwa 2 s je Wert, Voreinstellung etwa 20 s). Drehung je Messer gibt es dort nicht. Keine Rückmeldung."
                 : "grandMA3: sendet Attributbefehle (Blade1A bis Blade4B, Blade1Rot, ShaperRot) an die gewählten Fixtures. Namen hängen vom Fixture-Typ ab. Keine Rückmeldung.")
                .font(.pad(.caption2)).foregroundStyle(theme.palette.legend.opacity(0.6))
            Spacer(minLength: 0)
        }
    }

    // MARK: Fader links und rechts

    private func endFader(_ title: LocalizedStringKey, _ value: Binding<Double>, commit: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Text(verbatim: "\(Int((value.wrappedValue * 100).rounded())) %").font(.value(.callout)).foregroundStyle(theme.palette.accent)
            GeometryReader { g in
                let cap: CGFloat = 54
                let travel = max(g.size.height - cap, 1)
                let v = value.wrappedValue
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 5).fill(theme.palette.groove)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(theme.palette.legend.opacity(0.12)))
                        .frame(width: 14).padding(.vertical, cap / 2)
                    // 0 = Messer draussen (oben), 1 = bis zur Mitte (unten): Fuellung von oben.
                    RoundedRectangle(cornerRadius: 3).fill(theme.palette.accent.opacity(0.85))
                        .frame(width: 6, height: travel * v).frame(maxHeight: .infinity, alignment: .top).padding(.top, cap / 2)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [theme.palette.key, Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(theme.palette.accent.opacity(v > 0 ? 0.9 : 0.35), lineWidth: 1))
                        .overlay(Rectangle().fill(Color.white.opacity(0.9)).frame(height: 2).padding(.horizontal, 8))
                        .frame(height: cap)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .offset(y: travel * v)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                    value.wrappedValue = min(max(Double((d.location.y - cap / 2) / travel), 0), 1)
                }.onEnded { _ in commit() })
            }
            .frame(width: 72)
            Text(title).font(.pad(.caption)).foregroundStyle(theme.palette.legend.opacity(0.75))
        }
    }

    // MARK: Vorschau

    /// Eckpunkte der Linie von Messer i, Ende A zuerst, im Quadrat s mal s mit Kreisradius r um die Mitte.
    private func line(_ i: Int, _ s: CGFloat) -> (CGPoint, CGPoint) {
        let c = s / 2, r = s * 0.46
        let da = CGFloat(a[i]) * r, db = CGFloat(b[i]) * r
        switch i {
        case 0: return (CGPoint(x: c - r, y: c - r + da), CGPoint(x: c + r, y: c - r + db))
        case 1: return (CGPoint(x: c + r - da, y: c - r), CGPoint(x: c + r - db, y: c + r))
        case 2: return (CGPoint(x: c + r, y: c + r - da), CGPoint(x: c - r, y: c + r - db))
        default: return (CGPoint(x: c - r + da, y: c + r), CGPoint(x: c - r + db, y: c - r))
        }
    }

    private func outerCorners(_ i: Int, _ s: CGFloat) -> (CGPoint, CGPoint) {
        let c = s / 2, r = s * 0.46
        switch i {
        case 0: return (CGPoint(x: c - r, y: c - r), CGPoint(x: c + r, y: c - r))
        case 1: return (CGPoint(x: c + r, y: c - r), CGPoint(x: c + r, y: c + r))
        case 2: return (CGPoint(x: c + r, y: c + r), CGPoint(x: c - r, y: c + r))
        default: return (CGPoint(x: c - r, y: c + r), CGPoint(x: c - r, y: c - r))
        }
    }

    private var preview: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            let r = s * 0.46
            ZStack {
                Circle().fill(Color(white: 0.09)).frame(width: r * 2 + 10, height: r * 2 + 10)
                ZStack {
                    Circle().fill(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.75)], startPoint: .top, endPoint: .bottom)).frame(width: r * 2, height: r * 2)
                    ForEach(0..<4, id: \.self) { i in
                        let (p, q) = line(i, s), (o, e) = outerCorners(i, s)
                        Path { path in path.move(to: o); path.addLine(to: e); path.addLine(to: q); path.addLine(to: p); path.closeSubpath() }
                            .fill(Color(white: 0.08).opacity(0.96))
                    }
                }
                .mask(Circle().frame(width: r * 2, height: r * 2))
                .rotationEffect(.degrees((total - 0.5) * 90))
                Circle().strokeBorder(Color(white: 0.35), lineWidth: 2).frame(width: r * 2, height: r * 2)
                ZStack {
                    ForEach(0..<4, id: \.self) { i in
                        let (p, q) = line(i, s)
                        Path { path in path.move(to: p); path.addLine(to: q) }.stroke(blade == i ? theme.palette.accent : Color(white: 0.6), lineWidth: blade == i ? 3 : 1.5)
                    }
                    ForEach(0..<4, id: \.self) { i in nodes(i, s) }
                }
                .rotationEffect(.degrees((total - 0.5) * 90))
            }
            .frame(width: s, height: s)
            .coordinateSpace(name: "shaper")
            .position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .accessibilityLabel(Text("Shaper-Vorschau"))
    }

    private func nodes(_ i: Int, _ s: CGFloat) -> some View {
        let (p, q) = line(i, s)
        let mid = CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
        return ZStack {
            node("\(i + 1)A", p, i, 0, s)
            node("\(i + 1)B", q, i, 1, s)
            Circle().fill(blade == i ? theme.palette.accent : Color(white: 0.25)).overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1.5))
                .frame(width: 44, height: 44)
                .overlay(Text(verbatim: "\(i + 1)").font(.system(size: 13, weight: .bold)).foregroundStyle(blade == i ? .black : .white))
                .position(mid)
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("shaper")).onChanged { v in
                    blade = i
                    let d = depth(i, v.location, s)
                    set(i, 0, d, both: true)
                }.onEnded { _ in commitBlade(i) })
        }
    }

    private func node(_ title: String, _ point: CGPoint, _ i: Int, _ end: Int, _ s: CGFloat) -> some View {
        Circle().fill(Color(white: 0.15)).overlay(Circle().strokeBorder(blade == i ? theme.palette.accent : .white.opacity(0.7), lineWidth: 2))
            .frame(width: 44, height: 44)
            .overlay(Text(verbatim: title).font(.system(size: 10, weight: .bold)).foregroundStyle(.white))
            .position(point)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("shaper")).onChanged { v in
                blade = i
                set(i, end, depth(i, v.location, s), both: together)
            }.onEnded { _ in commitBlade(i) })
    }

    private func depth(_ i: Int, _ p: CGPoint, _ s: CGFloat) -> Double {
        let c = s / 2, r = s * 0.46
        let d: CGFloat = switch i { case 0: p.y - (c - r); case 1: (c + r) - p.x; case 2: (c + r) - p.y; default: p.x - (c - r) }
        return min(max(Double(d / r), 0), 1)
    }

    // MARK: Werte

    private func set(_ i: Int, _ end: Int, _ v: Double, both: Bool = false) {
        if end == 0 || both { a[i] = v; push(.bladeA(i + 1), v) }
        if end == 1 || both { b[i] = v; if both && end == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { model.framing(.bladeB(i + 1), v) } } else { push(.bladeB(i + 1), v) } }
    }

    /// Wischen sendet hoechstens alle 70 ms, der letzte Wert je Achse geht immer noch hinterher (sonst bleibt das Pult kurz vor dem Ziel stehen).
    private func push(_ axis: FramingAxis, _ v: Double) {
        if model.choice == .chimp { return }  // Chimp: Wert wird erst beim Loslassen gesetzt (ein Wert dauert etwa 2 s)
        let key = "\(axis)"
        latest[key] = (axis, v)
        if Date().timeIntervalSince(lastSend) > 0.07 { lastSend = Date(); latest[key] = nil; model.framing(axis, v); return }
        guard !flushing else { return }
        flushing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            flushing = false
            for (_, e) in latest { model.framing(e.0, e.1) }
            latest = [:]
        }
    }

    /// Chimp: nach dem Loslassen den Stand des Messers absolut senden.
    private func commitBlade(_ i: Int) {
        guard model.choice == .chimp else { return }
        model.framing(.bladeA(i + 1), a[i]); model.framing(.bladeB(i + 1), b[i])
    }

    private func apply(_ p: (String, [Double], [Double])) {
        a = p.1; b = p.2
        for i in 0..<4 { model.framing(.bladeA(i + 1), a[i]); model.framing(.bladeB(i + 1), b[i]) }
    }

    private func reset() {
        apply(Self.presets[0]); rot = [0.5, 0.5, 0.5, 0.5]; total = 0.5
        for i in 1...4 { model.framing(.bladeRotation(i), 0.5) }
        model.framing(.shaperRotation, 0.5)
    }

    private func slider(_ title: LocalizedStringKey, _ value: Binding<Double>, release: @escaping () -> Void, onChange: ((Double) -> Void)? = nil) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.pad(.caption)).foregroundStyle(theme.palette.legend.opacity(0.7)).frame(width: 110, alignment: .leading)
            Slider(value: value, in: 0...1) { editing in if !editing { release() } }
                .tint(theme.palette.accent)
                .onChange(of: value.wrappedValue) { _, new in onChange?(new) }
        }
    }
}
