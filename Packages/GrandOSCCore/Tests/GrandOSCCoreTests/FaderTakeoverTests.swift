import Testing
@testable import GrandOSCCore

@Test func unknownFaderNeverSends() {
    for mode in FaderMode.allCases {
        var t = FaderTouch(mode: mode, known: nil, start: 0.2)
        #expect(t.move(to: 0.2) == nil)
        #expect(t.move(to: 0.9) == nil)
        #expect(t.move(to: 0) == nil)
    }
}

@Test func pickupGrabsOnlyAtTheDeskValue() {
    var t = FaderTouch(mode: .pickup, known: 0.8, start: 0.1)
    #expect(t.move(to: 0.1) == nil)
    #expect(t.move(to: 0.5) == nil)
    #expect(t.move(to: 0.85) == 0.85)
    #expect(t.move(to: 0.3) == 0.3)
}

@Test func relativeMovesFromTheDeskValue() {
    var t = FaderTouch(mode: .relative, known: 0.8, start: 0.1)
    #expect(t.move(to: 0.1) == nil)
    #expect(abs((t.move(to: 0.2) ?? 0) - 0.9) < 1e-9)
    #expect(t.move(to: 0.9) == 1)
}

@Test func rampEndsAtTheTargetInSmallSteps() {
    let steps = faderRamp(from: 1, to: 0.2)
    #expect(steps.last == 0.2)
    #expect(zip([1.0] + steps, steps).allSatisfy { abs($0 - $1) <= 0.05 + 1e-9 })
    #expect(faderRamp(from: 0.5, to: 0.5) == [0.5])
}
