import SwiftUI

/// Startanimation: fuenf Fader fahren nacheinander auf ihre Positionen, darunter der Name.
/// Mit "Bewegung reduzieren" nur ein kurzes Einblenden.
struct StartupView: View {
    var onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var raised = 0
    @State private var fade = false

    private static let levels: [CGFloat] = [0.45, 0.8, 0.6, 0.95, 0.3]
    private let accent = Color(red: 1.0, green: 0x9F / 255, blue: 0x1C / 255)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 28) {
                HStack(spacing: 22) {
                    ForEach(0..<5, id: \.self) { fader($0) }
                }
                Text(verbatim: "GrandOSC").font(.system(size: 22, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .opacity(fade ? 0 : 1)
        .allowsHitTesting(!fade)
        .accessibilityHidden(true)
        .task { await run() }
    }

    private func fader(_ i: Int) -> some View {
        let height: CGFloat = 150
        let level = i < raised ? Self.levels[i] : 0
        return ZStack(alignment: .bottom) {
            Capsule().fill(.white.opacity(0.1)).frame(width: 6, height: height)
            Capsule().fill(accent).frame(width: 6, height: height * level)
            RoundedRectangle(cornerRadius: 3).fill(.white).frame(width: 26, height: 12)
                .offset(y: -(height - 12) * level)
        }
        .frame(width: 26, height: height)
    }

    private func run() async {
        if reduceMotion {
            raised = 5
        } else {
            for i in 1...5 {
                withAnimation(.spring(duration: 0.45)) { raised = i }
                try? await Task.sleep(for: .milliseconds(160))
            }
        }
        try? await Task.sleep(for: .milliseconds(550))
        withAnimation(.easeOut(duration: 0.35)) { fade = true }
        try? await Task.sleep(for: .milliseconds(370))
        onFinish()
    }
}
