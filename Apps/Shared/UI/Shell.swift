import SwiftUI
import GrandOSCCore

extension Screen {
    var title: LocalizedStringKey {
        switch self {
        case .playback: "Playback"
        case .faders: "Fader"
        case .keypad: "Eingabe"
        case .pools: "Pools"
        case .encoder: "Encoder"
        }
    }
    var symbol: String {
        switch self {
        case .playback: "play.square.stack"
        case .faders: "slider.vertical.3"
        case .keypad: "circle.grid.3x3"
        case .pools: "square.grid.3x2"
        case .encoder: "dial.medium"
        }
    }
}

/// Das eine Geruest der App: oben Status und Kommandozeile, links (schmal: unten) die Ansichten.
struct Shell: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var showConnect = Shell.launchFlag("-sheet")
    @State private var showHistory = Shell.launchFlag("-history")

    var body: some View {
        GeometryReader { g in
            let narrow = g.size.width < 700
            VStack(spacing: Metric.gap) {
                topBar(narrow: narrow)
                if narrow {
                    guarded
                    tabs(vertical: false)
                } else {
                    HStack(spacing: Metric.gap) {
                        tabs(vertical: true)
                        guarded
                    }
                }
            }
            .padding(Metric.gap)
        }
        .background(theme.palette.background.ignoresSafeArea())
        .foregroundStyle(theme.palette.legend)
        // Groessere Systemschrift ja, aber nicht so gross, dass das Pultraster zerbricht.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sheet(isPresented: $showConnect) { ConnectSheet() }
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
            .opacity(model.isConnected ? 1 : 0.3)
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
            case .playback: PlaybackScreen()
            case .faders: FaderScreen()
            case .keypad: KeypadScreen()
            case .pools: PoolScreen()
            case .encoder: EncoderScreen()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tabs(vertical: Bool) -> some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: Metric.gap)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            ForEach(Screen.allCases) { s in
                let on = model.screen == s
                Button { model.screen = s } label: {
                    VStack(spacing: 4) {
                        Image(systemName: s.symbol).font(.system(size: 18))
                        Text(s.title).font(.pad(.caption2)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(on ? theme.palette.accent : theme.palette.legend.opacity(0.65))
                    .background(on ? theme.palette.panel : .clear, in: RoundedRectangle(cornerRadius: Metric.radius))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if vertical { Spacer(minLength: 0) }
        }
        .frame(width: vertical ? 76 : nil)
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
                    Text(verbatim: model.statusText).font(.caption2).opacity(0.7).lineLimit(1)
                }
            }
            .padding(.horizontal, 12).frame(minHeight: Metric.touch)
            .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: Metric.radius))
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Verbindung einrichten"))
    }

    private var pageStepper: some View {
        HStack(spacing: 2) {
            step("chevron.left", label: "Vorige Seite") { model.changePage(-1) }
            Text(model.choice == .grandma3 ? "Seite \(model.page)" : "Seite").font(.pad(.footnote).monospacedDigit()).fixedSize()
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
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: model.lastError ?? model.history.last ?? " ")
                    .font(.system(.caption2, design: .monospaced)).lineLimit(1)
                    .foregroundStyle(model.lastError == nil ? theme.palette.legend.opacity(0.7) : Theme.error)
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
