import SwiftUI
import GrandOSCCore

/// Verbindung und Einstellungen an einem Ort.
struct ConnectSheet: View {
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
                    .pickerStyle(.segmented).labelsHidden()
                    Toggle("Demo ohne Pult", isOn: $model.demoMode).disabled(model.isActive)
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
                    ForEach(Array(model.diagnosis.enumerated()), id: \.offset) { _, item in
                        Label {
                            Text(verbatim: item.text).font(.system(size: 13))
                        } icon: {
                            Image(systemName: item.ok == true ? "checkmark.circle.fill" : item.ok == false ? "exclamationmark.triangle.fill" : "info.circle")
                                .foregroundStyle(item.ok == true ? Theme.ok : item.ok == false ? Theme.error : Theme.textMuted)
                        }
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
                Section("Fader") {
                    Picker("Übernahme", selection: $model.faderMode) {
                        Text("Pickup").tag(FaderMode.pickup)
                        Text("Relativ").tag(FaderMode.relative)
                    }
                    .pickerStyle(.segmented)
                    Text(model.faderMode == .pickup ? "Der Fader greift erst, wenn der Finger den Pultwert erreicht." : "Der Finger zieht relativ zum Pultwert.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    Text("Ist der Stand unbekannt, sendet der Fader erst nach ruhigem Halten.")
                        .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                }
                Section("Darstellung") { ThemePicker() }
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
            .navigationTitle("Verbindung")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 620)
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
