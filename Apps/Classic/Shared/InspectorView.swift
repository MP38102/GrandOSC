import SwiftUI
import GrandOSCCore

private enum TargetType: String, CaseIterable, Identifiable {
    case none = "Kein Ziel", fader = "Fader (Seite/Nr.)", key = "Taste (Seite/Nr.)", namedFader = "Fader (Name)",
         namedKey = "Taste (Name)", command = "Befehl", encoder = "Encoder-Drehung"
    var id: String { rawValue }

    init(_ t: WidgetTarget) {
        switch t {
        case .none: self = .none
        case .fader: self = .fader
        case .key: self = .key
        case .namedFader: self = .namedFader
        case .namedKey: self = .namedKey
        case .command, .cmdToken, .cmdEnter, .cmdClear, .attribute: self = .command
        case .encoderTurn: self = .encoder
        }
    }

    var empty: WidgetTarget {
        switch self {
        case .none: .none
        case .fader: .fader(page: 1, number: 1)
        case .key: .key(page: 1, number: 1)
        case .namedFader: .namedFader("fader/1")
        case .namedKey: .namedKey("")
        case .command: .command("")
        case .encoder: .encoderTurn(index: 1)
        }
    }
}

struct InspectorView: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget

    var body: some View {
        Form {
            Section("Widget") {
                TextField("Titel", text: binding(\.title))
                Picker("Art", selection: binding(\.kind)) {
                    ForEach(WidgetKind.allCases, id: \.self) { Text(LocalizedStringKey($0.displayName)).tag($0) }
                }
                if widget.kind == .label {
                    Toggle("Verbindungsstatus zeigen", isOn: binding(\.showsStatus))
                }
            }
            if widget.kind != .label { targetSection }
            Section("Größe und Position (Raster)") {
                Stepper("Breite \(widget.rect.cols)", value: Binding(get: { widget.rect.cols },
                    set: { model.resizeWidget(widget.id, cols: $0, rows: widget.rect.rows) }), in: 1...model.layout.columns)
                Stepper("Höhe \(widget.rect.rows)", value: Binding(get: { widget.rect.rows },
                    set: { model.resizeWidget(widget.id, cols: widget.rect.cols, rows: $0) }), in: 1...model.layout.rows)
                Stepper("Spalte \(widget.rect.col + 1)", value: Binding(get: { widget.rect.col },
                    set: { model.moveWidget(widget.id, col: $0, row: widget.rect.row) }), in: 0...max(model.layout.columns - 1, 0))
                Stepper("Reihe \(widget.rect.row + 1)", value: Binding(get: { widget.rect.row },
                    set: { model.moveWidget(widget.id, col: widget.rect.col, row: $0) }), in: 0...max(model.layout.rows - 1, 0))
            }
            Section {
                Button("Widget löschen", role: .destructive) { model.removeWidget(widget.id) }
            }
        }
        .formStyle(.grouped)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<PanelWidget, T>) -> Binding<T> {
        Binding(get: { widget[keyPath: keyPath] },
                set: { v in model.updateWidget(widget.id) { $0[keyPath: keyPath] = v } })
    }

    @ViewBuilder private var targetSection: some View {
        Section("Ziel am Pult") {
            Picker("Typ", selection: Binding(get: { TargetType(widget.target) },
                                             set: { t in model.updateWidget(widget.id) { $0.target = t.empty } })) {
                ForEach(TargetType.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
            }
            switch widget.target {
            case .none: EmptyView()
            case .fader(let p, let n):
                intField("Seite/Bank", p) { v in model.updateWidget(widget.id) { $0.target = .fader(page: v, number: n) } }
                intField("Nummer", n) { v in model.updateWidget(widget.id) { $0.target = .fader(page: p, number: v) } }
            case .key(let p, let n):
                intField("Seite", p) { v in model.updateWidget(widget.id) { $0.target = .key(page: v, number: n) } }
                intField("Nummer", n) { v in model.updateWidget(widget.id) { $0.target = .key(page: p, number: v) } }
            case .namedFader(let s):
                TextField("Name, z. B. fader/3", text: Binding(get: { s }, set: { v in model.updateWidget(widget.id) { $0.target = .namedFader(v) } }))
            case .namedKey(let s):
                TextField("Name, z. B. go_0", text: Binding(get: { s }, set: { v in model.updateWidget(widget.id) { $0.target = .namedKey(v) } }))
            case .command(let s):
                TextField("Befehl", text: Binding(get: { s }, set: { v in model.updateWidget(widget.id) { $0.target = .command(v) } }))
                if widget.kind == .toggle {
                    TextField("Befehl für „aus“ (optional)", text: Binding(get: { widget.offCommand ?? "" },
                        set: { v in model.updateWidget(widget.id) { $0.offCommand = v.isEmpty ? nil : v } }))
                }
            case .cmdToken, .cmdEnter, .cmdClear, .attribute:
                Text(widget.target.summary).font(.system(size: 12)).foregroundStyle(Theme.textMuted)
            case .encoderTurn(let i):
                intField("Encoder", i) { v in model.updateWidget(widget.id) { $0.target = .encoderTurn(index: v) } }
            }
            Text("Belegungen sind Beispiele. Ob sie am echten Pult stimmen, ist nicht geprüft.")
                .font(.system(size: 11)).foregroundStyle(Theme.textMuted)
        }
    }

    private func intField(_ title: String, _ value: Int, set: @escaping (Int) -> Void) -> some View {
        LabeledContent(title) {
            TextField("", value: Binding(get: { value }, set: { set($0) }), format: .number)
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
        }
    }
}
