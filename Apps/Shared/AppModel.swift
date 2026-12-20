import SwiftUI
import GrandOSCCore
import Network

/// Ansichten der App. Jede ist mit einem Tipp erreichbar.
enum Screen: String, CaseIterable, Identifiable {
    case magic, overview, playback, faders, mix, keypad, pools, encoder, shaper, executors, layout
    var id: String { rawValue }

    /// Nur LuTTOSC (Compiler-Schalter LUTTOSC) hat die Magic-Sheet-Ansicht und nur den Chimp.
    static let isLuTT: Bool = {
        #if LUTTOSC
        return true
        #else
        return false
        #endif
    }()

    /// Startansicht je Pult. LuTTOSC beginnt mit dem Magic Sheet.
    static func home(for choice: AdapterChoice) -> Screen {
        if isLuTT { return .magic }
        return choice == .chimp ? .overview : .playback
    }

    /// Executors: beim Chimp die Executor-Tasten und virtuellen Executoren, bei grandMA3 nur mit Runtime-Plugin (Schalter im Verbindungsdialog, standardmaessig aus).
    /// Layout nur mit Runtime-Plugin.
    static func visible(for choice: AdapterChoice, runtime: Bool = false) -> [Screen] {
        allCases.filter { s in
            switch s {
            case .magic: isLuTT
            case .overview: choice == .chimp
            case .playback: choice != .chimp
            case .mix: choice != .chimp
            case .executors: choice == .grandma3 && runtime
            case .layout: choice == .grandma3 && runtime
            default: true
            }
        }
    }
}

@MainActor
@Observable
final class AppModel {
    private let defaults = UserDefaults.standard

    // MARK: Einstellungen
    var choice: AdapterChoice {
        didSet {
            guard choice != oldValue else { return }
            defaults.set(choice.rawValue, forKey: "choice")
            portText = String(choice.defaultPort)
            listenPortText = choice.defaultListenPort.map(String.init) ?? ""
            resetLiveState()
            disconnectForSwitch()
        }
    }
    var host: String { didSet { defaults.set(host, forKey: "host") } }
    var portText: String { didSet { defaults.set(portText, forKey: "port.\(choice.rawValue)") } }
    var listenPortText: String { didSet { defaults.set(listenPortText, forKey: "listen.\(choice.rawValue)") } }
    /// Display bleibt an, solange verbunden (Gerät in der Hand, weg vom Pult).
    var keepAwake: Bool = UserDefaults.standard.object(forKey: "keepAwake") as? Bool ?? true {
        didSet { defaults.set(keepAwake, forKey: "keepAwake") }
    }
    var demoMode: Bool { didSet { defaults.set(demoMode, forKey: "demoMode2") } }
    /// Optional: grandMA3 mit den GrandOSC-Plugins. Aus = reines OSC, wie bisher.
    var useRuntime = UserDefaults.standard.bool(forKey: "useRuntime") {
        didSet {
            guard useRuntime != oldValue else { return }
            defaults.set(useRuntime, forKey: "useRuntime")
            runtimeState = ConsoleState()
            if !runtimeActive, Screen.allCases.filter({ $0 == .executors || $0 == .layout }).contains(screen) { screen = .playback }
            disconnectForSwitch()
        }
    }
    var runtimeActive: Bool { choice == .grandma3 && useRuntime }
    /// Zustand aus dem Runtime-Plugin. Leer, solange keines antwortet.
    private(set) var runtimeState = ConsoleState()
    var screen = Screen.playback { didSet { defaults.set(screen.rawValue, forKey: "screen") } }

    // MARK: Pult-Zustand (lokal, das Pult meldet ueber reines OSC nur wenig)
    var page = 1
    /// Fader-Pegel nach Kennung ("f:201"), 0...1.
    var levels: [String: Double] = [:]
    /// Leuchtende Tasten nach Kennung.
    var lit: Set<String> = []
    /// Eigene Namen nach Kennung, pro Pult gespeichert.
    private(set) var names: [String: String] = [:]
    /// Namen, die das Pult meldet (Chimp `/name`, `/text1`), pro Pult gemerkt. Eigene Namen gehen vor.
    private(set) var consoleNames: [String: String] = [:]
    /// Vom Pult gemeldete Namen der Fader-Seiten (Chimp), nach lokal mitgezaehlter Seite.
    private(set) var pageNames: [Int: String] = [:]
    /// Name der Executor-Seite laut Pult (Chimp).
    private(set) var executorPageName: String?
    /// Kommandozeile des Pults als Text (Chimp) und ihr Fehlerzustand.
    private(set) var consoleLine = ""
    var consoleLineError: Bool { lit.contains("programmer/commandline/error") }
    /// Gesendete Befehle und Meldungen des Pults, neueste unten.
    private(set) var history: [String] = []
    var command = CommandBuffer()
    /// Uebernahme bekannter Fader (DESIGN.md). Unbekannte Fader senden nie durch blosses Beruehren.
    var faderMode = FaderMode(rawValue: UserDefaults.standard.string(forKey: "faderMode") ?? "") ?? .pickup {
        didSet { defaults.set(faderMode.rawValue, forKey: "faderMode") }
    }
    private var midiLast: [String: Double] = [:]
    @ObservationIgnored private var ramps: [String: Task<Void, Never>] = [:]

    // MARK: MIDI
    var learning = false { didSet { if !learning { learnTarget = nil } } }
    private(set) var learnTarget: String?
    private(set) var midiBindings: [String: MIDIKey] = [:]
    private(set) var midiRunning = false
    private(set) var midiInfo = String(localized: "MIDI aus")
    private var midi: MIDIManager?
    private var midiTask: Task<Void, Never>?

    // MARK: Verbindung
    private(set) var connection: ConnectionState = .disconnected
    private(set) var peerActivity: PeerActivity = .never
    private(set) var transportFailure: String?
    private(set) var traffic = TrafficStats()
    private(set) var lastError: String?
    var chimpVariant = UserDefaults.standard.data(forKey: "chimpVariant")
        .flatMap { try? JSONDecoder().decode(ChimpVariant.self, from: $0) } ?? ChimpVariant() {
        didSet {
            guard oldValue != chimpVariant else { return }
            defaults.set(try? JSONEncoder().encode(chimpVariant), forKey: "chimpVariant")
            if isActive, choice == .chimp { reconnect() }
        }
    }

    private var session: ConsoleSession?
    private var manager: ConnectionManager?
    private var mock: MockConsoleServer?
    private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var reconnecting: Task<Void, Never>?
    private var lastSent: [String: Int] = [:]

    init() {
        let d = UserDefaults.standard
        var c = AdapterChoice(rawValue: d.string(forKey: "choice") ?? "") ?? .grandma3
        #if LUTTOSC
        c = .chimp   // LuTTOSC kennt nur den Infinity Chimp
        #endif
        choice = c
        host = d.string(forKey: "host") ?? "192.168.0.10"
        portText = d.string(forKey: "port.\(c.rawValue)") ?? String(c.defaultPort)
        listenPortText = d.string(forKey: "listen.\(c.rawValue)") ?? c.defaultListenPort.map(String.init) ?? ""
        demoMode = d.object(forKey: "demoMode2") as? Bool ?? AppDefaults.demoMode
        let saved = Screen(rawValue: d.string(forKey: "screen") ?? "") ?? .playback
        screen = Screen.visible(for: c).contains(saved) ? saved : Screen.home(for: c)
        names = d.dictionary(forKey: "names.\(c.rawValue)") as? [String: String] ?? [:]
        consoleNames = d.dictionary(forKey: "consoleNames.\(c.rawValue)") as? [String: String] ?? [:]
        page = max(d.integer(forKey: "page.\(c.rawValue)"), 1)
        pageNames = (d.dictionary(forKey: "pageNames.\(c.rawValue)") as? [String: String] ?? [:])
            .reduce(into: [:]) { if let k = Int($1.key) { $0[k] = $1.value } }
        if let data = d.data(forKey: "midiMap2"), let m = try? JSONDecoder().decode([String: MIDIKey].self, from: data) { midiBindings = m }
        startPathMonitor()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-showcase") { Task { await self.showcase() } }
        #endif
    }

    // MARK: Sicherheit
    /// Bediensperre: Alles ausser Entsperren (2 s halten) ist blockiert.
    var locked = false

    // MARK: Sicherung
    /// Verbindung und MIDI-Belegung als JSON. Namen und Farbschema gehoeren nicht dazu.
    func backupData() throws -> Data {
        try SettingsBackup(adapterID: choice.rawValue, host: host, port: portText, listenPort: listenPortText,
                           section: nil, midiMap: midiBindings, keyMap: [:]).encoded()
    }

    /// Spielt eine Sicherung ein. Laeuft eine Verbindung, bleibt alles unveraendert und die Meldung sagt warum.
    func restoreBackup(_ data: Data) {
        guard !isActive else { lastError = String(localized: "Erst trennen, dann Sicherung einlesen"); return }
        do {
            let b = try SettingsBackup.decode(data, knownAdapters: AdapterChoice.allCases.map(\.rawValue))
            if let c = AdapterChoice(rawValue: b.adapterID) { choice = c }
            host = b.host; portText = b.port; listenPortText = b.listenPort
            midiBindings = b.midiMap; saveMIDI()
            lastError = nil
        } catch SettingsBackup.BackupError.newerVersion {
            lastError = String(localized: "Die Sicherung stammt von einer neueren Version")
        } catch {
            lastError = String(localized: "Sicherung nicht lesbar")
        }
    }

    // MARK: Namen
    /// Eigener Name vor Pultname.
    func displayName(_ id: String) -> String? { names[id] ?? consoleNames[id] }

    /// Name der aktuellen Fader-Seite, falls das Pult ihn gemeldet hat.
    var currentPageName: String? { pageNames[page] }

    func rename(_ id: String, to name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        names[id] = n.isEmpty ? nil : n
        defaults.set(names, forKey: "names.\(choice.rawValue)")
    }

    // MARK: Bedienen

    /// Fader bewegen. Kennungen: "f:<nr>" Playback, "m:<nr>" Master.
    func setLevel(_ id: String, _ value: Double) {
        ramps.removeValue(forKey: id)?.cancel()
        apply(level: value, to: id)
    }

    /// Bewusst gesetzter Wert: bei bekanntem Stand als Rampe statt Sprung.
    func rampLevel(_ id: String, to target: Double) {
        guard let from = levels[id] else { setLevel(id, target); return }
        ramps[id]?.cancel()
        ramps[id] = Task {
            for v in faderRamp(from: from, to: target) {
                guard !Task.isCancelled, isConnected else { return }
                apply(level: v, to: id)
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    /// Alles, was ueber Pultstaende bekannt war, vergessen (Trennen, Seitenwechsel, Pultwechsel).
    private func forgetLevels(prefix: String = "") {
        for id in ramps.keys where id.hasPrefix(prefix) { ramps.removeValue(forKey: id)?.cancel() }
        levels = levels.filter { !$0.key.hasPrefix(prefix) }
        lastSent = lastSent.filter { !$0.key.hasPrefix(prefix) }
        midiLast = [:]
    }

    private func apply(level value: Double, to id: String) {
        guard isConnected else { lastError = String(localized: "Nicht verbunden"); return }
        let v = min(max(value, 0), 1)
        levels[id] = v
        let step = Int((v * 200).rounded())
        guard step != lastSent[id] else { return }
        lastSent[id] = step
        let parts = id.split(separator: ":")
        guard parts.count == 2, let n = Int(parts[1]) else { return }
        switch (choice, parts[0]) {
        case (.grandma3, "f"): send(.fader(page: page, number: n, value: v), record: false)
        case (.chimp, "f"): send(.namedFader(name: "fader/\(n)", value: v), record: false)
        case (.chimp, "m"): send(.namedFader(name: "master/\(n)", value: v), record: false)
        // Master 2.1 ist der Grand Master (an onPC 2.5.1.1 belegt).
        case (.grandma3, "m"): send(.command("FaderMaster Master 2.\(n) At \(Int((v * 100).rounded()))"), record: false)
        default: break
        }
    }

    enum Transport { case go, back, pause }

    func transport(_ t: Transport, number n: Int) {
        switch choice {
        case .grandma3:
            let c: PlaybackCommand = switch t { case .go: .go; case .back: .goBack; case .pause: .pause }
            send(.playback(page: page, number: n, command: c))
        case .chimp:
            tap("fader/\(n)/" + (t == .pause ? "pause" : "go"))
        }
    }

    /// Flash-Taste unter einem Fader.
    func flash(number n: Int, down: Bool) {
        if down { lit.insert("k:\(n)") } else { lit.remove("k:\(n)") }
        switch choice {
        case .grandma3: send(.key(page: page, number: n - 100, pressed: down), record: false)
        case .chimp: send(.namedKey(name: "fader/\(n)/flash", pressed: down), record: false)
        }
    }

    /// Benannte Taste des Chimp kurz druecken.
    func tap(_ name: String) {
        send(.namedKey(name: name, pressed: true))
        send(.namedKey(name: name, pressed: false), record: false)
    }

    /// Chimp: "Delete ... Enter" nur nach Rueckfrage (abschaltbar). Die Zeile kennt die App aus `commandline/content`.
    var confirmDelete: Bool = UserDefaults.standard.object(forKey: "confirmDelete") as? Bool ?? true {
        didSet { defaults.set(confirmDelete, forKey: "confirmDelete") }
    }
    private(set) var pendingDelete: String?
    @ObservationIgnored private var suppressEnterUp = false

    func press(_ name: String, down: Bool) {
        if choice == .chimp, name == "programmer/keypad/enter" {
            if down, confirmDelete, consoleLine.range(of: "delete", options: .caseInsensitive) != nil {
                pendingDelete = consoleLine
                suppressEnterUp = true
                return
            }
            if !down, suppressEnterUp { suppressEnterUp = false; return }
        }
        send(.namedKey(name: name, pressed: down), record: down)
    }

    func resolveDelete(_ confirmed: Bool) {
        pendingDelete = nil
        if confirmed { tap("programmer/keypad/enter") }
    }

    // MARK: Runtime-Ansichten
    func goExecutor(page: Int, number: Int, down: Bool) {
        if down { send(.playback(page: page, number: number, command: .go)) }
    }
    func selectFixtures(_ ids: [String]) { send(.selectFixtures(ids)) }
    func recallGroup(_ n: Int) { send(.recallGroup(n)) }
    func recallPreset(_ n: Int) { send(.recallPreset(n)) }
    func loadLayout(_ slot: Int) { send(.runtime(.loadLayout(slot: slot)), record: false) }
    func refreshRuntime() { send(.runtime(.refresh), record: false) }


    /// Ganzen Befehl senden (grandMA3).
    func run(_ text: String) { send(.command(text)) }

    /// Gesammelte Kommandozeile senden.
    func please() {
        let text = command.text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        send(.command(text))
        if isConnected { command.clear() }
    }

    /// Drehgeber: relative Schritte.
    /// Fein/Grob der Drehgeber (Pult- und Encoder-Ansicht). Grob dreht deutlich schneller.
    var coarseEncoders: Bool = UserDefaults.standard.object(forKey: "coarseEncoders") as? Bool ?? true {
        didSet { defaults.set(coarseEncoders, forKey: "coarseEncoders") }
    }
    static let coarseFactor = 8

    func turnEncoder(chimp index: Int, attribute: String, steps raw: Int) {
        let steps = coarseEncoders ? raw * Self.coarseFactor : raw
        switch choice {
        case .chimp: send(.encoder(index: index, delta: steps), record: false)
        // An onPC 2.5.1.1 fuer Dimmer, Pan und Tilt belegt.
        case .grandma3: send(.command("Attribute \"\(attribute)\" At \(steps > 0 ? "+" : "-") \(abs(steps))"), record: false)
        }
    }

    /// Merkmalseite der Encoder (Intensity, Position, ...), die zuletzt von der App gewaehlt wurde. Das Pult meldet sie nicht per OSC.
    /// nil = unbekannt (noch nie gewaehlt oder am Pult umgeschaltet, erkennbar an neuen Encoder-Texten).
    private(set) var activeFeature: String?
    /// Encoder-Texte je Merkmalseite, zuletzt vom Pult gemeldet (Schluessel wie `consoleNames`).
    private(set) var featureLabels: [String: [String: String]] = UserDefaults.standard.dictionary(forKey: "featureLabels") as? [String: [String: String]] ?? [:]
    @ObservationIgnored private var lastFeaturePress = Date.distantPast
    /// Kurze Einblendung bei Seitenwechsel.
    private(set) var toast: (id: Int, text: String)?
    @ObservationIgnored private var toastCount = 0
    /// Hat das Pult in dieser Sitzung je Fader-Werte gemeldet? Sonst bleibt nur Halten zum Uebernehmen.
    private(set) var consoleReportsValues = false
    /// Seite wurde gerade gewechselt und die Antwort des Pults steht noch aus.
    private(set) var pageLoading = false

    func feature(_ name: String) {
        activeFeature = name
        lastFeaturePress = Date()
        // Zuletzt bekannte Encoder-Texte dieser Merkmalseite sofort zeigen, die Antwort des Pults ueberschreibt sie.
        if let known = featureLabels[name] { for (k, v) in known { consoleNames[k] = v } }
        send(.tool(.feature(name)))
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            syncConsole()
        }
    }

    /// Chimp: Objekt waehlen wie am Pult: Taste (Fixture, Group, Cuelist), Nummer, Enter.
    func chimpSelect(_ key: String, _ n: Int, prefix: String? = nil) {
        guard choice == .chimp else { return }
        Task {
            if let prefix { tap("programmer/keypad/\(prefix)"); try? await Task.sleep(for: .milliseconds(40)) }
            tap("programmer/keypad/\(key)")
            for d in String(n) {
                try? await Task.sleep(for: .milliseconds(40))
                tap("programmer/keypad/\(d)")
            }
            try? await Task.sleep(for: .milliseconds(40))
            tap("programmer/keypad/enter")
        }
    }

    /// Chimp: "At <Wert> Enter" wie am Pult (Wert in Prozent, 100 = Full).
    func chimpAt(_ percent: Int) {
        guard choice == .chimp else { return }
        Task {
            tap("programmer/keypad/at")
            for d in String(percent) { try? await Task.sleep(for: .milliseconds(40)); tap("programmer/keypad/\(d)") }
            try? await Task.sleep(for: .milliseconds(40))
            tap("programmer/keypad/enter")
        }
    }

    @ObservationIgnored private var lastPicked: (r: Double, g: Double, b: Double)?

    /// Farbwahl der Encoder-Ansicht (siehe EncoderScreen.colorRow).
    func pickColor(_ color: Color) {
        let c = color.rgb
        defer { lastPicked = c }
        switch choice {
        case .grandma3: send(.tool(.color(red: c.r, green: c.g, blue: c.b)), record: false)
        case .chimp: chimpColor(c)
        }
    }

    @ObservationIgnored private var colorTask: Task<Void, Never>?

    /// Chimp: Die Color-Seite hat Hue, Saturation und Value auf Encoder 1 bis 3 und meldet die Werte als Text zurueck
    /// (am virtuellen Chimp gemessen). Daher geregelt: Abstand zum Ziel lesen, Schritt senden, erneut lesen.
    private func chimpColor(_ c: (r: Double, g: Double, b: Double)) {
        let mx = max(c.r, c.g, c.b), mn = min(c.r, c.g, c.b), d = mx - mn
        var hue = 0.0
        if d > 0 {
            if mx == c.r { hue = 60 * ((c.g - c.b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == c.g { hue = 60 * ((c.b - c.r) / d + 2) } else { hue = 60 * ((c.r - c.g) / d + 4) }
            if hue < 0 { hue += 360 }
        }
        let target = [hue, mx == 0 ? 0 : d / mx * 100, mx * 100]
        let wraps = [true, false, false]
        colorTask?.cancel()
        colorTask = Task { @MainActor in
            if activeFeature != "color" { feature("color"); try? await Task.sleep(for: .milliseconds(400)) }
            for _ in 0..<24 {
                var done = true
                for i in 0..<3 {
                    guard let text = consoleNames["programmer/encoder/\(i + 1)/text2"],
                          let cur = Double(text.filter { $0.isNumber || $0 == "." }) else { continue }
                    var err = target[i] - cur
                    if wraps[i] { err = (err + 540).truncatingRemainder(dividingBy: 360) - 180 }
                    if abs(err) <= (wraps[i] ? 2 : 1.5) { continue }
                    done = false
                    send(.encoder(index: i + 1, delta: Self.colorSteps(err, hue: wraps[i])), record: false)
                }
                if done { break }
                try? await Task.sleep(for: .milliseconds(700))
                if Task.isCancelled { return }
            }
        }
    }

    /// Encoder-Einheiten fuer eine Farbaenderung. Am virtuellen Chimp gemessen (bei etwa 0,7 s Abstand): die Wirkung waechst mit dem Betrag
    /// des Schritts. Hue: Grad = 0,1 s^2 - 0,9 s (ab s 10), darunter etwa 0,55 Grad je Einheit. Saturation/Value: Prozent = 0,027 s^2, darunter etwa 0,2.
    nonisolated static func colorSteps(_ error: Double, hue: Bool) -> Int {
        let d = abs(error)
        var s: Double
        if hue { s = d < 5 ? d / 0.55 : (0.9 + (0.81 + 0.4 * d).squareRoot()) / 0.2 } else { s = d < 2.5 ? d / 0.2 : (d / 0.027).squareRoot() }
        s = min(max(s.rounded(), 1), hue ? 45 : 40)
        return Int(error < 0 ? -s : s)
    }

    private func showToast(_ text: String) {
        toastCount += 1
        let id = toastCount
        toast = (id, text)
        Task {
            try? await Task.sleep(for: .milliseconds(1300))
            if toast?.id == id { toast = nil }
        }
    }

    func changePage(_ delta: Int) {
        switch choice {
        case .grandma3:
            page = max(1, page + delta)
            forgetLevels(prefix: "f:")
            defaults.set(page, forKey: "page.grandma3")
        case .chimp:
            forgetLevels(prefix: "f:")
            // Das Pult nennt keine Seitennummer. Die App zaehlt mit und merkt sich die Stellung.
            page = max(1, page + delta)
            defaults.set(page, forKey: "page.chimp")
            tap("fader/page/" + (delta > 0 ? "next" : "previous"))
            showToast(String(localized: "Fader-Seite \(page)") + (currentPageName.map { ": \($0)" } ?? ""))
            // Das Pult schickt Werte und Namen der neuen Seite nur, wenn es das von sich aus tut. Abgleich anfordern (/chimp/sync).
            pageLoading = true
            Task {
                try? await Task.sleep(for: .milliseconds(250))
                syncConsole()
                try? await Task.sleep(for: .milliseconds(1500))
                pageLoading = false
            }
        }
    }

    /// Wenn die mitgezaehlte Seite nicht mehr zum Pult passt: am Pult auf Seite 1 stehen und hier abgleichen.
    func resetPage() {
        page = 1
        forgetLevels(prefix: "f:")
        defaults.set(1, forKey: "page.\(choice.rawValue)")
    }

    /// Chimp: Pult bittet um Abgleich (Pfad `/chimp/sync`, Wirkung am Pult nicht belegt).
    func syncConsole() {
        guard choice == .chimp else { return }
        send(.namedKey(name: "sync", pressed: true), record: false)
        send(.namedKey(name: "sync", pressed: false), record: false)
    }

    /// Chimp: letztes Zeichen loeschen.
    func backspace() {
        send(.namedKey(name: "programmer/keypad/backspace", pressed: true), record: false)
        send(.namedKey(name: "programmer/keypad/backspace", pressed: false), record: false)
    }

    @ObservationIgnored private var repeatTask: Task<Void, Never>?

    /// Zurueck-Taste: einmal beim Druecken, bei langem Halten wiederholt.
    func holdBackspace(_ down: Bool) {
        repeatTask?.cancel()
        guard down else { return }
        backspace()
        repeatTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            while !Task.isCancelled {
                backspace()
                try? await Task.sleep(for: .milliseconds(90))
            }
        }
    }

    // MARK: Unterwegs (WLAN-Wechsel, Standby, Verbindungsverlust)

    /// Gedrueckt gehaltene Tasten und ihre Loslass-Aktion. Nichts darf am Pult haengen bleiben.
    @ObservationIgnored private var held: [String: ConsoleAction] = [:]
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private var lastPath = ""

    private func track(_ action: ConsoleAction) {
        switch action {
        case .namedKey(let n, let p): held["n:" + n] = p ? .namedKey(name: n, pressed: false) : nil
        case .key(let pg, let n, let p): held["k:\(pg).\(n)"] = p ? .key(page: pg, number: n, pressed: false) : nil
        default: break
        }
    }

    /// Alle gehaltenen Tasten loslassen (App geht in den Hintergrund, Sperre, Trennen). Ohne Verbindung nur vergessen.
    func releaseHeld() {
        repeatTask?.cancel()
        for t in ramps.values { t.cancel() }
        let pending = held
        held = [:]
        guard let session, isConnected else { return }
        for action in pending.values { session.submit(action) { _ in } }
    }

    /// Bei Wechsel des Netzes (WLAN-Roaming zwischen Zugangspunkten mit anderem Interface, WLAN weg und wieder da) neu verbinden.
    private func startPathMonitor() {
        let m = NWPathMonitor()
        m.pathUpdateHandler = { [weak self] path in
            let sig = path.status == .satisfied ? path.availableInterfaces.map(\.name).joined(separator: ",") : "none"
            Task { @MainActor in self?.pathChanged(sig) }
        }
        m.start(queue: DispatchQueue(label: "grandosc.path", qos: .utility))
        pathMonitor = m
    }

    private func pathChanged(_ signature: String) {
        let previous = lastPath
        lastPath = signature
        guard !previous.isEmpty, signature != previous, signature != "none", isActive, !demoMode else { return }
        reconnect()
    }

    private func send(_ action: ConsoleAction, record: Bool = true) {
        guard let session, isConnected else {
            lastError = String(localized: "Nicht verbunden")
            return
        }
        lastError = nil
        track(action)
        if record, let line = (try? choice.makeAdapter(demo: demoMode).messages(for: action))?.first {
            if case .string(let s)? = line.arguments.first { remember(s) } else { remember(line.address) }
        }
        session.submit(action) { [weak self] error in
            Task { @MainActor in self?.lastError = String(localized: "Senden fehlgeschlagen: \(error)") }
        }
    }

    private func remember(_ line: String) {
        history.append(line)
        if history.count > 100 { history.removeFirst(history.count - 100) }
    }

    private func apply(_ fb: ConsoleFeedback) {
        if runtimeActive {
            let changes = runtimeState.apply(fb)
            if changes.contains(.needsRefresh), let session { Task { try? await session.perform(.runtime(.refresh)) } }
            if case .history(let line) = fb { remember(line) }
        }
        switch fb {
        case .fader(_, let n, let v): levels["f:\(n)"] = v
        case .key(_, let n, let p): if p { lit.insert("k:\(n + 100)") } else { lit.remove("k:\(n + 100)") }
        case .value(let c, let v):
            let p = c.split(separator: "/")
            if p.count == 2, let n = Int(p[1]) {
                levels[(p[0] == "master" ? "m:" : "f:") + "\(n)"] = v
                consoleReportsValues = true
                pageLoading = false
            }
        case .label(let c, let text):
            storeConsoleName(control: c, text: text)
        case .led(let c, let on): if on { lit.insert(c) } else { lit.remove(c) }
        case .consoleText(let t):
            if choice == .chimp { consoleLine = t } else { remember("Pult: " + t) }
        case .playbackState(let object, let function, let active, let label):
            remember("Pult: \(label.isEmpty ? object : label) \(function)")
        default: break
        }
    }

    private func storeConsoleName(control c: String, text: String) {
        let p = c.split(separator: "/").map(String.init)
        var id: String?
        if p.count == 2, p[0] == "fader", p[1] == "page" { pageNames[page] = text; persistPageNames(); return }
        if p.count == 2, p[0] == "executor", p[1] == "page" { executorPageName = text; return }
        if p.count == 2, let n = Int(p[1]) {
            switch p[0] {
            case "fader": id = "f:\(n)"
            case "executor": id = "e:\(n)"
            case "virtual_executor": id = "v:\(n)"
            default: break
            }
        } else if p.count == 4, p[0] == "programmer", p[1] == "encoder" {
            id = c   // "programmer/encoder/<n>/text1"
        }
        guard let id else { return }
        // Neue Encoder-Beschriftung ohne eigenen Tastendruck: am Pult wurde die Merkmalseite gewechselt.
        if id.hasPrefix("programmer/encoder/"), id.hasSuffix("text1"), let old = consoleNames[id], old != text,
           Date().timeIntervalSince(lastFeaturePress) > 2 { activeFeature = nil }
        if id.hasPrefix("programmer/encoder/"), let f = activeFeature {
            featureLabels[f, default: [:]][id] = text
            defaults.set(featureLabels, forKey: "featureLabels")
        }
        consoleNames[id] = text
        defaults.set(consoleNames, forKey: "consoleNames.\(choice.rawValue)")
    }

    private func persistPageNames() {
        defaults.set(pageNames.reduce(into: [String: String]()) { $0[String($1.key)] = $1.value }, forKey: "pageNames.\(choice.rawValue)")
    }

    private func resetLiveState() {
        if !Screen.visible(for: choice, runtime: runtimeActive).contains(screen) { screen = Screen.home(for: choice) }
        runtimeState = ConsoleState()
        forgetLevels(); lit = []; history = []; command.clear()
        activeFeature = nil; consoleReportsValues = false; pageLoading = false
        consoleLine = ""; executorPageName = nil
        page = max(defaults.integer(forKey: "page.\(choice.rawValue)"), 1)
        consoleNames = defaults.dictionary(forKey: "consoleNames.\(choice.rawValue)") as? [String: String] ?? [:]
        pageNames = (defaults.dictionary(forKey: "pageNames.\(choice.rawValue)") as? [String: String] ?? [:])
            .reduce(into: [:]) { if let k = Int($1.key) { $0[k] = $1.value } }
        names = defaults.dictionary(forKey: "names.\(choice.rawValue)") as? [String: String] ?? [:]
    }

    // MARK: MIDI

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
        midiRunning = false; learning = false; midiInfo = String(localized: "MIDI aus")
    }

    /// Im Lernmodus: dieses Element als Ziel merken.
    func learn(_ id: String) { learnTarget = learnTarget == id ? nil : id }

    func clearMIDI() { midiBindings = [:]; saveMIDI() }

    private func saveMIDI() { defaults.set(try? JSONEncoder().encode(midiBindings), forKey: "midiMap2") }

    private func handleMIDI(_ msg: MIDIMessage) {
        if let id = learnTarget {
            midiBindings = midiBindings.filter { $0.value != msg.key }
            midiBindings[id] = msg.key; learnTarget = nil; saveMIDI()
            return
        }
        guard !learning, let id = midiBindings.first(where: { $0.value == msg.key })?.key else { return }
        let value: Double = switch msg {
        case .noteOn(_, _, let v): Double(v) / 127
        case .noteOff: 0
        case .controlChange(_, _, let v): Double(v) / 127
        }
        let n = Int(id.dropFirst(2)) ?? 0
        switch id.prefix(2) {
        case "f:", "m:":
            // Wie Pickup: ein MIDI-Regler greift erst am Pultwert, bei unbekanntem Stand gar nicht.
            let previous = midiLast[id] ?? value
            midiLast[id] = value
            if let current = levels[id], FaderTouch.reaches(from: previous, to: value, target: current) { setLevel(id, value) }
        case "k:": flash(number: n, down: value > 0)
        case "g:": if value > 0 { transport(.go, number: n) }
        default: break
        }
    }

    // MARK: Verbindung

    var isActive: Bool { connection != .disconnected }
    var isConnected: Bool { connection == .connected }

    /// Rote Warnleiste: Verbindung stand und ist weg (oder das Pult antwortet nicht mehr).
    var connectionAlarm: Bool {
        switch connection {
        case .lost, .noReply: return true
        default: return false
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
            if demoMode { return String(localized: "Demo, sendet nichts ans Pult") }
            // Ueber reines OSC kann die App nicht sehen, ob etwas ankommt, solange das Pult nichts schickt.
            return peerActivity == .recent ? String(localized: "\(choice.title) antwortet")
                : String(localized: "Sendet an \(choice.title)")
        }
    }

    var statusColor: Color {
        switch connection {
        case .disconnected: Theme.textMuted
        case .connecting, .searching: Theme.warning
        case .noReply, .lost: Theme.error
        case .connected: demoMode ? Theme.warning : Theme.ok
        }
    }

    /// Pruefliste fuer die Verbindung.
    var diagnosis: [(ok: Bool?, text: String)] {
        var r: [(Bool?, String)] = []
        if let failure = transportFailure { r.append((false, failure)) }
        if let e = lastError { r.append((false, e)) }
        if demoMode { return r }
        let h = host.trimmingCharacters(in: .whitespaces)
        if h.contains(":") {
            r.append((false, String(localized: "Nur IPv4-Adressen verwenden, zum Beispiel 192.168.0.10")))
        } else if LocalNetwork.reachesDirectly(h, from: LocalNetwork.interfaces()) == false {
            let own = LocalNetwork.interfaces().map { "\($0.address) / \($0.netmask)" }.joined(separator: ", ")
            let base = String(localized: "Pult nicht im Netz dieses Geräts (\(own)). Adresse und Netzmaske beider Seiten vergleichen.")
            r.append((false, choice == .chimp ? base + " " + String(localized: "Der Chimp nutzt laut Handbuch 2.x oder 10.x mit 255.0.0.0.") : base))
        }
        if isActive {
            r.append((nil, String(localized: "Pakete gesendet: \(traffic.sent), zuletzt \(traffic.lastSentAddress ?? "-")")))
            r.append((traffic.received > 0 ? true : nil, String(localized: "Pakete empfangen: \(traffic.received), zuletzt \(traffic.lastReceivedAddress ?? "-")")))
            if choice == .chimp {
                r.append((consoleReportsValues ? true : nil, consoleReportsValues
                          ? String(localized: "Das Pult meldet Fader-Werte.")
                          : String(localized: "Das Pult hat noch keine Fader-Werte gemeldet. Dann hilft nur Halten am Fader.")))
                r.append((nil, chimpVariantText))
            }
        }
        return r
    }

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

    /// Was am Pult einzustellen ist.
    var setupSteps: [String] {
        switch choice {
        case .grandma3:
            [String(localized: "Am Pult: Menu, In & Out, OSC. Eine Zeile anlegen, Port \(portText), Prefix leer."),
             String(localized: "Auf der Zeile Receive und Receive Command einschalten, dazu Enable Input. Kein Plugin nötig."),
             String(localized: "Hier die IP des Pults eintragen (bei onPC die IP des Rechners)."),
             String(localized: "Für Rückmeldung: auf der Zeile Destination IP dieses Geräts, Send und Enable Output an.")]
        case .chimp:
            [String(localized: "Am Pult: Setup, Input Output, OSC Connection, Enable OSC Input."),
             String(localized: "Hier die IP des Pults eintragen. Empfang auf \(listenPortText)."),
             String(localized: "Unter Clients Connected muss dieses Gerät erscheinen.")]
        }
    }

    private func disconnectForSwitch() {
        guard session != nil else { return }
        let previous = reconnecting
        reconnecting = Task {
            await previous?.value
            await disconnect()
        }
    }

    func reconnect() {
        let previous = reconnecting
        reconnecting = Task {
            await previous?.value
            guard isActive else { return }
            await disconnect()
            await connect()
        }
    }

    func connect() async {
        guard session == nil else { return }
        lastError = nil
        let runtime = runtimeActive
        let adapter = choice.makeAdapter(demo: demoMode, chimp: chimpVariant, runtime: runtime)
        var targetHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        var targetPort = UInt16(portText) ?? 0
        var spec = adapter.defaultTransport
        if demoMode {
            let server = choice.makeMock(runtime: runtime)
            do { targetPort = try await server.start() } catch {
                lastError = String(localized: "Mock-Pult startet nicht: \(error)")
                return
            }
            // Waehrend des Starts gewechselt oder schon verbunden: diesen Aufbau verwerfen.
            guard session == nil, adapter.id == choice.makeAdapter(demo: demoMode, runtime: runtime).id else { await server.stop(); return }
            targetHost = "127.0.0.1"
            mock = server
            spec = .udp(listenPort: nil)   // Mock antwortet an den Absenderport
            if case .udpRuntime = adapter.defaultTransport { spec = .udpRuntime(listenPort: nil, runtimePort: targetPort) }
        } else {
            guard targetPort != 0, !targetHost.isEmpty else { lastError = String(localized: "Host und Port angeben"); return }
            if case .udp = spec { spec = .udp(listenPort: UInt16(listenPortText)) }
            if case .udpRuntime(let fallback, let port) = spec { spec = .udpRuntime(listenPort: UInt16(listenPortText) ?? fallback, runtimePort: port) }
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
                if state != .connected { self?.forgetLevels(); self?.held = [:]; self?.repeatTask?.cancel() }
                else if self?.choice == .chimp {
                    // Namen und Encodertexte holt der Chimp nur auf Anfrage: gleich nach dem Verbinden abgleichen.
                    try? await Task.sleep(for: .milliseconds(400))
                    self?.syncConsole()
                }
            }
        })
        tasks.append(Task { [weak self] in
            for await fb in s.feedback { self?.apply(fb) }
        })
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                if let a = await self?.manager?.peerActivity(), a != self?.peerActivity { self?.peerActivity = a }
                if let t = await self?.manager?.traffic, t != self?.traffic { self?.traffic = t }
                if let m = self?.manager { let failure = await m.lastFailure; if failure != self?.transportFailure { self?.transportFailure = failure } }
                try? await Task.sleep(for: .seconds(1))
            }
        })
        await s.start()
    }

    /// Chimp: Encoder-Taste antippen (am Pult je nach Merkmal, z. B. Wert zuruecksetzen).
    func pressEncoder(_ index: Int) { if choice == .chimp { tap("programmer/encoder/\(index)/btn") } }

    /// Chimp: Pan/Tilt als XY-Wert 0...1 (Pfad laut Handbuch, zwei Argumente sind eine Annahme).
    func panTilt(_ x: Double, _ y: Double) { send(.tool(.panTilt(pan: x, tilt: y)), record: false) }

    /// Taste der Pultansicht: Ziel aus der festen Pultflaeche (`ConsoleLayout.surface`).
    func deskPress(_ target: WidgetTarget, down: Bool) {
        switch target {
        case .namedKey(let name):
            if name == "programmer/keypad/backspace" { holdBackspace(down) } else { press(name, down: down) }
        case .key(let p, let n):
            send(.key(page: p >= 1 ? page : p, number: n, pressed: down), record: false)
        case .command(let c): if down { run(c) }
        case .cmdToken(let t): if down { command.append(t) }
        case .cmdEnter: if down { please() }
        case .cmdClear(let c): if down { if command.isEmpty, !c.isEmpty { run(c) } else { command.clear() } }
        default: break
        }
    }

    @ObservationIgnored private var framingLast: [String: Double] = [:]  // zuletzt gesetzter Wert in Hundertsteln
    /// Chimp: noch zu setzende Shaper-Werte (jeder braucht etwa 2 s), fuer die Fortschrittsanzeige.
    private(set) var framingQueue = 0
    @ObservationIgnored private var framingRunner: Task<Void, Never>?
    @ObservationIgnored private var framingPending: [String: ((page: Int, encoder: Int), Int)] = [:]

    /// Framing (Shaper): grandMA3 setzt den Wert per Attributbefehl. Chimp: absolut ueber den Wertedialog (gegen den virtuellen Chimp
    /// getestet): Shaper-Seite waehlen, Encoder-Taste druecken (oeffnet "Set Value for Frame 1a"), Wert als Ziffern tippen, Enter.
    /// Eingetippt wird in Hundertsteln (45 -> 0,45, 100 -> 1,00). Jeder Wert braucht etwa 1,5 s; beim Ziehen gilt je Achse der letzte Wert.
    func framing(_ axis: FramingAxis, _ value: Double) {
        switch choice {
        case .grandma3: send(.tool(.framing(axis, value)), record: false)
        case .chimp:
            guard let target = ChimpAdapter.framingTarget(axis) else { return }
            let key = "\(target.page)/\(target.encoder)"
            let typed = Int((min(max(value, 0), 1) * 100).rounded())
            guard framingLast[key] != Double(typed) else { return }
            framingPending[key] = (target, typed)
            framingQueue = framingPending.count + (framingRunner == nil ? 0 : 1)
            guard framingRunner == nil else { return }
            framingRunner = Task { @MainActor in
                while let (k, entry) = framingPending.min(by: { ($0.value.0.page, $0.value.0.encoder) < ($1.value.0.page, $1.value.0.encoder) }) {
                    framingPending[k] = nil
                    framingQueue = framingPending.count + 1
                    await setFramingValue(entry.0, typed: entry.1)
                    framingLast[k] = Double(entry.1)
                }
                framingRunner = nil
                framingQueue = 0
            }
        }
    }

    @MainActor private func setFramingValue(_ target: (page: Int, encoder: Int), typed: Int) async {
        // Seite am Pult pruefen (Encoder-1-Text) und per Shaper-Taste weiterschalten, bis die richtige Seite steht.
        for _ in 0..<5 {
            let label = consoleNames["programmer/encoder/1/text1"] ?? ""
            if ChimpAdapter.framingPage(label: label) == target.page { break }
            feature("shaper")
            try? await Task.sleep(for: .milliseconds(450))
        }
        let d = UserDefaults.standard
        func ms(_ key: String, _ fallback: Int) -> Int { d.object(forKey: key) == nil ? fallback : d.integer(forKey: key) }
        // LuTTOSC: Schalter "Shaper schnell" (Magic-Sheet-Leiste) verkuerzt die Wartezeiten, nicht am Pult geprueft.
        let fast = Screen.isLuTT && d.bool(forKey: "luttShaperFast")
        pressEncoder(target.encoder)
        try? await Task.sleep(for: .milliseconds(ms("framePress", fast ? 450 : 1000)))
        for ch in String(typed) { tap("programmer/keypad/\(ch)"); try? await Task.sleep(for: .milliseconds(ms("frameDigit", fast ? 60 : 120))) }
        tap("programmer/keypad/enter")
        try? await Task.sleep(for: .milliseconds(ms("frameEnter", fast ? 350 : 700)))
    }

    func selectTool(_ name: String) { tap("programmer/select/\(name)") }

    func disconnect() async {
        releaseHeld()
        await session?.stop()
        await mock?.stop()
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        session = nil; manager = nil; mock = nil
        connection = .disconnected
        peerActivity = .never
        traffic = TrafficStats()
        transportFailure = nil
        forgetLevels()
    }

    #if DEBUG
    /// Nur fuer Screenshots: `-showcase` verbindet die Demo. `-screen <name>`, `-console chimp`.
    private func showcase() async {
        demoMode = true
        let args = ProcessInfo.processInfo.arguments
        func value(_ flag: String) -> String? { args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
        if let c = value("-console").flatMap(AdapterChoice.init(rawValue:)) { choice = c }
        if let s = value("-screen").flatMap(Screen.init(rawValue:)) { screen = s }
        await connect()
        try? await Task.sleep(for: .seconds(1.5))
        let demo = [0.72, 0.0, 0.5, 1.0, 0.88, 0.0, 0.34, 0.0, 0.25, 0.6]
        for i in 0..<30 { levels["f:\(i + (choice == .chimp ? 1 : 201))"] = demo[i % demo.count] }
        if choice == .grandma3 { transport(.go, number: 201); run("Group 3 At 50") }
    }
    #endif
}
