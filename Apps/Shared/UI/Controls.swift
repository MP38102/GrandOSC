import SwiftUI
import GrandOSCCore
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Masse des Designsystems (DESIGN.md).
enum Metric {
    static let gap: CGFloat = 8
    static let radius: CGFloat = 10
    static let touch: CGFloat = 48
}

private struct CompactKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Wenig Hoehe (iPhone quer): Tasten und Reihen werden niedriger, Beschriftungen kuerzer.
    var padCompact: Bool {
        get { self[CompactKey.self] }
        set { self[CompactKey.self] = newValue }
    }
}

extension Font {
    /// Skaliert mit der Textgroesse des Systems.
    static func pad(_ style: TextStyle = .subheadline) -> Font { .system(style, design: .rounded, weight: .semibold) }
}

/// Die eine Taste der App: meldet Druecken und Loslassen getrennt.
struct PadKey: View {
    @Environment(ThemeStore.self) private var theme
    let title: String
    /// SF Symbol statt Text; `title` bleibt der Name fuer VoiceOver.
    var symbol: String?
    var tint: Color?
    var lit = false
    /// Hauptaktion (Please, Go): gefuellt.
    var strong = false
    /// Symbol und Name untereinander (Eingabetasten). Bei wenig Hoehe nur das Symbol.
    var labeled = false
    /// Feste Schriftgroesse (Pultansicht mit sehr kleinen Tasten), sonst Textstil.
    var fontSize: CGFloat?
    @Environment(\.padCompact) private var compact
    var onDown: () -> Void = {}
    var onUp: () -> Void = {}
    @State private var pressed = false

    var body: some View {
        let color = tint ?? theme.palette.accent
        let filled = pressed || lit || strong
        Group {
            if let symbol, labeled {
                // Symbol und Name immer zusammen: bei wenig Hoehe (iPhone quer) nebeneinander, sonst untereinander.
                let content = Group {
                    Image(systemName: symbol).font(.system(size: compact ? 12 : 17, weight: .semibold))
                    if title.count > 1 {
                        Text(verbatim: title).font(.system(size: 11, weight: .semibold, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.4).allowsTightening(true)
                    }
                }
                if compact { HStack(spacing: 3) { content } } else { VStack(spacing: 2) { content } }
            } else if let symbol { Image(systemName: symbol) } else { Text(verbatim: title).multilineTextAlignment(.center) }
        }
            .font(fontSize.map { .system(size: $0, weight: .semibold, design: .rounded) } ?? .pad())
            .lineLimit(fontSize == nil ? 1 : 2).minimumScaleFactor(fontSize == nil ? 0.55 : 0.5)
            .padding(.horizontal, fontSize == nil ? 4 : 1)
            .foregroundStyle(filled ? Color.black.opacity(0.85) : tint == Theme.error ? Theme.error : theme.palette.legend)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(filled ? color.opacity(pressed ? 0.75 : 1) : theme.palette.key, in: RoundedRectangle(cornerRadius: Metric.radius))
            .overlay(RoundedRectangle(cornerRadius: Metric.radius).strokeBorder(color.opacity(filled ? 0 : 0.28)))
            .scaleEffect(pressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.12), value: pressed)
            .overlay {
                TouchSurface(onBegin: { _, _ in pressed = true; onDown() }, onMove: { _, _ in },
                             onEnd: { pressed = false; onUp() })
            }
            #if os(iOS)
            .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, now in now }
            #endif
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onDown(); onUp() }
    }
}

/// Klebestreifen wie am echten Pult: Name in eigener Farbe, lange druecken benennt um.
struct TapeLabel: View {
    @Environment(AppModel.self) private var model
    let id: String
    let fallback: String
    let tint: Color
    @State private var editing = false
    @State private var draft = ""

    var body: some View {
        Text(verbatim: model.displayName(id) ?? fallback)
            .font(.pad(.caption)).lineLimit(1).minimumScaleFactor(0.4).allowsTightening(true)
            .foregroundStyle(Color.black.opacity(0.85))
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(tint, in: RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
            .onLongPressGesture { rename() }
            .contextMenu { Button("Umbenennen") { rename() } }
            .alert("Name", isPresented: $editing) {
                TextField("Name", text: $draft)
                Button("Sichern") { model.rename(id, to: draft) }
                Button("Abbrechen", role: .cancel) {}
            }
    }

    private func rename() { draft = model.displayName(id) ?? ""; editing = true }
}

/// Senkrechter Fader. Beruehren allein sendet nie einen Sprung:
/// unbekannter Stand wird erst durch Halten uebernommen, bekannter Stand per Pickup oder relativ.
struct LevelFader: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    let id: String
    let tint: Color
    @State private var touch: FaderTouch?
    @State private var finger = 0.0
    @State private var hold: Task<Void, Never>?
    @State private var confirm: Double?

    private var level: Double? { model.levels[id] }
    private var isMaster: Bool { id.hasPrefix("m:") }

    var body: some View {
        let value = level ?? 0
        let known = level != nil
        VStack(spacing: 4) {
            Text(verbatim: known ? "\(Int((value * 100).rounded()))" : "?")
                .font(.pad().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(known && value > 0 ? tint : theme.palette.legend.opacity(known ? 0.6 : 0.8))
            GeometryReader { g in
                let cap: CGFloat = min(44, g.size.height * 0.3)
                let travel = max(g.size.height - cap, 1)
                let width = min(g.size.width, 60)
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: Metric.radius).fill(theme.palette.groove)
                    if known {
                        RoundedRectangle(cornerRadius: Metric.radius).fill(tint.opacity(0.35))
                            .frame(height: cap / 2 + travel * value)
                        RoundedRectangle(cornerRadius: 8).fill(theme.palette.key)
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tint.opacity(value > 0 ? 1 : 0.4), lineWidth: 1.5))
                            .overlay(Capsule().fill(value > 0 ? tint : theme.palette.legend.opacity(0.5)).frame(height: 3).padding(.horizontal, 8))
                            .frame(height: cap)
                            .offset(y: -travel * value)
                    } else {
                        // Stand unbekannt: normale Bahn, Kappe unten mit gestricheltem Rand. Nicht ausgegraut, nur ehrlich.
                        RoundedRectangle(cornerRadius: 8).fill(theme.palette.key)
                            .overlay(RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(tint.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
                            .overlay(Capsule().fill(tint.opacity(0.7)).frame(height: 3).padding(.horizontal, 8))
                            .frame(height: cap)
                        Text("Halten").font(.pad(.caption2)).lineLimit(1).minimumScaleFactor(0.4).allowsTightening(true)
                            .foregroundStyle(theme.palette.legend.opacity(0.85))
                            .frame(maxHeight: .infinity)
                    }
                    // Pickup noch nicht erreicht: zeigen, wo der Finger steht.
                    if let touch, known, !touch.grabbed, model.faderMode == .pickup {
                        Capsule().fill(theme.palette.legend).frame(height: 2).offset(y: -(cap / 2 + travel * finger))
                    }
                }
                .frame(width: width)
                .frame(maxWidth: .infinity)
                .overlay {
                    TouchSurface(
                        onBegin: { p, _ in
                            if model.learning { model.learn(id); return }
                            finger = position(p.y, cap: cap, travel: travel)
                            touch = FaderTouch(mode: model.faderMode, known: level, start: finger)
                            if level == nil || isMaster { startHold() }
                        },
                        onMove: { p, _ in
                            guard var t = touch else { return }
                            finger = position(p.y, cap: cap, travel: travel)
                            if abs(finger - t.start) > 0.04 { hold?.cancel() }
                            if let v = t.move(to: finger) { model.setLevel(id, v) }
                            touch = t
                        },
                        onEnd: { hold?.cancel(); touch = nil })
                }
                .overlay { LearnMark(id: id) }
            }
        }
        .alert("Master setzen?", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button("Setzen", role: .destructive) { if let v = confirm { model.rampLevel(id, to: v) } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(verbatim: "\(level.map { "\(Int(($0 * 100).rounded())) %" } ?? "?") -> \(Int(((confirm ?? 0) * 100).rounded())) %")
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: model.displayName(id) ?? id))
        .accessibilityValue(Text(verbatim: level.map { "\(Int($0 * 100))" } ?? "?"))
        .accessibilityAdjustableAction { direction in
            if let level { model.setLevel(id, level + (direction == .increment ? 0.05 : -0.05)) }
        }
        .accessibilityAction(named: Text("Auf 0 übernehmen")) { if level == nil { model.setLevel(id, 0) } }
    }

    private func position(_ y: CGFloat, cap: CGFloat, travel: CGFloat) -> Double {
        min(max(Double(1 - (y - cap / 2) / travel), 0), 1)
    }

    /// Bewusste Uebernahme: Finger ruhig halten setzt den Wert an diese Stelle. Beim Master mit Rueckfrage.
    private func startHold() {
        hold?.cancel()
        let target = finger
        hold = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, model.isConnected else { return }
            touch = nil
            if isMaster { confirm = target } else { model.setLevel(id, target) }
        }
    }
}

/// Markierung im MIDI-Lernmodus.
struct LearnMark: View {
    @Environment(AppModel.self) private var model
    let id: String
    var body: some View {
        if model.learning {
            RoundedRectangle(cornerRadius: Metric.radius)
                .strokeBorder(model.learnTarget == id ? Theme.ok : Theme.edit,
                              style: StrokeStyle(lineWidth: 2, dash: model.midiBindings[id] == nil ? [5, 4] : []))
                .allowsHitTesting(false)
        }
    }
}

/// Drehgeber: senkrecht ziehen.
struct Knob: View {
    @Environment(ThemeStore.self) private var theme
    let title: String
    var subtitle: String?
    let tint: Color
    var onStep: (Int) -> Void
    /// Kurzes Antippen ohne Drehen (Chimp: Encoder-Taste).
    var onTap: (() -> Void)?
    @State private var moved = false
    @State private var lastY: CGFloat?
    /// Aufsummierte Raststeps aus dem Modell, damit auch das Jog-Rad den Ring bewegt.
    var ticks = 0

    var body: some View {
        VStack(spacing: title.isEmpty ? 0 : 6) {
            ZStack {
                Circle().fill(theme.palette.groove)
                // Aeusserer Ring: Zuordnung (Farbe der Gruppe). Innerer Ring: Stellung, laeuft mit jedem Schritt mit.
                Circle().strokeBorder(tint.opacity(0.35), lineWidth: title.isEmpty ? 3 : 5)
                Circle().trim(from: 0, to: max(KnobMath.ringFraction(steps: ticks, perRevolution: 30), 0.02))
                    .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(11)
                Circle().strokeBorder(theme.palette.legend.opacity(0.12), lineWidth: 2).padding(11)
                Circle().fill(theme.palette.key).padding(22)
                GeometryReader { g in
                    Capsule().fill(theme.palette.legend)
                        .frame(width: 4, height: g.size.height * 0.18)
                        .position(x: g.size.width / 2, y: g.size.height * 0.25)
                        .rotationEffect(.degrees(Double(ticks) * 12))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                TouchSurface(
                    onBegin: { p, _ in lastY = p.y; moved = false },
                    onMove: { p, _ in
                        guard let last = lastY else { return }
                        let steps = Int((last - p.y) / 8)
                        guard steps != 0 else { return }
                        lastY = p.y
                        moved = true
                        step(steps)
                    },
                    onEnd: { lastY = nil; if !moved { onTap?() } })
            }
            if !title.isEmpty { Text(verbatim: title).font(.pad(.footnote)).lineLimit(1).minimumScaleFactor(0.7) }
            if let subtitle {
                Text(verbatim: subtitle).font(.system(.caption2, design: .monospaced)).lineLimit(1)
                    .foregroundStyle(tint)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
    }

    private func step(_ n: Int) {
        onStep(n)
    }
}

/// Nur anzeigen: senkrechter Pegel fuer die Uebersicht.
struct LevelMeter: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    let id: String
    let tint: Color

    var body: some View {
        let value = model.levels[id]
        VStack(spacing: 2) {
            Text(verbatim: value.map { "\(Int(($0 * 100).rounded()))" } ?? "-")
                .font(.pad(.caption).monospacedDigit())
                .foregroundStyle((value ?? 0) > 0 ? tint : theme.palette.legend.opacity(0.6))
            GeometryReader { g in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 6).fill(theme.palette.groove)
                    RoundedRectangle(cornerRadius: 6).fill(tint.opacity(value == nil ? 0.15 : 0.8))
                        .frame(height: g.size.height * (value ?? 0))
                }
                .frame(width: min(g.size.width, 28)).frame(maxWidth: .infinity)
            }
        }
        .animation(.snappy(duration: 0.15), value: value)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: model.displayName(id) ?? id))
        .accessibilityValue(Text(verbatim: value.map { "\(Int($0 * 100))" } ?? "?"))
    }
}

/// XY-Flaeche fuer Pan und Tilt (0...1). Sendet nur, solange der Finger liegt und die Flaeche freigegeben ist.
struct XYPad: View {
    @Environment(ThemeStore.self) private var theme
    var armed: Bool
    var onMove: (Double, Double) -> Void
    @State private var point: CGPoint?
    @State private var last = Date.distantPast

    var body: some View {
        GeometryReader { g in
            ZStack {
                RoundedRectangle(cornerRadius: Metric.radius).fill(theme.palette.groove)
                RoundedRectangle(cornerRadius: Metric.radius).strokeBorder(theme.palette.accent.opacity(armed ? 0.8 : 0.2))
                Path { p in
                    p.move(to: CGPoint(x: g.size.width / 2, y: 0)); p.addLine(to: CGPoint(x: g.size.width / 2, y: g.size.height))
                    p.move(to: CGPoint(x: 0, y: g.size.height / 2)); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height / 2))
                }
                .stroke(theme.palette.legend.opacity(0.12))
                if let point { Circle().fill(theme.palette.accent).frame(width: 22, height: 22).position(point) }
                if !armed {
                    Text("Gesperrt").font(.pad(.caption)).foregroundStyle(theme.palette.legend.opacity(0.6))
                }
            }
            .overlay {
                TouchSurface(
                    onBegin: { p, s in update(p, s) },
                    onMove: { p, s in update(p, s) },
                    onEnd: { point = nil })
                .allowsHitTesting(armed)
            }
        }
    }

    private func update(_ p: CGPoint, _ size: CGSize) {
        let x = min(max(p.x / max(size.width, 1), 0), 1), y = min(max(1 - p.y / max(size.height, 1), 0), 1)
        point = CGPoint(x: x * size.width, y: (1 - y) * size.height)
        // Hoechstens etwa 20 Nachrichten pro Sekunde.
        guard Date().timeIntervalSince(last) > 0.05 else { return }
        last = Date()
        onMove(x, y)
    }
}

extension Color {
    /// sRGB-Anteile 0...1.
    var rgb: (r: Double, g: Double, b: Double) {
        #if os(iOS)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
        #else
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
        #endif
    }
}

/// Jog-Rad: im Kreis ziehen dreht den gewaehlten Encoder, je 12 Grad eine Raste.
struct JogWheel: View {
    @Environment(ThemeStore.self) private var theme
    let tint: Color
    var onStep: (Int) -> Void
    @State private var lastAngle: Double?
    @State private var total = 0.0
    @State private var sent = 0
    @State private var shown = 0.0

    private static let step = 12.0 * .pi / 180

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            ZStack {
                Circle().fill(theme.palette.groove)
                Circle().strokeBorder(tint.opacity(0.5), lineWidth: 6)
                ForEach(0..<24, id: \.self) { i in
                    Capsule().fill(theme.palette.legend.opacity(i % 6 == 0 ? 0.6 : 0.25))
                        .frame(width: 3, height: side * 0.06)
                        .offset(y: -side * 0.38)
                        .rotationEffect(.degrees(Double(i) * 15 + shown))
                }
                Circle().fill(theme.palette.key).padding(side * 0.2)
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: side * 0.14))
                    .foregroundStyle(theme.palette.legend.opacity(0.5))
            }
            .frame(width: side, height: side).position(x: g.size.width / 2, y: g.size.height / 2)
            .overlay {
                TouchSurface(
                    onBegin: { p, _ in lastAngle = angle(p, g.size); total = 0; sent = 0 },
                    onMove: { p, _ in
                        guard let last = lastAngle else { return }
                        let a = angle(p, g.size)
                        let d = KnobMath.wrappedDelta(from: last, to: a)
                        lastAngle = a
                        total += d
                        shown += d * 180 / .pi
                        let n = KnobMath.newSteps(totalAngle: total, stepAngle: Self.step, alreadySent: sent)
                        if n != 0 { sent += n; onStep(n) }
                    },
                    onEnd: { lastAngle = nil })
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Jog-Rad"))
        .accessibilityAdjustableAction { onStep($0 == .increment ? 1 : -1) }
    }

    private func angle(_ p: CGPoint, _ size: CGSize) -> Double {
        KnobMath.angle(x: p.x, y: p.y, centerX: size.width / 2, centerY: size.height / 2)
    }
}
