import SwiftUI
import GrandOSCCore

/// Masse des Designsystems (DESIGN.md).
enum Metric {
    /// Unter dieser Inhaltshoehe wird nebeneinander statt uebereinander gebaut.
    static let flat: CGFloat = 400
    static let gap: CGFloat = 8
    static let radius: CGFloat = 10
    static let touch: CGFloat = 48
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
    var onDown: () -> Void = {}
    var onUp: () -> Void = {}
    @State private var pressed = false

    var body: some View {
        let color = tint ?? theme.palette.accent
        let filled = pressed || lit || strong
        Group {
            if let symbol { Image(systemName: symbol) } else { Text(verbatim: title) }
        }
            .font(.pad()).lineLimit(1).minimumScaleFactor(0.55).padding(.horizontal, 4)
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
        Text(verbatim: model.names[id] ?? fallback)
            .font(.pad(.caption)).lineLimit(1).minimumScaleFactor(0.6)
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
                .font(.pad().monospacedDigit())
                .foregroundStyle(known && value > 0 ? tint : theme.palette.legend.opacity(0.45))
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
                        RoundedRectangle(cornerRadius: Metric.radius)
                            .strokeBorder(theme.palette.legend.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [4, 5]))
                        Text("Halten").font(.pad(.caption2)).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(theme.palette.legend.opacity(0.7))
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
        .accessibilityLabel(Text(verbatim: model.names[id] ?? id))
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
            Text(verbatim: title).font(.pad(.footnote)).lineLimit(1)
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
