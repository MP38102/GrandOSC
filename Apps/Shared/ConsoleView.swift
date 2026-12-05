import SwiftUI
import GrandOSCCore

struct ConsoleView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var compact: Bool { sizeClass == .compact }

    var body: some View {
        VStack(spacing: 0) {
            if model.demoMode { SimulationBanner() }
            ConnectionBar()
            Group {
                if compact {
                    VStack(spacing: 12) { controls; LogView() }
                } else {
                    HStack(alignment: .top, spacing: 20) { controls; LogView() }
                }
            }
            .padding(compact ? 12 : 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .foregroundStyle(Theme.text)
    }

    private var controls: some View {
        HStack(alignment: .top, spacing: 20) {
            FaderView()
            PadButtonView()
        }
        .padding(compact ? 14 : 20)
        .frame(maxWidth: compact ? .infinity : nil)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct SimulationBanner: View {
    var body: some View {
        Text("SIMULATION: Mock-Pult, kein echtes Geraet")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(Theme.warning, ignoresSafeAreaEdges: [])
            .accessibilityLabel("Simulation, Mock-Pult, kein echtes Geraet")
    }
}

struct ConnectionBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(model.statusColor).frame(width: 10, height: 10)
                Text(model.statusText).font(.system(size: 15, weight: .semibold))
                Spacer()
                Toggle("Demo", isOn: $model.demoMode)
                    .toggleStyle(.switch)
                    .disabled(model.isActive)
                    .fixedSize()
            }
            HStack(spacing: 8) {
                field("Pult-IP", text: $model.host)
                field("Port", text: $model.portText).frame(width: 72)
                field("Empfang", text: $model.listenPortText).frame(width: 84)
            }
            Button {
                Task { model.isActive ? await model.disconnect() : await model.connect() }
            } label: {
                Text(model.isActive ? "Trennen" : "Verbinden")
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .tint(model.isActive ? Theme.surfaceRaised : Theme.accent)
            .foregroundStyle(model.isActive ? Theme.text : .black)
            .controlSize(.large)
            if let e = model.lastError {
                Text(e).font(.system(size: 12)).foregroundStyle(Theme.error)
            }
        }
        .padding(16)
        .background(Theme.surface)
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(Theme.textMuted).lineLimit(1)
            TextField(title, text: text)
                .textFieldStyle(.roundedBorder)
                .disabled(model.isActive || model.demoMode)
                #if os(iOS)
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
                #endif
        }
    }
}

struct LogView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Protokoll").font(.system(size: 11)).foregroundStyle(Theme.textMuted)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(model.log.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.textMuted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 80, maxHeight: 360, alignment: .topLeading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
    }
}
