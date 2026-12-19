import Foundation

/// Auswahl im Pult-Layout: Gummiband-Rechteck und Zusammenfuehren mit der bestehenden Auswahl. Reine Logik, ohne Hersteller.
public enum LayoutSelection {
    /// Rechteck in den Einheiten des Layouts.
    public struct Rect: Equatable, Sendable {
        public var x: Double, y: Double, width: Double, height: Double
        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x; self.y = y; self.width = width; self.height = height
        }
        /// Rechteck aus zwei beliebigen Ecken.
        public init(from a: (x: Double, y: Double), to b: (x: Double, y: Double)) {
            self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        }
    }

    /// Zellen, die das Rechteck beruehren, sortiert nach Index.
    public static func hits(in rect: Rect, cells: [LayoutCell]) -> [LayoutCell] {
        cells.filter { c in
            Double(c.x) < rect.x + rect.width && Double(c.x + c.width) > rect.x
                && Double(c.y) < rect.y + rect.height && Double(c.y + c.height) > rect.y
        }
        .sorted { $0.index < $1.index }
    }

    /// Zelle, die den Punkt enthaelt.
    public static func cell(at point: (x: Double, y: Double), cells: [LayoutCell]) -> LayoutCell? {
        cells.first { c in
            point.x >= Double(c.x) && point.x < Double(c.x + c.width) && point.y >= Double(c.y) && point.y < Double(c.y + c.height)
        }
    }

    /// Neue Auswahl. Additiv: bestehende bleiben, Treffer werden ergaenzt, ein einzelner schon gewaehlter Treffer faellt heraus.
    /// Sonst ersetzen die Treffer die Auswahl. Reihenfolge stabil, keine Doppelten.
    public static func merged(current: [String], hits: [String], additive: Bool) -> [String] {
        guard additive else { return unique(hits) }
        if hits.count == 1, current.contains(hits[0]) { return current.filter { $0 != hits[0] } }
        return unique(current + hits)
    }

    private static func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }
}
