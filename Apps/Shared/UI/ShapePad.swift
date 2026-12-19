import SwiftUI
import GrandOSCCore

/// Form-Bewegung (Shaper): eine Form (Kreis, Rechteck, Linie, Acht) in der Pan/Tilt-Flaeche.
/// Verschieben mit dem Finger, Groesse, Drehung und Tempo mit Reglern. Mit "Start" laeuft die Position der Auswahl entlang der Form.
/// Die App rechnet die Bahn und sendet etwa 15 Mal pro Sekunde Pan/Tilt, wie ein Finger auf dem Pan/Tilt-Feld. Das Pult selbst bekommt keine Form.
struct ShapePad: View {
    enum Kind: Int, CaseIterable {
        case circle, rect, line, eight
        var symbol: String { ["circle", "rectangle", "line.diagonal", "infinity"][rawValue] }
        var title: String.LocalizationValue { [String.LocalizationValue("Kreis"), "Rechteck", "Linie", "Acht"][rawValue] }
    }

    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var kind = Kind.circle
    @State private var center = CGPoint(x: 0.5, y: 0.5)
    @State private var radius = 0.25
    @State private var angle = 0.0
    @State private var speed = 0.25
    @State private var running = false
    @State private var phase = 0.0
    @State private var lastSend = Date.distantPast

    var body: some View {
        VStack(spacing: Metric.gap * 1.5) {
            HStack(spacing: Metric.gap) {
                ForEach(Kind.allCases, id: \.rawValue) { k in
                    PadKey(title: String(localized: k.title), symbol: k.symbol, lit: kind == k, labeled: true, onDown: { kind = k })
                }
            }
            .frame(height: 52)
            pad
            sliders
            PadKey(title: running ? String(localized: "Stopp") : String(localized: "Start"), symbol: running ? "stop.fill" : "play.fill",
                   tint: running ? Theme.error : theme.palette.accent, lit: running, strong: !running, labeled: true, onDown: { running.toggle() })
                .frame(height: 52)
        }
        .task(id: running) {
            guard running else { return }
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(65))
                let now = Date()
                phase = (phase + speed * now.timeIntervalSince(last)).truncatingRemainder(dividingBy: 1)
                last = now
                let p = point(at: phase)
                model.panTilt(p.x, 1 - p.y)
            }
        }
        .onDisappear { running = false }
    }

    // MARK: Bahn

    /// Punkt der Form bei Phase 0...1, Mitte und Drehung eingerechnet, Werte 0...1 (y nach unten).
    private func point(at t: Double) -> CGPoint {
        var x = 0.0, y = 0.0
        switch kind {
        case .circle: x = cos(2 * .pi * t); y = sin(2 * .pi * t)
        case .eight: x = sin(2 * .pi * t); y = sin(4 * .pi * t) / 2
        case .line: x = t < 0.5 ? t * 4 - 1 : 3 - t * 4
        case .rect:
            let s = t * 4, side = Int(s) % 4, f = s - Double(Int(s))
            switch side {
            case 0: x = -1 + 2 * f; y = -1
            case 1: x = 1; y = -1 + 2 * f
            case 2: x = 1 - 2 * f; y = 1
            default: x = -1; y = 1 - 2 * f
            }
        }
        let a = angle * .pi / 180
        let rx = (x * cos(a) - y * sin(a)) * radius, ry = (x * sin(a) + y * cos(a)) * radius
        return CGPoint(x: min(max(center.x + rx, 0), 1), y: min(max(center.y + ry, 0), 1))
    }

    // MARK: Ansicht

    private var pad: some View {
        GeometryReader { g in
            let size = g.size
            let outline = Path { p in
                for i in 0...96 {
                    let q = point(at: Double(i) / 96 * (kind == .line ? 0.5 : 1))
                    let pt = CGPoint(x: q.x * size.width, y: q.y * size.height)
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                if kind != .line { p.closeSubpath() }
            }
            ZStack {
                RoundedRectangle(cornerRadius: Metric.radius).fill(theme.palette.groove)
                Path { p in
                    p.move(to: CGPoint(x: size.width / 2, y: 0)); p.addLine(to: CGPoint(x: size.width / 2, y: size.height))
                    p.move(to: CGPoint(x: 0, y: size.height / 2)); p.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                }
                .stroke(theme.palette.legend.opacity(0.12))
                outline.stroke(theme.palette.accent.opacity(running ? 0.9 : 0.6), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [9, 6]))
                Circle().fill(theme.palette.legend.opacity(0.5)).frame(width: 14, height: 14)
                    .position(x: center.x * size.width, y: center.y * size.height)
                if running {
                    let q = point(at: phase)
                    Circle().fill(theme.palette.accent).frame(width: 24, height: 24).position(x: q.x * size.width, y: q.y * size.height)
                }
                RoundedRectangle(cornerRadius: Metric.radius).strokeBorder(theme.palette.accent.opacity(0.8))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                center = CGPoint(x: min(max(v.location.x / size.width, 0), 1), y: min(max(v.location.y / size.height, 0), 1))
                // Steht die Bewegung, folgt die Position dem Finger.
                guard !running, Date().timeIntervalSince(lastSend) > 0.06 else { return }
                lastSend = Date()
                model.panTilt(center.x, 1 - center.y)
            })
        }
        .accessibilityLabel(Text("Formfläche"))
    }

    private var sliders: some View {
        VStack(spacing: 6) {
            slider("Größe", $radius, 0.03...0.5)
            slider("Drehung", Binding(get: { angle / 360 + 0.5 }, set: { angle = ($0 - 0.5) * 360 }), 0...1)
            slider("Tempo", $speed, 0.03...1)
        }
    }

    private func slider(_ title: LocalizedStringKey, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.pad(.caption)).foregroundStyle(theme.palette.legend.opacity(0.7)).frame(width: 64, alignment: .leading)
            Slider(value: value, in: range).tint(theme.palette.accent)
        }
    }
}
