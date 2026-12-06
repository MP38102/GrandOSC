import SwiftUI
import UniformTypeIdentifiers
import GrandOSCCore

private enum LightTab: String, CaseIterable, Identifiable {
    case scenes = "Szenen", stage2D = "2D", stage3D = "3D", patch = "Patch", triggers = "Belegung"
    var id: String { rawValue }
}

/// Eigene Lichtsteuerung nach Daslight-Vorbild: Szenen, Mixer, 2D- und 3D-Ansicht, Patch, Belegung, DMX-Beobachter.
struct LightingView: View {
    @State private var light = LightingModel()
    @State private var tab: LightTab = .scenes
    @State private var showOutput = false
    @State private var exporting = false
    @State private var opening = false
    @State private var exportDoc = ShowDocument(data: Data())
    @State private var editing: LightScene?
    @State private var editingSuper: SuperScene?
    @State private var lockCode = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 10) {
            header
            Picker("", selection: $tab) { ForEach(LightTab.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).padding(.horizontal, 14)
            Group {
                switch tab {
                case .scenes: ScrollView { scenesTab.padding(.horizontal, 14) }
                case .stage2D: Stage2DView(light: light).padding(.horizontal, 14)
                case .stage3D: Stage3DView(light: light)
                case .patch: ScrollView { PatchTab(light: light).padding(.horizontal, 14) }
                case .triggers: ScrollView { TriggerTab(light: light).padding(.horizontal, 14) }
                }
            }
            if !light.message.isEmpty {
                Text(light.message).font(.system(size: 11)).foregroundStyle(Theme.textMuted).padding(.horizontal, 14)
            }
        }
        .padding(.vertical, 12)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .up]) { press in
            light.handleKey(press.characters, down: press.phase == .down) ? .handled : .ignored
        }
        .onAppear { focused = true }
        .fileExporter(isPresented: $exporting, document: exportDoc, contentType: .json, defaultFilename: light.showName) { _ in }
        .fileImporter(isPresented: $opening, allowedContentTypes: [.json]) { r in if case .success(let u) = r { light.openShow(u) } }
        .sheet(isPresented: $showOutput) { outputSheet }
        .sheet(item: $editing) { s in SceneEditor(light: light, scene: s) { editing = nil } }
        .sheet(item: $editingSuper) { s in SuperEditor(light: light, sup: s) { editingSuper = nil } }
        .overlay { if light.locked { lockOverlay } }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Licht").font(.system(size: 18, weight: .semibold))
            Text(light.outputEnabled ? "Ausgabe: \(light.proto.rawValue) an \(light.host)" : "Ausgabe aus")
                .font(.system(size: 11)).foregroundStyle(light.outputEnabled ? Theme.ok : Theme.textMuted)
            Spacer()
            Menu("Show") {
                Button("Speichern unter ...") { Task { exportDoc = ShowDocument(data: await light.currentShowData() ?? Data()); exporting = true } }
                Button("Oeffnen ...") { opening = true }
            }
            Button("Ausgabe") { showOutput = true }
            Button("Alle aus") { light.stopAll() }
            Button { light.lock(lockCode.isEmpty ? "1234" : lockCode) } label: { Image(systemName: "lock") }
            Button {
                light.blackout.toggle()
            } label: {
                Text("BLACKOUT").font(.system(size: 12, weight: .bold)).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(light.blackout ? Theme.error : Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain)
        }.padding(.horizontal, 14)
    }

    private var lockOverlay: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill").font(.largeTitle)
            Text("Gesperrt").font(.headline)
            SecureField("Code", text: $lockCode).textFieldStyle(.roundedBorder).frame(width: 160)
            Button("Entsperren") { if light.unlock(lockCode) { lockCode = "" } }
            Text("Standardcode ist 1234, wenn beim Sperren kein Code im Feld stand.").font(.system(size: 10)).foregroundStyle(Theme.textMuted)
        }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.85))
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.textMuted)
            content()
        }
    }

    private var scenesTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            section("Szenen") { sceneGrid }
            section("Live-Mixer") { mixer }
            section("Super Scenes") { timeline }
            section("DMX-Beobachter, Universum 1") { monitor }
        }
    }

    private var sceneGrid: some View {
        VStack(alignment: .leading, spacing: 6) { sceneGridInner }
    }

    @ViewBuilder private var sceneGridInner: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
            ForEach(light.scenes) { s in
                let on = light.running.contains(s.id)
                Button { light.toggle(s) } label: {
                    VStack(spacing: 4) {
                        Text(s.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Text(on ? "LAEUFT" : (s.steps.count > 1 ? "\(s.steps.count) Steps" : "Szene")).font(.system(size: 9)).foregroundStyle(on ? Theme.accent : Theme.textMuted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(on ? Theme.accent.opacity(0.22) : Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? Theme.accent : Theme.line, lineWidth: 1))
                }.buttonStyle(.plain)
                .contextMenu { Button("Bearbeiten") { editing = s } }
            }
            Button { editing = LightScene(name: "Neue Szene", steps: []) } label: {
                Label("Neue Szene", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 54)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4])))
            }.buttonStyle(.plain)
        }
        Text("Rechtsklick oder langer Druck auf eine Szene: Bearbeiten.").font(.system(size: 10)).foregroundStyle(Theme.textMuted)
    }

    private var mixer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Master").frame(width: 70, alignment: .leading)
                Slider(value: $light.master, in: 0...1)
                Text("\(Int(light.master * 100))%").monospacedDigit().frame(width: 44, alignment: .trailing)
            }
            ForEach(light.groups) { g in
                HStack {
                    Text(g.name).frame(width: 70, alignment: .leading)
                    Slider(value: Binding(get: { light.groupLevels[g.id] ?? 1 }, set: { light.setGroup(g, $0) }), in: 0...1)
                    Text("FLASH").font(.system(size: 10, weight: .bold)).padding(6)
                        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 5))
                        .gesture(DragGesture(minimumDistance: 0).onChanged { _ in light.flash(g, true) }.onEnded { _ in light.flash(g, false) })
                }
            }
            HStack(spacing: 10) {
                Text("Tempo").frame(width: 70, alignment: .leading)
                Text(String(format: "%.1f BPM", light.bpm)).monospacedDigit().frame(width: 90, alignment: .leading)
                Button("TAP") { light.tap() }.buttonStyle(.borderedProminent).tint(Theme.accent)
                Button("-") { light.setBPM(light.bpm - 1) }
                Button("+") { light.setBPM(light.bpm + 1) }
                Toggle("Mikrofon-Beat", isOn: Binding(get: { light.listening }, set: { light.setAudioBeat($0) })).toggleStyle(.switch)
            }
        }
        .padding(12).background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 8) { timelineInner }
    }

    @ViewBuilder private var timelineInner: some View {
        ForEach(light.supers) { s in
            HStack {
                Text(s.name)
                Text("\(Int(s.lengthBeats)) Beats, \(s.clips.count) Clips").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
                Spacer()
                Button("Bearbeiten") { editingSuper = s }
                Button(light.timelineRunning ? "Stopp" : "Start") { light.toggleTimeline(s) }
            }.padding(12).background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
        }
        Button("Neue Super Scene") { editingSuper = SuperScene(name: "Neue Super Scene", clips: [], lengthBeats: 32) }
    }

    private var monitor: some View {
        let data = light.frame.universes[0] ?? [UInt8](repeating: 0, count: 512)
        return Canvas { ctx, size in
            let cols = 64, cell = size.width / CGFloat(cols)
            for i in 0..<512 {
                let r = CGRect(x: CGFloat(i % cols) * cell, y: CGFloat(i / cols) * cell, width: cell - 1, height: cell - 1)
                let v = Double(data[i]) / 255
                ctx.fill(Path(r), with: .color(v == 0 ? Theme.surfaceRaised : Theme.accent.opacity(0.25 + 0.75 * v)))
            }
        }
        .aspectRatio(8, contentMode: .fit)
        .frame(maxWidth: .infinity)
    }

    private var outputSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("DMX-Ausgabe").font(.headline)
            Text("Art-Net und sACN laufen ohne Test an einem Node. Die Ausgabe der App ist unabhaengig vom Chimp. Ob der Chimp Art-Net oder sACN empfaengt, ist offen (docs/DASLIGHT.md).")
                .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
            Picker("Protokoll", selection: $light.proto) { ForEach(DMXProtocol.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
            TextField("Ziel-IP (Node oder Pult)", text: $light.host).textFieldStyle(.roundedBorder)
            Toggle("Ausgabe aktiv", isOn: $light.outputEnabled)
            Button("Fertig") { showOutput = false }
        }.padding(20).frame(minWidth: 360).background(Theme.background).foregroundStyle(Theme.text)
    }
}

// MARK: Patch und Profile

private struct PatchTab: View {
    let light: LightingModel
    @State private var profileID = "generic.rgbd"
    @State private var universe = 0
    @State private var newName = ""
    @State private var newChannels: [ChannelFunction] = []
    @State private var importing = false
    @State private var importingGDTF = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("GERAETE").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.textMuted)
            ForEach(light.fixtures) { f in
                HStack {
                    Text(f.name).frame(minWidth: 140, alignment: .leading)
                    Text("U\(f.universe + 1) / \(f.address)").monospacedDigit().foregroundStyle(Theme.textMuted)
                    Spacer()
                    Button(role: .destructive) { light.removeFixture(f.id) } label: { Image(systemName: "trash") }
                }
                .padding(8).background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
            }
            HStack {
                Picker("Profil", selection: $profileID) { ForEach(light.profiles) { Text($0.name).tag($0.id) } }
                Stepper("Universum \(universe + 1)", value: $universe, in: 0...(Patch.maxUniverses - 1))
                Button("Hinzufuegen") { light.addFixture(profileID: profileID, universe: universe) }
            }
            Text("PROFIL-EDITOR").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.textMuted).padding(.top, 8)
            TextField("Name des Profils", text: $newName).textFieldStyle(.roundedBorder)
            HStack {
                Menu("Kanal anhaengen") {
                    ForEach(ChannelFunction.allCases, id: \.self) { fn in Button(fn.rawValue) { newChannels.append(fn) } }
                }
                Button("Letzten entfernen") { _ = newChannels.popLast() }.disabled(newChannels.isEmpty)
                Button("Profil speichern") { light.addProfile(name: newName, channels: newChannels); newName = ""; newChannels = [] }
                    .disabled(newName.isEmpty || newChannels.isEmpty)
            }
            Text(newChannels.isEmpty ? "Noch keine Kanaele" : newChannels.enumerated().map { "\($0.offset + 1): \($0.element.rawValue)" }.joined(separator: ", "))
                .font(.system(size: 11)).foregroundStyle(Theme.textMuted)
            HStack {
                Button("Open-Fixture-Library-Datei importieren (JSON)") { importing = true }
                Button("GDTF-Datei importieren") { importingGDTF = true }
            }
            Text("Die eingebaute Bibliothek ist klein, siehe docs/DASLIGHT.md. GDTF und OFL nur mit selbst gebauten Beispielen getestet.").font(.system(size: 10)).foregroundStyle(Theme.textMuted)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in if case .success(let u) = r { light.importOFL(u) } }
        .fileImporter(isPresented: $importingGDTF, allowedContentTypes: [.data]) { r in if case .success(let u) = r { light.importGDTF(u) } }
    }
}

// MARK: Belegung (Mapping-Modus)

private struct TriggerTab: View {
    let light: LightingModel

    private var actions: [(String, LightingAction)] {
        var a: [(String, LightingAction)] = [("Master", .master), ("Blackout", .blackoutToggle), ("Alle aus", .stopAll), ("Tap", .tap)]
        for s in light.scenes { a.append(("Szene \(s.name)", .toggleScene(s.id))) }
        for s in light.scenes { a.append(("Pegel \(s.name)", .sceneLevel(s.id))) }
        for g in light.groups { a.append(("Gruppe \(g.name) Pegel", .groupLevel(g.id))); a.append(("Gruppe \(g.name) Flash", .flashGroup(g.id))) }
        for s in light.supers { a.append(("Super Scene \(s.name)", .toggleTimeline(s.id))) }
        return a
    }

    private func name(_ a: LightingAction) -> String { actions.first { $0.1 == a }?.0 ?? a.title }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                Toggle("MIDI-Eingang", isOn: Binding(get: { light.midiOn }, set: { light.setMIDI($0) }))
                Toggle("Art-Net-Eingang (6454)", isOn: Binding(get: { light.artNetInOn }, set: { light.setArtNetInput($0) }))
            }.toggleStyle(.switch)
            Text("Funktion waehlen, dann Taste, MIDI-Note oder Regler betaetigen (Lernen). DMX-Eingang ist ueber die Liste unten setzbar.")
                .font(.system(size: 11)).foregroundStyle(Theme.textMuted)
            ForEach(Array(actions.enumerated()), id: \.offset) { _, item in
                HStack {
                    Text(item.0)
                    Spacer()
                    let bound = light.triggers.bindings.filter { $0.action == item.1 }
                    ForEach(bound, id: \.source) { b in
                        Button { light.unbind(b.source) } label: { Text(b.source.displayText + "  x").font(.system(size: 11)) }.buttonStyle(.bordered)
                    }
                    Button(light.learning == item.1 ? "Warte ..." : "Lernen") { light.startLearning(item.1) }
                        .tint(light.learning == item.1 ? Theme.accent : nil)
                }
                .padding(8).background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }
}
