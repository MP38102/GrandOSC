import SwiftUI
import GrandOSCCore

/// Masse des Designsystems (DESIGN.md).
enum Metric {
    static let gap: CGFloat = 8
    static let radius: CGFloat = 10
    static let touch: CGFloat = 48
}

extension Font {
    static func pad(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .rounded) }
}

/// Die eine Taste der App: meldet Druecken und Loslassen getrennt.
struct PadKey: View {
    @Environment(ThemeStore.self) private var theme
    let title: String
    var tint: Color?
    var lit = false
    /// Hauptaktion (Please, Go): gefuellt.
    var strong = false
    var onDown: () -> Void = {}
    var onUp: () -> Void = {}
    @State private var pressed = false

    var body: some View {
        let color = tint ?? theme.palette.accent
        let filled = pressed || lit || strong
        Text(verbatim: title)
            .font(.pad(15)).lineLimit(1).minimumScaleFactor(0.55).padding(.horizontal, 4)
            .foregroundStyle(filled ? Color.black.opacity(0.85) : theme.palette.legend)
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
        Text(verbatim: model.names[id] ?? fallback)
            .font(.pad(12)).lineLimit(1).minimumScaleFactor(0.6)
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

    private func rename() { draft = model.names[id] ?? ""; editing = true }
}

/// Senkrechter Fader mit relativem Ziehen: Antippen springt nicht.
struct LevelFader: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    let id: String
    let tint: Color
    @State private var start: (y: CGFloat, value: Double)?

    private var value: Double { model.levels[id] ?? 0 }

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: "\(Int((value * 100).rounded()))")
                .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(value > 0 ? tint : theme.palette.legend.opacity(0.45))
            GeometryReader { g in
                let cap: CGFloat = min(44, g.size.height * 0.3)
                let travel = max(g.size.height - cap, 1)
                let width = min(g.size.width, 60)
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: Metric.radius).fill(theme.palette.groove)
                    RoundedRectangle(cornerRadius: Metric.radius).fill(tint.opacity(0.35))
                        .frame(height: cap / 2 + travel * value)
                    RoundedRectangle(cornerRadius: 8).fill(theme.palette.key)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tint.opacity(value > 0 ? 1 : 0.4), lineWidth: 1.5))
                        .overlay(Capsule().fill(value > 0 ? tint : theme.palette.legend.opacity(0.5)).frame(height: 3).padding(.horizontal, 8))
                        .frame(height: cap)
                        .offset(y: -travel * value)
                }
                .frame(width: width)
                .frame(maxWidth: .infinity)
                .overlay {
                    TouchSurface(
                        onBegin: { p, _ in
                            if model.learning { model.learn(id) } else { start = (p.y, value) }
                        },
                        onMove: { p, _ in
                            guard let start else { return }
                            model.setLevel(id, start.value + Double((start.y - p.y) / travel))
                        },
                        onEnd: { start = nil })
                }
                .overlay { LearnMark(id: id) }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: model.names[id] ?? id))
        .accessibilityValue(Text(verbatim: "\(Int(value * 100))"))
        .accessibilityAdjustableAction { model.setLevel(id, value + ($0 == .increment ? 0.05 : -0.05)) }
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
    let tint: Color
    var onStep: (Int) -> Void
    @State private var lastY: CGFloat?
    @State private var turn = 0.0

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(theme.palette.groove)
                Circle().strokeBorder(tint, lineWidth: 5)
                Circle().fill(theme.palette.key).padding(14)
                GeometryReader { g in
                    Capsule().fill(theme.palette.legend)
                        .frame(width: 4, height: g.size.height * 0.18)
                        .position(x: g.size.width / 2, y: g.size.height * 0.25)
                        .rotationEffect(.degrees(turn))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                TouchSurface(
                    onBegin: { p, _ in lastY = p.y },
                    onMove: { p, _ in
                        guard let last = lastY else { return }
                        let steps = Int((last - p.y) / 8)
                        guard steps != 0 else { return }
                        lastY = p.y
                        step(steps)
                    },
                    onEnd: { lastY = nil })
            }
            Text(verbatim: title).font(.pad(13)).lineLimit(1)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
    }

    private func step(_ n: Int) {
        turn += Double(n) * 12
        onStep(n)
    }
}
