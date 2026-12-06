import Foundation

/// Sicherung der Einstellungen und Belegungen (Verbindung, Sektion, MIDI- und Tastatur-Mapping) als JSON-Datei.
/// Layouts haben eigene Sicherungen im LayoutStore.
public struct SettingsBackup: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var created: Date
    public var adapterID: String
    public var host: String
    public var port: String
    public var listenPort: String
    public var section: String?
    public var midiMap: [String: MIDIKey]
    public var keyMap: [String: String]

    public init(adapterID: String, host: String, port: String, listenPort: String, section: String?,
                midiMap: [String: MIDIKey], keyMap: [String: String], created: Date = Date()) {
        self.version = Self.currentVersion; self.created = created
        self.adapterID = adapterID; self.host = host; self.port = port; self.listenPort = listenPort
        self.section = section; self.midiMap = midiMap; self.keyMap = keyMap
    }

    public enum BackupError: Error, Equatable { case unreadable, newerVersion(Int), unknownAdapter(String) }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return try e.encode(self)
    }

    /// Liest eine Sicherung und prueft Version und Pult-Kennung gegen die bekannten Adapter.
    public static func decode(_ data: Data, knownAdapters: [String]) throws -> SettingsBackup {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let b = try? d.decode(SettingsBackup.self, from: data) else { throw BackupError.unreadable }
        guard b.version <= currentVersion else { throw BackupError.newerVersion(b.version) }
        guard knownAdapters.contains(b.adapterID) else { throw BackupError.unknownAdapter(b.adapterID) }
        return b
    }
}
