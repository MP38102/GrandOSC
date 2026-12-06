import SwiftUI
import GrandOSCCore

/// Eigene Lichtsteuerung nach Daslight-Vorbild: Szenen starten, Master, Blackout, Tap, DMX-Beobachter.
struct LightingView: View {
    @State private var light = LightingModel()
    @State private var showOutput = false

    var body: some View {
        VStack(spacing: 12) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    section("Szenen") { sceneGrid }
                    section("Live-Mixer") { mixer }
                    if !light.supers.isEmpty { section("Super Scenes") { timeline } }
                    section("DMX-Beobachter, Universum 1") { monitor }
                }.padding(.horizontal, 14)
            }
        }
        .padding(.vertical, 12)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .sheet(isPresented: $showOutput) { outputSheet }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Licht").font(.system(size: 18, weight: .semibold))
            Text(light.outputEnabled ? "Ausgabe: \(light.proto.rawValue) an \(light.host)" : "Ausgabe aus")
                .font(.system(size: 11)).foregroundStyle(light.outputEnabled ? Theme.ok : Theme.textMuted)
            Spacer()
            Button("Ausgabe") { showOutput = true }
            Button("Alle aus") { light.stopAll() }
            Button {
                light.blackout.toggle()
            } label: {
                Text("BLACKOUT").font(.system(size: 12, weight: .bold)).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(light.blackout ? Theme.error : Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain)
        }.padding(.horizontal, 14)
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.textMuted)
            content()
        }
    }

    private var sceneGrid: some View {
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
            }
        }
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
            }
        }
        .padding(12).background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
    }

    private var timeline: some View {
        ForEach(light.supers) { s in
            HStack {
                Text(s.name)
                Text("\(Int(s.lengthBeats)) Beats, \(s.clips.count) Clips").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
                Spacer()
                Button(light.timelineRunning ? "Stopp" : "Start") { light.toggleTimeline(s) }
            }.padding(12).background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var monitor: some View {
        let data = light.frame.universes[0] ?? [UInt8](repeating: 0, count: 512)
        return Canvas { ctx, size in
            let cols = 64, cell = size.width / CGFloat(cols), rows = 8
            for i in 0..<512 {
                let r = CGRect(x: CGFloat(i % cols) * cell, y: CGFloat(i / cols) * cell, width: cell - 1, height: cell - 1)
                let v = Double(data[i]) / 255
                ctx.fill(Path(r), with: .color(v == 0 ? Theme.surfaceRaised : Theme.accent.opacity(0.25 + 0.75 * v)))
            }
            _ = rows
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
