import SwiftUI
import GrandOSCCore

/// Bediensperre: deckt alles ab, Entsperren durch 2 Sekunden Halten.
struct LockOverlay: View {
    @Environment(AppModel.self) private var model
    @State private var holding = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea().contentShape(Rectangle())
            VStack(spacing: 18) {
                Image(systemName: "lock.fill").font(.system(size: 44))
                Text("Gesperrt").font(.pad(.title2))
                Text("Zum Entsperren 2 Sekunden halten").font(.footnote).opacity(0.7)
                ZStack {
                    Circle().stroke(.white.opacity(0.2), lineWidth: 6)
                    Circle().trim(from: 0, to: holding ? 1 : 0)
                        .stroke(Theme.edit, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(holding ? .linear(duration: 2) : .easeOut(duration: 0.2), value: holding)
                    Image(systemName: "lock.open").font(.system(size: 26))
                }
                .frame(width: 96, height: 96)
                .contentShape(Circle())
                .onLongPressGesture(minimumDuration: 2, pressing: { holding = $0 }, perform: { model.locked = false })
                .accessibilityLabel(Text("Entsperren"))
                .accessibilityAddTraits(.isButton)
            }
            .foregroundStyle(.white)
        }
        .transition(.opacity)
    }
}

/// Eigene Tastenfolgen fuer den Chimp. Antippen startet, lange druecken bearbeitet.
struct MacroScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var editing: AppModel.Macro?
    @State private var isNew = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: Metric.gap) {
            if model.macros.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bolt.square").font(.system(size: 34)).opacity(0.5)
                    Text("Noch keine Makros").font(.pad(.headline))
                    Text("Ein Makro drückt eine Folge von Tasten für Dich, zum Beispiel: record cue 1 enter. Ziffern werden einzeln gesendet.")
                        .font(.footnote).multilineTextAlignment(.center).opacity(0.7).frame(maxWidth: 380)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: Metric.gap)], spacing: Metric.gap) {
                        ForEach(model.macros) { m in
                            Button { model.runMacro(m.id) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: m.name).font(.pad(.headline))
                                    Text(verbatim: m.text).font(.system(.caption2, design: .monospaced)).lineLimit(3).opacity(0.7)
                                }
                                .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading).padding(14)
                                .background(theme.palette.key, in: RoundedRectangle(cornerRadius: Metric.radius))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Bearbeiten") { editing = m; isNew = false; error = nil }
                                Button("Löschen", role: .destructive) { model.deleteMacro(m.id) }
                            }
                        }
                    }
                }
            }
            Text("Makro lange drücken zum Bearbeiten oder Löschen.")
                .font(.footnote).foregroundStyle(Theme.textMuted).frame(maxWidth: .infinity, alignment: .leading)
            PadKey(title: String(localized: "Neues Makro"), symbol: "plus", strong: true, labeled: true,
                   onDown: { editing = AppModel.Macro(name: "", text: ""); isNew = true; error = nil })
                .frame(maxWidth: 320, minHeight: Metric.touch, maxHeight: Metric.touch)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(item: $editing) { m in MacroEditor(macro: m, isNew: isNew, close: { editing = nil }) }
    }
}

private struct MacroEditor: View {
    @Environment(AppModel.self) private var model
    @State var macro: AppModel.Macro
    let isNew: Bool
    let close: () -> Void
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $macro.name)
                TextField("Tasten, z. B. record cue 1 enter", text: $macro.text)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .font(.system(.body, design: .monospaced))
                if let error { Text(verbatim: error).foregroundStyle(Theme.error).font(.footnote) }
                Text("Erlaubt: die Tasten des Pults (record, cue, group, at, full, enter ...), Ziffern, plus, minus, thru. Delete und Move fragen vor dem Senden nach.")
                    .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
            }
            .navigationTitle(isNew ? "Neues Makro" : "Makro bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", action: close) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { if let e = model.saveMacro(macro) { error = e } else { close() } }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 320)
        #endif
    }
}
