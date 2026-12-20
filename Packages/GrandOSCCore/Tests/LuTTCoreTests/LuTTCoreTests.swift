import Testing
@testable import LuTTCore

/// Ein Pult, das nur bestimmte Nummern kennt. Fehler-LED geht an, wenn Enter nach einer unbekannten Nummer kommt.
@MainActor
private final class FakeConsole {
    let known: Set<LuTTObject>
    var typed: [String] = []
    var error = false
    var taps: [String] = []
    init(known: Set<LuTTObject>) { self.known = known }

    func tap(_ key: String) {
        taps.append(key)
        switch key {
        case "clear/btn": typed = []; error = false
        case "keypad/enter":
            guard let kind = typed.first else { return }
            let n = Int(typed.dropFirst().joined()) ?? -1
            let object: LuTTObject = kind == "group" ? .group(n) : .fixture(n)
            error = !known.contains(object)
            typed = []
        default: typed.append(String(key.dropFirst("keypad/".count)))
        }
    }

    var probe: PatchProbe {
        PatchProbe(tap: { self.tap($0) }, errorLit: { self.error }, lineText: { self.error ? "Fixture not found" : "" },
                   sleep: { _ in }, settle: .milliseconds(100), keyGap: .zero)
    }
}

@Suite @MainActor struct LuTTCoreTests {
    @Test func probeFindsPatchedAndMissing() async {
        let console = FakeConsole(known: [.fixture(101), .group(1)])
        let probe = console.probe
        #expect(await probe.check(.fixture(101)).status == .patched)
        let miss = await probe.check(.fixture(20))
        #expect(miss.status == .missing)
        #expect(miss.line == "Fixture not found")
        #expect(await probe.check(.group(1)).status == .patched)
        #expect(await probe.check(.group(7)).status == .missing)
    }

    @Test func probeClearsErrorBeforeNextCheck() async {
        let console = FakeConsole(known: [.fixture(101)])
        let probe = console.probe
        _ = await probe.check(.fixture(20))
        #expect(console.error == false)
        #expect(await probe.check(.fixture(101)).status == .patched)
    }

    @Test func probeSendsKeyThenDigitsThenEnter() async {
        let console = FakeConsole(known: [.fixture(704)])
        _ = await console.probe.check(.fixture(704))
        #expect(console.taps == ["keypad/fixture", "keypad/7", "keypad/0", "keypad/4", "keypad/enter"])
    }

    @Test func selectionKeysJoinWithPlus() {
        #expect(selectionKeys([.fixture(101), .fixture(102)]) == ["fixture", "1", "0", "1", "plus", "1", "0", "2", "enter"])
        #expect(selectionKeys([.fixture(5), .group(1)]) == ["fixture", "5", "plus", "group", "1", "enter"])
        #expect(selectionKeys([]).isEmpty)
    }

    @Test func magicSheetUsesPatchedFixturesAndStaysInBounds() {
        for tile in LuTT.magicSheet {
            #expect((0...1).contains(tile.x) && (0...1).contains(tile.y))
            if case .fixture(let n) = tile.object { #expect(LuTT.fixture(n) != nil, "Fixture \(n) fehlt im Patch") }
        }
        #expect(Set(LuTT.magicSheet.map(\.object)).count == LuTT.magicSheet.count)
        #expect(LuTT.probeList.count == LuTT.fixtures.count + LuTT.groupRange.count)
    }

    @Test func bottomSixSitOnOneLine() {
        let bottom = [704, 802, 703, 702, 801, 701].compactMap { n in LuTT.magicSheet.first { $0.object == .fixture(n) } }
        #expect(bottom.count == 6)
        #expect(Set(bottom.map(\.y)).count == 1)
    }
}
