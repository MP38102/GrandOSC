import SwiftUI
import GrandOSCCore

private struct WidgetCard<Content: View>: View {
    let title: String?
    let subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 4) {
            if let title {
                Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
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
    /// Nur Anordnung: das Element hat am Pult keine belegte Funktion und wird gedaempft gezeigt.
    private var unbound: Bool { widget.target == .none && widget.kind != .label && !model.layoutEditorEnabled }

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
        .allowsHitTesting(!model.editMode && !unbound)
        .compositingGroup()
        // Getrenntes Pult: Elemente sichtbar gedaempft, damit nie der Eindruck entsteht, sie wirkten.
        .opacity(unbound ? 0.4 : (model.isConnected || model.editMode ? 1 : 0.55))
        .saturation(model.isConnected || model.editMode || unbound ? (unbound ? 0.2 : 1) : 0.3)
        .animation(.easeOut(duration: 0.2), value: model.isConnected)
    }
}

struct FaderWidget: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget

    var body: some View {
        let value = model.faderValues[widget.id] ?? 0
        let live = value > 0.001
        WidgetCard(title: widget.title, subtitle: model.labels[widget.id]) {
            GeometryReader { geo in
                let cap = min(56, max(36, geo.size.height * 0.28))
                let travel = max(geo.size.height - cap, 1)
                let capY = (1 - CGFloat(value)) * travel
                ZStack(alignment: .top) {
                    // Skala links und rechts vom Kanal: 0, 25, 50, 75, 100
                    ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { f in
                        let y = (1 - CGFloat(f)) * travel + cap / 2
                        let long = f == 0 || f == 0.5 || f == 1
                        HStack(spacing: 22) {
                            Rectangle().fill(Theme.textMuted.opacity(0.55)).frame(width: long ? 8 : 5, height: 1)
                            Rectangle().fill(Theme.textMuted.opacity(0.55)).frame(width: long ? 8 : 5, height: 1)
                        }
                        .offset(y: y - 0.5)
                        .frame(maxWidth: .infinity)
                    }
                    // Kanal mit Pegelfuellung bis zur Kappenmitte
                    RoundedRectangle(cornerRadius: 6).fill(Theme.background)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
                        .frame(width: 12, height: travel + cap)
                        .overlay(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 6).fill(Theme.accent.opacity(0.4))
                                .frame(width: 12, height: max(0, CGFloat(value) * travel + cap / 2))
                        }
                        .frame(maxWidth: .infinity)
                    if let c = model.confirmedValues[widget.id] {
                        Rectangle().fill(Theme.ok).frame(width: 30, height: 3)
                            .offset(y: (1 - CGFloat(c)) * travel + cap / 2 - 1.5)
                            .accessibilityHidden(true)
                    }
                    // Kappe: grau im Nullstand, bernstein sobald Pegel anliegt; drei Griffrillen, mittige Marke
                    RoundedRectangle(cornerRadius: 9)
                        .fill(LinearGradient(colors: live ? [Theme.accent, Theme.accent.opacity(0.82)]
                                                          : [Color(red: 0.26, green: 0.29, blue: 0.34), Color(red: 0.19, green: 0.21, blue: 0.25)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(live ? 0.25 : 0.1), lineWidth: 1))
                        .overlay {
                            VStack(spacing: cap > 44 ? 5 : 4) {
                                ForEach(0..<3, id: \.self) { i in
                                    Rectangle().fill(.black.opacity(i == 1 ? 0.75 : 0.28)).frame(height: i == 1 ? 2 : 1)
                                }
                            }
                            .padding(.horizontal, 10)
                        }
                        .frame(width: min(geo.size.width, 68), height: cap)
                        .offset(y: capY)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    model.setValue(widget, 1 - (g.location.y - cap / 2) / travel)
                })
            }
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: 20, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(live ? Theme.text : Theme.textMuted)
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
        let active = model.pressedStates[widget.id] ?? false
        // Drei Zustaende: Ruhe, Finger drauf, Pult meldet aktiv (LED).
        let ledOn = down || active
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(down ? Theme.surfaceRaised.opacity(1.25) : (active ? Theme.accent.opacity(0.16) : Theme.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .stroke(active ? Theme.accent : (down ? Theme.text.opacity(0.5) : Theme.line), lineWidth: active ? 2 : 1))
            VStack(spacing: 6) {
                Capsule().fill(ledOn ? (active ? Theme.accent : Theme.text) : Theme.line)
                    .frame(width: 28, height: 5)
                    .shadow(color: active ? Theme.accent.opacity(0.9) : .clear, radius: 5)
                Spacer(minLength: 0)
                Text(widget.title).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                if let l = model.labels[widget.id] {
                    Text(l).font(.system(size: 11)).foregroundStyle(Theme.textMuted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10).padding(.horizontal, 6)
        }
        .scaleEffect(down ? 0.97 : 1)
        .animation(.easeOut(duration: 0.08), value: down)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widget.title)
        .accessibilityValue(active ? "aktiv" : "")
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
                    // Bogen 270 Grad: Spur, bei absoluten Zielen mit Fuellung bis zum Wert; relativ mit Rastpunkten
                    Circle().trim(from: 0, to: 0.75).rotation(.degrees(135))
                        .stroke(Theme.line, style: StrokeStyle(lineWidth: max(4, d * 0.07), lineCap: .round))
                        .padding(d * 0.04)
                    if absolute {
                        Circle().trim(from: 0, to: 0.75 * value).rotation(.degrees(135))
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: max(4, d * 0.07), lineCap: .round))
                            .padding(d * 0.04)
                    } else {
                        ForEach(0..<13, id: \.self) { i in
                            Circle().fill(Theme.textMuted.opacity(0.6)).frame(width: 3, height: 3)
                                .offset(y: -d * 0.46).rotationEffect(.degrees(-135 + Double(i) * 22.5))
                        }
                    }
                    Circle().fill(LinearGradient(colors: [Color(red: 0.26, green: 0.29, blue: 0.34), Theme.surfaceRaised],
                                                 startPoint: .top, endPoint: .bottom))
                        .overlay(Circle().stroke(.white.opacity(0.1), lineWidth: 1))
                        .padding(d * 0.2)
                    Capsule().fill(absolute && value > 0.001 ? Theme.accent : Theme.text)
                        .frame(width: 4, height: d * 0.2)
                        .offset(y: -d * 0.17).rotationEffect(angle)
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
