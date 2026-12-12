import Foundation

public struct GridRect: Codable, Equatable, Hashable, Sendable {
    public var col: Int
    public var row: Int
    public var cols: Int
    public var rows: Int

    public init(col: Int, row: Int, cols: Int, rows: Int) {
        self.col = col; self.row = row; self.cols = cols; self.rows = rows
    }

    public func intersects(_ o: GridRect) -> Bool {
        col < o.col + o.cols && o.col < col + cols && row < o.row + o.rows && o.row < row + rows
    }

    public func fits(columns: Int, rows gridRows: Int) -> Bool {
        col >= 0 && row >= 0 && cols >= 1 && rows >= 1 && col + cols <= columns && row + rows <= gridRows
    }
}

public enum WidgetKind: String, Codable, CaseIterable, Sendable {
    case fader, button, toggle, encoder, label

    public var displayName: String {
        switch self {
        case .fader: "Fader"
        case .button: "Taste"
        case .toggle: "Schalter"
        case .encoder: "Encoder"
        case .label: "Label"
        }
    }

    public var defaultSize: (cols: Int, rows: Int) {
        switch self {
        case .fader: (1, 4)
        case .button: (2, 2)
        case .toggle: (2, 1)
        case .encoder: (2, 2)
        case .label: (3, 1)
        }
    }
}

/// Was ein Widget am Pult bedient. Die Adapter uebersetzen das in OSC.
public enum WidgetTarget: Codable, Equatable, Sendable {
    case none
    case fader(page: Int, number: Int)
    case key(page: Int, number: Int)
    case namedFader(String)
    case namedKey(String)
    case command(String)
    case encoderTurn(index: Int)
    /// Haengt ein Stueck an die lokale Kommandozeile (MA3: Ziffern und Schluesselwoerter).
    case cmdToken(String)
    /// Sendet die lokale Kommandozeile als ganzen Befehl und leert sie ("Please").
    case cmdEnter
    /// Leert die lokale Kommandozeile; ist sie leer, wird der Befehl gesendet (MA3: "Clear").
    case cmdClear(String)
    /// MA3-Encoder: relative Aenderung eines Attributs per Befehl, `step` Prozent je Raste.
    case attribute(String, step: Int)

    public var summary: String {
        switch self {
        case .none: "kein Ziel"
        case .fader(let p, let n): "Fader \(p)/\(n)"
        case .key(let p, let n): "Taste \(p)/\(n)"
        case .namedFader(let s): "Fader \(s)"
        case .namedKey(let s): "Taste \(s)"
        case .command(let s): "Befehl \(s)"
        case .encoderTurn(let i): "Encoder \(i)"
        case .cmdToken(let t): "Eingabe \(t)"
        case .cmdEnter: "Eingabe senden"
        case .cmdClear: "Eingabe loeschen"
        case .attribute(let a, _): "Attribut \(a)"
        }
    }

    public var isFaderLike: Bool {
        switch self {
        case .fader, .namedFader: true
        default: false
        }
    }

    /// Legt die gemeinsame Pultseite auf das Ziel. Seite 0 (Master) und benannte Ziele bleiben unveraendert.
    public func onSharedPage(_ page: Int?) -> WidgetTarget {
        guard let page, page >= 1 else { return self }
        switch self {
        case .fader(let p, let n) where p >= 1: return .fader(page: page, number: n)
        case .key(let p, let n) where p >= 1: return .key(page: page, number: n)
        default: return self
        }
    }

    // MARK: Aktionen

    public func action(forValue v: Double) -> ConsoleAction? {
        switch self {
        case .fader(let p, let n): .fader(page: p, number: n, value: v)
        case .namedFader(let s): .namedFader(name: s, value: v)
        default: nil
        }
    }

    public func action(pressed: Bool) -> ConsoleAction? {
        switch self {
        case .key(let p, let n): .key(page: p, number: n, pressed: pressed)
        case .namedKey(let s): .namedKey(name: s, pressed: pressed)
        default: nil
        }
    }

    public func action(turn delta: Int) -> ConsoleAction? {
        switch self {
        case .encoderTurn(let i): return .encoder(index: i, delta: delta)
        case .attribute(let name, let step):
            let amount = abs(delta) * max(step, 1)
            let sign = delta > 0 ? "+" : "-"
            return .command(name.isEmpty ? "At \(sign) \(amount)" : "Attribute \"\(name)\" At \(sign) \(amount)")
        default: return nil
        }
    }

    public func action(command: Bool) -> ConsoleAction? {
        if case .command(let s) = self, command { return .command(s) }
        return nil
    }

    // MARK: Rueckmeldung

    public enum Update: Equatable, Sendable {
        case value(Double)
        case pressed(Bool)
        case label(String)
        case color(ConsoleColor?)
        case executor(ExecutorState)
    }

    /// Ordnet eine Rueckmeldung dem Ziel zu. nil = betrifft dieses Ziel nicht.
    public func update(for fb: ConsoleFeedback) -> Update? {
        switch (self, fb) {
        case (.fader(let p, let n), .fader(let fp, let fn, let v)) where p == fp && n == fn:
            return .value(v)
        case (.key(let p, let n), .key(let fp, let fn, let down)) where p == fp && n == fn:
            return .pressed(down)
        case (.namedFader(let name), .value(let c, let v)) where name == c:
            return .value(v)
        case (.namedFader(let name), .label(let c, let t)) where name == c:
            return .label(t)
        case (.namedKey(let name), .led(let c, let on)) where name == c || name == c + "/btn":
            return .pressed(on)
        case (.namedKey(let name), .label(let c, let t)) where name.hasPrefix(c + "/"):
            return .label(t)
        case (.fader(let p, let n), .executor(let e)) where e.id == ExecutorID(page: p, number: n),
             (.key(let p, let n), .executor(let e)) where e.id == ExecutorID(page: p, number: n):
            return .executor(e)
        default:
            return nil
        }
    }
}

public struct PanelWidget: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var kind: WidgetKind
    public var title: String
    public var rect: GridRect
    public var target: WidgetTarget
    /// Nur Schalter mit Befehl: Text fuer "aus". Fehlt er, wird der Befehl erneut gesendet.
    public var offCommand: String?
    /// Nur Labels: zeigt den Verbindungsstatus statt Text.
    public var showsStatus: Bool
    /// Optionale MIDI-Belegung (Eingang und Rueckmeldung).
    public var midi: MIDIBinding?
    /// Nur Tasten: Ziel bei langem Druecken (zum Beispiel Pause neben Go). Mit Ziel loest ein kurzer Druck erst beim Loslassen aus.
    public var altTarget: WidgetTarget?

    public init(id: UUID = UUID(), kind: WidgetKind, title: String, rect: GridRect,
                target: WidgetTarget = .none, offCommand: String? = nil, showsStatus: Bool = false,
                midi: MIDIBinding? = nil, altTarget: WidgetTarget? = nil) {
        self.id = id; self.kind = kind; self.title = title; self.rect = rect
        self.target = target; self.offCommand = offCommand; self.showsStatus = showsStatus; self.midi = midi
        self.altTarget = altTarget
    }
}

public struct LayoutPage: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var widgets: [PanelWidget]
    /// Eigene Rastergroesse der Seite. Ohne Angabe gilt das Raster des Layouts.
    public var columns: Int?
    public var rows: Int?
    /// Ruhige Gruppenflaechen hinter Tastenblöcken (nur Darstellung, ohne Funktion).
    public var groups: [GridRect]?

    public init(id: UUID = UUID(), name: String, widgets: [PanelWidget] = [], columns: Int? = nil, rows: Int? = nil,
                groups: [GridRect]? = nil) {
        self.id = id; self.name = name; self.widgets = widgets
        self.columns = columns; self.rows = rows; self.groups = groups
    }
}

public enum LayoutError: Error, Equatable {
    case unsupportedVersion(Int)
    case invalid(String)
}

public struct ConsoleLayout: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var adapterID: String
    public var columns: Int
    public var rows: Int
    public var pages: [LayoutPage]

    public init(adapterID: String, columns: Int, rows: Int, pages: [LayoutPage]) {
        version = Self.currentVersion
        self.adapterID = adapterID
        self.columns = columns
        self.rows = rows
        self.pages = pages.isEmpty ? [LayoutPage(name: "Seite 1")] : pages
    }

    // MARK: Zugriff

    public func pageIndex(_ id: UUID) -> Int? { pages.firstIndex { $0.id == id } }

    public func widget(_ id: UUID) -> PanelWidget? {
        pages.lazy.flatMap { $0.widgets }.first { $0.id == id }
    }

    private func location(of widgetID: UUID) -> (page: Int, index: Int)? {
        for (pi, p) in pages.enumerated() {
            if let wi = p.widgets.firstIndex(where: { $0.id == widgetID }) { return (pi, wi) }
        }
        return nil
    }

    // MARK: Raster

    /// Rastergroesse einer Seite (eigene Angabe oder Layout-Raster).
    public func dimensions(ofPage pageID: UUID) -> (columns: Int, rows: Int) {
        guard let pi = pageIndex(pageID) else { return (columns, rows) }
        return (pages[pi].columns ?? columns, pages[pi].rows ?? rows)
    }

    public func canPlace(_ rect: GridRect, onPage pageID: UUID, ignoring: UUID? = nil) -> Bool {
        let d = dimensions(ofPage: pageID)
        guard rect.fits(columns: d.columns, rows: d.rows), let pi = pageIndex(pageID) else { return false }
        return !pages[pi].widgets.contains { $0.id != ignoring && $0.rect.intersects(rect) }
    }

    public func firstFreeRect(cols: Int, rows wantedRows: Int, onPage pageID: UUID) -> GridRect? {
        let d = dimensions(ofPage: pageID)
        guard cols <= d.columns, wantedRows <= d.rows else { return nil }
        for r in 0...(d.rows - wantedRows) {
            for c in 0...(d.columns - cols) {
                let rect = GridRect(col: c, row: r, cols: cols, rows: wantedRows)
                if canPlace(rect, onPage: pageID) { return rect }
            }
        }
        return nil
    }

    // MARK: Bearbeiten (nur im Edit Mode aufzurufen)

    /// Fuegt ein Widget mit Standardgroesse an der ersten freien Stelle ein.
    @discardableResult
    public mutating func addWidget(kind: WidgetKind, title: String? = nil, target: WidgetTarget = .none,
                                   toPage pageID: UUID) -> PanelWidget? {
        guard let pi = pageIndex(pageID) else { return nil }
        let size = kind.defaultSize
        // Passt die Standardgroesse nicht mehr, wird schrittweise verkleinert (bis 1x1).
        var found: GridRect?
        var c = size.cols, r = size.rows
        while found == nil {
            found = firstFreeRect(cols: c, rows: r, onPage: pageID)
            if found != nil { break }
            if c == 1 && r == 1 { break }
            if c >= r, c > 1 { c -= 1 } else if r > 1 { r -= 1 } else { c -= 1 }
        }
        guard let rect = found else { return nil }
        let w = PanelWidget(kind: kind, title: title ?? kind.displayName, rect: rect, target: target)
        pages[pi].widgets.append(w)
        return w
    }

    @discardableResult
    public mutating func move(_ widgetID: UUID, toCol col: Int, row: Int) -> Bool {
        guard let loc = location(of: widgetID) else { return false }
        var rect = pages[loc.page].widgets[loc.index].rect
        rect.col = col; rect.row = row
        guard canPlace(rect, onPage: pages[loc.page].id, ignoring: widgetID) else { return false }
        pages[loc.page].widgets[loc.index].rect = rect
        return true
    }

    @discardableResult
    public mutating func resize(_ widgetID: UUID, cols: Int, rows wantedRows: Int) -> Bool {
        guard let loc = location(of: widgetID) else { return false }
        var rect = pages[loc.page].widgets[loc.index].rect
        rect.cols = cols; rect.rows = wantedRows
        guard canPlace(rect, onPage: pages[loc.page].id, ignoring: widgetID) else { return false }
        pages[loc.page].widgets[loc.index].rect = rect
        return true
    }

    public mutating func update(_ widgetID: UUID, _ change: (inout PanelWidget) -> Void) {
        guard let loc = location(of: widgetID) else { return }
        var w = pages[loc.page].widgets[loc.index]
        let rect = w.rect
        change(&w)
        w.rect = rect   // Position und Groesse nur ueber move und resize
        pages[loc.page].widgets[loc.index] = w
    }

    public mutating func removeWidget(_ widgetID: UUID) {
        guard let loc = location(of: widgetID) else { return }
        pages[loc.page].widgets.remove(at: loc.index)
    }

    @discardableResult
    public mutating func addPage(named name: String) -> LayoutPage {
        let p = LayoutPage(name: name)
        pages.append(p)
        return p
    }

    /// Die letzte Seite bleibt immer erhalten.
    @discardableResult
    public mutating func removePage(_ id: UUID) -> Bool {
        guard pages.count > 1, let i = pageIndex(id) else { return false }
        pages.remove(at: i)
        return true
    }

    public mutating func renamePage(_ id: UUID, to name: String) {
        if let i = pageIndex(id) { pages[i].name = name }
    }

    // MARK: Pruefung und JSON

    public func validate() throws {
        guard columns >= 1, rows >= 1 else { throw LayoutError.invalid("Raster leer") }
        guard !pages.isEmpty else { throw LayoutError.invalid("Keine Seite") }
        for p in pages {
            let d = dimensions(ofPage: p.id)
            for (i, w) in p.widgets.enumerated() {
                guard w.rect.fits(columns: d.columns, rows: d.rows) else {
                    throw LayoutError.invalid("\(w.title) liegt ausserhalb des Rasters")
                }
                for o in p.widgets[(i + 1)...] where o.rect.intersects(w.rect) {
                    throw LayoutError.invalid("\(w.title) ueberlappt \(o.title)")
                }
            }
        }
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(self)
    }

    public static func decode(_ data: Data) throws -> ConsoleLayout {
        struct Header: Decodable { var version: Int }
        let h = try JSONDecoder().decode(Header.self, from: data)
        guard h.version <= currentVersion else { throw LayoutError.unsupportedVersion(h.version) }
        let l = try JSONDecoder().decode(ConsoleLayout.self, from: data)
        try l.validate()
        return l
    }
}

/// Speichert ein Layout pro Adapter als JSON-Datei. Vor dem Ueberschreiben entsteht ein Backup,
/// hoechstens eines je `backupInterval` Sekunden, es bleiben die neuesten `keepBackups`.
public struct LayoutStore: Sendable {
    public let directory: URL
    public var backupInterval: TimeInterval
    public var keepBackups: Int

    public init(directory: URL, backupInterval: TimeInterval = 600, keepBackups: Int = 10) {
        self.directory = directory
        self.backupInterval = backupInterval
        self.keepBackups = keepBackups
    }

    public static func defaultDirectory() -> URL {
        #if os(iOS)
        // Dateien-App: Documents der App erscheint als ein Ordner "GrandOSC"; Layouts und Sicherungen liegen in "Layouts".
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Layouts", isDirectory: true)
        #else
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("GrandOSC", isDirectory: true)
        #endif
    }

    public func url(adapterID: String, compact: Bool) -> URL {
        directory.appendingPathComponent("layout-\(adapterID)-\(compact ? "compact" : "regular").json")
    }

    var backupDirectory: URL { directory.appendingPathComponent("Backups", isDirectory: true) }

    private func backupPrefix(adapterID: String, compact: Bool) -> String {
        "layout-\(adapterID)-\(compact ? "compact" : "regular")-"
    }

    public func save(_ layout: ConsoleLayout, compact: Bool, now: Date = Date()) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let target = url(adapterID: layout.adapterID, compact: compact)
        let new = try layout.encoded()
        if let old = try? Data(contentsOf: target), old != new {
            try? backUp(old, adapterID: layout.adapterID, compact: compact, now: now)
        }
        try new.write(to: target, options: .atomic)
    }

    private func backUp(_ data: Data, adapterID: String, compact: Bool, now: Date) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        let existing = backups(adapterID: adapterID, compact: compact)
        if let newest = existing.first, now.timeIntervalSince(newest.date) < backupInterval { return }
        let stamp = Int(now.timeIntervalSince1970)
        let name = backupPrefix(adapterID: adapterID, compact: compact) + "\(stamp).json"
        try data.write(to: backupDirectory.appendingPathComponent(name), options: .atomic)
        for old in backups(adapterID: adapterID, compact: compact).dropFirst(keepBackups) {
            try? fm.removeItem(at: old.url)
        }
    }

    public struct Backup: Equatable, Sendable {
        public let url: URL
        public let date: Date
    }

    /// Backups dieses Layouts, neueste zuerst.
    public func backups(adapterID: String, compact: Bool) -> [Backup] {
        let prefix = backupPrefix(adapterID: adapterID, compact: compact)
        let files = (try? FileManager.default.contentsOfDirectory(at: backupDirectory, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { f -> Backup? in
            let n = f.deletingPathExtension().lastPathComponent
            guard f.pathExtension == "json", n.hasPrefix(prefix), let t = TimeInterval(n.dropFirst(prefix.count)) else { return nil }
            return Backup(url: f, date: Date(timeIntervalSince1970: t))
        }.sorted { $0.date > $1.date }
    }

    /// Liest ein Backup. Gibt nil zurueck, wenn es nicht lesbar oder nicht gueltig ist.
    public func loadBackup(_ backup: Backup) -> ConsoleLayout? {
        guard let data = try? Data(contentsOf: backup.url) else { return nil }
        return try? ConsoleLayout.decode(data)
    }

    /// Laedt das gespeicherte Layout. Ist die Datei kaputt, wird sie zur Seite gelegt (`.broken`) und nil geliefert.
    public func load(adapterID: String, compact: Bool) -> ConsoleLayout? {
        let u = url(adapterID: adapterID, compact: compact)
        guard let data = try? Data(contentsOf: u) else { return nil }
        if let l = try? ConsoleLayout.decode(data) { return l }
        try? FileManager.default.removeItem(at: u.appendingPathExtension("broken"))
        try? FileManager.default.moveItem(at: u, to: u.appendingPathExtension("broken"))
        return nil
    }
}
