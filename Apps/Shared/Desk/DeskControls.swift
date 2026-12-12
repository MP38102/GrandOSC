import SwiftUI
import GrandOSCCore

extension ConsoleColor {
    var swiftUI: Color { Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255) }
}

/// Taste, die Druecken und Loslassen getrennt meldet (fuer Flash).
struct DeskKey: View {
    @Environment(ThemeStore.self) private var theme
    let title: String
    var tint: Color?
    var lit = false
    var onDown: () -> Void = {}
    var onUp: () -> Void = {}
    @State private var pressed = false

    var body: some View {
        let color = tint ?? theme.palette.accent
        Text(verbatim: title)
            .font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(theme.palette.legend)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(pressed ? color.opacity(0.55) : theme.palette.key, in: RoundedRectangle(cornerRadius: 6))
            .overlay(alignment: .bottom) {
                Capsule().fill(color.opacity(lit || pressed ? 1 : 0.35)).frame(height: 2).padding(.horizontal, 8).padding(.bottom, 3)
            }
            .overlay {
                TouchSurface(onBegin: { _, _ in pressed = true; onDown() }, onMove: { _, _ in },
                             onEnd: { pressed = false; onUp() })
            }
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onDown(); onUp() }
    }
}

/// Senkrechter Fader mit relativem Ziehen: Antippen springt nicht.
struct DeskFader: View {
    @Environment(ThemeStore.self) private var theme
    let title: String
    let caption: String
    var tint: Color
    /// Pegel vom Pult, nil wenn unbekannt.
    var feedback: Double?
    var onChange: (Double) -> Void

    @State private var dragged: Double?
    @State private var start: (y: CGFloat, value: Double)?
    @State private var lastStep = -1

    private var value: Double { dragged ?? feedback ?? 0 }

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: caption).font(.system(size: 10, weight: .medium)).lineLimit(1).foregroundStyle(theme.palette.legend)
            GeometryReader { g in
                let cap: CGFloat = 26
                let travel = max(g.size.height - cap, 1)
                ZStack(alignment: .top) {
                    Capsule().fill(theme.palette.groove).frame(width: 8)
                    VStack { Spacer(minLength: 0); Capsule().fill(tint).frame(width: 4, height: travel * value) }
                        .padding(.bottom, cap / 2)
                    RoundedRectangle(cornerRadius: 4).fill(theme.palette.key)
                        .overlay(Rectangle().fill(tint).frame(height: 2))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.18)))
                        .frame(width: min(g.size.width - 6, 44), height: cap)
                        .offset(y: travel * (1 - value))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .overlay {
                    TouchSurface(
                        onBegin: { p, _ in start = (p.y, value) },
                        onMove: { p, _ in
                            guard let start else { return }
                            set(start.value + Double((start.y - p.y) / travel))
                        },
                        onEnd: { start = nil; dragged = nil })
                }
            }
            Text(verbatim: "\(title)  \(Int((value * 100).rounded()))").font(.system(size: 10).monospacedDigit()).opacity(0.7)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "\(caption) \(title)"))
        .accessibilityValue(Text(verbatim: "\(Int(value * 100))"))
        .accessibilityAdjustableAction { set(value + ($0 == .increment ? 0.05 : -0.05)); dragged = nil }
    }

    /// Nur bei spuerbarer Aenderung senden (Schritte zu 0,5 Prozent).
    private func set(_ v: Double) {
        let v = min(max(v, 0), 1)
        dragged = v
        let step = Int((v * 200).rounded())
        guard step != lastStep else { return }
        lastStep = step
        onChange(v)
    }
}
