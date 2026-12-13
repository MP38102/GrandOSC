import SwiftUI
import GrandOSCCore
#if os(iOS)
import UIKit
#endif

// MARK: Eigene Touch-Flaeche (UIKit), damit Drehen ohne Verzoegerung und mit mehreren Fingern gleichzeitig geht

/// Meldet Beginn, Bewegung und Ende eines einzelnen Fingers in den Koordinaten der Flaeche.
/// iOS: eigene `UIView` mit `touchesBegan/Moved/Ended`, keine Gestenerkennung, also keine Wartezeit und kein Wettstreit mit anderen Gesten.
struct TouchSurface: View {
    var onBegin: (CGPoint, CGSize) -> Void
    var onMove: (CGPoint, CGSize) -> Void
    var onEnd: () -> Void

    var body: some View {
        #if os(iOS)
        TouchSurfaceRepresentable(onBegin: onBegin, onMove: onMove, onEnd: onEnd)
        #else
        GeometryReader { g in
            Color.clear.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { v in
                        if v.translation == .zero { onBegin(v.location, g.size) } else { onMove(v.location, g.size) }
                    }
                    .onEnded { _ in onEnd() })
        }
        #endif
    }
}

#if os(iOS)
private struct TouchSurfaceRepresentable: UIViewRepresentable {
    var onBegin: (CGPoint, CGSize) -> Void
    var onMove: (CGPoint, CGSize) -> Void
    var onEnd: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = false   // je Flaeche ein Finger; mehrere Flaechen nebeneinander laufen parallel
        v.isExclusiveTouch = false
        return v
    }
    func updateUIView(_ v: TouchView, context: Context) { v.onBegin = onBegin; v.onMove = onMove; v.onEnd = onEnd }

    final class TouchView: UIView {
        var onBegin: ((CGPoint, CGSize) -> Void)?
        var onMove: ((CGPoint, CGSize) -> Void)?
        var onEnd: (() -> Void)?
        private var tracked: UITouch?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard tracked == nil, let t = touches.first else { return }
            tracked = t
            onBegin?(t.location(in: self), bounds.size)
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = tracked, touches.contains(t) else { return }
            onMove?(t.location(in: self), bounds.size)
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
        private func finish(_ touches: Set<UITouch>) {
            guard let t = tracked, touches.contains(t) else { return }
            tracked = nil
            onEnd?()
        }
    }
}
#endif

// MARK: Encoder und Knopf

/// Drehregler. Ein Finger kreist um die Mitte (Winkel mit Sprungkorrektur), nahe der Mitte zieht er senkrecht.
/// Der Zeiger dreht sofort mit, ohne Animation. Haptik pro Raste. Alle Drehregler haben dieselbe Mechanik,
/// auch die kleinen: Die Trefferflaeche ist groesser als die gezeichnete Scheibe.
struct EncoderWidget: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget

    private enum Mode { case rotate, vertical }
    @State private var mode: Mode?
    @State private var lastAngle = 0.0
    @State private var totalAngle = 0.0
    @State private var hapticAngle = 0.0
    @State private var sentSteps = 0
    @State private var startValue = 0.0
    @State private var startY: CGFloat = 0
    @State private var active = false
    /// Sichtbarer Zeigerwinkel fuer Relativ-Encoder (bleibt nach dem Loslassen stehen).
    @State private var pointer = 0.0
    private let stepAngle = 10 * Double.pi / 180
    private let detentAngle = 8 * Double.pi / 180
    private let pointsPerStep: CGFloat = 12
    private let absoluteSpan = 1.5 * Double.pi
    /// Zusaetzliche Trefferflaeche ueber den Rand hinaus.
    private let slop: CGFloat = 10

    var body: some View {
        let absolute = widget.target.isFaderLike
        let value = model.faderValues[widget.id] ?? 0
        let turn = model.lastTurn[widget.id]
        let compact = widget.title.hasPrefix("~")
        let dot = widget.title.hasPrefix("~Dot")
        VStack(spacing: 4) {
            if !compact {
                MiniDisplay(title: widget.title, value: absolute ? value : nil, color: Theme.encoderColors[0])
                    .overlay(alignment: .bottomLeading) {
                        if !absolute, let t = turn {
                            Text(t > 0 ? "+\(t)" : "\(t)").font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.text).padding(.horizontal, 4).padding(.bottom, 3)
                        }
                    }
            }
            GeometryReader { geo in
                let d = min(geo.size.width, geo.size.height)
                let big = !compact || widget.title.hasPrefix("~Enc")
                let pointerDegrees = absolute ? -135 + 270 * value : pointer * 180 / .pi
                ZStack {
                    if dot { DotDisc() }
                    else if big { EncoderDisc(d: d, active: active, silver: widget.title.hasSuffix("Enc 5"), pointer: pointerDegrees) }
                    else { KnobDisc(d: d, active: active, tint: knobTint, pointer: pointerDegrees) }
                    if absolute && big {
                        Circle().trim(from: 0, to: 0.75 * value).rotation(.degrees(135))
                            .stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .frame(width: d * 0.9, height: d * 0.9)
                    }
                }
                .frame(width: d, height: d)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
                .transaction { $0.animation = nil }
                // Trefferflaeche: groesser als die Scheibe, eigene Touch-Ebene ohne Verzoegerung
                .overlay {
                    if !dot {
                        TouchSurface(
                            onBegin: { p, s in begin(p, s, absolute: absolute, value: value) },
                            onMove: { p, s in move(p, s, absolute: absolute, value: value) },
                            onEnd: { end() })
                        .frame(width: d + 2 * slop, height: d + 2 * slop)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    }
                }
            }
        }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-showcase"),
               ["~Enc 2", "~Enc 5", "~Knob A1", "~Knob A3", "~Knob A6", "~Knob B1", "~Knob B3", "~Knob B6", "~Knob K4", "~Knob K5", "~Knob L1"].contains(widget.title) { active = true }
        }
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widget.title)
        .accessibilityAdjustableAction { dir in
            if absolute { model.setValue(widget, value + (dir == .increment ? 0.05 : -0.05)) }
            else { model.turn(widget, delta: dir == .increment ? 1 : -1) }
        }
    }

    private var knobTint: Color {
        let t = widget.title
        if t.hasPrefix("~Knob L") || t == "~Knob K5" { return Color(red: 0.86, green: 0.47, blue: 0.3) }
        if t == "~Knob K4" { return Color(red: 0.35, green: 0.62, blue: 0.9) }
        if t.hasSuffix("6") { return Color(white: 0.82) }
        return Color(red: 0.36, green: 0.4, blue: 0.95)
    }

    private func begin(_ p: CGPoint, _ s: CGSize, absolute: Bool, value: Double) {
        active = true
        Haptics.tap()
        mode = nil; totalAngle = 0; hapticAngle = 0; sentSteps = 0
        startValue = value; startY = p.y
        let dx = Double(p.x - s.width / 2), dy = Double(p.y - s.height / 2)
        let r = (dx * dx + dy * dy).squareRoot()
        // Nahe der Mitte: senkrechtes Ziehen, sonst Kreisbewegung
        mode = r < Double(min(s.width, s.height)) * 0.2 ? .vertical : .rotate
        lastAngle = KnobMath.angle(x: Double(p.x), y: Double(p.y), centerX: Double(s.width / 2), centerY: Double(s.height / 2))
    }

    private func move(_ p: CGPoint, _ s: CGSize, absolute: Bool, value: Double) {
        guard active else { return }
        switch mode {
        case .rotate:
            let cx = Double(s.width / 2), cy = Double(s.height / 2)
            let dx = Double(p.x) - cx, dy = Double(p.y) - cy
            guard (dx * dx + dy * dy).squareRoot() > Double(min(s.width, s.height)) * 0.08 else { return }
            let a = KnobMath.angle(x: Double(p.x), y: Double(p.y), centerX: cx, centerY: cy)
            let delta = KnobMath.wrappedDelta(from: lastAngle, to: a)
            lastAngle = a
            apply(delta: delta, absolute: absolute)
        case .vertical:
            let dy = Double(startY - p.y)   // aufwaerts = mehr
            let target = dy / Double(pointsPerStep) * stepAngle
            apply(delta: target - totalAngle, absolute: absolute)
        case nil: break
        }
    }

    private func apply(delta: Double, absolute: Bool) {
        totalAngle += delta
        pointer += delta
        hapticAngle += delta
        while abs(hapticAngle) >= detentAngle {
            hapticAngle -= detentAngle * (hapticAngle > 0 ? 1 : -1)
            Haptics.detent()
        }
        if absolute {
            model.setValue(widget, startValue + totalAngle / absoluteSpan)
        } else {
            let n = KnobMath.newSteps(totalAngle: totalAngle, stepAngle: stepAngle, alreadySent: sentSteps)
            if n != 0 { sentSteps += n; model.turn(widget, delta: n) }
        }
    }

    private func end() { active = false; mode = nil }
}

/// Grosser Encoder: dunkler Rahmen, innen Knopf mit feinen Strichen, Zeiger oben. Aktiv: leuchtender Ring um den Knopf.
private struct EncoderDisc: View {
    let d: CGFloat
    let active: Bool
    let silver: Bool
    let pointer: Double

    var body: some View {
        let R = d / 2
        ZStack {
            // Rahmen
            Circle().fill(RadialGradient(colors: [Color(white: 0.085), Color(white: 0.055)], center: .center, startRadius: 0, endRadius: R))
            Circle().stroke(Color.white.opacity(0.07), lineWidth: 1)
            Circle().stroke(Color.black.opacity(0.8), lineWidth: R * 0.05).padding(R * 0.03)
            // Leuchtring um den Knopf, nur aktiv
            if active {
                let ring: [Color] = silver ? [Color(white: 0.95), Color(white: 0.55), Color(white: 0.9)] : [Color(red: 0.5, green: 0.82, blue: 1), Color(red: 0.14, green: 0.45, blue: 0.82), Color(red: 0.4, green: 0.76, blue: 0.98)]
                Circle().strokeBorder(AngularGradient(colors: ring + [ring[0]], center: .center), lineWidth: R * 0.24)
                    .padding(R * 0.06)
                    .shadow(color: (silver ? Color.white : Color(red: 0.2, green: 0.55, blue: 1)).opacity(0.55), radius: R * 0.16)
            }
            // Zeiger auf dem Rahmen
            Capsule().fill(.white.opacity(0.92)).frame(width: max(2, R * 0.04), height: R * 0.11)
                .offset(y: -R * 0.8)
            // Knopf mit Strichen, dreht mit
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(white: 0.17), Color(white: 0.085)], startPoint: .top, endPoint: .bottom))
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 1)
                ForEach(0..<36, id: \.self) { i in
                    Rectangle().fill(.white.opacity(i % 3 == 0 ? 0.2 : 0.1)).frame(width: 0.9, height: R * 0.07)
                        .offset(y: -R * 0.55).rotationEffect(.degrees(Double(i) * 10))
                }
                Capsule().fill(.white).frame(width: max(2, R * 0.04), height: R * 0.13).offset(y: -R * 0.4)
            }
            .rotationEffect(.degrees(pointer))
            .frame(width: R * 1.34, height: R * 1.34)
            .shadow(color: .black.opacity(0.7), radius: R * 0.05, y: 1)
        }
    }
}

/// Kleiner Knopf: flache dunkle Scheibe mit kurzem weissen Strich. Aktiv: dueuner farbiger Ring.
private struct KnobDisc: View {
    let d: CGFloat
    let active: Bool
    let tint: Color
    let pointer: Double

    var body: some View {
        let R = d / 2
        ZStack {
            Circle().fill(Color(white: 0.13))
            Circle().stroke(active ? tint : Color.white.opacity(0.07), lineWidth: active ? 1.6 : 1)
                .shadow(color: tint.opacity(active ? 0.5 : 0), radius: 3)
            Capsule().fill(.white.opacity(0.95)).frame(width: max(1.6, R * 0.09), height: R * 0.34)
                .offset(y: -R * 0.5)
                .rotationEffect(.degrees(pointer))
        }
        .padding(1)
    }
}

/// Kleine runde Taste neben einem Encoder (Zierde wie am Pult, ohne Funktion).
private struct DotDisc: View {
    var body: some View {
        Circle().fill(Color(white: 0.2))
            .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
            .padding(2)
    }
}

// MARK: Level-Rad

/// Senkrechte Metallrolle in dunklem Rahmen. Waagerechte feine Rillen laufen beim Wischen mit, Mitte hell, oben und unten dunkel.
/// Bei MA3 sendet jede Raste "At + n" bzw. "At - n".
struct LevelWheel: View {
    @Environment(AppModel.self) private var model
    var widget: PanelWidget?
    @State private var phase: CGFloat = 0
    @State private var lastY: CGFloat = 0
    @State private var carry: CGFloat = 0
    @State private var active = false
    private let pitch: CGFloat = 7

    var body: some View {
        GeometryReader { g in
            let ph = phase
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(white: 0.1))
                RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.white.opacity(active ? 0.28 : 0.1), lineWidth: 1)
                Canvas { ctx, size in
                    let inset: CGFloat = 5
                    let rect = CGRect(x: inset, y: inset, width: size.width - 2 * inset, height: size.height - 2 * inset)
                    let body = Path(roundedRect: rect, cornerRadius: 4)
                    // Zylinder: oben und unten dunkel, Mitte hell
                    ctx.fill(body, with: .linearGradient(Gradient(stops: [
                        .init(color: Color(white: 0.1), location: 0),
                        .init(color: Color(white: 0.36), location: 0.22),
                        .init(color: Color(white: 0.62), location: 0.5),
                        .init(color: Color(white: 0.36), location: 0.78),
                        .init(color: Color(white: 0.1), location: 1)]),
                        startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))
                    ctx.clip(to: body)
                    // Rillen: dunkle Linie mit heller Kante darunter, wandern mit der Drehung
                    let off = ph.truncatingRemainder(dividingBy: pitch)
                    var y = rect.minY - pitch + off
                    while y < rect.maxY + pitch {
                        var line = Path(); line.move(to: CGPoint(x: rect.minX, y: y)); line.addLine(to: CGPoint(x: rect.maxX, y: y))
                        ctx.stroke(line, with: .color(.black.opacity(0.5)), lineWidth: 1.3)
                        var hi = Path(); hi.move(to: CGPoint(x: rect.minX, y: y + 1.6)); hi.addLine(to: CGPoint(x: rect.maxX, y: y + 1.6))
                        ctx.stroke(hi, with: .color(.white.opacity(0.18)), lineWidth: 0.8)
                        y += pitch
                    }
                    // Seitliche Rundung
                    ctx.fill(body, with: .linearGradient(Gradient(colors: [.black.opacity(0.5), .clear, .clear, .black.opacity(0.5)]),
                                                         startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
                }
            }
            .overlay {
                TouchSurface(
                    onBegin: { p, _ in active = true; lastY = p.y; carry = 0; Haptics.tap() },
                    onMove: { p, _ in
                        let dy = p.y - lastY; lastY = p.y
                        phase += dy; carry += dy
                        // Aufwaerts = mehr
                        while abs(carry) >= pitch {
                            let step = carry > 0 ? -1 : 1
                            carry -= pitch * (carry > 0 ? 1 : -1)
                            Haptics.detent()
                            if let w = widget { model.turn(w, delta: step) }
                        }
                    },
                    onEnd: { active = false; carry = 0 })
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .transaction { $0.animation = nil }
        .accessibilityLabel("Level-Rad")
        .accessibilityAdjustableAction { dir in
            if let w = widget { model.turn(w, delta: dir == .increment ? 1 : -1) }
        }
    }
}
