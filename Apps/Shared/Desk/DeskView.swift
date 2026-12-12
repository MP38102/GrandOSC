import SwiftUI
import GrandOSCCore

extension DeskWorkspace {
    var title: LocalizedStringKey {
        switch self {
        case .control: "Control"
        case .fadersKnobs: "Faders + Encoder"
        case .faders: "Faders"
        case .executors: "Executors"
        case .layout: "Layout"
        }
    }
}

/// Pult-Oberflaeche fuer grandMA3 mit den GrandOSC-Plugins.
struct DeskView: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var showSettings = DeskView.launchFlag("-sheet")
    @State private var showHistory = DeskView.launchFlag("-history")
    #if os(macOS)
    @AppStorage("deskExecutorPanel") private var executorPanel = false
    @AppStorage("deskLayoutPanel") private var layoutPanel = false
    @Environment(\.openWindow) private var openWindow
    #endif
    /// Anteil der Fader an der Hoehe im Bereich Control, per Griff verschiebbar.
    @AppStorage("deskSplit") private var split = 0.62

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            header
            if model.demoMode { SimulationBanner() }
            HStack {
                Picker("Bereich", selection: $model.deskWorkspace) {
                    ForEach(DeskWorkspace.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                #if os(macOS)
                Toggle("Executors-Panel", isOn: $executorPanel).toggleStyle(.button)
                Toggle("Layout-Panel", isOn: $layoutPanel).toggleStyle(.button)
                #endif
            }
            content
            if let e = model.lastError { Text(verbatim: e).font(.system(size: 12)).foregroundStyle(Theme.error) }
        }
        .padding(8)
        .background(theme.palette.background.ignoresSafeArea())
        .foregroundStyle(theme.palette.legend)
        .sheet(isPresented: $showSettings) { SettingsSheet() }
    }

    /// Nur fuer Screenshots: Dialoge direkt beim Start zeigen.
    static func launchFlag(_ name: String) -> Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(name)
        #else
        false
        #endif
    }

    #if os(macOS)
    /// Bis zu drei Bereiche nebeneinander, Breite per Trennlinie ziehen, jedes Zusatz-Panel auch als eigenes Fenster.
    private var content: some View {
        HSplitView {
            DeskContent(workspace: model.deskWorkspace, split: $split).frame(minWidth: 420).padding(.trailing, 4)
            if executorPanel { panel(.executors, shown: $executorPanel) }
            if layoutPanel { panel(.layout, shown: $layoutPanel) }
        }
    }

    private func panel(_ workspace: DeskWorkspace, shown: Binding<Bool>) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(workspace.title).font(.system(size: 11, weight: .semibold))
                Spacer()
                Button("Abdocken") { openWindow(id: "desk", value: workspace.rawValue); shown.wrappedValue = false }
                Button { shown.wrappedValue = false } label: { Image(systemName: "xmark") }
                    .accessibilityLabel(Text("Panel schließen"))
            }
            DeskContent(workspace: workspace, split: .constant(0.6))
        }
        .frame(minWidth: 320).padding(.horizontal, 4)
    }
    #else
    private var content: some View { DeskContent(workspace: model.deskWorkspace, split: $split) }
    #endif

    private var phase: LocalizedStringKey {
        guard model.isActive else { return "Getrennt" }
        return switch model.deskPhase {
        case .waitingForRuntime: "Warte auf die Runtime"
        case .feedbackReceived: "Pult sendet, Runtime antwortet noch nicht"
        case .connected: "Verbunden"
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { showHistory.toggle() } label: {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(model.deskHistory.suffix(2).enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line).font(.system(size: 11, design: .monospaced)).opacity(0.6).lineLimit(1)
                    }
                    Text(verbatim: "\(model.deskPrompt) \(model.deskCommand.text)_")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .bottomLeading)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Befehlsverlauf zeigen"))
            .popover(isPresented: $showHistory) { history }

            VStack(spacing: 4) {
                Button { showSettings = true } label: {
                    HStack(spacing: 6) {
                        Circle().fill(model.isActive && model.deskPhase == .connected ? Theme.ok : model.isActive ? Theme.warning : Theme.textMuted)
                            .frame(width: 9, height: 9)
                        Text(phase).font(.system(size: 12)).lineLimit(1)
                        Image(systemName: "gearshape")
                    }
                }
                if !model.isActive {
                    Button(model.demoMode ? "Demo starten" : "Verbinden") { Task { await model.connect() } }
                        .buttonStyle(.borderedProminent).tint(theme.palette.accent)
                }
                Stepper(value: Binding(get: { model.deskPage }, set: { model.desk(.runtime(.setPage($0))) }), in: 1...9999) {
                    Text(verbatim: "Page \(model.deskPage) \(model.deskPageName)").font(.system(size: 12)).lineLimit(1)
                }
                .disabled(!model.isConnected)
            }
            .frame(width: 220)
        }
    }

    private var history: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 3) {
                if model.deskHistory.isEmpty { Text("Noch keine Befehle") }
                ForEach(Array(model.deskHistory.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line).font(.system(size: 12, design: .monospaced))
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom)
        .frame(minWidth: 320, idealWidth: 480, minHeight: 240, idealHeight: 360)
    }
}

/// Inhalt eines Arbeitsbereichs, auch als eigenes Fenster nutzbar.
struct DeskContent: View {
    let workspace: DeskWorkspace
    @Binding var split: Double
    @State private var dragStart: Double?

    var body: some View {
        GeometryReader { g in
            let narrow = g.size.width < 700
            switch workspace {
            case .control:
                VStack(spacing: 0) {
                    scrolling(narrow) {
                        HStack(spacing: 10) {
                            FaderBank(numbers: 201..<211)
                            MasterBank()
                        }
                    }
                    .frame(height: max((g.size.height - 16) * split, 180))
                    grip(height: g.size.height)
                    CommandPad()
                }
            case .fadersKnobs:
                VStack(spacing: 12) {
                    scrolling(narrow) { EncoderRow() }.frame(height: min(g.size.height * 0.28, 160))
                    scrolling(narrow) { FaderBank(numbers: 201..<211) }
                }
            case .faders:
                VStack(spacing: 12) {
                    scrolling(g.size.width < 900) { FaderBank(numbers: 201..<216, withKeys: false) }
                    scrolling(g.size.width < 900) { FaderBank(numbers: 301..<316, withKeys: false) }
                }
            case .executors: ExecutorGrid()
            case .layout: LayoutWindow()
            }
        }
    }

    /// Auf schmalen Geraeten waagerecht scrollen statt Spalten zu quetschen.
    @ViewBuilder
    private func scrolling(_ narrow: Bool, @ViewBuilder content: () -> some View) -> some View {
        if narrow { ScrollView(.horizontal) { content().frame(width: 900) } } else { content() }
    }

    private func grip(height: CGFloat) -> some View {
        Capsule().fill(.white.opacity(0.25)).frame(width: 60, height: 4)
            .frame(maxWidth: .infinity).frame(height: 16).contentShape(Rectangle())
            .gesture(DragGesture(coordinateSpace: .global)
                .onChanged { v in
                    let start = dragStart ?? split
                    dragStart = start
                    split = min(max(start + Double(v.translation.height / max(height, 1)), 0.35), 0.8)
                }
                .onEnded { _ in dragStart = nil })
            .accessibilityLabel(Text("Aufteilung verschieben"))
            .accessibilityAdjustableAction { split = min(max(split + ($0 == .increment ? 0.05 : -0.05), 0.35), 0.8) }
    }
}

/// Fuenf Drehgeber fuer die ausgewaehlten Fixtures: waagerecht oder senkrecht ziehen.
/// Annahme: `Attribute "Name" At + n` wirkt am Pult wie ein Encoder. Nicht geprueft.
struct EncoderRow: View {
    var body: some View {
        HStack(spacing: 12) {
            ForEach(["Dimmer", "Pan", "Tilt", "Zoom", "Iris"], id: \.self) { DeskEncoder(attribute: $0) }
        }
    }
}

struct DeskEncoder: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    let attribute: String
    @State private var lastY: CGFloat?
    @State private var turn = 0.0

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(theme.palette.accent.opacity(0.5), lineWidth: 6)
                Circle().fill(theme.palette.key).padding(10)
                Capsule().fill(theme.palette.legend).frame(width: 3, height: 14).offset(y: -20)
                    .rotationEffect(.degrees(turn))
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
            Text(verbatim: attribute).font(.system(size: 11, weight: .semibold))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: attribute))
        .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
    }

    private func step(_ n: Int) {
        turn += Double(n) * 12
        model.desk(.command("Attribute \"\(attribute)\" At \(n > 0 ? "+" : "-") \(abs(n))"))
    }
}

struct DeskWindow: View {
    @Environment(ThemeStore.self) private var theme
    let workspace: DeskWorkspace
    @State private var split = 0.62
    var body: some View {
        DeskContent(workspace: workspace, split: $split)
            .padding(8)
            .frame(minWidth: 700, minHeight: 420)
            .background(theme.palette.background)
            .foregroundStyle(theme.palette.legend)
    }
}
