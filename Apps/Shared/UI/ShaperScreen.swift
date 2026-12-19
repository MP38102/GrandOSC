import SwiftUI
import GrandOSCCore

/// Framing-Shaper: vier Messer (Blenden) vor dem Lichtkegel, jedes mit zwei Enden A und B, einer Drehung, dazu die Gesamtdrehung.
/// Die Ansicht ist fuer beide Pulte gleich. Gesetzt wird auf die am Pult gewaehlten Fixtures: grandMA3 per Attributbefehl, Chimp ueber die Encoder.
/// Es gibt keine Rueckmeldung, die Ansicht zeigt nur, was hier eingestellt wurde.
struct ShaperScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    /// Eindringtiefe 0 (offen) bis 1 (bis zur Mitte) je Messer und Ende.
    @State private var a = [0.0, 0.0, 0.0, 0.0]
    @State private var b = [0.0, 0.0, 0.0, 0.0]
    /// Drehung je Messer und gesamt, 0...1 mit 0,5 = keine Drehung.
    @State private var rot = [0.5, 0.5, 0.5, 0.5]
    @State private var total = 0.5
    @State private var blade = 0
    @State private var lastSend = Date.distantPast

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
            let layout = wide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 14))
            layout {
                preview.aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity)
                controls.frame(maxWidth: wide ? 430 : .infinity)
            }
        }
        .padding(8)
        .onAppear { if model.choice == .chimp { model.feature("shaper") } }
    }

    // MARK: Vorschau

    private func frameName(_ i: Int) -> String { ["1", "2", "3", "4"][i] }

    private var preview: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Color.black)
                // Lichtkegel
                RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                    .padding(8)
                ZStack {
                    ForEach(0..<4, id: \.self) { i in bladeShape(i, s: s) }
                }
                .rotationEffect(.degrees((total - 0.5) * 90))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                RoundedRectangle(cornerRadius: 14).strokeBorder(theme.palette.accent.opacity(0.8), lineWidth: 2)
                ForEach(0..<4, id: \.self) { i in handles(i, s: s) }
                    .rotationEffect(.degrees((total - 0.5) * 90))
            }
            .frame(width: s, height: s)
            .coordinateSpace(name: "shaper")
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .local).onChanged { v in
                // Wischen in der Flaeche: naechstes Messer an beiden Enden gemeinsam verschieben.
                let p = v.location
                let d = [p.y, s - p.x, s - p.y, p.x]
                let i = v.startLocation.y < 0 ? 0 : { let q = v.startLocation; let e = [q.y, s - q.x, s - q.y, q.x]; return e.firstIndex(of: e.min()!) ?? 0 }()
                blade = i
                let depth = min(max(Double(d[i] / (s * 0.5)), 0), 1)
                a[i] = depth; b[i] = depth
                push(.bladeA(i + 1), depth)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { model.framing(.bladeB(i + 1), depth) }
            })
            .position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .accessibilityLabel(Text("Shaper-Vorschau"))
    }

    /// Eckpunkte der Kante von Messer i (0 oben, 1 rechts, 2 unten, 3 links), Ende A zuerst, in Vorschaukoordinaten.
    private func edge(_ i: Int, s: CGFloat) -> (CGPoint, CGPoint) {
        let da = a[i] * s * 0.5, db = b[i] * s * 0.5
        switch i {
        case 0: return (CGPoint(x: 0, y: da), CGPoint(x: s, y: db))
        case 1: return (CGPoint(x: s - da, y: 0), CGPoint(x: s - db, y: s))
        case 2: return (CGPoint(x: s, y: s - da), CGPoint(x: 0, y: s - db))
        default: return (CGPoint(x: da, y: s), CGPoint(x: db, y: 0))
        }
    }

    private func bladeShape(_ i: Int, s: CGFloat) -> some View {
        let (p, q) = edge(i, s: s)
        let corner: [CGPoint] = [[CGPoint(x: 0, y: 0), CGPoint(x: s, y: 0)], [CGPoint(x: s, y: 0), CGPoint(x: s, y: s)],
                                 [CGPoint(x: s, y: s), CGPoint(x: 0, y: s)], [CGPoint(x: 0, y: s), CGPoint(x: 0, y: 0)]][i]
        return Path { path in
            path.move(to: corner[0]); path.addLine(to: corner[1]); path.addLine(to: q); path.addLine(to: p); path.closeSubpath()
        }
        .fill(blade == i ? Color(white: 0.2) : Color(white: 0.1))
        .overlay(Path { path in path.move(to: p); path.addLine(to: q) }.stroke(blade == i ? theme.palette.accent : Color.gray, lineWidth: 3))
        .rotationEffect(.degrees((rot[i] - 0.5) * 60), anchor: UnitPoint(x: [0.5, 1, 0.5, 0][i], y: [0, 0.5, 1, 0.5][i]))
    }

    private func handles(_ i: Int, s: CGFloat) -> some View {
        let (p, q) = edge(i, s: s)
        return ZStack {
            handle(i, end: 0, at: CGPoint(x: p.x + (q.x - p.x) * 0.2, y: p.y + (q.y - p.y) * 0.2), s: s)
            handle(i, end: 1, at: CGPoint(x: p.x + (q.x - p.x) * 0.8, y: p.y + (q.y - p.y) * 0.8), s: s)
        }
    }

    private func handle(_ i: Int, end: Int, at point: CGPoint, s: CGFloat) -> some View {
        Circle().fill(blade == i ? theme.palette.accent : Color.gray).overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .frame(width: 30, height: 30)
            .overlay(Text(verbatim: "\(i + 1)\(end == 0 ? "A" : "B")").font(.system(size: 10, weight: .bold)).foregroundStyle(.black))
            .position(point)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("shaper")).onChanged { v in
                blade = i
                // Tiefe aus dem Abstand des Fingers zur Aussenkante dieses Messers.
                let depth: CGFloat = switch i {
                case 0: v.location.y
                case 1: s - v.location.x
                case 2: s - v.location.y
                default: v.location.x
                }
                setDepth(i, end, min(max(Double(depth / (s * 0.5)), 0), 1))
            })
    }

    private func setDepth(_ i: Int, _ end: Int, _ v: Double) {
        if end == 0 { a[i] = v; push(.bladeA(i + 1), v) } else { b[i] = v; push(.bladeB(i + 1), v) }
    }

    /// Wischen sendet hoechstens alle 70 ms.
    private func push(_ axis: FramingAxis, _ v: Double, force: Bool = false) {
        guard force || Date().timeIntervalSince(lastSend) > 0.07 else { return }
        lastSend = Date()
        model.framing(axis, v)
    }

    // MARK: Bedienung

    private var controls: some View {
        VStack(spacing: Metric.gap * 1.5) {
            Picker("Messer", selection: $blade) {
                ForEach(0..<4, id: \.self) { Text(verbatim: String(localized: "Messer") + " \($0 + 1)").tag($0) }
            }
            .pickerStyle(.segmented)
            slider("Ende A", Binding(get: { a[blade] }, set: { a[blade] = $0; push(.bladeA(blade + 1), $0) }), release: { model.framing(.bladeA(blade + 1), a[blade]) })
            slider("Ende B", Binding(get: { b[blade] }, set: { b[blade] = $0; push(.bladeB(blade + 1), $0) }), release: { model.framing(.bladeB(blade + 1), b[blade]) })
            slider("Messer drehen", Binding(get: { rot[blade] }, set: { rot[blade] = $0; push(.bladeRotation(blade + 1), $0) }), release: { model.framing(.bladeRotation(blade + 1), rot[blade]) })
            Divider()
            slider("Gesamtdrehung", $total, release: { model.framing(.shaperRotation, total) }, onChange: { push(.shaperRotation, $0) })
            Divider()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Metric.gap) {
                    ForEach(Self.presets.indices, id: \.self) { i in
                        PadKey(title: String(localized: String.LocalizationValue(Self.presets[i].0)), onDown: { apply(Self.presets[i]) }).frame(width: 104)
                    }
                }
            }
            .frame(height: 52)
            PadKey(title: String(localized: "Zurücksetzen"), tint: Theme.error, onDown: { apply(Self.presets[0]); rot = [0.5, 0.5, 0.5, 0.5]; total = 0.5
                for i in 1...4 { model.framing(.bladeRotation(i), 0.5) }; model.framing(.shaperRotation, 0.5) })
                .frame(height: 52)
            Text(model.choice == .chimp
                 ? "Chimp: wirkt auf die Shaper-Seite der gewählten Fixtures über die Encoder 1 bis 4 (Ende A, Ende B, Drehung, Gesamtdrehung) für das am Pult gewählte Messerpaar. Keine Rückmeldung."
                 : "grandMA3: sendet Attributbefehle (Blade1A bis Blade4B, Blade1Rot, ShaperRot) an die gewählten Fixtures. Namen hängen vom Fixture-Typ ab. Keine Rückmeldung.")
                .font(.pad(.caption2)).foregroundStyle(theme.palette.legend.opacity(0.6))
            Spacer(minLength: 0)
        }
    }

    private func apply(_ p: (String, [Double], [Double])) {
        a = p.1; b = p.2
        for i in 0..<4 { model.framing(.bladeA(i + 1), a[i]); model.framing(.bladeB(i + 1), b[i]) }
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
