import SwiftUI
import GrandOSCCore

/// Szenen-Editor: Steps mit Farbe, Pegel und Zeiten, Wiedergabe-Optionen, Effekte. Bearbeitet eine Kopie, Speichern uebernimmt sie.
struct SceneEditor: View {
    let light: LightingModel
    @State var scene: LightScene
    var onClose: () -> Void

    @State private var targetGroup: UUID?
    @State private var color = Color.red
    @State private var level = 1.0
    @State private var fade = 0.5
    @State private var hold = 1.0
    @State private var fxFunction: ChannelFunction = .dimmer
    @State private var fxWave: Waveform = .sine
    @State private var fxSize = 0.5
    @State private var fxCycles = 0.25
    @State private var fxPhasing = 0.0
    @State private var fxRelative = true

    private var targets: [UUID] {
        if let g = light.groups.first(where: { $0.id == targetGroup }) { return g.fixtureIDs }
        return light.fixtures.map(\.id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Szene bearbeiten").font(.headline)
                TextField("Name", text: $scene.name).textFieldStyle(.roundedBorder)
                HStack {
                    Picker("Richtung", selection: $scene.direction) {
                        Text("Vorwaerts").tag(PlayDirection.forward); Text("Rueckwaerts").tag(PlayDirection.backward); Text("Hin und her").tag(PlayDirection.pingPong)
                    }
                    Toggle("Im Takt (Beats)", isOn: $scene.beatSynced)
                }
                HStack {
                    Toggle("Endlos", isOn: Binding(get: { scene.repeatCount == nil }, set: { scene.repeatCount = $0 ? nil : 1 }))
                    if let rc = scene.repeatCount { Stepper("Wiederholungen \(rc)", value: Binding(get: { rc }, set: { scene.repeatCount = $0 }), in: 1...99) }
                    Stepper("Prioritaet \(scene.priority)", value: $scene.priority, in: -9...9)
                    Stepper("Bank \(scene.bank + 1)", value: $scene.bank, in: 0...999)
                }
                Picker("Springe danach zu", selection: $scene.jumpTo) {
                    Text("Nichts").tag(UUID?.none)
                    ForEach(light.scenes.filter { $0.id != scene.id }) { Text($0.name).tag(Optional($0.id)) }
                }

                Text("STEPS (\(scene.steps.count))").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.textMuted)
                ForEach(Array(scene.steps.enumerated()), id: \.offset) { i, st in
                    HStack {
                        Text("Step \(i + 1)").frame(width: 56, alignment: .leading)
                        Text("Fade \(st.fadeIn, specifier: "%.2f") Halten \(st.hold, specifier: "%.2f")").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
                        Text("\(st.look.count) Geraete").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
                        Spacer()
                        Button { scene.steps.remove(at: i) } label: { Image(systemName: "trash") }
                    }.padding(6).background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
                }
                HStack {
                    Picker("Ziel", selection: $targetGroup) {
                        Text("Alle Geraete").tag(UUID?.none)
                        ForEach(light.groups) { Text($0.name).tag(Optional($0.id)) }
                    }
                    ColorPicker("Farbe", selection: $color).labelsHidden()
                    Slider(value: $level, in: 0...1).frame(width: 90)
                }
                HStack {
                    Stepper("Fade \(fade, specifier: "%.2f")", value: $fade, in: 0...60, step: 0.25)
                    Stepper("Halten \(hold, specifier: "%.2f")", value: $hold, in: 0...60, step: 0.25)
                    Button("Step hinzufuegen") { scene.steps.append(makeStep()) }
                }

                Text("EFFEKTE (\(scene.effects.count))").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.textMuted)
                ForEach(scene.effects) { e in
                    HStack {
                        Text("\(e.function.rawValue), \(e.waveform.rawValue), \(e.cyclesPerBeat, specifier: "%.3f")/Beat, Groesse \(e.size, specifier: "%.2f")").font(.system(size: 11))
                        Spacer()
                        Button { scene.effects.removeAll { $0.id == e.id } } label: { Image(systemName: "trash") }
                    }.padding(6).background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
                }
                HStack {
                    Picker("Funktion", selection: $fxFunction) { ForEach(ChannelFunction.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    Picker("Welle", selection: $fxWave) { ForEach(Waveform.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    Toggle("Relativ", isOn: $fxRelative)
                }
                HStack {
                    Stepper("Zyklen/Beat \(fxCycles, specifier: "%.3f")", value: $fxCycles, in: 0.0625...8, step: 0.0625)
                    Stepper("Groesse \(fxSize, specifier: "%.2f")", value: $fxSize, in: 0...1, step: 0.1)
                    Stepper("Phasing \(fxPhasing, specifier: "%.2f")", value: $fxPhasing, in: 0...1, step: 0.125)
                }
                HStack {
                    Button("Effekt hinzufuegen") {
                        scene.effects.append(Effect(function: fxFunction, fixtureIDs: targets, waveform: fxWave, size: fxSize, cyclesPerBeat: fxCycles, phasing: fxPhasing, mode: fxRelative ? .relative : .absolute))
                    }
                    Button("Farbzyklus") { scene.effects += Effect.colorCycle(fixtureIDs: targets, cyclesPerBeat: fxCycles, phasing: fxPhasing) }
                }

                HStack {
                    Button("Speichern") { light.saveScene(scene); onClose() }.buttonStyle(.borderedProminent).tint(Theme.accent).disabled(scene.name.isEmpty)
                    Button("Abbrechen") { onClose() }
                    Spacer()
                    Button("Loeschen", role: .destructive) { light.deleteScene(scene.id); onClose() }
                }
            }.padding(18)
        }
        .frame(minWidth: 520, minHeight: 560).background(Theme.background).foregroundStyle(Theme.text)
    }

    private func makeStep() -> SceneStep {
        let c = resolved(color)
        var look: Look = [:]
        for id in targets {
            guard let f = light.fixtures.first(where: { $0.id == id }), let p = light.profiles.first(where: { $0.id == f.profileID }) else { continue }
            var v: [ChannelFunction: Double] = [:]
            if p.hasDimmer { v[.dimmer] = level }
            let k = p.hasDimmer ? 1.0 : level
            if p.index(of: .red) != nil { v[.red] = c.r * k }
            if p.index(of: .green) != nil { v[.green] = c.g * k }
            if p.index(of: .blue) != nil { v[.blue] = c.b * k }
            if p.index(of: .white) != nil { v[.white] = min(c.r, c.g, c.b) * k }
            if p.index(of: .red) == nil && !p.hasDimmer { continue }
            look[id] = v
        }
        return SceneStep(look: look, fadeIn: fade, hold: hold)
    }

    private func resolved(_ c: Color) -> (r: Double, g: Double, b: Double) {
        #if os(macOS)
        let n = NSColor(c).usingColorSpace(.sRGB) ?? .white
        return (Double(n.redComponent), Double(n.greenComponent), Double(n.blueComponent))
        #else
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
        #endif
    }
}

/// Super-Scene-Editor: Clips auf der Beat-Zeitleiste, Dimmer-Automation, Laenge, Schleife.
struct SuperEditor: View {
    let light: LightingModel
    @State var sup: SuperScene
    var onClose: () -> Void
    @State private var clipScene: UUID?
    @State private var clipStart = 0.0
    @State private var clipLength = 8.0
    @State private var autoBeat = 0.0
    @State private var autoLevel = 1.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Super Scene bearbeiten").font(.headline)
                TextField("Name", text: $sup.name).textFieldStyle(.roundedBorder)
                HStack {
                    Stepper("Laenge \(Int(sup.lengthBeats)) Beats", value: $sup.lengthBeats, in: 1...1024, step: 4)
                    Toggle("Schleife", isOn: $sup.loop)
                }
                Canvas { ctx, size in
                    let len = max(sup.lengthBeats, 1)
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.surface))
                    for (i, c) in sup.clips.enumerated() {
                        let r = CGRect(x: c.startBeat / len * size.width, y: 6 + CGFloat(i % 4) * 24, width: max(4, c.lengthBeats / len * size.width), height: 20)
                        ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(Theme.accent.opacity(0.6)))
                    }
                    var path = Path()
                    let pts = sup.dimmer.sorted { $0.beat < $1.beat }
                    for (i, p) in pts.enumerated() {
                        let pt = CGPoint(x: p.beat / len * size.width, y: size.height - 4 - p.level * 30)
                        i == 0 ? path.move(to: pt) : path.addLine(to: pt)
                    }
                    ctx.stroke(path, with: .color(Theme.edit), lineWidth: 2)
                }.frame(height: 110).clipShape(RoundedRectangle(cornerRadius: 6))
                ForEach(sup.clips) { c in
                    HStack {
                        Text(light.scenes.first { $0.id == c.sceneID }?.name ?? "?")
                        Text("ab Beat \(Int(c.startBeat)), \(Int(c.lengthBeats)) Beats").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
                        Spacer()
                        Button { sup.clips.removeAll { $0.id == c.id } } label: { Image(systemName: "trash") }
                    }.padding(6).background(Theme.surface, in: RoundedRectangle(cornerRadius: 6))
                }
                HStack {
                    Picker("Szene", selection: $clipScene) { Text("Waehlen").tag(UUID?.none); ForEach(light.scenes) { Text($0.name).tag(Optional($0.id)) } }
                    Stepper("Start \(Int(clipStart))", value: $clipStart, in: 0...1024, step: 1)
                    Stepper("Laenge \(Int(clipLength))", value: $clipLength, in: 1...1024, step: 1)
                    Button("Clip") { if let id = clipScene { sup.clips.append(TimelineClip(sceneID: id, startBeat: clipStart, lengthBeats: clipLength)) } }.disabled(clipScene == nil)
                }
                HStack {
                    Stepper("Automation bei Beat \(Int(autoBeat))", value: $autoBeat, in: 0...1024, step: 1)
                    Slider(value: $autoLevel, in: 0...1).frame(width: 100)
                    Button("Punkt") { sup.dimmer.append(AutomationPoint(beat: autoBeat, level: autoLevel)) }
                    Button("Automation leeren") { sup.dimmer = [] }
                }
                HStack {
                    Button("Speichern") { light.saveSuper(sup); onClose() }.buttonStyle(.borderedProminent).tint(Theme.accent)
                    Button("Abbrechen") { onClose() }
                    Spacer()
                    Button("Loeschen", role: .destructive) { light.deleteSuper(sup.id); onClose() }
                }
            }.padding(18)
        }
        .frame(minWidth: 520, minHeight: 520).background(Theme.background).foregroundStyle(Theme.text)
    }
}
