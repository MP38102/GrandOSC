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
        .defaultSize(width: 1280, height: 820)
        #endif
        #if os(macOS)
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
            Shell()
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
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            // `-size 700x500` prueft ein kleines Fenster.
            if let j = args.firstIndex(of: "-size"), j + 1 < args.count {
                let v = args[j + 1].split(separator: "x").compactMap { Double($0) }
                if v.count == 2 { NSApp.windows.first { $0.isVisible }?.setContentSize(NSSize(width: v[0], height: v[1])) }
            }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            // Echtes Fenster (samt Blatt oder Popover) in PNG zeichnen. Braucht kein Bildschirmaufnahme-Recht.
            let name = URL(fileURLWithPath: args[i + 1]).deletingPathExtension().lastPathComponent
            for (n, window) in NSApp.windows.filter({ $0.isVisible && $0.contentView != nil }).enumerated() {
                guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                let out = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("\(name)-\(n).png")
                try? rep.representation(using: .png, properties: [:])?.write(to: out); NSLog("snapshot: %@", out.path)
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
struct WindowCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    var body: some Commands {
        CommandMenu("Pult") {
            ForEach(Array(Screen.allCases.enumerated()), id: \.element) { i, screen in
                Button(screen.title) { model.screen = screen }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
            }
            Divider()
            Button("Licht (eigene DMX-Engine)") { openWindow(id: "light") }
                .keyboardShortcut("l", modifiers: [.command, .option])
        }
    }
}
#endif
