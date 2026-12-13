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
            case .fader: widget.title.contains("Level") ? AnyView(LevelWheel(widget: widget)) : AnyView(FaderWidget(widget: widget))
            case .button: ButtonWidget(widget: widget)
            case .toggle: ToggleWidget(widget: widget)
            case .encoder: EncoderWidget(widget: widget)
            case .label: widget.title == "Display" ? AnyView(InfoDisplay()) : (widget.title == "@cmdline" ? AnyView(CommandLineView()) : widget.title == "Handrest" ? AnyView(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.55)).accessibilityHidden(true)) : widget.title == "Power" ? AnyView(PowerMark()) : AnyView(LabelWidget(widget: widget)))
            }
        }
        .allowsHitTesting(!model.editMode && !unbound && !model.mappingMode)
        .overlay { if model.mappingMode && !unbound && widget.kind != .label { MappingBadge(widget: widget) } }
        // Getrenntes Pult: Elemente sichtbar gedaempft, damit nie der Eindruck entsteht, sie wirkten.
        .opacity(unbound ? 0.72 : (model.isConnected || model.editMode ? 1 : 0.55))
    }
}

/// Mini-Display wie am Pult: schwarz, Name, Pegelbalken, Zahl.
struct MiniDisplay: View {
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
        let color = Theme.faderColors[Theme.paletteIndex(widget, fallbackDivisor: 4) % Theme.faderColors.count]
        let compact = widget.title.hasPrefix("~")
        let numbers = !compact || widget.title.hasSuffix("*")
        let lit = widget.target != .none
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
                        if live {
                            Capsule().fill(color)
                                .frame(width: 3, height: max(0, CGFloat(value) * travel + cap / 2 - 4))
                                .shadow(color: color.opacity(0.5), radius: 4)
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
                    // Kappe: hellgrau mit weissem Strich
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.faderCap, Theme.faderCap.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.12)).frame(height: 1).padding(.horizontal, 2) }
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(.white.opacity(0.1), lineWidth: 1))
                        .overlay(Capsule().fill(.white).frame(height: 2.5).padding(.horizontal, 5)
                            .shadow(color: .black.opacity(0.45), radius: 0.5, y: 0.5))
                        .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                        .frame(width: compact ? 30 : min(geo.size.width * 0.62, 38), height: cap)
                        .position(x: cx, y: capY + cap / 2)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).onChanged { g in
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

    var body: some View {
        let active = model.pressedStates[widget.id] ?? false
        let lit = down || active
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            // Weiches Quadrat: helle Oberkante, dunkle Unterkante, Schatten
            shape
                .fill(LinearGradient(colors: [Theme.keyFaceTop, Theme.keyFaceBottom], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(LinearGradient(colors: [Theme.keyEdgeLight, .clear, Theme.keyEdgeDark], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .overlay(alignment: .bottom) {
                    // Aktiv: leuchtende lila/pinke Unterkante mit Schein nach unten
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.keyGlowPink, Theme.keyGlow], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 2.5).padding(.horizontal, 3).padding(.bottom, 1)
                        .shadow(color: Theme.keyGlow.opacity(0.9), radius: 5, y: 2)
                        .opacity(lit ? 1 : 0)
                }
                .overlay(shape.fill(Color.white.opacity(down ? 0.08 : 0)))
                .shadow(color: .black.opacity(0.55), radius: 2, y: down ? 0.5 : 2)
            Text(widget.title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(lit ? 1 : 0.9))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize()
                .padding(.horizontal, 0).padding(.bottom, lit ? 2 : 0)
        }
        .padding(1)
        .scaleEffect(down && !reduceMotion ? 0.97 : 1)
        .transaction { $0.animation = nil }
        .contentShape(Rectangle())
        // Touch-down sendet sofort, Loslassen sendet "up". Jedes Widget hat seine eigene Geste (Multitouch).
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !down else { return }
                down = true
                Haptics.tap()
                model.press(widget, down: true)
            }
            .onEnded { _ in
                guard down else { return }
                down = false
                model.press(widget, down: false)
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
    #if os(iOS)
    // Vorbereitete Generatoren: ein frisch erzeugter braucht beim ersten Impuls spuerbar laenger.
    @MainActor private static let selection: UISelectionFeedbackGenerator = { let g = UISelectionFeedbackGenerator(); g.prepare(); return g }()
    @MainActor private static let impact: UIImpactFeedbackGenerator = { let g = UIImpactFeedbackGenerator(style: .light); g.prepare(); return g }()
    #endif
    @MainActor static func detent() {
        #if os(iOS)
        selection.selectionChanged(); selection.prepare()
        #endif
    }
    @MainActor static func tap() {
        #if os(iOS)
        impact.impactOccurred(intensity: 0.6); impact.prepare()
        #endif
    }
}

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
        }
        .background(Color(red: 0.04, green: 0.05, blue: 0.07), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black, lineWidth: 2))
    }
}


/// Kommandozeile wie am Pult: oben der zuletzt gesendete Befehl, darunter die Eingabe. Tasten und Tastatur schreiben hinein,
/// "Please" (oder Return) sendet den ganzen Text als einen Befehl.
struct CommandLineView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        let text = Binding(get: { model.commandLine.text }, set: { model.commandLine.set($0) })
        VStack(alignment: .leading, spacing: 3) {
            Text(model.lastCommand.isEmpty ? "Noch kein Befehl gesendet" : model.lastCommand)
                .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.silk).lineLimit(1)
            HStack(spacing: 8) {
                Text(">").font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(Theme.encoderColors[0])
                TextField("Befehl, z. B. Fixture 1 Thru 4 At 100", text: text)
                    .focused($focused)
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .tint(Theme.encoderColors[0])
                    .submitLabel(.send)
                    .onSubmit { model.commandEnter() }
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.asciiCapable)
                    #endif
                    .autocorrectionDisabled()
                Button { model.commandLine.backspace() } label: {
                    Image(systemName: "delete.left").font(.system(size: 16, weight: .semibold)).frame(width: 36, height: 28)
                }
                .buttonStyle(.plain).foregroundStyle(Theme.silk).accessibilityLabel("Letztes Zeichen loeschen")
                Button { model.commandEnter() } label: {
                    Text("Please").font(.system(size: 12, weight: .bold)).padding(.horizontal, 10).frame(height: 28)
                        .background(Color(red: 0.54, green: 0.16, blue: 0.19), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain).foregroundStyle(.white).accessibilityLabel("Befehl senden")
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(focused ? Theme.encoderColors[0].opacity(0.8) : Color.white.opacity(0.1), lineWidth: 1))
    }
}
