import SwiftUI

@main
struct GrandOSCApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ConsoleView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
        #if os(macOS)
        .defaultSize(width: 1500, height: 740)
        #endif
        #if os(macOS)
        WindowGroup("Panel", id: "panel", for: String.self) { $name in
            PanelWindow(pageName: name ?? "")
                .environment(model)
                .preferredColorScheme(.dark)
        }
        Window("Werkzeuge", id: "tools") {
            ToolsView().frame(minWidth: 460, minHeight: 600)
                .environment(model)
                .preferredColorScheme(.dark)
        }
        Window("Licht", id: "light") {
            LightingView().frame(minWidth: 560, minHeight: 560)
                .preferredColorScheme(.dark)
        }
        .commands { WindowCommands(model: model) }
        #endif
    }
}

#if os(macOS)
/// Eine Pult-Seite als eigenes Fenster, etwa Executors links und Programmer auf dem zweiten Bildschirm.
struct PanelWindow: View {
    @Environment(AppModel.self) private var model
    let pageName: String
    var body: some View {
        if let page = model.layout.pages.first(where: { $0.name == pageName }) {
            PanelSection(pageID: page.id).padding(6)
                .frame(minWidth: 700, minHeight: 400)
                .background(Theme.background)
                .navigationTitle(pageName)
        } else {
            Text("Seite nicht vorhanden").foregroundStyle(Theme.textMuted)
        }
    }
}

struct WindowCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    var body: some Commands {
        CommandMenu("Fenster oeffnen") {
            Button("Executors als eigenes Fenster") { openWindow(id: "panel", value: "Executors") }
                .keyboardShortcut("1", modifiers: [.command, .option])
            Button("Programmer als eigenes Fenster") { openWindow(id: "panel", value: "Programmer") }
                .keyboardShortcut("2", modifiers: [.command, .option])
            Button("Licht (eigene DMX-Engine)") { openWindow(id: "light") }
                .keyboardShortcut("l", modifiers: [.command, .option])
            Button("Werkzeuge") { openWindow(id: "tools") }
                .keyboardShortcut("t", modifiers: [.command, .option])
            Divider()
            Button(model.showAllPanels ? "Ansicht: Getrennt" : "Ansicht: Gesamtpult") { model.showAllPanels.toggle() }
                .keyboardShortcut("g", modifiers: [.command, .option])
            Button(model.mappingMode ? "Mapping beenden" : "Mapping starten") { model.mappingMode.toggle() }
                .keyboardShortcut("m", modifiers: [.command, .option])
        }
    }
}
#endif
