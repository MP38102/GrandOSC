import SwiftUI
import GrandOSCCore

extension Screen {
    var title: LocalizedStringKey {
        switch self {
        case .overview: "Pult"
        case .playback: "Playback"
        case .faders: "Fader"
        case .keypad: "Eingabe"
        case .pools: "Pools"
        case .encoder: "Encoder"
        case .executors: "Executors"
        case .layout: "Layout"
        case .macros: "Makros"
        }
    }
    var symbol: String {
        switch self {
        case .overview: "rectangle.grid.2x2"
        case .playback: "play.square.stack"
        case .faders: "slider.vertical.3"
        case .keypad: "circle.grid.3x3"
        case .pools: "square.grid.3x2"
        case .encoder: "dial.medium"
        case .executors: "rectangle.split.3x3"
        case .layout: "square.grid.3x3.topleft.filled"
        case .macros: "bolt.square"
        }
    }
}

/// Das eine Geruest der App: oben Status und Kommandozeile, links (schmal: unten) die Ansichten.
struct Shell: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showConnect = Shell.launchFlag("-sheet")
    @State private var showHistory = Shell.launchFlag("-history")

    var body: some View {
        GeometryReader { g in
            let narrow = g.size.width < 700
            // Wenig Hoehe: iPhone quer. Dann alles niedriger und nur Symbole.
            let compact = g.size.height < 430
            VStack(spacing: Metric.gap) {
                topBar(narrow: narrow)
                if narrow {
                    guarded
                    tabs(vertical: false, compact: compact)
                } else {
                    HStack(spacing: Metric.gap) {
                        tabs(vertical: true, compact: compact)
                        guarded
                    }
                }
            }
            .padding(Metric.gap)
            .environment(\.padCompact, compact)
        }
        .background(theme.palette.background.ignoresSafeArea())
        .foregroundStyle(theme.palette.legend)
        // Groessere Systemschrift ja, aber nicht so gross, dass das Pultraster zerbricht.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sheet(isPresented: $showConnect) { ConnectSheet() }
        .overlay { if model.locked { LockOverlay() } }
        .overlay(alignment: .bottom) {
            if model.connectionAlarm {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(verbatim: model.statusText).font(.pad(.headline))
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(Theme.error, in: Capsule()).foregroundStyle(.white)
                .padding(.bottom, 14).shadow(radius: 8, y: 3).allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: model.connectionAlarm)
        .alert("Makro ausführen?", isPresented: Binding(get: { model.pendingMacro != nil }, set: { if !$0 { model.pendingMacro = nil } })) {
            Button("Ausführen", role: .destructive) { model.confirmMacro() }
            Button("Abbrechen", role: .cancel) { model.pendingMacro = nil }
        } message: { Text(verbatim: model.macros.first { $0.id == model.pendingMacro }?.text ?? "") }
        .alert("Löschen bestätigen", isPresented: Binding(get: { model.pendingDelete != nil }, set: { if !$0 { model.resolveDelete(false) } })) {
            Button("Löschen", role: .destructive) { model.resolveDelete(true) }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(verbatim: model.pendingDelete ?? "")
        }
        .overlay(alignment: .top) {
            if let toast = model.toast {
                Text(verbatim: toast.text).font(.pad(.headline)).padding(.horizontal, 18).padding(.vertical, 10)
                    .background(theme.palette.accent, in: Capsule()).foregroundStyle(Color.black.opacity(0.85))
                    .padding(.top, 20).shadow(radius: 8, y: 3).allowsHitTesting(false)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: model.toast?.id)
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: model.toast?.id)
        #endif
    }

    /// Nur fuer Screenshots: Dialoge direkt beim Start zeigen.
    static func launchFlag(_ name: String) -> Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(name)
        #else
        false
        #endif
    }

    /// Ohne Verbindung sieht man die Ansicht gedaempft, bedienen laesst sie sich nicht: nichts tut so, als wirke es.
    private var guarded: some View {
        content
            .opacity(model.isConnected ? 1 : 0.5)
            .allowsHitTesting(model.isConnected)
            .accessibilityHidden(!model.isConnected)
            .overlay { if !model.isConnected { offline } }
            .animation(.easeOut(duration: 0.2), value: model.isConnected)
    }

    private var offline: some View {
        VStack(spacing: 12) {
            Text(verbatim: model.statusText).font(.pad(.title3)).multilineTextAlignment(.center)
            if let problem = model.diagnosis.first(where: { $0.ok == false }) {
                Text(verbatim: problem.text).font(.footnote).foregroundStyle(Theme.error).multilineTextAlignment(.center)
            }
            if !model.isActive {
                PadKey(title: String(localized: model.demoMode ? "Demo starten" : "Verbinden"), strong: true,
                       onUp: { Task { await model.connect() } })
                    .frame(height: 56)
            }
            PadKey(title: String(localized: "Verbindung einrichten"), onUp: { showConnect = true })
                .frame(height: Metric.touch)
        }
        .padding(20).frame(maxWidth: 360)
        .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: 14))
        .padding()
    }

    private var content: some View {
        Group {
            switch model.screen {
            case .overview: DeskScreen()
            case .playback: PlaybackScreen()
            case .faders: FaderScreen()
            case .keypad: KeypadScreen()
            case .pools: PoolScreen()
            case .encoder: EncoderScreen()
            case .executors where model.choice == .chimp: ChimpExecutorScreen()
            case .executors where model.runtimeActive: ExecutorScreen()
            case .layout where model.runtimeActive: LayoutScreen()
            case .macros where model.choice == .chimp: MacroScreen()
            case .executors, .layout, .macros: PlaybackScreen()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tabs(vertical: Bool, compact: Bool = false) -> some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: Metric.gap)) : AnyLayout(HStackLayout(spacing: 4))
        return TimelineView(.animation(minimumInterval: 1.0 / 20, paused: theme.accentCycle == 0 || reduceMotion)) { context in
            tabsBody(layout: layout, vertical: vertical, compact: compact)
                .hueRotation(.degrees(theme.accentCycle > 0 && !reduceMotion
                    ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: theme.accentCycle) / theme.accentCycle * 360 : 0))
        }
    }

    private func tabsBody(layout: AnyLayout, vertical: Bool, compact: Bool) -> some View {
        layout {
            ForEach(Screen.visible(for: model.choice, runtime: model.runtimeActive)) { s in
                let on = model.screen == s
                Button { model.screen = s } label: {
                    VStack(spacing: compact ? 1 : 4) {
                        Image(systemName: s.symbol).font(.system(size: compact ? 16 : 18))
                        Text(s.title).font(.pad(.caption2)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    // Hoch: feste Mindesthoehe. Quer am iPhone: die Tasten teilen sich die vorhandene Hoehe.
                    .frame(maxWidth: .infinity, minHeight: compact ? 32 : 56, maxHeight: compact && vertical ? .infinity : nil)
                    .foregroundStyle(on ? theme.palette.accent : theme.palette.legend.opacity(0.65))
                    .background(on ? theme.palette.panel : .clear, in: RoundedRectangle(cornerRadius: Metric.radius))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if vertical { Spacer(minLength: 0) }
        }
        .frame(width: vertical ? (compact ? 64 : 76) : nil)
    }

    private func topBar(narrow: Bool) -> some View {
        let layout = narrow ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: Metric.gap))
        return layout {
            HStack(spacing: Metric.gap) {
                connectButton
                if narrow { Spacer(minLength: 0) }
                pageStepper
            }
            commandLine
        }
    }

    private var connectButton: some View {
        Button { showConnect = true } label: {
            HStack(spacing: 8) {
                Circle().fill(model.statusColor).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: model.choice.title).font(.pad())
                    Text(verbatim: model.statusText).font(.caption2).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .padding(.horizontal, 12).frame(minHeight: Metric.touch)
            .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: Metric.radius))
        }
        .buttonStyle(.plain)
        .layoutPriority(1)
        .accessibilityHint(Text("Verbindung einrichten"))
    }

    private var pageStepper: some View {
        HStack(spacing: 2) {
            step("chevron.left", label: "Vorige Seite") { model.changePage(-1) }
            // Feste Breite, damit die Pfeile beim Blättern nicht wandern. Oben steht, was die Seite ist.
            VStack(spacing: 0) {
                Text(model.choice == .chimp ? LocalizedStringKey("Fader-Seite") : LocalizedStringKey("Executor-Seite")).font(.pad(.caption2)).lineLimit(1)
                    .opacity(0.6)
                Text(verbatim: model.choice == .chimp
                     ? "\(model.page)" + (model.currentPageName.map { "  \($0)" } ?? "") : "\(model.page)")
                    .font(.pad(.footnote).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.numericText(countsDown: false)).animation(.snappy, value: model.page)
            }
            .frame(width: 112)
            .contextMenu {
                if model.choice == .chimp { Button("Als Seite 1 setzen") { model.resetPage() } }
            }
            step("chevron.right", label: "Nächste Seite") { model.changePage(1) }
        }
        .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: Metric.radius))
    }

    private func step(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 44, height: Metric.touch).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private var commandLine: some View {
        @Bindable var model = model
        return HStack(spacing: 8) {
            Button { showHistory.toggle() } label: {
                Image(systemName: "clock.arrow.circlepath").frame(width: 44, height: Metric.touch).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Befehlsverlauf zeigen"))
            .popover(isPresented: $showHistory) { history }
            Button { model.locked = true } label: {
                Image(systemName: "lock").frame(width: 44, height: Metric.touch).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Bedienung sperren"))
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: model.lastError ?? model.history.last ?? " ")
                    .font(.system(.caption2, design: .monospaced)).lineLimit(1)
                    .foregroundStyle(model.lastError == nil ? theme.palette.legend.opacity(0.7) : Theme.error)
                if model.choice == .chimp {
                    Text(verbatim: model.consoleLine.isEmpty ? " " : model.consoleLine)
                        .font(.system(.callout, design: .monospaced, weight: .semibold)).lineLimit(1)
                        .foregroundStyle(model.consoleLineError ? Theme.error : theme.palette.legend)
                }
                if model.choice == .grandma3 {
                    TextField("Befehl", text: Binding(get: { model.command.text }, set: { model.command.set($0) }))
                        .textFieldStyle(.plain)
                        .font(.system(.callout, design: .monospaced, weight: .semibold))
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .onSubmit { model.please() }
                }
            }
            if model.choice == .chimp {
                // Loeschen immer griffbereit: Zurueck (halten wiederholt) und ganzer letzter Abschnitt.
                Spacer(minLength: 8)
                // Zeichen: ein Anschlag Backspace (halten wiederholt). Wort weg: den ganzen letzten Abschnitt der Zeile (z. B. "Fixture 12").
                PadKey(title: String(localized: "Letztes Zeichen löschen"), symbol: "delete.left",
                       onDown: { model.holdBackspace(true) }, onUp: { model.holdBackspace(false) })
                    .frame(width: 52, height: Metric.touch - 8)
                PadKey(title: String(localized: "Wort weg"), symbol: "text.badge.xmark", tint: Theme.error, labeled: true,
                       onDown: { model.deleteSegment() })
                    .frame(width: 72, height: Metric.touch - 8)
            }
            if model.choice == .grandma3, !model.command.isEmpty {
                PadKey(title: "Please", strong: true, onDown: { model.please() }).frame(width: 84, height: Metric.touch - 8)
            }
        }
        .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .leading)
        .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: Metric.radius))
    }

    private var history: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                if model.history.isEmpty { Text("Noch keine Befehle") }
                ForEach(Array(model.history.enumerated()), id: \.offset) { _, line in
                    Button {
                        if !line.hasPrefix("/"), !line.hasPrefix("Pult:") { model.command.set(line) }
                        showHistory = false
                    } label: {
                        Text(verbatim: line).font(.system(.footnote, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .defaultScrollAnchor(.bottom)
        .frame(minWidth: 320, idealWidth: 460, minHeight: 240, idealHeight: 380)
        // Auch auf dem iPhone als kleines Fenster an der Uhr, nicht als leeres Vollbild.
        .presentationCompactAdaptation(.popover)
    }
}
