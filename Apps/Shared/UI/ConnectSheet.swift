import SwiftUI
import GrandOSCCore
import UniformTypeIdentifiers

struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// Verbindung und Einstellungen an einem Ort.
struct ConnectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var exporting = false
    @State private var importing = false
    @State private var backup = BackupFile(data: Data())

    private enum Page: String, CaseIterable, Identifiable {
        case connection, control, look, midi, data, info, help
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .connection: "Verbindung"
            case .control: "Bedienung"
            case .look: "Darstellung"
            case .midi: "MIDI"
            case .data: "Daten und Plugins"
            case .info: "Info"
            case .help: "Hilfe"
            }
        }
        var symbol: String {
            switch self {
            case .connection: "network"
            case .control: "slider.horizontal.3"
            case .look: "paintpalette"
            case .midi: "pianokeys"
            case .data: "externaldrive"
            case .info: "info.circle"
            case .help: "questionmark.circle"
            }
        }
    }

    @State private var page: Page? = .connection
    @State private var confirmReset = false

    @ViewBuilder private var connectionPage: some View {
        @Bindable var model = model
        Form {
                Section("Pult") {
                    Picker("Pult", selection: $model.choice) {
                        ForEach(AdapterChoice.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    Toggle("Demo ohne Pult", isOn: $model.demoMode).disabled(model.isActive)
                    if model.choice == .grandma3 {
                        Toggle("Runtime-Plugin nutzen (optional)", isOn: $model.useRuntime).disabled(model.isActive)
                        Text("Aus: reines OSC, kein Plugin nötig. An: Executor-Kacheln und Layout-Ansicht, wenn die GrandOSC-Plugins am Pult laufen.")
                            .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    }
                    if !model.demoMode {
                        LabeledContent("IP-Adresse") { field("192.168.0.10", $model.host) }
                        LabeledContent("Sendeport") { field("8000", $model.portText) }
                        LabeledContent("Empfangsport") { field("optional", $model.listenPortText) }
                    }
                    if model.isActive {
                        Button("Trennen", role: .destructive) { Task { await model.disconnect() } }
                    } else {
                        Button(model.demoMode ? "Demo starten" : "Verbinden") { Task { await model.connect() } }
                    }
                }
                Section {
                    HStack {
                        Circle().fill(model.statusColor).frame(width: 9, height: 9)
                        Text(verbatim: model.statusText)
                    }
                    if model.isActive, !model.demoMode {
                        LabeledContent("Pakete") {
                            Text(verbatim: "RX \(DisplayFormat.shortCount(model.traffic.received))  TX \(DisplayFormat.shortCount(model.traffic.sent))")
                                .font(.system(.footnote, design: .monospaced))
                        }
                    }
                    ForEach(Array(model.diagnosis.enumerated()), id: \.offset) { _, item in
                        Label {
                            Text(verbatim: item.text).font(.system(size: 13))
                        } icon: {
                            Image(systemName: item.ok == true ? "checkmark.circle.fill" : item.ok == false ? "exclamationmark.triangle.fill" : "info.circle")
                                .foregroundStyle(item.ok == true ? Theme.ok : item.ok == false ? Theme.error : Theme.textMuted)
                        }
                    }
                    if model.choice == .chimp, model.isConnected {
                        Button("Pult abgleichen") { model.syncConsole() }
                    }
                    if model.choice == .chimp, model.isActive, !model.demoMode {
                        Button("Testtaste senden (Ziffer 1)") { model.tap("programmer/keypad/1") }
                        Button("Nächste Sende-Variante") { model.chimpVariant = model.chimpVariant.next }
                    }
                } header: { Text("Status") }
                Section("So richtest Du das Pult ein") {
                    ForEach(Array(model.setupSteps.enumerated()), id: \.offset) { i, step in
                        Text(verbatim: "\(i + 1). \(step)").font(.system(size: 13))
                    }
                }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var controlPage: some View {
        @Bindable var model = model
        Form {
                if model.choice == .chimp {
                    Section("Sicherheit") {
                        Toggle("Löschen bestätigen", isOn: $model.confirmDelete)
                        Text("Vor Enter fragt die App nach, wenn die Befehlszeile des Pults \"Delete\" enthält.")
                            .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    }
                }
                Section("Fader") {
                    Picker("Übernahme", selection: $model.faderMode) {
                        Text("Pickup").tag(FaderMode.pickup)
                        Text("Relativ").tag(FaderMode.relative)
                    }
                    .pickerStyle(.segmented)
                    Text(model.faderMode == .pickup ? "Tippen auf die Bahn springt direkt auf den Wert, danach folgt der Fader dem Finger." : "Der Finger zieht relativ zum Pultwert.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    Text("Ist der Stand unbekannt, sendet der Fader erst nach ruhigem Halten.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
                #if os(iOS)
                Section("Unterwegs") {
                    Toggle("Display anlassen, solange verbunden", isOn: $model.keepAwake)
                    Text("Wechselt das WLAN oder wacht das Gerät auf, verbindet die App neu. Gehaltene Tasten werden beim Verlassen der App und bei Verbindungsverlust losgelassen.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
                #endif
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var lookPage: some View {
        @Bindable var model = model
        Form {
                Section("Darstellung") { ThemePicker(); ThemeColorsEditor() }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var midiPage: some View {
        @Bindable var model = model
        Form {
                Section("MIDI") {
                    Toggle("MIDI-Eingang nutzen", isOn: Binding(get: { model.midiRunning }, set: { $0 ? model.startMIDI() : model.stopMIDI() }))
                    Text(verbatim: model.midiInfo).font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    if model.midiRunning {
                        Toggle("Lernen: Element antippen, dann Regler bewegen", isOn: $model.learning)
                        Button("Belegung löschen", role: .destructive) { model.clearMIDI() }.disabled(model.midiBindings.isEmpty)
                    }
                }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var dataPage: some View {
        @Bindable var model = model
        Form {
                if model.choice == .grandma3 {
                    Section("Plugins") {
                        let files = PluginFiles.urls
                        if files.isEmpty {
                            Text("Plugin-Dateien nicht in der App gefunden").font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                        } else {
                            ShareLink(items: files) { Label("Plugin-Dateien exportieren", systemImage: "square.and.arrow.up") }
                        }
                        Text("Optional. Die sechs Dateien nach gma3_library/datapools/plugins/GrandOSC kopieren und im Plugin-Pool importieren. Ohne Plugin läuft alles über reines OSC.")
                            .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    }
                }
                Section("Sicherung") {
                    Button("Einstellungen sichern") {
                        if let d = try? model.backupData() { backup = BackupFile(data: d); exporting = true }
                    }
                    Button("Sicherung einlesen") { importing = true }.disabled(model.isActive)
                    Text("Enthält Pult, Adresse, Ports und MIDI-Belegung. Namen und Farben nicht.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
                Section("Zurücksetzen") {
                    Button("Alle Einstellungen zurücksetzen", role: .destructive) { confirmReset = true }.disabled(model.isActive)
                    Text("Setzt Pult, Adresse, Ports, MIDI-Belegung und Darstellung auf den Auslieferungszustand. Danach die App neu starten.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var infoPage: some View {
        let info = Bundle.main.infoDictionary
        Form {
            Section("GrandOSC") {
                LabeledContent("Version", value: "\(info?["CFBundleShortVersionString"] as? String ?? "-") (\(info?["CFBundleVersion"] as? String ?? "-"))")
                Text("Fernbedienung für grandMA3 und Infinity Chimp über OSC. Es gibt kein Konto, keine Werbung und keine Auswertung. Die App spricht nur mit dem Pult im eigenen Netz.")
                    .font(.system(size: 13)).foregroundStyle(Theme.textMuted)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var helpPage: some View {
        @Bindable var model = model
        Form {
                Section("Hilfe") { NavigationLink("Hilfe und Fehlersuche") { HelpView() } }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private func detail(_ p: Page) -> some View {
        switch p {
        case .connection: connectionPage
        case .control: controlPage
        case .look: lookPage
        case .midi: midiPage
        case .data: dataPage
        case .info: infoPage
        case .help: helpPage
        }
    }

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { p in
                Label(p.title, systemImage: p.symbol).tag(p)
            }
            .navigationTitle("Einstellungen")
        } detail: {
            NavigationStack {
                detail(page ?? .connection)
                    .navigationTitle(Text((page ?? .connection).title))
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            }
            .confirmationDialog("Alle Einstellungen zurücksetzen?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Zurücksetzen", role: .destructive) {
                    if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
                    dismiss()
                }
            } message: { Text("Das lässt sich nicht rückgängig machen.") }
            .fileExporter(isPresented: $exporting, document: backup, contentType: .json, defaultFilename: "GrandOSC-Sicherung") { _ in }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let d = try? Data(contentsOf: url) { model.restoreBackup(d) }
            }
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 620)
        #endif
    }

    private func field(_ prompt: LocalizedStringKey, _ text: Binding<String>) -> some View {
        TextField("", text: text, prompt: Text(prompt))
            .multilineTextAlignment(.trailing)
            .autocorrectionDisabled()
            #if os(iOS)
            .keyboardType(.numbersAndPunctuation)
            #endif
            .disabled(model.isActive)
    }
}

/// Die mitgelieferten grandMA3-Plugin-Dateien (Lua und XML) aus dem App-Paket.
enum PluginFiles {
    static var urls: [URL] {
        guard let dir = Bundle.main.url(forResource: "MA3", withExtension: nil) else { return [] }
        let all = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return all.filter { ["lua", "xml"].contains($0.pathExtension) }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
