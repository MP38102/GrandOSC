import Testing
@testable import GrandOSCCore

@Suite struct LayoutSelectionTests {
    private let cells = (0..<4).map { i in
        LayoutCell(index: i + 1, label: "\(201 + i)", x: i % 2 * 100, y: i / 2 * 100, width: 90, height: 90)
    }

    @Test func rubberbandTouchesCells() {
        let all = LayoutSelection.Rect(from: (x: -10, y: -10), to: (x: 300, y: 300))
        #expect(LayoutSelection.hits(in: all, cells: cells).map(\.label) == ["201", "202", "203", "204"])
        // Nur die obere Reihe, Ecken in beliebiger Reihenfolge.
        let top = LayoutSelection.Rect(from: (x: 150, y: 40), to: (x: 20, y: 10))
        #expect(LayoutSelection.hits(in: top, cells: cells).map(\.label) == ["201", "202"])
        // Luecke zwischen den Zellen trifft nichts.
        let gap = LayoutSelection.Rect(x: 92, y: 0, width: 5, height: 50)
        #expect(LayoutSelection.hits(in: gap, cells: cells).isEmpty)
    }

    @Test func pointLookup() {
        #expect(LayoutSelection.cell(at: (x: 105, y: 5), cells: cells)?.label == "202")
        #expect(LayoutSelection.cell(at: (x: 95, y: 5), cells: cells) == nil)
    }

    @Test func mergeReplacesOrAdds() {
        #expect(LayoutSelection.merged(current: ["201"], hits: ["202", "203"], additive: false) == ["202", "203"])
        #expect(LayoutSelection.merged(current: ["201"], hits: ["202", "201"], additive: true) == ["201", "202"])
        #expect(LayoutSelection.merged(current: ["201", "202"], hits: ["202"], additive: true) == ["201"])
        #expect(LayoutSelection.merged(current: [], hits: ["201", "201"], additive: false) == ["201"])
    }
}
