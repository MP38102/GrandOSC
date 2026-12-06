import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import GrandOSCCore

/// Haelt die eigene Lichtengine (Daslight-Funktionen). Getrennt vom Pult-Adapter: sendet nie an den Chimp.
@MainActor
@Observable
final class LightingModel {
    private let runner: LightingRunner
    private(set) var scenes: [LightScene]
    private(set) var supers: [SuperScene]
    private(set) var groups: [FixtureGroup]
    private(set) var fixtures: [PatchedFixture]
    private(set) var profiles: [FixtureProfile]
    private(set) var running: Set<UUID> = []
    private(set) var timelineRunning = false
    private(set) var frame = DMXFrame()
    private(set) var bpm = 120.0
    var master = 1.0 { didSet { let v = master; push { $0.master = v } } }
    var blackout = false { didSet { let v = blackout; push { $0.blackout = v } } }
    var groupLevels: [UUID: Double] = [:]
    var outputEnabled = false { didSet { applyOutput() } }
    var host = "127.0.0.1" { didSet { if outputEnabled { applyOutput() } } }
    var proto: DMXProtocol = .artNet { didSet { if outputEnabled { applyOutput() } } }
    var message = ""

    // Trigger
    private(set) var triggers = TriggerMap()
    var learning: LightingAction?
    private(set) var midiOn = false
    private(set) var artNetInOn = false
    private(set) var listening = false
    // Sperre
    private(set) var locked = false
    private var passcode: String?
    @ObservationIgnored private var poll: Task<Void, Never>?
    @ObservationIgnored private var midi: MIDIManager?
    @ObservationIgnored private var midiTask: Task<Void, Never>?
    @ObservationIgnored private var artIn: ArtNetInput?
    @ObservationIgnored private var artTask: Task<Void, Never>?
    @ObservationIgnored private var dmxMapper = DMXInputMapper()
    @ObservationIgnored private var audio: AVAudioEngine?
    @ObservationIgnored private var detector = BeatDetector()
    @ObservationIgnored private let defaults = UserDefaults.standard

    static var autosaveURL: URL {
        let dir = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        let d = dir.appendingPathComponent("GrandOSC", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("licht-show.json")
    }
    var showName = "Demo-Show"
    @ObservationIgnored private var lastSaved: Data?
    @ObservationIgnored private var ticks = 0

    init(engine initial: LightingEngine = LightingDemo.makeEngine()) {
        var engine = initial
        if let show = try? ShowFile.load(from: Self.autosaveURL) {
            engine.load(show, at: 0)
            showName = show.name
        }
        runner = LightingRunner(engine: engine)
        scenes = engine.scenes.values.sorted { ($0.bank, $0.name) < ($1.bank, $1.name) }
        supers = Array(engine.supers.values)
        groups = engine.patch.groups
        fixtures = engine.patch.fixtures
        profiles = engine.patch.profiles
        if let d = defaults.data(forKey: "lightTriggers"), let t = try? JSONDecoder().decode(TriggerMap.self, from: d) { triggers = t }
        passcode = defaults.string(forKey: "lightPasscode")
        let r = runner
        Task { await r.start() }
        poll = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func push(_ change: @escaping @Sendable (inout LightingEngine) -> Void) {
        guard !locked else { return }
        let r = runner
        Task { await r.mutate { e, _ in change(&e) } }
    }

    private func refresh() async {
        let e = await runner.engine
        frame = await runner.latest
        running = Set(e.running.map(\.sceneID))
        timelineRunning = e.timelineID != nil
        bpm = e.clock.bpm
        fixtures = e.patch.fixtures
        profiles = e.patch.profiles
        groups = e.patch.groups
        scenes = e.scenes.values.sorted { ($0.bank, $0.name) < ($1.bank, $1.name) }
        supers = e.supers.values.sorted { $0.name < $1.name }
        ticks += 1
        if ticks % 40 == 0 { autosave(e) }
    }

    /// Schreibt die Show nur, wenn sie sich geaendert hat. Fehler landen in der Meldungszeile.
    private func autosave(_ e: LightingEngine) {
        guard let data = try? ShowFile.encode(e.makeShow(name: showName)), data != lastSaved else { return }
        do { try ShowFile.save(e.makeShow(name: showName), to: Self.autosaveURL); lastSaved = data } catch { message = "Speichern fehlgeschlagen: \(error)" }
    }

    func currentShowData() async -> Data? {
        let e = await runner.engine
        return try? ShowFile.encode(e.makeShow(name: showName))
    }

    func openShow(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let show = try ShowFile.load(from: url)
            showName = show.name
            let r = runner
            Task { await r.mutate { e, now in e.load(show, at: now) } }
            message = "Show geladen: \(show.name)"
        } catch { message = "Show nicht lesbar: \(error)" }
    }

    func importGDTF(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let ps = try GDTFImport.profiles(fromGDTF: Data(contentsOf: url))
            push { e in e.patch.profiles.append(contentsOf: ps) }
            message = "GDTF importiert: \(ps.count) Modi"
        } catch { message = "GDTF-Import fehlgeschlagen: \(error)" }
    }

    func saveScene(_ s: LightScene) { push { $0.add(s) } }
    func deleteScene(_ id: UUID) { push { $0.stop(id); $0.scenes[id] = nil } }
    func saveSuper(_ s: SuperScene) { push { $0.add(s) } }
    func deleteSuper(_ id: UUID) { push { $0.supers[id] = nil } }
    func addGroup(name: String, fixtureIDs: [UUID]) { guard !name.isEmpty else { return }; push { $0.patch.groups.append(FixtureGroup(name: name, fixtureIDs: fixtureIDs)) } }

    // MARK: Bedienung

    func toggle(_ scene: LightScene) { let id = scene.id; push { $0.toggle(id) } }
    func stopAll() { push { $0.stopAll() } }
    func toggleTimeline(_ s: SuperScene) {
        let id = s.id, on = timelineRunning
        push { on ? $0.stopTimeline() : $0.startTimeline(id) }
    }
    func flash(_ g: FixtureGroup, _ on: Bool) {
        let ids = Set(g.fixtureIDs)
        push { on ? $0.flashing.formUnion(ids) : $0.flashing.subtract(ids) }
    }
    func flashFixture(_ id: UUID, _ on: Bool) { push { e in if on { e.flashing.insert(id) } else { e.flashing.remove(id) } } }
    func setGroup(_ g: FixtureGroup, _ v: Double) {
        groupLevels[g.id] = v
        let id = g.id
        push { $0.groupLevels[id] = v }
    }
    func tap() {
        guard !locked else { return }
        let r = runner
        Task { await r.mutate { e, now in e.clock.tap(at: now) } }
    }
    func setBPM(_ b: Double) {
        guard !locked else { return }
        let r = runner
        Task { await r.mutate { e, now in e.clock.setBPM(b, at: now) } }
    }

    // MARK: Patch

    func addFixture(profileID: String, universe: Int) {
        guard !locked, let p = profiles.first(where: { $0.id == profileID }) else { return }
        let r = runner
        let name = "\(p.name) \(fixtures.count + 1)"
        Task {
            await r.mutate { e, _ in
                guard let addr = e.patch.nextFreeAddress(universe: universe, channels: p.channelCount) else { return }
                var f = PatchedFixture(name: name, profileID: profileID, universe: universe, address: addr)
                f.x = Double(e.patch.fixtures.count % 6) * 1.5 - 3.75
                try? e.patch.add(f)
            }
        }
    }
    func removeFixture(_ id: UUID) { push { $0.patch.remove(id) } }
    func move(_ id: UUID, x: Double, z: Double) {
        push { e in
            if var f = e.patch.fixture(id) { f.x = x; f.z = z; try? e.patch.update(f) }
        }
    }
    func addProfile(name: String, channels: [ChannelFunction]) {
        guard !locked, !name.isEmpty, !channels.isEmpty else { return }
        let p = FixtureProfile(id: "user.\(UUID().uuidString.prefix(8))", manufacturer: "Eigene", name: name, channels: channels.map { FixtureChannel($0) })
        push { $0.patch.profiles.append(p) }
    }
    func importOFL(_ url: URL) {
        do {
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            let p = try OFLImport.profile(from: Data(contentsOf: url), manufacturer: "OFL")
            push { $0.patch.profiles.append(p) }
            message = "Importiert: \(p.name)"
        } catch { message = "Import fehlgeschlagen: \(error)" }
    }

    /// Farbe und Helligkeit eines Geraets aus dem letzten Frame.
    func look(of f: PatchedFixture) -> (color: Color, level: Double) {
        guard let p = profiles.first(where: { $0.id == f.profileID }), let u = frame.universes[f.universe] else { return (.gray, 0) }
        func v(_ fn: ChannelFunction) -> Double? { p.index(of: fn).map { Double(u[f.address - 1 + $0]) / 255 } }
        let dim = v(.dimmer) ?? 1
        let r = v(.red), g = v(.green), b = v(.blue)
        let hasRGB = r != nil || g != nil || b != nil
        let col = hasRGB ? Color(red: r ?? 0, green: g ?? 0, blue: b ?? 0) : .white
        let level = hasRGB ? dim * max(r ?? 0, g ?? 0, b ?? 0) : dim
        return (col, level)
    }

    func angles(of f: PatchedFixture) -> (pan: Double, tilt: Double) {
        guard let p = profiles.first(where: { $0.id == f.profileID }), let u = frame.universes[f.universe] else { return (0.5, 0.5) }
        func v(_ fn: ChannelFunction) -> Double { p.index(of: fn).map { Double(u[f.address - 1 + $0]) / 255 } ?? 0.5 }
        return (v(.pan), v(.tilt))
    }

    // MARK: Ausgabe

    private func applyOutput() {
        let r = runner
        let on = outputEnabled, h = host, p = proto
        Task { await r.setOutputs(on ? [NetworkDMXOutput(proto: p, host: h)] : []) }
    }

    // MARK: Trigger

    func startLearning(_ a: LightingAction) { learning = a; message = "Taste, Note oder Regler betaetigen ..." }
    func unbind(_ s: TriggerSource) { triggers.unbind(s); saveTriggers() }
    private func saveTriggers() { if let d = try? JSONEncoder().encode(triggers) { defaults.set(d, forKey: "lightTriggers") } }

    private func run(_ list: [(LightingAction, TriggerEvent)]) {
        guard !locked, !list.isEmpty else { return }
        let r = runner
        Task { await r.mutate { e, now in for (a, ev) in list { e.apply(a, ev, at: now) } } }
    }

    func handle(_ msg: MIDIMessage) {
        if let a = learning, let k = msg.learnKey {
            triggers.bind(.midi(k), to: a); learning = nil; saveTriggers(); message = "Belegt: \(k.displayText)"
            return
        }
        run(triggers.actions(for: msg))
    }

    func handleKey(_ chars: String, down: Bool) -> Bool {
        guard let c = chars.lowercased().first.map(String.init), c != " " else { return false }
        if let a = learning {
            guard down else { return true }
            triggers.bind(.key(c), to: a); learning = nil; saveTriggers(); message = "Belegt: Taste \(c.uppercased())"
            return true
        }
        let list = triggers.actions(forKey: c, down: down)
        run(list)
        return !list.isEmpty
    }

    func setMIDI(_ on: Bool) {
        if on {
            let m = MIDIManager(name: "GrandOSC Licht")
            do { try m.start() } catch { message = "MIDI: \(error)"; return }
            midi = m
            midiTask = Task { [weak self] in for await msg in m.incoming { self?.handle(msg) } }
            midiOn = true
        } else {
            midiTask?.cancel(); midi?.stop(); midi = nil; midiOn = false
        }
    }

    func setArtNetInput(_ on: Bool) {
        if on {
            let a = ArtNetInput()
            artIn = a
            artTask = Task { [weak self] in
                do { try await a.start() } catch { self?.message = "Art-Net-Eingang: \(error)"; self?.artNetInOn = false; return }
                for await p in a.packets { self?.handleDMX(p.universe, p.data) }
            }
            artNetInOn = true
        } else {
            artTask?.cancel(); artIn?.stop(); artIn = nil; artNetInOn = false
        }
    }

    private func handleDMX(_ u: Int, _ d: [UInt8]) {
        run(dmxMapper.process(universe: u, data: d, map: triggers))
    }

    // MARK: Audio-Beat

    func setAudioBeat(_ on: Bool) {
        if !on { audio?.inputNode.removeTap(onBus: 0); audio?.stop(); audio = nil; listening = false; return }
        let eng = AVAudioEngine()
        let input = eng.inputNode
        let fmt = input.outputFormat(forBus: 0)
        guard fmt.sampleRate > 0 else { message = "Kein Audioeingang"; return }
        let det = DetectorBox(detector)
        let r = runner
        input.installTap(onBus: 0, bufferSize: 1024, format: fmt) { buf, time in
            guard let ch = buf.floatChannelData?[0] else { return }
            let n = Int(buf.frameLength)
            var sum: Float = 0
            for i in 0..<n { sum += ch[i] * ch[i] }
            let rms = Double((sum / Float(max(n, 1))).squareRoot())
            let t = Double(time.sampleTime) / fmt.sampleRate
            if let b = det.feed(energy: rms, at: t) {
                Task { await r.mutate { e, now in e.clock.setBPM(b, at: now) } }
            }
        }
        do { try eng.start(); audio = eng; listening = true } catch { message = "Audio: \(error)" }
    }

    // MARK: Sperre

    func lock(_ code: String) {
        guard !code.isEmpty else { return }
        passcode = code; defaults.set(code, forKey: "lightPasscode"); locked = true
    }
    func unlock(_ code: String) -> Bool {
        guard code == passcode else { return false }
        locked = false; return true
    }
}

/// Reicht den Detektor an den Audio-Thread; gibt bei erkanntem Beat das Tempo zurueck.
private final class DetectorBox: @unchecked Sendable {
    private var d: BeatDetector
    private let lock = NSLock()
    init(_ d: BeatDetector) { self.d = d }
    func feed(energy: Double, at t: Double) -> Double? {
        lock.lock(); defer { lock.unlock() }
        return d.feed(energy: energy, at: t) ? d.bpm : nil
    }
}


struct ShowDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
