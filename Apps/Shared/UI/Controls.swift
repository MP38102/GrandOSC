import SwiftUI
import GrandOSCCore
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Masse des Designsystems (DESIGN.md).
enum Metric {
    static let gap: CGFloat = 8
    static let radius: CGFloat = 7
    static let touch: CGFloat = 48
}

private struct CompactKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Wenig Hoehe (iPhone quer): Tasten und Reihen werden niedriger, Beschriftungen kuerzer.
    var padCompact: Bool {
        get { self[CompactKey.self] }
        set { self[CompactKey.self] = newValue }
    }
}

extension Font {
    /// Skaliert mit der Textgroesse des Systems.
    static func pad(_ style: TextStyle = .subheadline) -> Font { .system(style, design: .default, weight: .semibold).width(.condensed) }
    /// Zahlenwerte: gleich breite Ziffern, damit nichts springt.
    static func value(_ style: TextStyle = .subheadline) -> Font { .system(style, design: .monospaced, weight: .medium) }
}

/// Die eine Taste der App: meldet Druecken und Loslassen getrennt.
struct PadKey: View {
    @Environment(ThemeStore.self) private var theme
    let title: String
    /// SF Symbol statt Text; `title` bleibt der Name fuer VoiceOver.
    var symbol: String?
    var tint: Color?
    var lit = false
    /// Hauptaktion (Please, Go): gefuellt.
    var strong = false
    /// Symbol und Name untereinander (Eingabetasten). Bei wenig Hoehe nur das Symbol.
    var labeled = false
    /// Feste Schriftgroesse (Pultansicht mit sehr kleinen Tasten), sonst Textstil.
    var fontSize: CGFloat?
    @Environment(\.padCompact) private var compact
    var onDown: () -> Void = {}
    var onUp: () -> Void = {}
    @State private var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var lip: CGFloat { compact ? 2 : 3 }

    var body: some View {
        let color = tint ?? theme.palette.accent
        let filled = pressed || lit || strong
        Group {
            if let symbol, labeled {
                // Symbol und Name immer zusammen: bei wenig Hoehe (iPhone quer) nebeneinander, sonst untereinander.
                let content = Group {
                    Image(systemName: symbol).font(.system(size: compact ? 12 : 17, weight: .semibold))
                        .frame(height: compact ? 14 : 22)
                    if title.count > 1 {
                        Text(verbatim: title).font(.pad(.caption))
                            .lineLimit(1).minimumScaleFactor(0.4).allowsTightening(true)
                    }
                }
                if compact { HStack(spacing: 3) { content } } else { VStack(spacing: 2) { content } }
            } else if let symbol { Image(systemName: symbol) } else { Text(verbatim: title).multilineTextAlignment(.center) }
        }
            .font(fontSize.map { .system(size: $0, weight: .semibold, design: .rounded) } ?? .pad())
            .lineLimit(fontSize == nil ? 1 : 2).minimumScaleFactor(fontSize == nil ? 0.55 : 0.5)
            .padding(.horizontal, fontSize == nil ? 4 : 1)
            .foregroundStyle(filled ? Color.black.opacity(0.85) : tint == Theme.error ? Theme.error : theme.palette.legend)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, pressed ? 0 : lip)
            .background(alignment: .bottom) {
                // Gummitaste: Kappe mit dunkler Unterkante. Gedrueckt senkt sich die Kappe auf die Kante.
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: Metric.radius).fill(filled ? color.opacity(0.5) : Color.black.opacity(0.7))
                    RoundedRectangle(cornerRadius: Metric.radius)
                        .fill(filled ? color.opacity(pressed ? 0.8 : 1) : theme.palette.key)
                        .overlay(alignment: .top) {
                            Capsule().fill(Color.white.opacity(filled ? 0.28 : 0.07)).frame(height: 1).padding(.horizontal, Metric.radius * 0.6).padding(.top, 0.5)
                        }
                        .padding(.bottom, pressed ? 0 : lip)
                }
            }
            .overlay(alignment: .top) {
                // LED ueber der Taste wie am Pult: leuchtet bei aktiver Taste.
                Capsule().fill(lit ? color : Color.black.opacity(0.6)).frame(width: 14, height: 3).padding(.top, 3)
                    .shadow(color: lit ? color.opacity(0.9) : .clear, radius: 3)
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.1), value: pressed)
            .overlay {
                TouchSurface(onBegin: { _, _ in pressed = true; onDown() }, onMove: { _, _ in },
                             onEnd: { pressed = false; onUp() })
            }
            #if os(iOS)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.8), trigger: pressed) { _, now in now }
            #endif
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onDown(); onUp() }
    }
}

/// Klebestreifen wie am echten Pult: Name in eigener Farbe, lange druecken benennt um.
struct TapeLabel: View {
    @Environment(AppModel.self) private var model
    let id: String
    let fallback: String
    let tint: Color
    @State private var editing = false
    @State private var draft = ""

    var body: some View {
        Text(verbatim: model.displayName(id) ?? fallback)
            .font(.pad(.caption)).lineLimit(1).minimumScaleFactor(0.4).allowsTightening(true)
            .foregroundStyle(Color.black.opacity(0.85))
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(tint, in: RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
            .onLongPressGesture { rename() }
            .contextMenu { Button("Umbenennen") { rename() } }
            .alert("Name", isPresented: $editing) {
                TextField("Name", text: $draft)
                Button("Sichern") { model.rename(id, to: draft) }
                Button("Abbrechen", role: .cancel) {}
            }
    }

    private func rename() { draft = model.displayName(id) ?? ""; editing = true }
}

/// Senkrechter Fader. Beruehren allein sendet nie einen Sprung:
/// unbekannter Stand wird erst durch Halten uebernommen, bekannter Stand per Pickup oder relativ.
struct LevelFader: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    let id: String
    let tint: Color
    @State private var touch: FaderTouch?
    @State private var finger = 0.0
    @State private var hold: Task<Void, Never>?
    @State private var confirm: Double?

    private var level: Double? { model.levels[id] }
    private var isMaster: Bool { id.hasPrefix("m:") }

    var body: some View {
        let value = level ?? 0
        let known = level != nil
        VStack(spacing: 4) {
            Text(verbatim: known ? "\(Int((value * 100).rounded()))" : "·")
                .font(.value(.footnote)).lineLimit(1).minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity).frame(height: 18).padding(.horizontal, 1).clipped()
                .foregroundStyle(known && value > 0 ? tint : theme.palette.legend.opacity(known ? 0.6 : 0.8))
            GeometryReader { g in
                let cap: CGFloat = min(40, g.size.height * 0.22)
                let travel = max(g.size.height - cap, 1)
                let width = min(g.size.width, 60)
                ZStack(alignment: .bottom) {
                    // Wie am Pult: schmaler Schlitz mit Skala, breite Kappe mit heller Mittellinie.
                    Canvas { ctx, size in
                        for i in 0...10 {
                            let y = size.height - (cap / 2 + travel * CGFloat(i) / 10)
                            let len: CGFloat = i % 5 == 0 ? 10 : 6
                            var path = Path()
                            path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: len, y: y))
                            path.move(to: CGPoint(x: size.width - len, y: y)); path.addLine(to: CGPoint(x: size.width, y: y))
                            ctx.stroke(path, with: .color(theme.palette.legend.opacity(i % 5 == 0 ? 0.45 : 0.25)), lineWidth: 1)
                        }
                    }
                    RoundedRectangle(cornerRadius: 3).fill(theme.palette.groove)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(theme.palette.legend.opacity(0.12)))
                        .frame(width: 7, height: travel).padding(.bottom, cap / 2)
                    if known {
                        Capsule().fill(tint.opacity(value > 0 ? 0.9 : 0)).frame(width: 3, height: max(travel * value, 0))
                            .padding(.bottom, cap / 2)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(LinearGradient(colors: [theme.palette.key.opacity(1), Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(tint.opacity(value > 0 ? 0.9 : 0.35), lineWidth: 1))
                            .overlay {
                                // Gerillte Kappe: Rillen oben und unten, Zeigerlinie in der Mitte.
                                VStack(spacing: 0) {
                                    ForEach(0..<2, id: \.self) { _ in Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1); Spacer(minLength: 0) }
                                    Rectangle().fill(Color.white.opacity(value > 0 ? 0.95 : 0.55)).frame(height: 2)
                                    ForEach(0..<2, id: \.self) { _ in Spacer(minLength: 0); Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1) }
                                }
                                .padding(.horizontal, 4).padding(.vertical, 4)
                            }
                            .frame(height: cap)
                            .offset(y: -travel * value)
                    } else {
                        // Stand unbekannt: normale Bahn, Kappe unten mit gestricheltem Rand. Nicht ausgegraut, nur ehrlich.
                        RoundedRectangle(cornerRadius: 8).fill(theme.palette.key)
                            .overlay(RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(tint.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
                            .overlay(Capsule().fill(tint.opacity(0.7)).frame(height: 3).padding(.horizontal, 8))
                            .frame(height: cap)
                        Text("Halten").font(.pad(.caption2)).lineLimit(1).minimumScaleFactor(0.4).allowsTightening(true)
                            .foregroundStyle(theme.palette.legend.opacity(0.85))
                            .padding(.horizontal, 3).padding(.vertical, 1)
                            .background(theme.palette.panel.opacity(0.9), in: Capsule())
                            .frame(maxHeight: .infinity)
                    }
                    // Pickup noch nicht erreicht: zeigen, wo der Finger steht.
                    if let touch, known, !touch.grabbed, model.faderMode == .pickup {
                        Capsule().fill(theme.palette.legend).frame(height: 2).offset(y: -(cap / 2 + travel * finger))
                    }
                }
                .frame(width: width)
                .frame(maxWidth: .infinity)
                .overlay {
                    TouchSurface(
                        onBegin: { p, _ in
                            if model.learning { model.learn(id); return }
                            finger = position(p.y, cap: cap, travel: travel)
                            // Tippen auf die Bahn springt direkt auf diesen Wert (Pickup-Modus, ausser Master: dort mit Rueckfrage).
                            if model.faderMode == .pickup, level != nil, !isMaster {
                                model.setLevel(id, finger)
                                touch = FaderTouch(mode: .pickup, known: finger, start: finger)
                                return
                            }
                            touch = FaderTouch(mode: model.faderMode, known: level, start: finger)
                            if level == nil || isMaster { startHold() }
                        },
                        onMove: { p, _ in
                            guard var t = touch else { return }
                            finger = position(p.y, cap: cap, travel: travel)
                            if abs(finger - t.start) > 0.04 { hold?.cancel() }
                            if let v = t.move(to: finger) { model.setLevel(id, v) }
                            touch = t
                        },
                        onEnd: { hold?.cancel(); touch = nil })
                }
                .overlay { LearnMark(id: id) }
            }
        }
        .alert("Master setzen?", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button("Setzen", role: .destructive) { if let v = confirm { model.rampLevel(id, to: v) } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(verbatim: "\(level.map { "\(Int(($0 * 100).rounded())) %" } ?? "?") -> \(Int(((confirm ?? 0) * 100).rounded())) %")
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: model.displayName(id) ?? id))
        .accessibilityValue(Text(verbatim: level.map { "\(Int($0 * 100))" } ?? "?"))
        .accessibilityAdjustableAction { direction in
            if let level { model.setLevel(id, level + (direction == .increment ? 0.05 : -0.05)) }
        }
        .accessibilityAction(named: Text("Auf 0 übernehmen")) { if level == nil { model.setLevel(id, 0) } }
    }

    private func position(_ y: CGFloat, cap: CGFloat, travel: CGFloat) -> Double {
        min(max(Double(1 - (y - cap / 2) / travel), 0), 1)
    }

    /// Bewusste Uebernahme: Finger ruhig halten setzt den Wert an diese Stelle. Beim Master mit Rueckfrage.
    private func startHold() {
        hold?.cancel()
        let target = finger
        hold = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, model.isConnected else { return }
            touch = nil
            if isMaster { confirm = target } else { model.setLevel(id, target) }
        }
    }
}

/// Markierung im MIDI-Lernmodus.
struct LearnMark: View {
    @Environment(AppModel.self) private var model
    let id: String
    var body: some View {
        if model.learning {
            RoundedRectangle(cornerRadius: Metric.radius)
                .strokeBorder(model.learnTarget == id ? Theme.ok : Theme.edit,
                              style: StrokeStyle(lineWidth: 2, dash: model.midiBindings[id] == nil ? [5, 4] : []))
                .allowsHitTesting(false)
        }
    }
}

/// Nur anzeigen: senkrechter Pegel fuer die Uebersicht.
struct LevelMeter: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    let id: String
    let tint: Color

    var body: some View {
        let value = model.levels[id]
        VStack(spacing: 2) {
            Text(verbatim: value.map { "\(Int(($0 * 100).rounded()))" } ?? "-")
                .font(.pad(.caption).monospacedDigit())
                .foregroundStyle((value ?? 0) > 0 ? tint : theme.palette.legend.opacity(0.6))
            GeometryReader { g in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 6).fill(theme.palette.groove)
                    RoundedRectangle(cornerRadius: 6).fill(tint.opacity(value == nil ? 0.15 : 0.8))
                        .frame(height: g.size.height * (value ?? 0))
                }
                .frame(width: min(g.size.width, 28)).frame(maxWidth: .infinity)
            }
        }
        .animation(.snappy(duration: 0.15), value: value)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: model.displayName(id) ?? id))
        .accessibilityValue(Text(verbatim: value.map { "\(Int($0 * 100))" } ?? "?"))
    }
}

/// XY-Flaeche fuer Pan und Tilt (0...1). Sendet nur, solange der Finger liegt und die Flaeche freigegeben ist.
struct XYPad: View {
    @Environment(ThemeStore.self) private var theme
    var onMove: (Double, Double) -> Void
    @State private var point: CGPoint?
    @State private var last = Date.distantPast

    var body: some View {
        GeometryReader { g in
            ZStack {
                RoundedRectangle(cornerRadius: Metric.radius).fill(theme.palette.groove)
                RoundedRectangle(cornerRadius: Metric.radius).strokeBorder(theme.palette.accent.opacity(0.8))
                Path { p in
                    p.move(to: CGPoint(x: g.size.width / 2, y: 0)); p.addLine(to: CGPoint(x: g.size.width / 2, y: g.size.height))
                    p.move(to: CGPoint(x: 0, y: g.size.height / 2)); p.addLine(to: CGPoint(x: g.size.width, y: g.size.height / 2))
                }
                .stroke(theme.palette.legend.opacity(0.12))
                if let point { Circle().fill(theme.palette.accent).frame(width: 22, height: 22).position(point) }
            }
            .overlay {
                TouchSurface(
                    onBegin: { p, s in update(p, s) },
                    onMove: { p, s in update(p, s) },
                    onEnd: { point = nil })
            }
        }
    }

    private func update(_ p: CGPoint, _ size: CGSize) {
        let x = min(max(p.x / max(size.width, 1), 0), 1), y = min(max(1 - p.y / max(size.height, 1), 0), 1)
        point = CGPoint(x: x * size.width, y: (1 - y) * size.height)
        // Hoechstens etwa 20 Nachrichten pro Sekunde.
        guard Date().timeIntervalSince(last) > 0.05 else { return }
        last = Date()
        onMove(x, y)
    }
}

/// Farbfeld wie am Chimp: Kacheln zum Antippen, die gewaehlte Farbe wird sofort gesetzt.
/// 12 Farbtoene in 5 Stufen (hell bis dunkel) plus eine Reihe Weiss bis Grau.
struct ColorGrid: View {
    @Environment(ThemeStore.self) private var theme
    var onPick: (Color) -> Void
    @State private var picked: String?

    private static let hues = 12
    private static let shades: [(s: Double, b: Double)] = [(0.35, 1), (0.7, 1), (1, 1), (1, 0.75), (1, 0.5)]
    private static let grays: [Double] = [1, 0.85, 0.7, 0.55, 0.4, 0.25]

    var body: some View {
        GeometryReader { g in
            let gap: CGFloat = 4
            let rows = Self.shades.count + 1
            let tileH = (g.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
            VStack(spacing: gap) {
                ForEach(Self.shades.indices, id: \.self) { r in
                    HStack(spacing: gap) {
                        ForEach(0..<Self.hues, id: \.self) { h in
                            tile("\(r).\(h)", Color(hue: Double(h) / Double(Self.hues), saturation: Self.shades[r].s, brightness: Self.shades[r].b))
                        }
                    }
                    .frame(height: tileH)
                }
                HStack(spacing: gap) {
                    ForEach(Self.grays.indices, id: \.self) { i in tile("g.\(i)", Color(white: Self.grays[i])) }
                    ForEach(0..<(Self.hues - Self.grays.count), id: \.self) { _ in Color.clear }
                }
                .frame(height: tileH)
            }
        }
        .accessibilityLabel(Text("Farbfeld"))
    }

    private func tile(_ id: String, _ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 6).fill(color)
            .overlay { if picked == id { RoundedRectangle(cornerRadius: 6).strokeBorder(.white, lineWidth: 3) } }
            .contentShape(Rectangle())
            .onTapGesture { picked = id; onPick(color) }
            .accessibilityAddTraits(.isButton)
    }
}

/// Farbwaehler mit drei Reitern: Raster (Kacheln wie am Chimp), Spektrum (Flaeche zum Ziehen) und Regler (Rot, Gruen, Blau).
/// Oben die gewaehlte Farbe als grosse Kachel. Jede Aenderung geht sofort ans Pult.
struct ColorField: View {
    @Environment(ThemeStore.self) private var theme
    var onPick: (Color) -> Void
    @State private var mode = 1
    @State private var current = Color.white
    @State private var lastSend = Date.distantPast
    private let modes = [String(localized: "Raster"), String(localized: "Spektrum"), String(localized: "Regler")]

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 10).fill(current).frame(width: 52, height: 40)
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.25), lineWidth: 1))
                    .accessibilityHidden(true)
                Picker("Farbwahl", selection: $mode) {
                    ForEach(modes.indices, id: \.self) { Text(verbatim: modes[$0]).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Group {
                switch mode {
                case 0: ColorGrid { set($0, force: true) }
                case 1: SpectrumPad { set($0, force: false) }
                default: ColorSliders(color: current) { set($0, force: false) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Wischen sendet hoechstens alle 70 ms, Antippen immer.
    private func set(_ color: Color, force: Bool) {
        current = color
        let now = Date()
        if force || now.timeIntervalSince(lastSend) > 0.07 { lastSend = now; onPick(color) }
    }
}

/// Farbflaeche: waagerecht der Farbton, oben Weiss, in der Mitte volle Farbe, unten Schwarz.
struct SpectrumPad: View {
    var onPick: (Color) -> Void
    @State private var marker: CGPoint?

    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) }, startPoint: .leading, endPoint: .trailing)
                LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white.opacity(0), location: 0.5),
                                       .init(color: .black.opacity(0), location: 0.5), .init(color: .black, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                if let marker {
                    Circle().strokeBorder(.white, lineWidth: 3).background(Circle().strokeBorder(.black.opacity(0.4), lineWidth: 1))
                        .frame(width: 30, height: 30).position(marker)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let x = min(max(v.location.x, 0), g.size.width), y = min(max(v.location.y, 0), g.size.height)
                marker = CGPoint(x: x, y: y)
                let hue = Double(x / g.size.width), t = Double(y / g.size.height)
                onPick(t < 0.5 ? Color(hue: hue, saturation: 1 - (0.5 - t) * 2 + 0, brightness: 1) : Color(hue: hue, saturation: 1, brightness: 1 - (t - 0.5) * 2))
            })
        }
        .accessibilityLabel(Text("Farbspektrum"))
    }
}

/// Drei Regler Rot, Gruen, Blau mit Farbverlauf als Bahn.
struct ColorSliders: View {
    let color: Color
    var onChange: (Color) -> Void

    var body: some View {
        let c = color.rgb
        VStack(spacing: 14) {
            channel("R", c.r, Color(red: 0, green: c.g, blue: c.b), Color(red: 1, green: c.g, blue: c.b)) { onChange(Color(red: $0, green: c.g, blue: c.b)) }
            channel("G", c.g, Color(red: c.r, green: 0, blue: c.b), Color(red: c.r, green: 1, blue: c.b)) { onChange(Color(red: c.r, green: $0, blue: c.b)) }
            channel("B", c.b, Color(red: c.r, green: c.g, blue: 0), Color(red: c.r, green: c.g, blue: 1)) { onChange(Color(red: c.r, green: c.g, blue: $0)) }
        }
    }

    private func channel(_ name: String, _ value: Double, _ lo: Color, _ hi: Color, _ set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: name).font(.pad(.headline)).frame(width: 22)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [lo, hi], startPoint: .leading, endPoint: .trailing))
                    Circle().fill(.white).shadow(radius: 2).frame(width: g.size.height, height: g.size.height)
                        .offset(x: (g.size.width - g.size.height) * value)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { set(min(max(Double($0.location.x / g.size.width), 0), 1)) })
            }
            .frame(height: 38)
            Text(verbatim: "\(Int((value * 255).rounded()))").font(.pad().monospacedDigit()).frame(width: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: "\(Int((value * 255).rounded()))"))
        .accessibilityAdjustableAction { d in set(min(max(value + (d == .increment ? 0.05 : -0.05), 0), 1)) }
    }
}

extension Color {
    /// sRGB-Anteile 0...1.
    var rgb: (r: Double, g: Double, b: Double) {
        #if os(iOS)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
        #else
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
        #endif
    }
}

/// Jog-Rad: im Kreis ziehen dreht den gewaehlten Encoder, je 12 Grad eine Raste.
struct JogWheel: View {
    @Environment(ThemeStore.self) private var theme
    let tint: Color
    /// Optional: Beschriftung unter dem Rad (Encoder-Name und Pult-Text) und Antippen ohne Drehen (Encoder-Taste).
    var title = ""
    var subtitle: String?
    var onTap: (() -> Void)?
    var onStep: (Int) -> Void
    @State private var moved = false
    @State private var lastAngle: Double?
    @State private var total = 0.0
    @State private var sent = 0
    @State private var shown = 0.0

    private static let step = 12.0 * .pi / 180

    var body: some View {
        VStack(spacing: title.isEmpty ? 0 : 6) {
            wheel.aspectRatio(1, contentMode: .fit)
            if !title.isEmpty { Text(verbatim: title).font(.pad(.footnote)).lineLimit(1).minimumScaleFactor(0.7) }
            if let subtitle {
                Text(verbatim: subtitle).font(.system(.caption2, design: .monospaced)).lineLimit(1).foregroundStyle(tint)
            }
        }
    }

    private var wheel: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            ZStack {
                Circle().fill(theme.palette.groove)
                Circle().strokeBorder(tint.opacity(0.5), lineWidth: 6)
                ForEach(0..<24, id: \.self) { i in
                    Capsule().fill(theme.palette.legend.opacity(i % 6 == 0 ? 0.6 : 0.25))
                        .frame(width: 3, height: side * 0.06)
                        .offset(y: -side * 0.38)
                        .rotationEffect(.degrees(Double(i) * 15 + shown))
                }
                Circle().fill(theme.palette.key).padding(side * 0.2)
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: side * 0.14))
                    .foregroundStyle(theme.palette.legend.opacity(0.5))
            }
            .frame(width: side, height: side).position(x: g.size.width / 2, y: g.size.height / 2)
            .overlay {
                TouchSurface(
                    onBegin: { p, _ in lastAngle = angle(p, g.size); total = 0; sent = 0; moved = false },
                    onMove: { p, _ in
                        guard let last = lastAngle else { return }
                        let a = angle(p, g.size)
                        let d = KnobMath.wrappedDelta(from: last, to: a)
                        lastAngle = a
                        total += d
                        if abs(total) > 0.12 { moved = true }
                        shown += d * 180 / .pi
                        let n = KnobMath.newSteps(totalAngle: total, stepAngle: Self.step, alreadySent: sent)
                        if n != 0 { sent += n; onStep(n) }
                    },
                    onEnd: { lastAngle = nil; if !moved { onTap?() } })
            }
        }
        .accessibilityElement()
        .accessibilityLabel(title.isEmpty ? Text("Jog-Rad") : Text(verbatim: title))
        .accessibilityAdjustableAction { onStep($0 == .increment ? 1 : -1) }
    }

    private func angle(_ p: CGPoint, _ size: CGSize) -> Double {
        KnobMath.angle(x: p.x, y: p.y, centerX: size.width / 2, centerY: size.height / 2)
    }
}
