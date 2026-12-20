import Foundation

/// Ein gepatchtes Fixture der Technik-AG (Patch-Liste des grandMA3, Stand 16.12.2026). Die Nummer ist die Fixture-ID.
public struct LuTTFixture: Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    /// Anzahl der Instanzen (Zellen), z. B. 20 bei den Evos W7 Pixeln. Die App waehlt immer die ganze Nummer.
    public let instances: Int

    public init(id: Int, name: String, instances: Int = 1) {
        self.id = id; self.name = name; self.instances = instances
    }
}

/// Ein Objekt, das sich am Pult per Taste und Nummer waehlen laesst.
public enum LuTTObject: Hashable, Sendable {
    case fixture(Int)
    case group(Int)

    /// Tastenname relativ zu `/chimp/programmer/keypad/`.
    public var key: String {
        switch self {
        case .fixture: "fixture"
        case .group: "group"
        }
    }
    public var number: Int {
        switch self {
        case .fixture(let n), .group(let n): n
        }
    }
}

/// Eine Kachel im Magic Sheet. Position als Mittelpunkt in 0...1 der Flaeche.
public struct SheetTile: Identifiable, Equatable, Sendable {
    public let object: LuTTObject
    public let title: String
    public let x: Double
    public let y: Double
    public var id: LuTTObject { object }

    public init(_ object: LuTTObject, _ title: String, x: Double, y: Double) {
        self.object = object; self.title = title; self.x = x; self.y = y
    }
}

/// Fest eingebaute Daten der AG. Erweiterbar gedacht (spaeter eigene Sheets), jetzt bewusst nicht editierbar.
public enum LuTT {
    /// Alle Fixture-Nummern aus dem Patch.
    public static let fixtures: [LuTTFixture] = [
        LuTTFixture(id: 101, name: "OPUS SP5 FC"),
        LuTTFixture(id: 102, name: "OPUS S5"),
        LuTTFixture(id: 103, name: "OPUS S5"),
        LuTTFixture(id: 104, name: "OPUS SP5 FC"),
        LuTTFixture(id: 201, name: "Movo Beam Z100", instances: 5),
        LuTTFixture(id: 401, name: "Evos W7", instances: 20),
        LuTTFixture(id: 501, name: "Orgel L"),
        LuTTFixture(id: 502, name: "Orgel R"),
        LuTTFixture(id: 601, name: "Evos W3", instances: 8),
        LuTTFixture(id: 701, name: "OPUS SP5"),
        LuTTFixture(id: 702, name: "OPUS SP5"),
        LuTTFixture(id: 703, name: "OPUS SP5"),
        LuTTFixture(id: 704, name: "OPUS SP5"),
        LuTTFixture(id: 801, name: "Evos W7"),
        LuTTFixture(id: 802, name: "Evos W7"),
    ]

    public static func fixture(_ id: Int) -> LuTTFixture? { fixtures.first { $0.id == id } }

    /// Gruppen, die abgefragt werden. Bekannt ist nur Gruppe 1 "Evos W7" (Magic Sheet am grandMA3).
    public static let groupRange = 1...12
    public static let groupNames: [Int: String] = [1: "Evos W7"]

    /// Das Magic Sheet "MagicSheet #2" der AG: Orgel oben links und rechts, vier Kopfbeleuchter mit der Gruppe Evos W7 in der Mitte,
    /// unten je drei Geraete, alle sechs auf einer Linie (gleiches y). Positionen nach dem Foto vom Pult.
    public static let magicSheet: [SheetTile] = [
        SheetTile(.fixture(501), "Orgel L", x: 0.17, y: 0.20),
        SheetTile(.fixture(101), "OPUS SP5 FC", x: 0.29, y: 0.27),
        SheetTile(.fixture(102), "OPUS S5", x: 0.385, y: 0.27),
        SheetTile(.group(1), "Evos W7", x: 0.475, y: 0.27),
        SheetTile(.fixture(103), "OPUS S5", x: 0.565, y: 0.27),
        SheetTile(.fixture(104), "OPUS SP5 FC", x: 0.66, y: 0.27),
        SheetTile(.fixture(502), "Orgel R", x: 0.81, y: 0.20),
        SheetTile(.fixture(704), "OPUS SP5", x: 0.09, y: 0.72),
        SheetTile(.fixture(802), "Evos W7", x: 0.18, y: 0.72),
        SheetTile(.fixture(703), "OPUS SP5", x: 0.27, y: 0.72),
        SheetTile(.fixture(702), "OPUS SP5", x: 0.73, y: 0.72),
        SheetTile(.fixture(801), "Evos W7", x: 0.82, y: 0.72),
        SheetTile(.fixture(701), "OPUS SP5", x: 0.91, y: 0.72),
    ]

    /// Alle Objekte, die ein Durchlauf der Patch-Abfrage prueft: Fixtures des Patches (auch die auf dem Sheet) und Gruppen.
    public static var probeList: [LuTTObject] {
        fixtures.map { .fixture($0.id) } + groupRange.map { .group($0) }
    }
}

/// Befehlsfolge fuer "Fixture 101 + 102 + 103 Enter": Tastennamen relativ zu `/chimp/programmer/keypad/`.
public func selectionKeys(_ objects: [LuTTObject]) -> [String] {
    guard let first = objects.first else { return [] }
    var keys = [first.key]
    for (i, o) in objects.enumerated() {
        if i > 0 {
            keys.append("plus")
            // Wechselt die Art (Fixture zu Gruppe), kommt die Taste der neuen Art vor die Nummer.
            if o.key != objects[i - 1].key { keys.append(o.key) }
        }
        keys.append(contentsOf: String(o.number).map(String.init))
    }
    keys.append("enter")
    return keys
}
