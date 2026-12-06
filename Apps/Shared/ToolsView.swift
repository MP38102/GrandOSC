import SwiftUI
import GrandOSCCore

/// Programmer-Hilfen nach Art von Daslight: Tap-Tempo, Farbwahl, Pan/Tilt-Feld, Merkmal-Tasten.
/// Ohne eigene DMX-Ausgabe. Gesendet wird nur, wo der Adapter einen dokumentierten Pfad hat (derzeit Chimp).
struct ToolsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var taps: [Date] = []
    @State private var color = Color(red: 0.2, green: 0.5, blue: 1)
    @State private var pad = CGPoint(x: 0.5, y: 0.5)
    @State private var lastPad = CGPoint(x: 0.5, y: 0.5)

    private var bpm: Double? {
        guard taps.count >= 2 else { return nil }
        let gaps = zip(taps.dropFirst(), taps).map { $0.timeIntervalSince($1) }
        let avg = gaps.reduce(0, +) / Double(gaps.count)
        return avg > 0 ? 60 / avg : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    NavigationLink("Licht: eigene DMX-Engine (Szenen, Chaser, Effekte)") { LightingView() }
                    if !model.toolsSupported {
                        Text("Dieses Pult hat keinen geprueften Befehl fuer diese Werkzeuge. Sie bleiben sichtbar, senden aber nichts.")
                            .font(.system(size: 12)).foregroundStyle(Theme.textMuted)
                    }
                    tapTempo
                    panTilt
                    features
                    colorPicker
                }
                .padding(16)
            }
            .navigationTitle("Werkzeuge")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .background(Theme.background)
        }
    }

    private var tapTempo: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Tap-Tempo")
            HStack(spacing: 14) {
                Button {
                    let now = Date()
                    taps = (taps.filter { now.timeIntervalSince($0) < 3 } + [now]).suffix(8).map { $0 }
                    Haptics.tap()
                } label: {
                    Text("TAP").font(.system(size: 15, weight: .bold)).tracking(1.5)
                        .frame(width: 96, height: 64)
                        .background(LinearGradient(colors: [Theme.keyTop, Theme.keyBottom], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 4))
                }.buttonStyle(.plain)
                Text(bpm.map { String(format: "%.0f BPM", $0) } ?? "Mindestens zweimal tippen")
                    .font(.system(size: 22, weight: .semibold)).monospacedDigit()
                    .contentTransition(.numericText()).animation(.easeOut(duration: 0.2), value: bpm)
                Spacer()
                Text("Nur Anzeige: kein dokumentierter Tempo-Befehl.").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
            }
        }
    }

    private var panTilt: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Pan und Tilt")
            GeometryReader { g in
                ZStack {
                    RoundedRectangle(cornerRadius: 4).fill(Theme.groove)
                    RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line)
                    Path { p in
                        p.move(to: CGPoint(x: g.size.width / 2, y: 0)); p.addLine(to: CGPoint(x: g.size.width / 2, y: g.size.height))
                        p.move(to: CGPoint(x: 0, y: g.size.height / 2)); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height / 2))
                    }.stroke(Theme.line, lineWidth: 1)
                    Circle().fill(Theme.executor[0]).frame(width: 22, height: 22)
                        .shadow(color: Theme.executor[0].opacity(0.7), radius: 8)
                        .position(x: pad.x * g.size.width, y: pad.y * g.size.height)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let np = CGPoint(x: min(max(v.location.x / g.size.width, 0), 1), y: min(max(v.location.y / g.size.height, 0), 1))
                        let dx = Int(((np.x - lastPad.x) * 40).rounded()), dy = Int(((np.y - lastPad.y) * -40).rounded())
                        if dx != 0 { model.toolTurn(encoder: 1, delta: dx); lastPad.x = np.x }
                        if dy != 0 { model.toolTurn(encoder: 2, delta: dy); lastPad.y = np.y }
                        withAnimation(.interactiveSpring(duration: 0.15)) { pad = np }
                    })
            }
            .frame(height: 220)
            .opacity(model.toolsSupported ? 1 : 0.6)
            Text("Zieht relative Drehungen an Encoder 1 und 2, nicht absolute Werte.").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
        }
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Merkmale und Gobo")
            let names = ["intensity", "position", "color", "gobo", "beam", "shaper"]
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(names, id: \.self) { n in
                    Button { model.toolKey("programmer/feature/select/\(n)") } label: {
                        Text(n.capitalized).font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                            .background(LinearGradient(colors: [Theme.keyTop, Theme.keyBottom], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 4))
                    }.buttonStyle(.plain).disabled(!model.toolsSupported).opacity(model.toolsSupported ? 1 : 0.4)
                }
            }
        }
    }

    private var colorPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Farbe")
            ColorPicker("Farbwahl", selection: $color, supportsOpacity: false)
            Text("Nur Vorschau: kein geprueftes Farbkommando, die Farbe wird nicht gesendet.").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
        }
    }

    private func header(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(1).foregroundStyle(Theme.textMuted)
    }
}
