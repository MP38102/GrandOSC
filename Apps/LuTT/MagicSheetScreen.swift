import SwiftUI
import LuTTCore

/// Zustand der LuTTOSC-Ansichten. Eine Instanz fuer die ganze App, damit die Patch-Abfrage den Tabwechsel uebersteht.
@MainActor @Observable
final class MagicSheetStore {
    static let shared = MagicSheetStore()

    private(set) var status: [LuTTObject: PatchStatus] = [:]
    /// Kommandozeile des Pults nach der Abfrage (Fehlertext oder Name, falls das Pult ihn zeigt).
    private(set) var lines: [LuTTObject: String] = [:]
    private(set) var probing = false
    private(set) var progress = 0.0
    private(set) var checkedAt: Date?
    private(set) var note: String?
    /// Mehrfach-Modus: Kacheln sammeln, dann mit einem Befehl waehlen.
    var multi = false
    private(set) var picked: [LuTTObject] = []
    /// Zuletzt von der App gewaehlt (das Pult meldet die Auswahl nicht zurueck).
    private(set) var selected: [LuTTObject] = []

    func status(of object: LuTTObject) -> PatchStatus { status[object] ?? .unknown }

    /// Fragt alle Objekte ab (oder nur die uebergebenen). Dauert etwa eine halbe Sekunde je Objekt.
    func reload(_ model: AppModel, objects: [LuTTObject] = LuTT.probeList) {
        guard !probing else { return }
        guard model.isConnected else { note = String(localized: "Nicht verbunden"); return }
        guard model.peerActivity != .never else {
            note = String(localized: "Der Chimp hat noch nichts gemeldet. Ohne Rückmeldung lässt sich nicht abfragen, ob es ein Fixture gibt.")
            return
        }
        note = nil
        probing = true
        progress = 0
        for o in objects { status[o] = .checking }
        Task { [self] in
            let probe = PatchProbe(tap: { model.tap("programmer/\($0)") },
                                   errorLit: { model.consoleLineError },
                                   lineText: { model.consoleLine })
            var done = 0
            for o in objects {
                guard model.isConnected else { break }
                let result = await probe.check(o)
                status[o] = result.status
                lines[o] = result.line
                done += 1
                progress = Double(done) / Double(objects.count)
            }
            // Was nicht mehr drankam (Verbindung weg), bleibt unbekannt statt "wird geprueft".
            for o in objects where status[o] == .checking { status[o] = .unknown }
            if model.isConnected { model.tap("programmer/clear/btn") }
            selected = []
            checkedAt = Date()
            probing = false
        }
    }

    /// Beim ersten Oeffnen einmal automatisch abfragen.
    func loadOnce(_ model: AppModel) {
        guard checkedAt == nil, !probing, model.isConnected else { return }
        reload(model)
    }

    func tapped(_ object: LuTTObject, model: AppModel) {
        guard status(of: object) != .missing else { return }
        if multi {
            if let i = picked.firstIndex(of: object) { picked.remove(at: i) } else { picked.append(object) }
        } else {
            select([object], model: model)
        }
    }

    func applyPicked(model: AppModel) {
        select(picked, model: model)
        picked = []
    }

    func clearPicked() { picked = [] }
    func clearSelection() { selected = [] }

    /// "Fixture 101 + 102 Enter" wie am Pult tippen.
    private func select(_ objects: [LuTTObject], model: AppModel) {
        guard !objects.isEmpty else { return }
        selected = objects
        Task {
            for key in selectionKeys(objects) {
                model.tap("programmer/keypad/\(key)")
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }
}

/// Magic Sheet, Fixtures und Gruppen der Technik-AG, darunter die Leiste mit den Programmer-Tasten.
struct MagicSheetScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var store = MagicSheetStore.shared
    @State private var mode = Mode.sheet
    @AppStorage("luttShaperFast") private var shaperFast = false

    enum Mode: String, CaseIterable, Identifiable {
        case sheet, fixtures, groups
        var id: String { rawValue }
        var title: String {
            switch self {
            case .sheet: String(localized: "Magic Sheet")
            case .fixtures: String(localized: "Fixtures")
            case .groups: String(localized: "Gruppen")
            }
        }
    }

    var body: some View {
        VStack(spacing: Metric.gap) {
            header
            Group {
                switch mode {
                case .sheet: sheet
                case .fixtures: fixtureGrid
                case .groups: groupGrid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let note = store.note {
                Text(verbatim: note).font(.footnote).foregroundStyle(Theme.error).multilineTextAlignment(.center)
            }
            actionBar
        }
        .task { store.loadOnce(model) }
    }

    // MARK: Kopf

    private var header: some View {
        HStack(spacing: Metric.gap) {
            Picker("Ansicht", selection: $mode) {
                ForEach(Mode.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 380)
            Spacer(minLength: 0)
            if store.multi, !store.picked.isEmpty {
                PadKey(title: String(localized: "Wählen") + " (\(store.picked.count))", strong: true,
                       onDown: { store.applyPicked(model: model) })
                    .frame(width: 130, height: Metric.touch - 6)
            }
            PadKey(title: String(localized: "Mehrfach"), lit: store.multi, onDown: {
                store.multi.toggle()
                if !store.multi { store.clearPicked() }
            })
            .frame(width: 100, height: Metric.touch - 6)
            if store.probing {
                ProgressView(value: store.progress).frame(width: 90)
            }
            PadKey(title: String(localized: "Neu abfragen"), symbol: "arrow.clockwise", labeled: true,
                   onDown: { store.reload(model) })
                .frame(width: 110, height: Metric.touch - 6)
                .disabled(store.probing)
        }
        .frame(minHeight: Metric.touch)
    }

    // MARK: Magic Sheet

    private var sheet: some View {
        GeometryReader { g in
            let tw = max(min(g.size.width * 0.088, 150), 60)
            let th = min(tw * 0.85, g.size.height * 0.2)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14).fill(theme.palette.panel)
                ForEach(LuTT.magicSheet) { t in
                    TileView(object: t.object, title: t.title, subtitle: nil,
                             status: store.status(of: t.object), picked: store.picked.contains(t.object),
                             selected: store.selected.contains(t.object), isGroup: isGroup(t.object),
                             action: { store.tapped(t.object, model: model) })
                        .frame(width: tw, height: th)
                        .position(x: t.x * g.size.width, y: t.y * g.size.height)
                }
            }
        }
    }

    private func isGroup(_ o: LuTTObject) -> Bool {
        if case .group = o { return true }
        return false
    }

    // MARK: Raster

    private var fixtureGrid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: Metric.gap)], spacing: Metric.gap) {
                ForEach(LuTT.fixtures) { f in
                    let o = LuTTObject.fixture(f.id)
                    TileView(object: o, title: f.name, subtitle: f.instances > 1 ? "×\(f.instances)" : nil,
                             status: store.status(of: o), picked: store.picked.contains(o),
                             selected: store.selected.contains(o), isGroup: false,
                             action: { store.tapped(o, model: model) })
                        .frame(height: 84)
                }
            }
            .padding(Metric.gap)
        }
        .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: 14))
    }

    private var groupGrid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: Metric.gap)], spacing: Metric.gap) {
                ForEach(Array(LuTT.groupRange), id: \.self) { n in
                    let o = LuTTObject.group(n)
                    TileView(object: o, title: LuTT.groupNames[n] ?? String(localized: "Gruppe"), subtitle: nil,
                             status: store.status(of: o), picked: store.picked.contains(o),
                             selected: store.selected.contains(o), isGroup: true,
                             action: { store.tapped(o, model: model) })
                        .frame(height: 84)
                }
            }
            .padding(Metric.gap)
        }
        .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Leiste

    private func led(_ id: String) -> Bool { model.lit.contains(id) }

    private func key(_ title: String, symbol: String? = nil, lit: Bool = false, _ path: String, after: (() -> Void)? = nil) -> some View {
        PadKey(title: title, symbol: symbol, lit: lit, labeled: symbol != nil, onDown: {
            model.tap(path)
            after?()
        })
    }

    private var actionBar: some View {
        VStack(spacing: Metric.gap) {
            HStack(spacing: Metric.gap) {
                key("Highlight", lit: led("programmer/highlight"), "programmer/highlight/btn")
                key("Blind", lit: led("programmer/blind"), "programmer/blind/btn")
                key("Fan", lit: led("programmer/fan"), "programmer/fan/btn")
                key("Clear", lit: led("programmer/clear"), "programmer/clear/btn", after: { store.clearSelection() })
                Divider().frame(height: 30)
                key(String(localized: "Alle/Keine"), "programmer/select/all_none")
                key(String(localized: "Zurück"), "programmer/select/previous")
                key(String(localized: "Weiter"), "programmer/select/next")
                key("Gerade/Ungerade", "programmer/select/even_odd")
                key(String(localized: "Zufall"), "programmer/select/random")
                key(String(localized: "Umkehren"), "programmer/select/invert")
            }
            .frame(height: Metric.touch)
            HStack(spacing: Metric.gap) {
                ForEach([0, 25, 50, 75], id: \.self) { v in
                    PadKey(title: "At \(v)", onDown: { model.chimpAt(v) })
                }
                PadKey(title: "Full", strong: true, onDown: { model.chimpAt(100) })
                Divider().frame(height: 30)
                key(String(localized: "Beschleunigung"), "use_accel")
                PadKey(title: String(localized: "Shaper schnell"), lit: shaperFast, onDown: { shaperFast.toggle() })
            }
            .frame(height: Metric.touch)
        }
    }
}

/// Eine Kachel: Nummer gross, Name klein, Punkt fuer den Stand der Patch-Abfrage.
private struct TileView: View {
    @Environment(ThemeStore.self) private var theme
    let object: LuTTObject
    let title: String
    let subtitle: String?
    let status: PatchStatus
    let picked: Bool
    let selected: Bool
    let isGroup: Bool
    let action: () -> Void

    private var number: String {
        switch object {
        case .fixture(let n): String(n)
        case .group(let n): "Gr \(n)"
        }
    }

    private var dot: Color {
        switch status {
        case .patched: Color.green
        case .missing: Theme.error
        case .checking: Color.yellow
        case .unknown: theme.palette.legend.opacity(0.3)
        }
    }

    var body: some View {
        let on = picked || selected
        let tint = isGroup ? theme.palette.groups[1 % theme.palette.groups.count] : theme.palette.accent
        Button(action: action) {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Circle().fill(dot).frame(width: 7, height: 7)
                    Text(verbatim: number).font(.pad(.headline).monospacedDigit())
                    if let subtitle { Text(verbatim: subtitle).font(.pad(.caption2)).opacity(0.7) }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                Text(verbatim: status == .missing ? String(localized: "nicht gepatcht") : title)
                    .font(.pad(.caption2)).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                    .opacity(0.85)
            }
            .padding(4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(on ? Color.black.opacity(0.85) : theme.palette.legend)
            .background(on ? tint : theme.palette.key, in: RoundedRectangle(cornerRadius: Metric.radius))
            .overlay(RoundedRectangle(cornerRadius: Metric.radius).stroke(isGroup ? tint.opacity(0.8) : Color.clear, lineWidth: 1.5))
            .opacity(status == .missing ? 0.35 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(number) \(title)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
