import SwiftUI
import GrandOSCCore

/// Bediensperre: deckt alles ab, Entsperren durch 2 Sekunden Halten.
struct LockOverlay: View {
    @Environment(AppModel.self) private var model
    @State private var holding = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea().contentShape(Rectangle())
            VStack(spacing: 18) {
                Image(systemName: "lock.fill").font(.system(size: 44))
                Text("Gesperrt").font(.pad(.title2))
                Text("Zum Entsperren 2 Sekunden halten").font(.footnote).opacity(0.7)
                ZStack {
                    Circle().stroke(.white.opacity(0.2), lineWidth: 6)
                    Circle().trim(from: 0, to: holding ? 1 : 0)
                        .stroke(Theme.edit, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(holding ? .linear(duration: 2) : .easeOut(duration: 0.2), value: holding)
                    Image(systemName: "lock.open").font(.system(size: 26))
                }
                .frame(width: 96, height: 96)
                .contentShape(Circle())
                .onLongPressGesture(minimumDuration: 2, pressing: { holding = $0 }, perform: { model.locked = false })
                .accessibilityLabel(Text("Entsperren"))
                .accessibilityAddTraits(.isButton)
            }
            .foregroundStyle(.white)
        }
        .transition(.opacity)
    }
}
