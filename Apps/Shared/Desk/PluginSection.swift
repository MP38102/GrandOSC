import SwiftUI
import UniformTypeIdentifiers

/// Die mitgelieferten MA3-Plugins als Ordner zum Sichern auf USB-Stick oder Rechner.
struct PluginFolder: FileDocument {
    static let readableContentTypes: [UTType] = [.folder]
    init() {}
    init(configuration: ReadConfiguration) throws {}
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let url = Bundle.main.url(forResource: "MA3", withExtension: nil) else { throw CocoaError(.fileNoSuchFile) }
        return try FileWrapper(url: url, options: .immediate)
    }
}

struct PluginSection: View {
    @Environment(AppModel.self) private var model
    @State private var exporting = false
    @State private var failed = false

    var body: some View {
        Section("Verbindungsfolge") {
            step("Warte auf die Runtime", done: model.isActive)
            step("Pult sendet (OSC-Rückmeldung)", done: model.isActive && model.deskPhase != .waitingForRuntime)
            step("Verbunden mit dem Runtime-Plugin", done: model.isActive && model.deskPhase == .connected)
            Text("Pakete gesendet: \(model.traffic.sent), empfangen: \(model.traffic.received)")
                .font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.textMuted)
        }
        Section("grandMA3 Plugins") {
            Button("Plugins exportieren") { exporting = true }
            if failed { Text("Export fehlgeschlagen").foregroundStyle(Theme.error) }
            Text("1. Dateien nach gma3_library/datapools/plugins/GrandOSC kopieren. 2. Im Plugin-Pool je Feld Import. 3. Setup antippen und IP dieses Geräts eingeben. 4. Layout, dann Runtime antippen.")
                .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
            Text("Die Plugins sind noch an keinem grandMA3 gelaufen.")
                .font(.system(size: 12)).foregroundStyle(Theme.warning)
        }
        .fileExporter(isPresented: $exporting, document: PluginFolder(), contentType: .folder,
                      defaultFilename: "GrandOSC-Plugins") { if case .failure = $0 { failed = true } }
    }

    private func step(_ title: LocalizedStringKey, done: Bool) -> some View {
        Label(title, systemImage: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? Theme.ok : Theme.textMuted)
    }
}
