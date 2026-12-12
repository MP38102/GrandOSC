import SwiftUI
import GrandOSCCore
import UniformTypeIdentifiers

struct ConsoleView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showSettings = false
    @State private var renamingPage = false
    @State private var pageName = ""

    private var compact: Bool { sizeClass == .compact }

    /// Mac: Fenster in dem Seitenverhaeltnis oeffnen, das zur Pultflaeche passt (Chimp annaehernd wie das Pult, MA3 und Eos breit).
    private func fitWindow() {
        #if os(macOS)
        let size = model.choice == .chimp ? CGSize(width: 1420, height: 780) : CGSize(width: 1500, height: 740)
        DispatchQueue.main.async { NSApp.windows.first { $0.isVisible && $0.canBecomeMain }?.setContentSize(size) }
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(showSettings: $showSettings)
            if model.layoutEditorEnabled { PageTabs(renamingPage: $renamingPage, pageName: $pageName) }
            HStack(spacing: 0) {
                if let sec = model.effectiveSection, let page = model.layout.pages.first(where: { $0.name == sec.viewport.pageName }) {
                    PanelSection(pageID: page.id, columns: sec.viewport.columns).padding(6)
                }
                else if model.showsFullConsole {
                    HStack(spacing: 6) {
                        ForEach(model.layout.pages) { PanelSection(pageID: $0.id) }
                    }.padding(6)
                }
                else if model.showsCombined { PultView() }
                else if model.layoutEditorEnabled { CanvasView() }
                else { PanelSection(pageID: model.selectedPageID).padding(6).id(model.selectedPageID).transition(.opacity.combined(with: .scale(scale: 0.99))) }
                if model.editMode, !compact, let w = model.selectedWidget {
                    InspectorView(widget: w).frame(width: 300)
                        .overlay(alignment: .leading) { Rectangle().fill(Theme.line).frame(width: 1) }
                }
            }
            if let e = model.lastError {
                Text(e).font(.system(size: 12)).foregroundStyle(Theme.error).padding(.vertical, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .onAppear { model.setCompact(compact); fitWindow() }
        .onChange(of: model.choice) { fitWindow() }
        .onChange(of: sizeClass) { model.setCompact(compact) }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .focusable()
        .onKeyPress(phases: [.down, .up]) { press in
            model.handleKey(press.characters, down: press.phase == .down) ? .handled : .ignored
        }
        .sheet(isPresented: Binding(get: { compact && model.editMode && model.selectedWidget != nil && model.inspectorOpen },
                                    set: { model.inspectorOpen = $0 })) {
            if let w = model.selectedWidget {
                NavigationStack {
                    InspectorView(widget: w)
                        .navigationTitle(w.title)
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { model.inspectorOpen = false } } }
                }
                .presentationDetents([.medium, .large])
            }
        }
        .alert("Seite umbenennen", isPresented: $renamingPage) {
            TextField("Name", text: $pageName)
            Button("Abbrechen", role: .cancel) {}
            Button("Speichern") { model.renamePage(model.selectedPageID, to: pageName) }
        }
    }
}

extension AppModel {
    /// Eine gespeicherte Sektion gilt nur, solange dieses Geraet wirklich mit anderen gekoppelt ist.
    /// Ohne Kopplung zeigt jedes Geraet das ganze Pult, auch wenn frueher eine Sektion gewaehlt wurde.
    var effectiveSection: PultSection? { link.isActive ? activeSection : nil }
}

struct SimulationBanner: View {
    var body: some View {
        Text("SIMULATION: Mock-Pult, kein echtes Gerät")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(Theme.warning, ignoresSafeAreaEdges: [])
            .accessibilityLabel("Simulation, Mock-Pult, kein echtes Gerät")
    }
}

private struct TopBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var showSettings: Bool

    var body: some View {
        HStack(spacing: 10) {
            StatusDot(color: model.statusColor, pulsing: model.isConnected)
            if sizeClass != .compact { Text(model.statusText).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7) }
            if model.demoMode {
                Text(LocalizedStringKey(sizeClass == .compact ? "DEMO" : "DEMO: sendet nichts ans Pult")).font(.system(size: 9, weight: .bold, design: .default)).foregroundStyle(.black)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(Theme.warning, in: RoundedRectangle(cornerRadius: 3))
                    .accessibilityLabel("Simulation, Mock-Pult, kein echtes Gerät")
            }
            Spacer(minLength: 6)
            if let sec = model.effectiveSection {
                Text(LocalizedStringKey(sec.title)).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.textMuted)
            } else if !model.layoutEditorEnabled && !model.showsFullConsole { PanelSwitch() }
            if model.editMode {
                if model.selectedWidget != nil {
                    Button { model.inspectorOpen = true } label: { Image(systemName: "slider.horizontal.3") }
                        .buttonStyle(.borderless).accessibilityLabel("Eigenschaften des gewählten Widgets")
                }
                Menu {
                    ForEach(WidgetKind.allCases, id: \.self) { k in
                        Button("\(k.displayName) hinzufügen") { model.addWidget(k) }
                    }
                    Divider()
                    Button("Starterlayout wiederherstellen", role: .destructive) { model.resetLayoutToStarter() }
                } label: { Image(systemName: "plus.square") }
                    .menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel("Widget hinzufügen oder Layout zurücksetzen")
            }
            if model.mappingMode {
                Button { model.mappingMode = false } label: {
                    Label("Mapping beenden", systemImage: "keyboard").font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Theme.executor[2], in: Capsule()).foregroundStyle(.black)
                }
                .buttonStyle(.plain).accessibilityLabel("Mapping beenden")
            }
            Button { showSettings = true } label: { Image(systemName: "gearshape").frame(minWidth: 40, minHeight: 36).contentShape(Rectangle()) }
                .buttonStyle(.borderless).accessibilityLabel("Einstellungen")
            if model.layoutEditorEnabled {
            Button { model.editMode.toggle() } label: {
                Text(model.editMode ? "EDIT" : "LIVE")
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(model.editMode ? Theme.edit : Theme.surfaceRaised, in: Capsule())
                    .foregroundStyle(model.editMode ? .black : Theme.text)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(LocalizedStringKey(model.editMode ? "Edit-Modus, zu Live wechseln" : "Live-Modus, zu Edit wechseln"))
            }
        }
        .font(.system(size: 17))
        .padding(.horizontal, 12).padding(.vertical, 5)
        .background(Theme.chassis)
    }
}

private struct PageTabs: View {
    @Environment(AppModel.self) private var model
    @Binding var renamingPage: Bool
    @Binding var pageName: String

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.layout.pages) { p in
                        Button(LocalizedStringKey(p.name)) { model.selectedPageID = p.id }
                            .buttonStyle(.plain)
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(p.id == model.selectedPageID ? Theme.accent : Theme.surfaceRaised, in: Capsule())
                            .foregroundStyle(p.id == model.selectedPageID ? Color.black : Theme.text)
                    }
                }
            }
            if model.editMode {
                Button { pageName = model.currentPage.name; renamingPage = true } label: { Image(systemName: "pencil") }
                    .buttonStyle(.borderless).accessibilityLabel("Seite umbenennen")
                Button { model.removePage(model.selectedPageID) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).disabled(model.layout.pages.count < 2).accessibilityLabel("Seite löschen")
                Button { model.addPage() } label: { Image(systemName: "plus") }
                    .buttonStyle(.borderless).accessibilityLabel("Seite hinzufügen")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(Theme.background)
    }
}

struct SettingsFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// Alle Einstellungen an einem Ort: Pult, Verbindung, Tasten und MIDI, Werkzeuge, Sicherungen, Diagnose, Mehrgeraete-Pult.
struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var exporting = false
    @State private var importing = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                if model.demoMode {
                    Section {
                        Label("Demo-Modus an: Es wird nichts an ein Pult gesendet. Schalte ihn unten aus, um Dein Pult zu verbinden.", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(.black)
                            .listRowBackground(Theme.warning)
                    }
                }
                Section("Verbindung") {
                    // Liste statt Menue: alle Pulte sind sichtbar und immer waehlbar. Ein Wechsel trennt die Verbindung.
                    Picker("Pult", selection: $model.choice) {
                        ForEach(AdapterChoice.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                    if !model.demoMode {
                        LabeledContent("IP-Adresse") { TextField("192.168.0.10", text: $model.host).multilineTextAlignment(.trailing).disabled(model.isActive) }
                        LabeledContent("Sendeport") { TextField("8000", text: $model.portText).multilineTextAlignment(.trailing).disabled(model.isActive) }
                        if !model.choice.usesTCP { LabeledContent("Empfangsport") { TextField("optional", text: $model.listenPortText).multilineTextAlignment(.trailing).disabled(model.isActive) } }
                        Text(model.choice.usesTCP ? "Protokoll: TCP" : "Protokoll: UDP").font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    }
                    Button(LocalizedStringKey(model.isActive ? "Trennen" : (model.demoMode ? "Demo starten" : "Verbinden"))) {
                        Task { model.isActive ? await model.disconnect() : await model.connect() }
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    Text(model.statusText).font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    if let h = model.statusHint { Text(h).font(.system(size: 12)).foregroundStyle(Theme.warning) }
                    if let e = model.lastError { Text(e).font(.system(size: 12)).foregroundStyle(Theme.error) }
                    Toggle("Demo-Modus (Mock-Pult, sendet nichts)", isOn: $model.demoMode).disabled(model.isActive)
                }
                #if os(iOS)
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
                #endif
                Section("Tasten und MIDI") {
                    Toggle("MIDI-Eingang nutzen", isOn: Binding(get: { model.midiRunning }, set: { $0 ? model.startMIDI() : model.stopMIDI() }))
                    Text(model.midiInfo).font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    Button(LocalizedStringKey(model.mappingMode ? "Mapping beenden" : "Mapping starten (MIDI Learn)")) {
                        model.mappingMode.toggle()
                        if model.mappingMode { dismiss() }
                    }
                    Text("Nach dem Start: Tippe ein Element an, dann drücke eine Taste oder sende MIDI. Langes Drücken löscht die Belegung.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
                if model.choice == .grandma3Runtime { PluginSection() }
                Section("Farbschema der Pult-Oberfläche") { ThemePicker() }
                if model.choice == .chimp {
                    Section("Werkzeuge") {
                        NavigationLink("Tap-Tempo, Pan und Tilt, Merkmale, Farbe") { ToolsView() }
                    }
                }
                if model.layoutEditorEnabled {
                    Section("Sicherungen des Layouts") {
                        let list = model.backups
                        if list.isEmpty { Text("Noch keine Sicherung").foregroundStyle(Theme.textMuted) }
                        ForEach(Array(list.prefix(10).enumerated()), id: \.offset) { _, b in
                            Button("Wiederherstellen: \(b.date.formatted(date: .abbreviated, time: .standard))") { model.restore(b) }
                        }
                    }
                }
                Section("Sicherung der Einstellungen") {
                    Button("Einstellungen und Belegungen sichern") { exporting = true }
                    Button("Sicherung wiederherstellen") { importing = true }.disabled(model.isActive)
                    Text("Enthält Pult, Adresse, Ports, Sektion sowie MIDI- und Tastatur-Belegungen als JSON-Datei. Wiederherstellen geht nur im getrennten Zustand.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
                if model.choice == .chimp {
                    Section("Chimp-Schnelltest") {
                        Text(model.chimpVariantText).font(.system(size: 12, weight: .semibold))
                        Button("Nächste Variante testen") { model.chimpVariant = model.chimpVariant.next }
                        Text("Nach jedem Wechsel etwa 10 Sekunden warten und am Pult bei Clients Connected nachsehen.")
                            .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                        Picker("Quellport", selection: $model.chimpVariant.sendFromListenPort) {
                            Text("Empfangsport").tag(true)
                            Text("Zufällig").tag(false)
                        }
                        Picker("Ping", selection: $model.chimpVariant.ping) {
                            Text("Leeres Typ-Tag").tag(ChimpVariant.Ping.emptyTypeTag)
                            Text("Ohne Typ-Tag").tag(ChimpVariant.Ping.noTypeTag)
                            Text("Aus").tag(ChimpVariant.Ping.off)
                        }
                        Picker("Zahlentyp", selection: $model.chimpVariant.numberFormat) {
                            Text("Float").tag(ChimpProfile.NumberFormat.float)
                            Text("Int").tag(ChimpProfile.NumberFormat.int)
                        }
                        Button("Testtaste senden (Ziffer 1)") { model.sendChimpTest() }.disabled(!model.isConnected)
                        Text("Am Pult sollte eine 1 in der Kommandozeile erscheinen. Wenn nicht, den Zahlentyp wechseln und erneut senden. Mit Clear am Pult löschst Du sie.")
                            .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    }
                }
                Section("Diagnose") {
                    ForEach(Array(model.diagnosis.enumerated()), id: \.offset) { _, d in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: d.ok == nil ? "circle.dotted" : (d.ok! ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"))
                                .foregroundStyle(d.ok == nil ? Theme.textMuted : (d.ok! ? Theme.ok : Theme.warning))
                            Text(d.text).font(.system(size: 13))
                        }
                    }
                    NavigationLink("Protokoll") { LogSheet() }
                }
                Section("Pult über mehrere Geräte") {
                    Picker("Sektion dieses Geräts", selection: $model.section) {
                        Text("Ganzes Pult").tag(PultSection?.none)
                        ForEach(PultSection.allCases, id: \.self) { Text(LocalizedStringKey($0.title)).tag(PultSection?.some($0)) }
                    }
                    if model.link.isActive {
                        Text(model.link.summary + (model.link.note.isEmpty ? "" : ": " + model.link.note))
                            .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                        Stepper("Gemeinsame Seite: \(model.link.sharedPage)", value: Binding(
                            get: { model.link.sharedPage }, set: { model.link.setPage($0) }), in: 1...99)
                        Button("Kopplung beenden", role: .destructive) { model.link.stop() }
                    } else {
                        Button("Als Host starten") { model.link.start(as: .host, section: model.section ?? .left) }
                        Button("Host suchen und beitreten") { model.link.start(as: .client, section: model.section ?? .middle) }
                    }
                    Text("Die Sektion gilt nur bei aktiver Kopplung, sonst zeigt dieses Gerät das ganze Pult. Drei Geräte im selben WLAN bilden zusammen ein grandMA3 full-size. Die gemeinsame Seite wird synchronisiert, die Executor-Seite im Pult schaltest Du weiter am Pult selbst.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
                Section("Erweitert") {
                    Toggle("Layout-Editor (Entwickler)", isOn: $model.layoutEditorEnabled).disabled(model.isActive)
                    Text("Aus: feste Pult-Oberfläche. An: frei anordenbares Layout.").font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Einstellungen")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .fileExporter(isPresented: $exporting, document: SettingsFile(data: model.settingsBackupData() ?? Data()),
                      contentType: .json, defaultFilename: "GrandOSC-Einstellungen") { _ in }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            if let d = try? Data(contentsOf: url) { model.restoreSettings(from: d) }
        }
        .frame(minWidth: 460, minHeight: 560)
        .presentationDetents([.large])
    }
}

struct LogSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(model.log.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.system(size: 11, design: .default)).foregroundStyle(Theme.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle("Protokoll")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}


/// Umschalter fuer die Panels: ein Segment mit gleitender Auswahl.
private struct PanelSwitch: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ns
    private var isMac: Bool {
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    var body: some View {
        HStack(spacing: 2) {
            if sizeClass != .compact && (model.layout.pages.count == 3 || isMac) {
                seg("Gesamtpult", on: model.showsCombined || model.showsFullConsole) { model.showAllPanels = true }
            }
            ForEach(model.layout.pages) { p in
                seg(p.name, on: !(model.showsCombined || model.showsFullConsole) && p.id == model.selectedPageID) {
                    model.selectedPageID = p.id
                    model.showAllPanels = false
                }
            }
        }
        .padding(2)
        .background(Theme.groove, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private func seg(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            if reduceMotion { action() } else { withAnimation(.spring(response: 0.28, dampingFraction: 0.85), action) }
        } label: {
            Text(LocalizedStringKey(title)).font(.system(size: sizeClass == .compact ? 11 : 12, weight: .semibold)).tracking(sizeClass == .compact ? 0 : 0.2)
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Color.white : Theme.textMuted)
                .padding(.horizontal, sizeClass == .compact ? 3 : 14).frame(minWidth: sizeClass == .compact ? 0 : 64, minHeight: 28)
                .background {
                    if on {
                        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Theme.surfaceRaised)
                            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(.white.opacity(0.1), lineWidth: 1))
                            .matchedGeometryEffect(id: "sel", in: ns)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Ein Panel des Pults: abgesetzte Sektion mit Siebdruck-Titel und eingelassener Fuge.
struct PanelSection: View {
    @Environment(AppModel.self) private var model
    let pageID: UUID
    var columns: Range<Int>? = nil

    var body: some View {
        let name = model.layout.pages.first { $0.id == pageID }?.name ?? ""
        VStack(alignment: .leading, spacing: 2) {
            if model.layout.dimensions(ofPage: pageID).columns < 100 {
                Text(name.uppercased()).font(.system(size: 9, weight: .bold, design: .default))
                    .foregroundStyle(Theme.silk).padding(.leading, 4)
            }
            CanvasView(pageID: pageID, columns: columns)
        }
        .padding(5)
        .background(Theme.chassis, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.groove, lineWidth: 3))
    }
}

/// Alle Panels in einer Pultansicht, Querformat: Playback links, Programmer und Befehle rechts.
struct PultView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let pages = model.layout.pages
        let play = pages.first { $0.name == "Playback" } ?? pages[0]
        let rest = pages.filter { $0.id != play.id }
        let dp = model.layout.dimensions(ofPage: play.id)
        let rightCols = rest.map { model.layout.dimensions(ofPage: $0.id).columns }.max() ?? 12
        let restRows = rest.map { model.layout.dimensions(ofPage: $0.id).rows }
        let rowSum = max(restRows.reduce(0, +), 1)
        HStack(alignment: .top, spacing: 6) {
            GeometryReader { geo in
                let w = (geo.size.width - 6) * CGFloat(dp.columns) / CGFloat(dp.columns + rightCols)
                HStack(alignment: .top, spacing: 6) {
                    PanelSection(pageID: play.id).frame(width: w)
                    GeometryReader { g in
                        VStack(spacing: 6) {
                            ForEach(Array(rest.enumerated()), id: \.element.id) { i, p in
                                PanelSection(pageID: p.id)
                                    .frame(height: (g.size.height - 6 * CGFloat(rest.count - 1)) * CGFloat(restRows[i]) / CGFloat(rowSum))
                            }
                        }
                    }
                }
            }
        }
        .padding(6)
        .background(Color.black.opacity(0.25))
    }
}

/// Verbindungspunkt mit dezentem Puls, solange verbunden.
private struct StatusDot: View {
    let color: Color
    let pulsing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = false

    var body: some View {
        ZStack {
            if pulsing && !reduceMotion {
                Circle().fill(color.opacity(0.35)).frame(width: 10, height: 10)
                    .scaleEffect(phase ? 2.2 : 1).opacity(phase ? 0 : 0.8)
            }
            Circle().fill(color).frame(width: 10, height: 10)
        }
        .frame(width: 18, height: 18)
        .animation(.easeOut(duration: 0.3), value: color)
        // Dauerhafte Animation nur, solange wirklich gesucht wird.
        .onAppear { setPulse(pulsing) }
        .onChange(of: pulsing) { _, now in setPulse(now) }
        .accessibilityHidden(true)
    }

    private func setPulse(_ on: Bool) {
        if on && !reduceMotion {
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { phase = true }
        } else {
            var t = Transaction(); t.animation = nil
            withTransaction(t) { phase = false }
        }
    }
}
