import SwiftUI
import GrandOSCCore

@main
struct GrandOSCApp: App {
    @State private var model = AppModel()
    @State private var theme = ThemeStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(theme)
                .preferredColorScheme(.dark)
        }
        #if os(macOS)
        .defaultSize(width: 1500, height: 740)
        #endif
        #if os(macOS)
        WindowGroup("Panel", id: "panel", for: String.self) { $name in
            PanelWindow(pageName: name ?? "")
                .environment(model)
                .environment(theme)
                .preferredColorScheme(.dark)
        }
        WindowGroup("Pult-Bereich", id: "desk", for: String.self) { $name in
            DeskWindow(workspace: DeskWorkspace(rawValue: name ?? "") ?? .layout)
                .environment(model)
                .environment(theme)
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

/// Wurzel: Startanimation nur beim kalten Start, danach das Pult.
struct RootView: View {
    @State private var showStartup = StartupGate.pending
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false

    var body: some View {
        ZStack {
            if model.choice == .grandma3Runtime { DeskView() } else { ConsoleView() }
            if showStartup {
                StartupView { showStartup = false; StartupGate.pending = false }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        #if os(iOS)
        // Nach Sperre oder App-Wechsel ist der Socket meist tot: neu verbinden.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { wasInBackground = true }
            if phase == .active, wasInBackground { wasInBackground = false; model.reconnect() }
        }
        #endif
        #if DEBUG && os(macOS)
        .task {
            // Nur fuer Doku-Screenshots: `-snapshot <pfad>` rendert die Ansicht in eine PNG-Datei und beendet die App (kein Bildschirmaufnahme-Recht noetig).
            let args = ProcessInfo.processInfo.arguments
            guard let i = args.firstIndex(of: "-snapshot"), i + 1 < args.count else { return }
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            let renderer = ImageRenderer(content: RootSnapshot().environment(model).environment(theme).preferredColorScheme(.dark)
                .frame(width: 1420, height: 900).background(Theme.background))
            renderer.scale = 2
            if let img = renderer.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                let out = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(URL(fileURLWithPath: args[i + 1]).lastPathComponent)
                try? png.write(to: out); NSLog("snapshot: %@", out.path)
            }
            NSApp.terminate(nil)
        }
        #endif
    }
}

enum StartupGate {
    /// Gilt je Prozess einmal: neue Fenster oder Seitenwechsel zeigen die Animation nicht erneut.
    @MainActor static var pending = true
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
        CommandMenu("Fenster öffnen") {
            Button("Executors als eigenes Fenster") { openWindow(id: "panel", value: "Executors") }
                .keyboardShortcut("1", modifiers: [.command, .option])
            Button("Programmer als eigenes Fenster") { openWindow(id: "panel", value: "Programmer") }
                .keyboardShortcut("2", modifiers: [.command, .option])
            Button("Executors des Pults als eigenes Fenster") { openWindow(id: "desk", value: DeskWorkspace.executors.rawValue) }
            Button("Layout als eigenes Fenster") { openWindow(id: "desk", value: DeskWorkspace.layout.rawValue) }
            Button("Licht (eigene DMX-Engine)") { openWindow(id: "light") }
                .keyboardShortcut("l", modifiers: [.command, .option])
            Divider()
            Button(LocalizedStringKey(model.showAllPanels ? "Ansicht: Getrennt" : "Ansicht: Gesamtpult")) { model.showAllPanels.toggle() }
                .keyboardShortcut("g", modifiers: [.command, .option])
            Button(LocalizedStringKey(model.mappingMode ? "Mapping beenden" : "Mapping starten")) { model.mappingMode.toggle() }
                .keyboardShortcut("m", modifiers: [.command, .option])
        }
    }
}
#endif

#if DEBUG && os(macOS)
private struct RootSnapshot: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.choice == .grandma3Runtime { DeskView() } else { ConsoleView() }
    }
}
#endif
