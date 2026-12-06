import SwiftUI

/// Startanimation vor dem Pult: schwarzer Grund, ein leuchtender Farbring wie ein Encoder baut sich auf und dreht kurz,
/// darunter fuenf Ladepunkte. Danach blendet das Pult weich ein. Mit "Bewegung reduzieren" nur ein kurzes Einblenden.
struct StartupView: View {
    var onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @State private var spin: Double = 0
    @State private var glow = false
    @State private var litDots = 0
    @State private var fade = false

    private let turquoise = Color(red: 0x2F / 255, green: 0xD3 / 255, blue: 0xC8 / 255)
    private let violet = Color(red: 0xA4 / 255, green: 0x5C / 255, blue: 1.0)

    private var ringGradient: AngularGradient {
        AngularGradient(colors: [turquoise, violet, turquoise], center: .center)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 44) {
                ring
                HStack(spacing: 14) {
                    ForEach(0..<5, id: \.self) { i in
                        Circle()
                            .fill(i < litDots ? (i % 2 == 0 ? turquoise : violet) : Color.white.opacity(0.14))
                            .frame(width: 9, height: 9)
                            .shadow(color: i < litDots ? (i % 2 == 0 ? turquoise : violet).opacity(0.8) : .clear, radius: 6)
                    }
                }
            }
        }
        .opacity(fade ? 0 : 1)
        .allowsHitTesting(!fade)
        .accessibilityHidden(true)
        .task { await run() }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.07), lineWidth: 22)
            Circle().trim(from: 0, to: progress)
                .stroke(ringGradient, style: StrokeStyle(lineWidth: 22, lineCap: .round))
                .rotationEffect(.degrees(-90 + spin))
                .shadow(color: turquoise.opacity(glow ? 0.65 : 0.25), radius: glow ? 26 : 10)
                .shadow(color: violet.opacity(glow ? 0.5 : 0.15), radius: glow ? 40 : 14)
            // Indexstrich oben wie an einem Encoder, dreht mit
            Capsule().fill(Color.white)
                .frame(width: 5, height: 22)
                .shadow(color: .white.opacity(0.6), radius: 4)
                .offset(y: -100)
                .rotationEffect(.degrees(spin))
                .opacity(progress > 0.02 ? 1 : 0)
        }
        .frame(width: 200, height: 200)
    }

    private func run() async {
        if reduceMotion {
            progress = 1; litDots = 5; glow = true
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(.easeOut(duration: 0.25)) { fade = true }
            try? await Task.sleep(for: .milliseconds(260))
            onFinish()
            return
        }
        withAnimation(.easeInOut(duration: 1.3)) { progress = 1 }
        withAnimation(.easeInOut(duration: 1.8).delay(0.3)) { spin = 360 }
        withAnimation(.easeInOut(duration: 1.2).delay(0.4)) { glow = true }
        for i in 1...5 {
            try? await Task.sleep(for: .milliseconds(320))
            withAnimation(.easeOut(duration: 0.18)) { litDots = i }
        }
        try? await Task.sleep(for: .milliseconds(450))
        withAnimation(.easeInOut(duration: 0.45)) { fade = true }
        try? await Task.sleep(for: .milliseconds(480))
        onFinish()
    }
}
