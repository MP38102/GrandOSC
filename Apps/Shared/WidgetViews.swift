import SwiftUI
import GrandOSCCore

private struct WidgetCard<Content: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.system(size: 11)).foregroundStyle(Theme.textMuted).lineLimit(1)
            content
            if let subtitle {
                Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
    }
}

/// Zeigt das Widget passend zu seiner Art. Im Edit Mode ohne Bedienung (Hit-Testing aus).
struct WidgetContentView: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget

    var body: some View {
        Group {
            switch widget.kind {
            case .fader: FaderWidget(widget: widget)
            case .button: ButtonWidget(widget: widget)
            case .toggle: ToggleWidget(widget: widget)
            case .encoder: EncoderWidget(widget: widget)
            case .label: LabelWidget(widget: widget)
            }
        }
        .allowsHitTesting(!model.editMode)
    }
}

struct FaderWidget: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget

    var body: some View {
        let value = model.faderValues[widget.id] ?? 0
        WidgetCard(title: widget.title, subtitle: model.labels[widget.id]) {
            GeometryReader { geo in
                let cap = min(56, max(36, geo.size.height * 0.28))
                let travel = max(geo.size.height - cap, 1)
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceRaised).frame(width: 10)
                        .frame(maxWidth: .infinity)
                    if let c = model.confirmedValues[widget.id] {
                        Rectangle().fill(Theme.ok).frame(width: 28, height: 3)
                            .offset(y: (1 - CGFloat(c)) * travel + cap / 2)
                            .accessibilityHidden(true)
                    }
                    RoundedRectangle(cornerRadius: 10).fill(Theme.accent)
                        .frame(width: min(geo.size.width, 72), height: cap)
                        .overlay(Rectangle().fill(.black.opacity(0.5)).frame(height: 2))
                        .offset(y: (1 - CGFloat(value)) * travel)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    model.setValue(widget, 1 - (g.location.y - cap / 2) / travel)
                })
            }
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
            if let c = model.confirmedValues[widget.id] {
                Text("Pult \(Int((c * 100).rounded()))").font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.textMuted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widget.title)
        .accessibilityValue("\(Int((value * 100).rounded())) Prozent")
        .accessibilityAdjustableAction { dir in
            model.setValue(widget, value + (dir == .increment ? 0.05 : -0.05))
        }
    }
}

struct ButtonWidget: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget
    @State private var down = false

    var body: some View {
        let lit = down || (model.pressedStates[widget.id] ?? false)
        WidgetCard(title: widget.title, subtitle: model.labels[widget.id]) {
            RoundedRectangle(cornerRadius: 12)
                .fill(lit ? Theme.accent : Theme.surfaceRaised)
                .overlay(Text(widget.kind.displayName.uppercased()).font(.system(size: 13, weight: .bold))
                    .foregroundStyle(lit ? .black : Theme.text))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !down else { return }
                        down = true
                        model.press(widget, down: true)
                    }
                    .onEnded { _ in
                        down = false
                        model.press(widget, down: false)
                    })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widget.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.press(widget, down: true); model.press(widget, down: false) }
    }
}

struct ToggleWidget: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget

    var body: some View {
        let on = model.pressedStates[widget.id] ?? model.toggleStates[widget.id] ?? false
        WidgetCard(title: widget.title, subtitle: nil) {
            Button { model.tapToggle(widget) } label: {
                Capsule().fill(on ? Theme.accent : Theme.surfaceRaised)
                    .overlay(alignment: on ? .trailing : .leading) {
                        Circle().fill(on ? Color.black : Theme.textMuted).padding(4)
                            .aspectRatio(1, contentMode: .fit)
                    }
                    .frame(maxWidth: 80, maxHeight: 36)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widget.title)
        .accessibilityValue(on ? "an" : "aus")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.tapToggle(widget) }
    }
}

struct EncoderWidget: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget
    @State private var accumulated: CGFloat = 0
    @State private var startValue: Double?
    private let pointsPerStep: CGFloat = 12

    var body: some View {
        let absolute = widget.target.isFaderLike
        let value = model.faderValues[widget.id] ?? 0
        let angle = Angle.degrees(-135 + 270 * (absolute ? value : 0.5))
        WidgetCard(title: widget.title, subtitle: model.labels[widget.id]) {
            GeometryReader { geo in
                let d = min(geo.size.width, geo.size.height)
                ZStack {
                    Circle().fill(Theme.surfaceRaised)
                    Circle().stroke(Theme.line, lineWidth: 2)
                    Capsule().fill(Theme.accent).frame(width: 4, height: d * 0.28)
                        .offset(y: -d * 0.28).rotationEffect(angle)
                }
                .frame(width: d, height: d)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if absolute {
                            let s = startValue ?? value
                            startValue = s
                            model.setValue(widget, s - Double(g.translation.height) / 200)
                        } else {
                            let steps = Int((-g.translation.height / pointsPerStep).rounded(.towardZero))
                            let delta = steps - Int(accumulated)
                            if delta != 0 { accumulated = CGFloat(steps); model.turn(widget, delta: delta) }
                        }
                    }
                    .onEnded { _ in accumulated = 0; startValue = nil })
            }
            if absolute {
                Text("\(Int((value * 100).rounded()))").font(.system(size: 15, weight: .semibold).monospacedDigit())
            } else if let t = model.lastTurn[widget.id] {
                Text(t > 0 ? "+\(t)" : "\(t)").font(.system(size: 15, weight: .semibold).monospacedDigit())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widget.title)
        .accessibilityAdjustableAction { dir in
            if absolute { model.setValue(widget, value + (dir == .increment ? 0.05 : -0.05)) }
            else { model.turn(widget, delta: dir == .increment ? 1 : -1) }
        }
    }
}

struct LabelWidget: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget

    var body: some View {
        HStack(spacing: 8) {
            if widget.showsStatus {
                Circle().fill(model.statusColor).frame(width: 10, height: 10)
                Text(model.statusText).font(.system(size: 13, weight: .semibold)).lineLimit(2)
            } else {
                Text(widget.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
