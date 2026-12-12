import SwiftUI
import GrandOSCCore

@MainActor
@Observable
final class AppModel {
    // MARK: Einstellungen (werden gespeichert)
    var choice: AdapterChoice {
        didSet {
            guard choice != oldValue else { return }
            defaults.set(choice.rawValue, forKey: "choice")
            portText = String(choice.defaultPort)
            listenPortText = choice.defaultListenPort.map(String.init) ?? ""
            reloadLayout()
            disconnectForSwitch()
        }
    }
    var host: String { didSet { defaults.set(host, forKey: "host") } }
    var portText: String
    var listenPortText: String
    var demoMode: Bool { didSet { defaults.set(demoMode, forKey: "demoMode2") } }

    // MARK: Layout
    private(set) var layout: ConsoleLayout { didSet { widgetIndex = nil } }
    /// Alles, was das Pult gemeldet hat (Executoren, Verlauf, Layout).
    /// Nicht beobachtet: Ansichten lesen die einzelnen `desk...`-Werte, damit nur Betroffenes neu zeichnet.
    @ObservationIgnored private(set) var consoleState = ConsoleState()
    private(set) var deskPhase = RuntimePhase.waitingForRuntime
    private(set) var deskPage = 1
    private(set) var deskPageName = ""
    private(set) var deskExecutors: [ExecutorID: ExecutorState] = [:]
    private(set) var deskHistory: [String] = []
    private(set) var deskPrompt = ""
    private(set) var deskSlots: [SlotKind: [Int: SlotInfo]] = [:]
    private(set) var deskLayout: LayoutGrid?
    var deskWorkspace = DeskWorkspace(rawValue: UserDefaults.standard.string(forKey: "deskWorkspace") ?? "") ?? .control {
        didSet { UserDefaults.standard.set(deskWorkspace.rawValue, forKey: "deskWorkspace") }
    }
    var deskCommand = CommandBuffer()
    @ObservationIgnored private var widgetIndex: (page: Int?, index: WidgetIndex)?
    var selectedPageID: UUID
    var selectedWidgetID: UUID? {
        didSet { if selectedWidgetID == nil { inspectorOpen = false } }
    }
    /// Nur Compact: der Inspektor ist ein Sheet und wird getrennt von der Auswahl geoeffnet,
    /// damit der Groessen-Griff am gewaehlten Widget erreichbar bleibt.
    var inspectorOpen = false
    var editMode = false {
        didSet { if !editMode { selectedWidgetID = nil } }
    }
    private(set) var compact = false
    /// Alle Panels in einer Pultansicht (nur Regular-Breite, nur feste Oberflaeche).
    var showAllPanels = true
    /// Mac: komplettes Pult in einem Fenster, Executors links und Programmer rechts (Ansicht String(localized: "Getrennt") schaltet es aus).
    var showsFullConsole: Bool {
        #if os(macOS)
        showAllPanels && !compact && !layoutEditorEnabled && activeSection == nil && (layout.pages.map(\.name) == ["Executors", "Programmer"] || layout.pages.map(\.name) == ["Pult"])
        #else
        false
        #endif
    }
    var showsCombined: Bool { showAllPanels && !compact && !layoutEditorEnabled && layout.pages.count == 3 }
    /// Layout-Editor ist ausgeblendet, solange dieser Schalter aus ist. Dann gilt die feste Pult-Oberflaeche.
    var layoutEditorEnabled: Bool {
        didSet {
            defaults.set(layoutEditorEnabled, forKey: "layoutEditor")
            if !layoutEditorEnabled { editMode = false }
            reloadLayout()
        }
    }

    // MARK: Pult ueber mehrere Geraete
    let link = PultLink()
    /// Sektion dieses Geraets beim grandMA3 full-size. Ohne Auswahl zeigt das Geraet das ganze Pult.
    var section: PultSection? {
        didSet { defaults.set(section?.rawValue, forKey: "section") }
    }
    /// Sektionen gibt es nur fuer die zweiseitige MA3-Oberflaeche (Executors, Programmer).
    var activeSection: PultSection? {
        guard let section, layout.pages.map(\.name) == ["Executors", "Programmer"] else { return nil }
        return section
    }

    // MARK: Mapping (MIDI und Tastatur, MIDI Learn)
    /// Mapping-Modus: Tippen waehlt ein Element zum Belegen, die naechste MIDI-Nachricht oder Taste wird zugewiesen.
    var mappingMode = false { didSet { if !mappingMode { learnTarget = nil } } }
    private(set) var learnTarget: UUID?
    private(set) var midiBindings: [UUID: MIDIKey] = [:]
    private(set) var keyBindings: [UUID: String] = [:]
    private(set) var midiRunning = false
    private(set) var midiInfo = String(localized: "MIDI aus")
    private var midi: MIDIManager?
    private var midiTask: Task<Void, Never>?

    var allWidgets: [PanelWidget] { layout.pages.flatMap(\.widgets) }

    func selectLearn(_ w: PanelWidget) {
        guard mappingMode, w.target != .none, w.kind != .label else { return }
        learnTarget = learnTarget == w.id ? nil : w.id
    }

    func clearBinding(_ id: UUID) { midiBindings[id] = nil; keyBindings[id] = nil; saveMapping() }

    func bindingText(_ id: UUID) -> String? {
        if let k = midiBindings[id] { return k.displayText }
        if let c = keyBindings[id] { return String(localized: "Taste \(c.uppercased())") }
        return nil
    }

    func startMIDI() {
        guard midi == nil else { return }
        let m = MIDIManager(name: "GrandOSC")
        do { try m.start() } catch { midiInfo = String(localized: "MIDI nicht verfügbar: \(error)"); return }
        midi = m; midiRunning = true
        let n = m.sourceNames.count
        midiInfo = n == 0 ? String(localized: "MIDI aktiv, kein Eingang gefunden") : String(localized: "MIDI aktiv, \(n) Eingang/Eingänge")
        midiTask = Task { [weak self] in for await msg in m.incoming { self?.handleMIDI(msg) } }
    }

    func stopMIDI() {
        midiTask?.cancel(); midiTask = nil; midi?.stop(); midi = nil
        midiRunning = false; midiInfo = String(localized: "MIDI aus")
    }

    private func handleMIDI(_ msg: MIDIMessage) {
        if let id = learnTarget {
            midiBindings[id] = msg.key; keyBindings[id] = nil; learnTarget = nil; saveMapping()
            return
        }
        guard !mappingMode else { return }
        for w in allWidgets {
            let binding = midiBindings[w.id].map(MIDIBinding.init(key:)) ?? w.midi
            guard let ev = binding?.event(for: msg, kind: w.kind, target: w.target) else { continue }
            switch ev {
            case .setValue(let v): setValue(w, v)
            case .press(let d): press(w, down: d)
            case .toggle: tapToggle(w)
            case .turn(let d): turn(w, delta: d)
            }
        }
    }

    /// Tastatur: im Lernmodus zuweisen, sonst Tasten und Schalter bedienen. Gibt true zurueck, wenn verbraucht.
    func handleKey(_ chars: String, down: Bool) -> Bool {
        guard let c = chars.lowercased().first.map(String.init), c.unicodeScalars.allSatisfy({ !$0.properties.isWhitespace || $0 == " " }) else { return false }
        if let id = learnTarget {
            guard down else { return true }
            keyBindings[id] = c; midiBindings[id] = nil; learnTarget = nil; saveMapping()
            return true
        }
        guard !mappingMode, !editMode, let w = allWidgets.first(where: { keyBindings[$0.id] == c }) else { return false }
        switch w.kind {
        case .button: press(w, down: down)
        case .toggle: if down { tapToggle(w) }
        default: return false
        }
        return true
    }

    private func saveMapping() {
        let m = Dictionary(uniqueKeysWithValues: midiBindings.map { ($0.key.uuidString, $0.value) })
        let k = Dictionary(uniqueKeysWithValues: keyBindings.map { ($0.key.uuidString, $0.value) })
        if let d = try? JSONEncoder().encode(m) { defaults.set(d, forKey: "midiMap") }
        defaults.set(k, forKey: "keyMap")
    }

    private func loadMapping() {
        if let d = defaults.data(forKey: "midiMap"), let m = try? JSONDecoder().decode([String: MIDIKey].self, from: d) {
            midiBindings = Dictionary(uniqueKeysWithValues: m.compactMap { k, v in UUID(uuidString: k).map { ($0, v) } })
        }
        if let k = defaults.dictionary(forKey: "keyMap") as? [String: String] {
            keyBindings = Dictionary(uniqueKeysWithValues: k.compactMap { k, v in UUID(uuidString: k).map { ($0, v) } })
        }
    }

    // MARK: Werkzeuge (Programmer-Hilfen, nur wo das Pult sie per dokumentiertem Pfad annimmt)
    /// Chimp nimmt Encoder-Drehungen und Tasten des Programmers per OSC an, MA3 und Eos haben dafuer keine geprueften Befehle.
    /// Kennt der aktuelle Pult-Adapter einen belegten Pfad fuer dieses Werkzeug?
    func toolSupported(_ kind: ToolAction.Kind) -> Bool {
        choice.makeAdapter(demo: demoMode).supports(tool: kind)
    }
    var anyToolSupported: Bool { ToolAction.Kind.allCases.contains(where: toolSupported) }

    func tool(_ action: ToolAction) {
        guard toolSupported(action.kind) else { return }
        send(.tool(action))
    }

    // MARK: Live-Zustand
    // Pro Widget ein eigener Beobachtungs-Slot: eine Faderbewegung oder ein Tastendruck zeichnet nur dieses eine Element neu.
    let faderValues = SlotMap<Double>()
    let confirmedValues = SlotMap<Double>()
    let pressedStates = SlotMap<Bool>()
    let toggleStates = SlotMap<Bool>()
    let labels = SlotMap<String>()
    let lastTurn = SlotMap<Int>()

    private(set) var connection: ConnectionState = .disconnected
    private(set) var peerActivity: PeerActivity = .never
    /// Klartext, warum Aufbau oder Senden scheitert (Port belegt, Adresse unbekannt).
    private(set) var transportFailure: String?
    private(set) var traffic = TrafficStats()
    /// Sende-Variante fuer den Chimp. Das Handbuch laesst Quellport, Ping und Zahlentyp offen.
    var chimpVariant = UserDefaults.standard.data(forKey: "chimpVariant")
        .flatMap { try? JSONDecoder().decode(ChimpVariant.self, from: $0) } ?? ChimpVariant() {
        didSet {
            guard oldValue != chimpVariant else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(chimpVariant), forKey: "chimpVariant")
            if isActive, choice == .chimp { reconnect() }
        }
    }

    @ObservationIgnored private var reconnecting: Task<Void, Never>?

    /// Pultwechsel bei laufender (oder wiederholt scheiternder) Verbindung: sauber trennen, auch die Wiederverbindung.
    private func disconnectForSwitch() {
        guard session != nil else { return }
        let previous = reconnecting
        reconnecting = Task {
            await previous?.value
            await disconnect()
        }
    }

    /// Trennt und verbindet neu. Mehrere Aufrufe laufen nacheinander, nie gleichzeitig.
    func reconnect() {
        let previous = reconnecting
        reconnecting = Task {
            await previous?.value
            guard isActive else { return }
            await disconnect()
            await connect()
        }
    }

    /// Lesbare Beschreibung dessen, was gerade gesendet wird.
    var chimpVariantText: String {
        let v = chimpVariant
        let number = (ChimpVariant.all.firstIndex(of: v)).map { "\($0 + 1)/\(ChimpVariant.all.count)" } ?? "-"
        let source = v.sendFromListenPort ? String(localized: "Quellport \(listenPortText)") : String(localized: "Quellport zufällig")
        let ping: String = switch v.ping {
        case .emptyTypeTag: String(localized: "Ping mit leerem Typ-Tag")
        case .noTypeTag: String(localized: "Ping ohne Typ-Tag")
        case .off: String(localized: "Ping aus")
        }
        return String(localized: "Variante \(number): \(source), \(ping), \(v.numberFormat == .float ? "Float" : "Int")")
    }
    private(set) var sentCount = 0
    private(set) var receivedCount = 0
    private(set) var unmatchedCount = 0
    private(set) var lastError: String?
    private(set) var log: [String] = []

    private let defaults = UserDefaults.standard
    private let store = LayoutStore(directory: LayoutStore.defaultDirectory())
    private var session: ConsoleSession?
    private var manager: ConnectionManager?
    private var mock: MockConsoleServer?
    private var tasks: [Task<Void, Never>] = []
    private var lastSent: [UUID: Int] = [:]

    init() {
        let d = UserDefaults.standard
        let c = AdapterChoice(rawValue: d.string(forKey: "choice") ?? "") ?? .grandma3
        choice = c
        host = d.string(forKey: "host") ?? "192.168.0.10"
        portText = String(c.defaultPort)
        listenPortText = c.defaultListenPort.map(String.init) ?? ""
        demoMode = d.object(forKey: "demoMode2") as? Bool ?? AppDefaults.demoMode
        layoutEditorEnabled = d.bool(forKey: "layoutEditor")
        section = (d.string(forKey: "section")).flatMap(PultSection.init(rawValue:))
        let l = ConsoleLayout.surface(adapterID: c.rawValue, compact: false)
        layout = l
        selectedPageID = l.pages[0].id
        loadMapping()
        reloadLayout()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-showcase") { Task { await self.showcase() } }
        #endif
    }

    // MARK: Sicherungen und Diagnose
    var backups: [LayoutStore.Backup] { store.backups(adapterID: choice.rawValue, compact: compact) }

    /// Spielt eine Sicherung zurueck. Gilt nur mit aktivem Layout-Editor, die feste Oberflaeche hat nichts zu sichern.
    func restore(_ b: LayoutStore.Backup) {
        guard layoutEditorEnabled, let l = store.loadBackup(b) else { lastError = String(localized: "Sicherung nicht lesbar"); return }
        layout = l
        if !l.pages.contains(where: { $0.id == selectedPageID }) { selectedPageID = l.pages[0].id }
        selectedWidgetID = nil
        commit()
    }

    /// Pruefliste fuer die Verbindung: nennt, was vorliegt, und was als Naechstes zu pruefen ist. Keine Annahme ueber das Pult.
    var diagnosis: [(ok: Bool?, text: String)] {
        var r: [(Bool?, String)] = []
        if demoMode { return [(nil, String(localized: "Simulation: Es läuft ein Mock-Pult in der App, kein echtes Gerät"))] }
        let h = host.trimmingCharacters(in: .whitespaces)
        r.append((!h.isEmpty, h.isEmpty ? String(localized: "Host fehlt") : String(localized: "Host: \(h)")))
        let port = UInt16(portText)
        r.append((port != nil && port != 0, port == nil || port == 0 ? String(localized: "Port fehlt oder ist ungültig") : String(localized: "Port: \(portText)")))
        if let failure = transportFailure { r.append((false, failure)) }
        if h.contains(":") {
            r.append((false, String(localized: "Nur IPv4-Adressen verwenden, zum Beispiel 192.168.0.10")))
        } else if LocalNetwork.reachesDirectly(h, from: LocalNetwork.interfaces()) == false {
            let own = LocalNetwork.interfaces().map { "\($0.address) / \($0.netmask)" }.joined(separator: ", ")
            r.append((false, String(localized: "Pult nicht im Netz dieses Geräts (\(own)). Adresse und Netzmaske beider Seiten vergleichen. Der Chimp nutzt laut Handbuch 2.x oder 10.x mit 255.0.0.0.")))
        }
        switch connection {
        case .disconnected: r.append((nil, String(localized: "Nicht verbunden")))
        case .connecting(let n): r.append((nil, String(localized: "Verbinde, Versuch \(n). Gleiches Netzwerk? Firewall am Pult oder Rechner?")))
        case .searching: r.append((nil, String(localized: "Suche Pult: Ping gesendet, noch keine Antwort")))
        case .noReply:
            r.append((false, String(localized: "Keine Antwort vom Pult")))
            r.append((nil, Self.noReplyHint(for: choice)))
        case .lost where choice == .chimp:
            r.append((false, String(localized: "Senden nicht möglich. Netzwerk und IP prüfen, und ob eine andere App (zum Beispiel TouchOSC) den Port \(listenPortText) belegt.")))
        case .lost: r.append((false, String(localized: "Verbindung verloren. Am Pult prüfen: OSC-Eingang aktiv, Port gleich, Gerät im selben WLAN")))
        case .connected where choice == .chimp:
            r.append((nil, String(localized: "Entscheidend ist am Pult unter OSC Connection die Zeile Clients Connected. Die App selbst kann nicht sehen, ob etwas ankommt.")))
            r.append((nil, chimpVariantText))
            r.append((nil, String(localized: "Ziel: \(h):\(portText), Empfang auf \(listenPortText)")))
            r.append((nil, String(localized: "Pakete gesendet: \(traffic.sent), zuletzt \(traffic.lastSentAddress ?? "-")")))
            r.append((traffic.received > 0 ? true : nil, String(localized: "Pakete empfangen: \(traffic.received), zuletzt \(traffic.lastReceivedAddress ?? "-")")))
        case .connected:
            r.append((true, String(localized: "Transport steht")))
            switch peerActivity {
            case .never: r.append((nil, String(localized: "Noch keine Antwort vom Pult. UDP meldet keinen Fehler, wenn nichts ankommt. Bewege einen Fader und sieh am Pult nach.")))
            case .recent: r.append((true, String(localized: "Pult sendet")))
            case .stale: r.append((false, String(localized: "Lange nichts vom Pult empfangen")))
            }
        }
        if isConnected, choice != .chimp {
            r.append((nil, String(localized: "Gesendet: \(sentCount), empfangen: \(receivedCount)") + (unmatchedCount > 0 ? String(localized: ", davon keinem Element zugeordnet: \(unmatchedCount)") : "")))
        }
        r.append(contentsOf: portHints.map { (Bool?.none, $0) })
        if let e = lastError { r.append((false, e)) }
        return r
    }

    /// Ports und Firewall-Hinweise je Pult. Nur Hinweise aus docs/PROTOCOLS.md, nichts davon ist am Pult geprueft.
    var portHints: [String] {
        switch choice {
        case .grandma3Runtime:
            return [String(localized: "Am Pult die Plugins Setup, Layout und Runtime starten. Sie legen die OSC-Zeilen an."),
                    String(localized: "Ports: an das Pult UDP \(portText), an die Runtime UDP \(String(GrandMA3RuntimeAdapter.defaultRuntimePort)), Empfang auf \(listenPortText).")]
        case .chimp:
            let l = listenPortText.isEmpty ? "9000" : listenPortText
            return [String(localized: "Chimp: Senden an UDP \(portText). Rückmeldungen kommen auf UDP \(l) herein, dort muss die Firewall dieses Geräts eingehend offen sein."),
                    String(localized: "Am Pult: Setup, Input Output, OSC Connection, Enable OSC Input. Clients Connected muss dieses Gerät zeigen. Show Current OSC Input zeigt, was ankommt."),
                    String(localized: "Sperrt sich das iPad, endet die Verbindung. Die App verbindet beim Zurückkehren neu."),
                    String(localized: "Gerät und Pult im selben Netz. Den Zugriff auf das lokale Netzwerk erlauben (iPad, iPhone und Mac ab macOS 15).")]
        case .eos:
            return [String(localized: "Eos: TCP \(portText) (Standard 3032). Pult und Gerät im selben Netz, Firewall am Rechner mit Eos-Software prüfen."),
                    String(localized: "Am Pult: Show Control, OSC, TCP aktivieren. Der Ping alle paar Sekunden zeigt, ob das Pult antwortet.")]
        case .grandma3:
            return [String(localized: "grandMA3: UDP \(portText) muss mit der OSC-Zeile am Pult übereinstimmen. Enable Input und Receive Command aktivieren."),
                    String(localized: "Rückmeldungen nur mit Enable Output und Send auf der Zeile, Zielport = Port dieses Geräts. Die Firewall muss ihn eingehend erlauben.")]
        }
    }

    // MARK: Sicherung der Einstellungen und Belegungen
    func settingsBackupData() -> Data? {
        let m = Dictionary(uniqueKeysWithValues: midiBindings.map { ($0.key.uuidString, $0.value) })
        let k = Dictionary(uniqueKeysWithValues: keyBindings.map { ($0.key.uuidString, $0.value) })
        return try? SettingsBackup(adapterID: choice.rawValue, host: host, port: portText, listenPort: listenPortText,
                                   section: section?.rawValue, midiMap: m, keyMap: k).encoded()
    }

    /// Spielt Einstellungen und Mapping zurueck. Das Pult wird dabei auf das der Sicherung gestellt.
    func restoreSettings(from data: Data) {
        do {
            let b = try SettingsBackup.decode(data, knownAdapters: AdapterChoice.allCases.map(\.rawValue))
            guard !isActive else { lastError = String(localized: "Zum Wiederherstellen erst trennen"); return }
            if let c = AdapterChoice(rawValue: b.adapterID) { choice = c }
            host = b.host; portText = b.port; listenPortText = b.listenPort
            section = b.section.flatMap(PultSection.init(rawValue:))
            midiBindings = Dictionary(uniqueKeysWithValues: b.midiMap.compactMap { k, v in UUID(uuidString: k).map { ($0, v) } })
            keyBindings = Dictionary(uniqueKeysWithValues: b.keyMap.compactMap { k, v in UUID(uuidString: k).map { ($0, v) } })
            saveMapping()
            lastError = nil
        } catch SettingsBackup.BackupError.newerVersion(let v) {
            lastError = String(localized: "Sicherung stammt aus einer neueren App-Version (\(v))")
        } catch SettingsBackup.BackupError.unknownAdapter(let a) {
            lastError = String(localized: "Unbekanntes Pult in der Sicherung: \(a)")
        } catch { lastError = String(localized: "Sicherung nicht lesbar") }
    }

    // MARK: Layout laden und speichern

    func setCompact(_ value: Bool) {
        guard value != compact else { return }
        compact = value
        reloadLayout()
    }

    private func reloadLayout() {
        let l = (layoutEditorEnabled ? store.load(adapterID: choice.rawValue, compact: compact) : nil)
            ?? (layoutEditorEnabled ? .starter(adapterID: choice.rawValue, compact: compact)
                                    : .surface(adapterID: choice.rawValue, compact: compact))
        layout = l
        if !l.pages.contains(where: { $0.id == selectedPageID }) { selectedPageID = l.pages[0].id }
        selectedWidgetID = nil
        resetLiveState()
    }

    private func commit() {
        guard layoutEditorEnabled else { return }
        do { try store.save(layout, compact: compact) } catch { lastError = String(localized: "Layout nicht gespeichert: \(error.localizedDescription)") }
    }

    var currentPage: LayoutPage {
        layout.pages.first { $0.id == selectedPageID } ?? layout.pages[0]
    }

    var selectedWidget: PanelWidget? { selectedWidgetID.flatMap { layout.widget($0) } }

    func resetLayoutToStarter() {
        guard editMode else { return }
        layout = .starter(adapterID: choice.rawValue, compact: compact)
        selectedPageID = layout.pages[0].id
        selectedWidgetID = nil
        resetLiveState()
        commit()
    }

    private func resetLiveState() {
        faderValues.removeAll(); confirmedValues.removeAll(); pressedStates.removeAll()
        toggleStates.removeAll(); labels.removeAll(); lastTurn.removeAll(); lastSent = [:]
    }

    // MARK: Layout bearbeiten (nur im Edit Mode)

    func addWidget(_ kind: WidgetKind) {
        guard editMode else { return }
        if let w = layout.addWidget(kind: kind, toPage: selectedPageID) {
            selectedWidgetID = w.id
            commit()
        } else {
            lastError = String(localized: "Kein Platz mehr auf dieser Seite")
        }
    }

    func moveWidget(_ id: UUID, col: Int, row: Int) {
        guard editMode, layout.move(id, toCol: col, row: row) else { return }
        commit()
    }

    func resizeWidget(_ id: UUID, cols: Int, rows: Int) {
        guard editMode, layout.resize(id, cols: cols, rows: rows) else { return }
        commit()
    }

    func updateWidget(_ id: UUID, _ change: (inout PanelWidget) -> Void) {
        guard editMode else { return }
        layout.update(id, change)
        commit()
    }

    func removeWidget(_ id: UUID) {
        guard editMode else { return }
        layout.removeWidget(id)
        if selectedWidgetID == id { selectedWidgetID = nil }
        commit()
    }

    func addPage() {
        guard editMode else { return }
        let p = layout.addPage(named: String(localized: "Seite \(layout.pages.count + 1)"))
        selectedPageID = p.id
        commit()
    }

    func renamePage(_ id: UUID, to name: String) {
        guard editMode, !name.isEmpty else { return }
        layout.renamePage(id, to: name)
        commit()
    }

    func removePage(_ id: UUID) {
        guard editMode, layout.removePage(id) else { return }
        if selectedPageID == id { selectedPageID = layout.pages[0].id }
        selectedWidgetID = nil
        commit()
    }

    // MARK: Verbindung

    var isActive: Bool { connection != .disconnected }
    /// Erst wahr, wenn das Pult wirklich geantwortet hat (bei Adaptern mit Ping), sonst sobald der Transport steht.
    var isConnected: Bool { connection == .connected }
    /// Zustand fuer die UI: Pult wird gesucht (Ping gesendet, noch keine Antwort).
    var isSearching: Bool { connection == .searching }
    /// Zustand fuer die UI: Timeout ohne Antwort, es wird weiter gepingt.
    var hasNoReply: Bool { connection == .noReply }
    /// Hilfreicher Hinweistext, nur bei Keine Antwort vom Pult, sonst nil.
    var statusHint: String? { transportFailure ?? (hasNoReply ? Self.noReplyHint(for: choice) : nil) }

    static func noReplyHint(for choice: AdapterChoice) -> String {
        switch choice {
        case .grandma3Runtime:
            String(localized: "IP-Adresse prüfen und am Pult das Runtime-Plugin starten. Ohne Plugin kommt keine Antwort. Den Zugriff auf das lokale Netzwerk erlauben (iPad, iPhone und Mac ab macOS 15).")
        case .chimp:
            String(localized: "IP-Adresse und Port prüfen (Chimp: Standard 8000), Pult im selben Netz, am Chimp den OSC-Eingang aktivieren, Firewall prüfen. In den Systemeinstellungen den Zugriff auf das lokale Netzwerk erlauben (iPad, iPhone und Mac ab macOS 15).")
        case .eos:
            String(localized: "IP-Adresse und Port prüfen (Eos: 3032), Pult im selben Netz, am Pult OSC-Eingang (TCP) aktivieren, Firewall prüfen. In den Systemeinstellungen den Zugriff auf das lokale Netzwerk erlauben (iPad, iPhone und Mac ab macOS 15).")
        case .grandma3:
            String(localized: "IP-Adresse und Port prüfen. Bei grandMA3 onPC ist das die IP des Rechners (nicht 127.0.0.1). In In & Out > OSC eine Zeile mit Enable Input und Receive Command auf Yes und demselben Port anlegen. UDP-Port in der Firewall des Rechners freigeben. In den Systemeinstellungen den Zugriff auf das lokale Netzwerk erlauben (iPad, iPhone und Mac ab macOS 15).")
        }
    }

    var statusText: String {
        switch connection {
        case .disconnected: return String(localized: "Getrennt")
        case .connecting(let n): return n > 1 ? String(localized: "Verbinde (Versuch \(n))") : String(localized: "Verbinde")
        case .searching: return String(localized: "Suche Pult ...")
        case .noReply: return String(localized: "Keine Antwort vom Pult")
        case .lost(let s, _): return String(localized: "Verbindung verloren, neuer Versuch in \(Int(s.rounded())) s")
        case .connected:
            if choice == .chimp, !demoMode {
                switch peerActivity {
                case .never: return String(localized: "Sendet an Chimp, keine Rückmeldung")
                case .recent: return String(localized: "Chimp antwortet")
                case .stale: return String(localized: "Sendet an Chimp, länger keine Rückmeldung")
                }
            }
            let base = demoMode ? String(localized: "Mock-Pult verbunden") : String(localized: "\(choice.title) verbunden")
            switch choice.makeAdapter(demo: demoMode).liveness {
            case .lastReceived:
                switch peerActivity {
                case .never: return base + String(localized: ", noch nichts empfangen")
                case .recent: return base + String(localized: ", Pult sendet")
                case .stale: return base + String(localized: ", lange nichts empfangen")
                }
            case .ping: return base + String(localized: ", Ping ok")
            default: return base
            }
        }
    }

    var statusColor: Color {
        switch connection {
        case .disconnected: Theme.textMuted
        case .connecting, .searching: Theme.warning
        case .noReply, .lost: Theme.error
        case .connected: peerActivity == .stale || (choice == .chimp && !demoMode && peerActivity == .never) ? Theme.warning : Theme.ok
        }
    }

    func connect() async {
        guard session == nil else { return }
        lastError = nil
        var adapter = choice.makeAdapter(demo: demoMode, chimp: chimpVariant)
        if var runtime = adapter as? GrandMA3RuntimeAdapter {
            runtime.receivePort = demoMode ? nil : (UInt16(listenPortText) ?? GrandMA3RuntimeAdapter.defaultReceivePort)
            adapter = runtime
        }
        var targetHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        var targetPort = UInt16(portText) ?? 0
        var spec = adapter.defaultTransport
        if demoMode {
            let server = choice.makeMock()
            do { targetPort = try await server.start() } catch {
                lastError = String(localized: "Mock-Pult startet nicht: \(error)")
                return
            }
            // Waehrend des Starts gewechselt oder schon verbunden: diesen Aufbau verwerfen.
            guard session == nil, adapter.id == choice.makeAdapter(demo: demoMode).id else { await server.stop(); return }
            targetHost = "127.0.0.1"
            mock = server
            if case .udp = spec { spec = .udp(listenPort: nil) }   // Mock antwortet an den Absenderport
            if case .udpRuntime = spec { spec = .udpRuntime(listenPort: nil, runtimePort: targetPort) }
            if case .udpSharedPort = spec { spec = .udp(listenPort: nil) }
        } else {
            guard targetPort != 0, !targetHost.isEmpty else { lastError = String(localized: "Host und Port angeben"); return }
            if case .udp = spec { spec = .udp(listenPort: UInt16(listenPortText)) }
            if case .udpRuntime(let fallback, let runtime) = spec { spec = .udpRuntime(listenPort: UInt16(listenPortText) ?? fallback, runtimePort: runtime) }
            if case .udpSharedPort(let fallback) = spec { spec = .udpSharedPort(localPort: UInt16(listenPortText) ?? fallback) }
        }
        let h = targetHost, p = targetPort, sp = spec
        let m = ConnectionManager(adapter: adapter) { sp.makeTransport(host: h, port: p) }
        let s = ConsoleSession(adapter: adapter, connection: m)
        manager = m
        session = s

        tasks.append(Task { [weak self] in
            for await state in m.stateUpdates {
                if Task.isCancelled { break }   // Nach dem Trennen darf kein alter Zustand mehr ankommen.
                self?.connection = state
                self?.append(String(localized: "Status: \(state)"))
            }
        })
        tasks.append(Task { [weak self] in
            for await fb in s.feedback { self?.apply(fb) }
        })
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                if let a = await self?.manager?.peerActivity() { self?.peerActivity = a }
                if let t = await self?.manager?.traffic, t != self?.traffic { self?.traffic = t }
                if let m = self?.manager { let failure = await m.lastFailure; if failure != self?.transportFailure { self?.transportFailure = failure } }
                try? await Task.sleep(for: .seconds(1))
            }
        })
        await s.start()
    }

    func disconnect() async {
        await session?.stop()
        await mock?.stop()
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        session = nil; manager = nil; mock = nil
        connection = .disconnected
        peerActivity = .never
        traffic = TrafficStats()
        transportFailure = nil
        sentCount = 0; receivedCount = 0; unmatchedCount = 0
        confirmedValues.removeAll(); pressedStates.removeAll(); labels.removeAll()
        consoleState = ConsoleState()
        publishDesk([.phase, .page, .history, .prompt, .layout] + SlotKind.allCases.map { .slots($0) })
    }

    // MARK: Pult-Oberflaeche mit Runtime-Plugin

    /// Aktion der Pult-Oberflaeche. Ohne Verbindung nur ein Hinweis.
    func desk(_ action: ConsoleAction) { send(action) }

    /// Ziffern und Schluesselwoerter sammeln, "Please" sendet die Zeile.
    func deskPlease() {
        guard !deskCommand.isEmpty else { return }
        send(.command(deskCommand.text))
        if isConnected { deskCommand.clear() }
    }

    private func publishDesk(_ changes: some Sequence<StateChange>) {
        var executors = false, cells = false
        for c in changes {
            switch c {
            case .phase: deskPhase = consoleState.phase
            case .page:
                deskPage = consoleState.page; deskPageName = consoleState.pageName
                executors = true
            case .executor: executors = true
            case .history: deskHistory = consoleState.history
            case .prompt: deskPrompt = consoleState.prompt
            case .slots: deskSlots = consoleState.slots
            case .layout, .cell: cells = true
            case .needsRefresh: break
            }
        }
        if executors { deskExecutors = consoleState.executors }
        if cells { deskLayout = consoleState.layout }
    }

    #if DEBUG
    /// Nur fuer Screenshots: Start mit `-showcase` verbindet die Demo und setzt einige Fader und aktive Tasten.
    func showcase() async {
        demoMode = true
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-desk") { choice = .grandma3Runtime }
        if let i = args.firstIndex(of: "-workspace"), i + 1 < args.count, let w = DeskWorkspace(rawValue: args[i + 1]) { deskWorkspace = w }
        await connect()
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        if args.contains("-select") {
            send(.playback(page: 1, number: 202, command: .go))
            send(.selectFixtures((0..<4).flatMap { row in (0..<4).map { String(212 + row * 10 + $0) } }))
        }
        let faders = allWidgets.filter { $0.kind == .fader }
        let levels = [0.72, 0.0, 0.5, 0.0, 0.88, 0.0, 0.34, 0.0, 0.0, 0.6]
        for (i, w) in faders.enumerated() { faderValues[w.id] = levels[i % levels.count] }
        for w in allWidgets where w.kind == .button && ["Go", "Blind", "Clear", "3", "Rec"].contains(w.title) && w.target != .none {
            if w.title == "Go" && w.rect.col > 12 { continue }
            pressedStates[w.id] = true
        }
    }
    #endif

    // MARK: Bedienen (nur im Live Mode)

    /// Ziel des Widgets, bei aktiver Kopplung auf der gemeinsamen Pultseite.
    private func target(of w: PanelWidget) -> WidgetTarget {
        w.target.onSharedPage(link.isActive ? link.sharedPage : nil)
    }

    func setValue(_ w: PanelWidget, _ value: Double) {
        guard !editMode else { return }
        let v = min(max(value, 0), 1)
        faderValues[w.id] = v
        let step = Int((v * 1000).rounded())
        guard step != lastSent[w.id] else { return }
        lastSent[w.id] = step
        if let a = target(of: w).action(forValue: v) { send(a) }
    }

    // MARK: Lokale Kommandozeile (MA3)
    /// Was auf dem Display steht, bis "Please" es als ganzen Befehl sendet.
    var commandLine = CommandBuffer()
    private(set) var lastCommand = ""

    func commandEnter() {
        let text = commandLine.text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        guard isConnected else { lastError = "Nicht verbunden"; return }
        lastCommand = text
        commandLine.clear()
        send(.command(text))
    }

    func commandClear(sending cmd: String) {
        if commandLine.isEmpty { if !cmd.isEmpty, isConnected { lastCommand = cmd; send(.command(cmd)) } }
        else { commandLine.clear() }
    }

    func press(_ w: PanelWidget, down: Bool) {
        guard !editMode else { return }
        let tgt = target(of: w)
        switch tgt {
        case .cmdToken(let t): if down { commandLine.append(t) }; return
        case .cmdEnter: if down { commandEnter() }; return
        case .cmdClear(let c): if down { commandClear(sending: c) }; return
        default: break
        }
        if let a = tgt.action(pressed: down) { send(a) }
        else if down, let a = tgt.action(command: true) { send(a) }
    }

    /// Langer Druck: Alternativziel (etwa Pause neben Go) kurz druecken und loslassen.
    func pressAlt(_ w: PanelWidget) {
        guard !editMode, let t = w.altTarget, let d = t.action(pressed: true), let u = t.action(pressed: false) else { return }
        send(d); send(u)
    }

    func tapToggle(_ w: PanelWidget) {
        guard !editMode else { return }
        let on = !(toggleStates[w.id] ?? false)
        toggleStates[w.id] = on
        if case .command(let on_) = w.target {
            send(.command(on ? on_ : (w.offCommand ?? on_)))
        } else if let down = target(of: w).action(pressed: true), let up = target(of: w).action(pressed: false) {
            send(down); send(up)
        }
    }

    func turn(_ w: PanelWidget, delta: Int) {
        guard !editMode, delta != 0 else { return }
        lastTurn[w.id] = delta
        if let a = w.target.action(turn: delta) { send(a) }
    }

    /// Testtaste fuer den Chimp: Ziffer 1 druecken und loslassen. Am Pult erscheint sie in der Kommandozeile.
    func sendChimpTest() {
        guard let session, isConnected, choice == .chimp else { return }
        Task { [weak self] in
            do {
                try await session.perform(.namedKey(name: "programmer/keypad/1", pressed: true))
                try await Task.sleep(for: .milliseconds(100))
                try await session.perform(.namedKey(name: "programmer/keypad/1", pressed: false))
                self?.lastError = nil
            } catch {
                self?.lastError = String(localized: "Senden fehlgeschlagen: \(error)")
            }
        }
    }

    private func send(_ action: ConsoleAction) {
        guard let session, isConnected else {
            lastError = String(localized: "Nicht verbunden")
            return
        }
        lastError = nil
        sentCount += 1
        session.submit(action) { [weak self] error in
            Task { @MainActor in self?.lastError = String(localized: "Senden fehlgeschlagen: \(error)") }
        }
    }

    private func apply(_ fb: ConsoleFeedback) {
        if fb != .heartbeat { receivedCount += 1 }
        let changes = consoleState.apply(fb)
        publishDesk(changes)
        if changes.contains(.needsRefresh), let session {
            Task { try? await session.perform(.runtime(.refresh)) }
        }
        var handled = fb.isFromRuntime
        for (id, u) in index().updates(for: fb) {
            handled = true
            switch u {
            case .value(let v): confirmedValues[id] = v
            case .pressed(let p): pressedStates[id] = p
            case .label(let t): labels[id] = t
            case .executor(let e):
                confirmedValues[id] = e.level
                pressedStates[id] = e.active
                labels[id] = e.assigned ? e.name : nil
            case .color: break   // Darstellung folgt mit der neuen Oberflaeche.
            }
        }
        if !handled, fb != .heartbeat { unmatchedCount += 1 }
        if !handled, fb != .heartbeat { append(String(localized: "Rückmeldung: \(fb)")) }
    }

    private func index() -> WidgetIndex {
        let page = link.isActive ? link.sharedPage : nil
        if let c = widgetIndex, c.page == page { return c.index }
        let index = WidgetIndex(layout.pages.flatMap(\.widgets).map { ($0.id, target(of: $0)) })
        widgetIndex = (page, index)
        return index
    }

    private func append(_ line: String) {
        log.append(line)
        if log.count > 80 { log.removeFirst(log.count - 80) }
    }
}

/// Ein beobachtbarer Wert fuer genau ein Widget.
@Observable final class Slot<V> {
    var value: V?
    init(_ value: V? = nil) { self.value = value }
}

/// Dictionary mit Beobachtung pro Schluessel: Lesen im View-Body registriert nur den einen Slot.
final class SlotMap<V> {
    private var slots: [UUID: Slot<V>] = [:]
    private func slot(_ id: UUID) -> Slot<V> {
        if let s = slots[id] { return s }
        let s = Slot<V>(); slots[id] = s; return s
    }
    subscript(id: UUID) -> V? {
        get { slot(id).value }
        set { slot(id).value = newValue }
    }
    func removeAll() { for s in slots.values where s.value != nil { s.value = nil } }
}
