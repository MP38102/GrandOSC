import Foundation

/// Arbeitsbereiche der Pult-Oberflaeche.
public enum DeskWorkspace: String, CaseIterable, Sendable {
    case control, fadersKnobs, faders, executors, layout
}

/// Normiert Pult-Layoutkoordinaten auf 0...1 und prueft die Wisch-Auswahl.
public struct LayoutGeometry: Sendable {
    public struct Rect: Equatable, Sendable {
        public var x: Double, y: Double, width: Double, height: Double
        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x; self.y = y; self.width = width; self.height = height
        }
        /// Rechteck zwischen zwei Ecken, egal in welche Richtung gezogen wurde.
        public init(from a: (x: Double, y: Double), to b: (x: Double, y: Double)) {
            self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        }
        public func intersects(_ o: Rect) -> Bool {
            x <= o.x + o.width && o.x <= x + width && y <= o.y + o.height && o.y <= y + height
        }
    }

    /// Zellindex -> Rechteck in 0...1.
    public let frames: [Int: Rect]
    /// Breite durch Hoehe des ganzen Layouts.
    public let aspect: Double

    public init(cells: [LayoutCell]) {
        let minX = cells.map(\.x).min() ?? 0, minY = cells.map(\.y).min() ?? 0
        let width = Double(max((cells.map { $0.x + $0.width }.max() ?? 1) - minX, 1))
        let height = Double(max((cells.map { $0.y + $0.height }.max() ?? 1) - minY, 1))
        var frames: [Int: Rect] = [:]
        for c in cells {
            frames[c.index] = Rect(x: Double(c.x - minX) / width, y: Double(c.y - minY) / height,
                                   width: Double(c.width) / width, height: Double(c.height) / height)
        }
        self.frames = frames
        aspect = width / height
    }

    /// Alle Zellen, die das Auswahlrechteck (in 0...1) beruehrt, nach Index sortiert.
    public func hits(_ selection: Rect) -> [Int] {
        frames.filter { $0.value.intersects(selection) }.keys.sorted()
    }
}
