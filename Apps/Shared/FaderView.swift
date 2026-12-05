import SwiftUI

/// Vertikaler Fader mit grosser Kappe (>= 56 pt) und Soll-/Ist-Anzeige.
struct FaderView: View {
    @Environment(AppModel.self) private var model
    private let trackHeight: CGFloat = 210
    private let capHeight: CGFloat = 60

    var body: some View {
        VStack(spacing: 8) {
            Text("Fader \(model.faderNumber)").font(.system(size: 11)).foregroundStyle(Theme.textMuted).lineLimit(1).fixedSize()
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceRaised).frame(width: 12)
                    .frame(maxHeight: .infinity)
                if let c = model.faderConfirmed {
                    Rectangle().fill(Theme.ok).frame(width: 26, height: 3)
                        .offset(y: yOffset(for: c) + capHeight / 2)
                        .accessibilityHidden(true)
                }
                RoundedRectangle(cornerRadius: 10)
                    .fill(Theme.accent)
                    .frame(width: 64, height: capHeight)
                    .overlay(Rectangle().fill(.black.opacity(0.5)).frame(height: 2))
                    .offset(y: yOffset(for: model.faderValue))
            }
            .frame(width: 80, height: trackHeight + capHeight)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let v = 1 - (g.location.y - capHeight / 2) / trackHeight
                model.setFader(v)
            })
            Text("\(Int((model.faderValue * 100).rounded()))")
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
            Text(model.faderConfirmed.map { "Pult: \(Int(($0 * 100).rounded()))" } ?? "Pult: -")
                .font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.textMuted).lineLimit(1).fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fader \(model.faderNumber)")
        .accessibilityValue("\(Int((model.faderValue * 100).rounded())) Prozent")
        .accessibilityAdjustableAction { dir in
            let step = 0.05
            model.setFader(model.faderValue + (dir == .increment ? step : -step))
        }
    }

    private func yOffset(for value: Double) -> CGFloat {
        (1 - CGFloat(value)) * trackHeight
    }
}

struct PadButtonView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 8) {
            Text("Taste \(model.keyNumber)").font(.system(size: 11)).foregroundStyle(Theme.textMuted).lineLimit(1).fixedSize()
            RoundedRectangle(cornerRadius: 14)
                .fill(model.keyPressed ? Theme.accent : Theme.surfaceRaised)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
                .overlay(Text("GO").font(.system(size: 20, weight: .bold))
                    .foregroundStyle(model.keyPressed ? .black : Theme.text))
                .frame(width: 110, height: 110)
                .contentShape(RoundedRectangle(cornerRadius: 14))
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in model.setKey(true) }
                    .onEnded { _ in model.setKey(false) })
            Text(model.keyConfirmed.map { $0 ? "Pult: gedrueckt" : "Pult: frei" } ?? "Pult: -")
                .font(.system(size: 11)).foregroundStyle(Theme.textMuted).lineLimit(1).fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Taste \(model.keyNumber)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.setKey(true); model.setKey(false) }
    }
}
