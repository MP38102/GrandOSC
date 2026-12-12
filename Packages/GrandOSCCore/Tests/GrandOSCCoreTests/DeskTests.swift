import Testing
@testable import GrandOSCCore

private func cell(_ i: Int, _ x: Int, _ y: Int) -> LayoutCell {
    LayoutCell(index: i, label: "\(200 + i)", x: x, y: y, width: 90, height: 90)
}

@Test func layoutGeometryNormalizes() {
    let g = LayoutGeometry(cells: [cell(1, 100, 100), cell(2, 200, 100)])
    #expect(g.frames[1] == .init(x: 0, y: 0, width: 90.0 / 190, height: 1))
    #expect(g.aspect == 190.0 / 90)
    #expect(LayoutGeometry(cells: []).frames.isEmpty)
}

@Test func layoutRubberbandSelects() {
    let g = LayoutGeometry(cells: [cell(1, 0, 0), cell(2, 100, 0), cell(3, 0, 100), cell(4, 100, 100)])
    // Rueckwaerts gezogen, nur die obere Reihe.
    #expect(g.hits(.init(from: (0.9, 0.2), to: (0.1, 0.1))) == [1, 2])
    #expect(g.hits(.init(from: (0, 0), to: (1, 1))) == [1, 2, 3, 4])
    // In der Luecke.
    #expect(g.hits(.init(from: (0.485, 0.485), to: (0.5, 0.5))) == [])
}
