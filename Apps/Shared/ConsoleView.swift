import SwiftUI
import GrandOSCCore

struct ConsoleView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showConnection = false
    @State private var showLog = false
    @State private var renamingPage = false
    @State private var pageName = ""

    private var compact: Bool { sizeClass == .compact }

    var body: some View {
        VStack(spacing: 0) {
            if model.demoMode { SimulationBanner() }
            TopBar(showConnection: $showConnection, showLog: $showLog)
            PageTabs(renamingPage: $renamingPage, pageName: $pageName)
            HStack(spacing: 0) {
                CanvasView()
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
        .onAppear { model.setCompact(compact) }
        .onChange(of: sizeClass) { model.setCompact(compact) }
        .sheet(isPresented: $showConnection) { ConnectionSheet() }
        .sheet(isPresented: $showLog) { LogSheet() }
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

struct SimulationBanner: View {
    var body: some View {
        Text("SIMULATION: Mock-Pult, kein echtes Geraet")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(Theme.warning, ignoresSafeAreaEdges: [])
            .accessibilityLabel("Simulation, Mock-Pult, kein echtes Geraet")
    }
}

private struct TopBar: View {
    @Environment(AppModel.self) private var model
    @Binding var showConnection: Bool
    @Binding var showLog: Bool

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(model.statusColor).frame(width: 10, height: 10)
            Text(model.statusText).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            if model.editMode {
                if model.selectedWidget != nil {
                    Button { model.inspectorOpen = true } label: { Image(systemName: "slider.horizontal.3") }
                        .buttonStyle(.borderless).accessibilityLabel("Eigenschaften des gewaehlten Widgets")
                }
                Menu {
                    ForEach(WidgetKind.allCases, id: \.self) { k in
                        Button("\(k.displayName) hinzufuegen") { model.addWidget(k) }
                    }
                    Divider()
                    Button("Starterlayout wiederherstellen", role: .destructive) { model.resetLayoutToStarter() }
                } label: { Image(systemName: "plus.square") }
                    .menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel("Widget hinzufuegen oder Layout zuruecksetzen")
            }
            Button { showLog = true } label: { Image(systemName: "list.bullet.rectangle") }
                .buttonStyle(.borderless).accessibilityLabel("Protokoll")
            Button { showConnection = true } label: { Image(systemName: "cable.connector") }
                .buttonStyle(.borderless).accessibilityLabel("Verbindung")
            if model.layoutEditorEnabled {
            Button { model.editMode.toggle() } label: {
                Text(model.editMode ? "EDIT" : "LIVE")
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(model.editMode ? Theme.edit : Theme.surfaceRaised, in: Capsule())
                    .foregroundStyle(model.editMode ? .black : Theme.text)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.editMode ? "Edit Mode, zu Live wechseln" : "Live Mode, zu Edit wechseln")
            }
        }
        .font(.system(size: 17))
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Theme.surface)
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
                        Button(p.name) { model.selectedPageID = p.id }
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
                    .buttonStyle(.borderless).disabled(model.layout.pages.count < 2).accessibilityLabel("Seite loeschen")
                Button { model.addPage() } label: { Image(systemName: "plus") }
                    .buttonStyle(.borderless).accessibilityLabel("Seite hinzufuegen")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(Theme.background)
    }
}

struct ConnectionSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("Pult") {
                    Picker("Pult", selection: $model.choice) {
                        ForEach(AdapterChoice.allCases) { Text($0.title).tag($0) }
                    }
                    .disabled(model.isActive)
                    Toggle("Demo (SIMULATION, Mock-Pult)", isOn: $model.demoMode).disabled(model.isActive)
                }
                Section("Erweitert") {
                    Toggle("Layout-Editor (Entwickler)", isOn: $model.layoutEditorEnabled).disabled(model.isActive)
                    Text("Aus: feste Pult-Oberflaeche. An: frei anordenbares Layout.").font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
                if !model.demoMode {
                    Section("Netzwerk (\(model.choice.usesTCP ? "TCP" : "UDP"))") {
                        TextField("Pult-IP", text: $model.host)
                        TextField("Port", text: $model.portText)
                        if !model.choice.usesTCP { TextField("Empfangsport (optional)", text: $model.listenPortText) }
                    }
                    .disabled(model.isActive)
                    #if os(iOS)
                    .keyboardType(.numbersAndPunctuation)
                    .autocorrectionDisabled()
                    #endif
                }
                Section {
                    Button(model.isActive ? "Trennen" : "Verbinden") {
                        Task { model.isActive ? await model.disconnect() : await model.connect() }
                    }
                    Text(model.statusText).font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    if let e = model.lastError { Text(e).font(.system(size: 12)).foregroundStyle(Theme.error) }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Verbindung")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .frame(minWidth: 360, minHeight: 360)
        .presentationDetents([.medium, .large])
    }
}

struct LogSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(model.log.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.textMuted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .navigationTitle("Protokoll")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .frame(minWidth: 360, minHeight: 300)
    }
}
