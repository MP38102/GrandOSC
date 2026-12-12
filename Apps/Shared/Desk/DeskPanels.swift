import SwiftUI
import GrandOSCCore

/// Eine Spalte je Executor: Tasten 1xx, Fader 2xx.
struct FaderBank: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    let numbers: Range<Int>
    var withKeys = true

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(numbers), id: \.self) { n in
                column(n)
            }
        }
    }

    private func column(_ n: Int) -> some View {
        let page = model.deskPage
        let e = model.deskExecutors[ExecutorID(page: page, number: n)]
        let tint = e?.color?.swiftUI ?? theme.palette.groups[((n % 100) - 1) / 5 % theme.palette.groups.count]
        let keyNumber = n - 100
        return VStack(spacing: 4) {
            if withKeys {
                Group {
                    DeskKey(title: "Go+", tint: tint, lit: e?.active == true,
                            onDown: { model.desk(.playback(page: page, number: n, command: .go)) })
                    DeskKey(title: "Go-", tint: tint,
                            onDown: { model.desk(.playback(page: page, number: n, command: .goBack)) })
                    DeskKey(title: "Pause", tint: tint,
                            onDown: { model.desk(.playback(page: page, number: n, command: .pause)) })
                }
                .frame(height: 34)
            }
            DeskFader(title: "\(n)", caption: e.map { $0.assigned ? $0.name : "" } ?? "", tint: tint, feedback: e?.level) {
                model.desk(.fader(page: page, number: n, value: $0))
            }
            if withKeys, keyNumber > 0 {
                DeskKey(title: "Flash", tint: tint,
                        onDown: { model.desk(.key(page: page, number: keyNumber, pressed: true)) },
                        onUp: { model.desk(.key(page: page, number: keyNumber, pressed: false)) })
                    .frame(height: 44)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Grand Master und Programmer-Dimmer. SIMULATION/Annahme: die Befehlssyntax ist nicht am Pult geprueft.
struct MasterBank: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme

    var body: some View {
        HStack(spacing: 6) {
            DeskFader(title: "GM", caption: "Master", tint: theme.palette.accent, feedback: nil) {
                model.desk(.command("FaderMaster Master 2.1 At \(Int(($0 * 100).rounded()))"))
            }
            DeskFader(title: "Dim", caption: "Auswahl", tint: theme.palette.accent, feedback: nil) {
                model.desk(.command("At \(Int(($0 * 100).rounded()))"))
            }
        }
        .frame(width: 120)
    }
}

/// Befehlstasten und Ziffernblock. Die Zeile wird in der App gesammelt, "Please" sendet sie.
struct CommandPad: View {
    @Environment(AppModel.self) private var model
    private static let words = [["Fixture", "Group", "Preset", "Store"], ["Edit", "Update", "Delete", "Copy"],
                                ["Move", "Assign", "Sequence", "Cue"], ["At", "Thru", "Full", "Time"]]
    private static let digits = [["7", "8", "9", "+"], ["4", "5", "6", "-"], ["1", "2", "3", "Thru"], [".", "0", "Back", "Please"]]

    var body: some View {
        HStack(spacing: 14) {
            grid(Self.words)
            grid(Self.digits)
        }
    }

    private func grid(_ rows: [[String]]) -> some View {
        VStack(spacing: 5) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(row, id: \.self) { key in
                        DeskKey(title: key == "Back" ? "<-" : key, lit: key == "Please", onDown: { tap(key) })
                    }
                }
            }
        }
    }

    private func tap(_ key: String) {
        switch key {
        case "Please": model.deskPlease()
        case "Back": model.deskCommand.backspace()
        default: model.deskCommand.append(key)
        }
    }
}

/// Alle Executoren der Seite als Kacheln: 4 Reihen zu 15.
struct ExecutorGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    static let rows = [401, 301, 201, 101]

    var body: some View {
        GeometryReader { g in
            let width = max((g.size.width - 14 * 4) / 15, 64)
            ScrollView(.horizontal) {
                VStack(spacing: 4) {
                    ForEach(Self.rows, id: \.self) { first in
                        HStack(spacing: 4) {
                            ForEach(first..<(first + 15), id: \.self) { tile($0).frame(width: width) }
                        }
                    }
                }
            }
        }
    }

    private func tile(_ n: Int) -> some View {
        let page = model.deskPage
        let e = model.deskExecutors[ExecutorID(page: page, number: n)]
        let assigned = e?.assigned == true
        let color = e?.color?.swiftUI ?? theme.palette.key
        return Button {
            model.desk(.playback(page: page, number: n, command: .go))
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(verbatim: "\(n)").font(.system(size: 9).monospacedDigit()).opacity(0.6)
                    Spacer(minLength: 0)
                    if e?.active == true { Image(systemName: "play.fill").font(.system(size: 9)) }
                }
                Text(verbatim: assigned ? (e?.name ?? "") : "").font(.system(size: 11, weight: .semibold)).lineLimit(2)
                Spacer(minLength: 0)
                Text(verbatim: assigned ? (e?.cue ?? "") : "").font(.system(size: 9)).lineLimit(1)
                ProgressView(value: assigned ? (e?.level ?? 0) : 0).tint(theme.palette.legend)
            }
            .padding(5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(assigned ? color.opacity(e?.active == true ? 0.75 : 0.35) : theme.palette.panel,
                        in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(e?.active == true ? theme.palette.accent : .white.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .disabled(!assigned)
        .accessibilityLabel(Text(verbatim: assigned ? "\(n) \(e?.name ?? "")" : "\(n)"))
    }
}
