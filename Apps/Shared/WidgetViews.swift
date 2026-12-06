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
            case .fader: widget.title.contains("Level") ? AnyView(LevelWheel()) : AnyView(FaderWidget(widget: widget))
            case .button: ButtonWidget(widget: widget)
            case .toggle: ToggleWidget(widget: widget)
            case .encoder: EncoderWidget(widget: widget)
            case .label: widget.title == "Display" ? AnyView(InfoDisplay()) : (widget.title == "Handrest" ? AnyView(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.55)).accessibilityHidden(true)) : widget.title == "Power" ? AnyView(PowerMark()) : AnyView(LabelWidget(widget: widget)))
            }
        }
        .allowsHitTesting(!model.editMode && !unbound && !model.mappingMode)
        .overlay { if model.mappingMode && !unbound && widget.kind != .label { MappingBadge(widget: widget) } }
        .compositingGroup()
        // Getrenntes Pult: Elemente sichtbar gedaempft, damit nie der Eindruck entsteht, sie wirkten.
        .opacity(unbound ? 0.72 : (model.isConnected || model.editMode ? 1 : 0.55))
        .saturation(model.isConnected || model.editMode || unbound ? 0.7 : 0.3)
        .animation(.easeOut(duration: 0.2), value: model.isConnected)
    }
}

/// Mini-Display wie am Pult: schwarz, Name, Pegelbalken, Zahl.
private struct MiniDisplay: View {
    let title: String
    let value: Double?
    let color: Color
    var lines: Int = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 8, weight: .semibold)).tracking(0.6)
                .foregroundStyle(color.opacity(0.95)).lineLimit(1).minimumScaleFactor(0.6)
            if let v = value {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(color.opacity(0.18))
                        Rectangle().fill(color).frame(width: g.size.width * CGFloat(min(max(v, 0), 1)))
                    }
                }
                .frame(height: 4)
                Text("\(Int((v * 100).rounded()))").font(.system(size: 10, weight: .semibold, design: .default))
                    .foregroundStyle(Theme.text.opacity(0.9))
            }
        }
        .padding(.horizontal, 4).padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.groove, lineWidth: 1))
    }
}

struct FaderWidget: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let widget: PanelWidget

    var body: some View {
        let value = model.faderValues[widget.id] ?? 0
        let live = value > 0.001
        let color = Theme.executor[(widget.rect.col / 3) % Theme.executor.count]
        let compact = widget.title.hasPrefix("~")
        let numbers = !compact || widget.title.hasSuffix("*")
        let lit = compact && widget.target != .none
        VStack(spacing: 3) {
            if !compact {
                MiniDisplay(title: model.labels[widget.id] ?? "Exec \(widget.title)", value: value, color: live ? color : Theme.silk)
            }
            GeometryReader { geo in
                let cap: CGFloat = compact ? min(46, max(30, geo.size.height * 0.17)) : min(34, max(24, geo.size.height * 0.12))
                let travel = max(geo.size.height - cap, 1)
                let capY = (1 - CGFloat(value)) * travel
                let cx = geo.size.width / 2
                ZStack(alignment: .top) {
                    // Skala mit Strichen und kleinen Zahlen
                    ForEach(0..<11, id: \.self) { n in
                        let f = Double(n) / 10
                        let y = (1 - CGFloat(f)) * travel + cap / 2
                        let major = n % 2 == 0
                        Rectangle().fill(Theme.silk.opacity(major ? 0.75 : 0.4))
                            .frame(width: major ? 7 : 4, height: 1)
                            .position(x: cx - 12, y: y)
                        if compact {
                            Rectangle().fill(Theme.silk.opacity(major ? 0.75 : 0.4))
                                .frame(width: major ? 7 : 4, height: 1)
                                .position(x: cx + 12, y: y)
                        }
                        if major && numbers {
                            Text("\(n * 10)").font(.system(size: 7).monospacedDigit()).foregroundStyle(Theme.silk.opacity(0.8))
                                .position(x: cx - 22, y: y)
                        }
                    }
                    // Schlitz und farbiger Leuchtstreifen
                    Capsule().fill(Color.black)
                        .frame(width: compact ? 12 : 6, height: travel + cap)
                        .overlay(Capsule().stroke(Color.white.opacity(0.07), lineWidth: 1))
                        .position(x: cx, y: (travel + cap) / 2)
                    // Leuchtlinie im Schlitz: durchgehend bei belegtem Executor, kraeftiger unterhalb der Kappe
                    if lit {
                        Capsule().fill(color.opacity(0.55))
                            .frame(width: 4, height: max(0, travel + cap - 10))
                            .shadow(color: color.opacity(0.6), radius: 5)
                            .position(x: cx, y: (travel + cap) / 2)
                        if live {
                            Capsule().fill(color)
                                .frame(width: 4, height: max(0, CGFloat(value) * travel + cap / 2 - 4))
                                .shadow(color: color.opacity(0.9), radius: 6)
                                .position(x: cx, y: (travel + cap) - max(0, CGFloat(value) * travel + cap / 2 - 4) / 2 - 2)
                        }
                    } else if !compact && live {
                        Rectangle().fill(color).frame(width: 2, height: max(0, CGFloat(value) * travel + cap / 2))
                            .shadow(color: color.opacity(0.8), radius: 3)
                            .position(x: cx + 6, y: (travel + cap) - max(0, CGFloat(value) * travel + cap / 2) / 2)
                    }
                    if let c = model.confirmedValues[widget.id] {
                        Rectangle().fill(Theme.ok).frame(width: 14, height: 2)
                            .position(x: cx + 14, y: (1 - CGFloat(c)) * travel + cap / 2)
                            .accessibilityHidden(true)
                    }
                    // Kappe: schwarzer Gummiknopf mit hellem Indexstrich
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: [Color(red: 0x4A/255, green: 0x4B/255, blue: 0x50/255), Color(red: 0x26/255, green: 0x27/255, blue: 0x2A/255)], startPoint: .top, endPoint: .bottom))
                        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.18)).frame(height: 1).padding(.horizontal, 1) }
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(.black.opacity(0.55), lineWidth: 1))
                        .overlay(Rectangle().fill(.white.opacity(0.92)).frame(height: 2).padding(.horizontal, 5))
                        .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                        .frame(width: compact ? 30 : min(geo.size.width * 0.62, 38), height: cap)
                        .position(x: cx, y: capY + cap / 2)
                }
                .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78), value: value)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    model.setValue(widget, 1 - (g.location.y - cap / 2) / travel)
                })
            }
        }
        .padding(.horizontal, 2)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let widget: PanelWidget
    @State private var down = false
    @State private var altFired = false

    /// Wichtigkeit: Haupttasten treten hervor, Nebentasten bleiben zurueckhaltend.
    private enum Tier { case go, main, normal }
    private var tier: Tier {
        switch widget.title {
        case "Go+", "Go": .go
        case "Pause", "Go-", "Clear", "Store", "Update", "Oops", "Blind", "Flash": .main
        default: .normal
        }
    }

    var body: some View {
        let active = model.pressedStates[widget.id] ?? false
        let ledOn = down || active
        let tint: Color = tier == .go ? Theme.ok : Theme.executor[2]
        let top: Color = tier == .normal ? Color(red: 0x30/255, green: 0x31/255, blue: 0x35/255) : Color(red: 0x38/255, green: 0x39/255, blue: 0x3D/255)
        ZStack {
            // Flache Tastenkappe mit feiner Fase: helle Oberkante, dunkle Unterkante, kleiner Radius
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [top, Color(red: 0x22/255, green: 0x23/255, blue: 0x26/255)], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.white.opacity(tier == .go ? 0.2 : 0.09)).frame(height: 1).padding(.horizontal, 1)
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.black.opacity(0.55)).frame(height: 1).padding(.horizontal, 1)
                }
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(tier == .go ? Theme.ok.opacity(0.5) : Color.black.opacity(0.6), lineWidth: 1))
                .shadow(color: .black.opacity(0.65), radius: 1.5, y: down ? 0 : 2)
            VStack(spacing: 0) {
                Rectangle().fill(ledOn ? tint : tint.opacity(tier == .normal ? 0 : 0.28))
                    .frame(width: 14, height: 2)
                    .shadow(color: ledOn ? tint.opacity(0.9) : .clear, radius: 4)
                    .padding(.top, 3)
                Spacer(minLength: 0)
                Text(widget.title)
                    .font(.system(size: 11, weight: tier == .normal ? .medium : .semibold))
                    .foregroundStyle(Color(white: tier == .normal ? 0.7 : 0.94))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    .allowsTightening(true)
                    .padding(.horizontal, 0)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 1).padding(.bottom, 3)
        }
        .padding(1)
        .scaleEffect(down && !reduceMotion ? 0.96 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.7), value: down)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: ledOn)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !down else { return }
                down = true
                altFired = false
                Haptics.tap()
                if widget.altTarget != nil {
                    // Mit Alternativziel: lang gedrueckt loest das Alternativziel aus, kurz erst beim Loslassen die Taste
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        if down && !altFired { altFired = true; Haptics.tap(); model.pressAlt(widget) }
                    }
                } else {
                    model.press(widget, down: true)
                }
            }
            .onEnded { _ in
                down = false
                if widget.altTarget != nil {
                    if !altFired { model.press(widget, down: true); model.press(widget, down: false) }
                } else {
                    model.press(widget, down: false)
                }
            })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(widget.title)
        .accessibilityValue(active ? String(localized: "aktiv") : "")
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
        let turn = model.lastTurn[widget.id]
        let compact = widget.title.hasPrefix("~")
        VStack(spacing: 4) {
            if !compact {
            MiniDisplay(title: widget.title, value: absolute ? value : nil, color: Theme.executor[0])
                .overlay(alignment: .bottomLeading) {
                    if !absolute, let t = turn {
                        Text(t > 0 ? "+\(t)" : "\(t)").font(.system(size: 10, weight: .semibold, design: .default))
                            .foregroundStyle(Theme.text).padding(.horizontal, 4).padding(.bottom, 3)
                    }
                }
            }
            GeometryReader { geo in
                let d = min(geo.size.width, geo.size.height)
                let big = !compact
                let silver = widget.title.hasSuffix("Enc 5")
                let bound = widget.target != .none
                let ring: Color = silver ? Color(white: 0.88) : (big || bound ? Theme.executor[0] : Color(white: 0.55))
                ZStack {
                    // LED-Bogen (aeusserer Ring)
                    Circle().trim(from: 0, to: 0.75).rotation(.degrees(135))
                        .stroke(Color.black.opacity(0.7), style: StrokeStyle(lineWidth: max(3, d * 0.05), lineCap: .round))
                        .padding(d * 0.03)
                    // Ruhezustand: weich leuchtender Doppelring (aussen blau, innen schwach)
                    Circle().trim(from: 0, to: 0.75).rotation(.degrees(135))
                        .stroke(ring.opacity(model.isConnected ? (big ? 0.95 : 0.7) : 0.3),
                                style: StrokeStyle(lineWidth: big ? max(5, d * 0.065) : max(2, d * 0.03), lineCap: .round))
                        .shadow(color: ring.opacity(model.isConnected ? 0.9 : 0.25), radius: big ? d * 0.08 : d * 0.05)
                        .padding(d * 0.04)
                    Circle().trim(from: 0, to: 0.75).rotation(.degrees(135))
                        .stroke(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                        .padding(d * 0.095)
                    if absolute {
                        Circle().trim(from: 0, to: 0.75 * value).rotation(.degrees(135))
                            .stroke(ring, style: StrokeStyle(lineWidth: max(3, d * 0.05), lineCap: .round))
                            .shadow(color: ring.opacity(0.7), radius: 3)
                            .padding(d * 0.03)
                    } else if let t = turn, t != 0 {
                        Circle().trim(from: 0.375 + (t > 0 ? 0.0 : -0.04), to: 0.375 + (t > 0 ? 0.04 : 0.0)).rotation(.degrees(135))
                            .stroke(ring, style: StrokeStyle(lineWidth: max(3, d * 0.05), lineCap: .round))
                            .padding(d * 0.03)
                    }
                    // Drehknopf mit geriffeltem Rand
                    ZStack {
                        Circle().fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                        ForEach(0..<36, id: \.self) { i in
                            Rectangle().fill(.white.opacity(0.1)).frame(width: 1, height: d * 0.07)
                                .offset(y: -d * 0.33).rotationEffect(.degrees(Double(i) * 10))
                        }
                        Circle().fill(Color(white: 0.11)).padding(d * 0.18)
                            .overlay(Circle().stroke(.white.opacity(0.08), lineWidth: 1).padding(d * 0.18))
                        Capsule().fill(Color.white.opacity(0.85)).frame(width: 2, height: d * 0.14)
                            .offset(y: -d * 0.18)
                            .rotationEffect(.degrees(-135 + 270 * (absolute ? value : 0.5)))
                    }
                    .padding(d * 0.12)
                }
                .frame(width: d, height: d)
                .animation(.easeOut(duration: 0.18), value: value)
                .animation(.easeOut(duration: 0.18), value: turn)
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
        HStack(spacing: 6) {
            if widget.showsStatus {
                Circle().fill(model.statusColor).frame(width: 7, height: 7)
                Text(model.statusText.uppercased()).font(.system(size: 9, weight: .bold, design: .default)).lineLimit(2)
            } else {
                Text(widget.title.uppercased()).font(.system(size: 9, weight: .bold, design: .default)).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.silk)
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// Leichte Haptik beim Tastendruck (nur iPhone und iPad).
enum Haptics {
    @MainActor static func tap() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
        #endif
    }
}

/// Level-Wheel: senkrechter geriffelter Zylinder, oben und unten abgedunkelt.
struct LevelWheel: View {
    var body: some View {
        GeometryReader { g in
            let n = max(8, Int(g.size.height / 4))
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(Color.black)
                VStack(spacing: 2) {
                    ForEach(0..<n, id: \.self) { i in
                        let t = abs(Double(i) / Double(n - 1) - 0.5) * 2
                        Rectangle().fill(Color(white: 0.34 - 0.22 * t)).frame(height: 2)
                    }
                }
                .padding(.vertical, 3)
                LinearGradient(colors: [.black.opacity(0.75), .clear, .clear, .black.opacity(0.75)],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.08), lineWidth: 1))
            .padding(.horizontal, g.size.width * 0.12)
        }
        .accessibilityLabel("Level Wheel")
    }
}


/// Mapping-Modus: Flaeche zum Waehlen des Lernziels, zeigt die aktuelle Belegung.
struct MappingBadge: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget
    var body: some View {
        let learning = model.learnTarget == widget.id
        let text = model.bindingText(widget.id)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4)
                .fill(learning ? Theme.executor[2].opacity(0.28) : Color.black.opacity(0.35))
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(learning ? Theme.executor[2] : (text == nil ? Color.white.opacity(0.18) : Theme.accent.opacity(0.8)), lineWidth: learning ? 2 : 1)
            if learning {
                Text("Warte auf Taste oder MIDI").font(.system(size: 9, weight: .semibold)).padding(3)
                    .foregroundStyle(Theme.executor[2])
            } else if let text {
                Text(text).font(.system(size: 9, weight: .semibold)).padding(3).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { model.selectLearn(widget) } }
        .onLongPressGesture { model.clearBinding(widget.id) }
        .animation(.easeOut(duration: 0.18), value: learning)
        .accessibilityLabel("Belegung für \(widget.title)")
        .accessibilityHint("Tippen zum Belegen, lange drücken zum Löschen")
    }
}


/// Kleine rote Power-Markierung wie am Pult, rein dekorativ.
struct PowerMark: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(Color(red: 0.8, green: 0.1, blue: 0.1)).frame(width: 7, height: 7)
            Text("POWER").font(.system(size: 8, weight: .semibold)).tracking(0.8).foregroundStyle(Theme.silk)
            Text("USB").font(.system(size: 8, weight: .semibold)).tracking(0.8).foregroundStyle(Theme.silk).padding(.leading, 6)
        }
        .accessibilityHidden(true)
    }
}

/// Info-Display im Bereich des Pult-Touchscreens: oben Status, in der Mitte klare Meldung, unten die Executor-Leiste.
/// Gezeigt wird nur, was die App wirklich weiss (Verbindung, Faderstaende, Fehler), keine erfundenen Cues oder Namen.
struct InfoDisplay: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let faders = model.allWidgets.filter { $0.kind == .fader && !$0.title.hasPrefix("~M") && !$0.title.hasPrefix("Master") }
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(model.statusColor).frame(width: 8, height: 8)
                Text(model.statusText).font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(model.choice.title.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(1).foregroundStyle(Theme.textMuted)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
            VStack(spacing: 6) {
                Text(LocalizedStringKey(model.isConnected ? "Verbunden" : "Nicht verbunden")).font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(model.isConnected ? Theme.text : Theme.textMuted)
                Text(LocalizedStringKey(model.isConnected ? (model.demoMode ? "Simulation, kein echtes Pult" : "Das Pult sendet Namen und Werte, sobald es sie meldet")
                                       : "Tippe oben rechts auf das Kabelsymbol, um zu verbinden"))
                    .font(.system(size: 13)).foregroundStyle(Theme.textMuted)
                if let e = model.lastError { Text(e).font(.system(size: 12)).foregroundStyle(Theme.error) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.2), value: model.isConnected)
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
            HStack(spacing: 0) {
                ForEach(faders) { w in
                    let v = model.faderValues[w.id] ?? 0
                    let n = w.title.replacingOccurrences(of: "~", with: "").replacingOccurrences(of: "*", with: "")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.labels[w.id] ?? "Exec \(n)").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.textMuted).lineLimit(1)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                Capsule().fill(Theme.executor[0]).frame(width: max(g.size.width * CGFloat(v), v > 0 ? 3 : 0))
                            }
                        }.frame(height: 5)
                        Text("\(Int((v * 100).rounded()))").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    }
                    .padding(.horizontal, 8).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .animation(.easeOut(duration: 0.2), value: model.faderValues)
        }
        .background(Color(red: 0.04, green: 0.05, blue: 0.07), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black, lineWidth: 2))
    }
}
