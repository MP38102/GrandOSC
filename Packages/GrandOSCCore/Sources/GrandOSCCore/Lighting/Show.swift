import Foundation

/// Komplette Show: Patch mit Profilen und Gruppen, Szenen, Super Scenes, Tempo. Laufzeitzustand (laufende Szenen, Master) gehoert nicht dazu.
public struct LightShow: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version = LightShow.currentVersion
    public var name: String
    public var patch: Patch
    public var scenes: [LightScene]
    public var supers: [SuperScene]
    public var bpm: Double

    public init(name: String, patch: Patch, scenes: [LightScene], supers: [SuperScene], bpm: Double) {
        self.name = name
        self.patch = patch
        self.scenes = scenes
        self.supers = supers
        self.bpm = bpm
    }
}

public enum ShowError: Error, Equatable {
    case unreadable(String)
    case newerVersion(Int)
}

public extension LightingEngine {
    func makeShow(name: String) -> LightShow {
        LightShow(name: name, patch: patch, scenes: scenes.values.sorted { ($0.bank, $0.name) < ($1.bank, $1.name) }, supers: supers.values.sorted { $0.name < $1.name }, bpm: clock.bpm)
    }

    /// Ersetzt Patch, Szenen und Tempo. Laufende Szenen werden gestoppt.
    mutating func load(_ show: LightShow, at now: Double) {
        stopAll()
        patch = show.patch
        scenes = Dictionary(uniqueKeysWithValues: show.scenes.map { ($0.id, $0) })
        supers = Dictionary(uniqueKeysWithValues: show.supers.map { ($0.id, $0) })
        groupLevels = [:]
        flashing = []
        solo = []
        clock.setBPM(show.bpm, at: now)
    }
}

public enum ShowFile {
    public static func encode(_ show: LightShow) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(show)
    }

    public static func decode(_ data: Data) throws -> LightShow {
        struct Peek: Decodable { var version: Int }
        do {
            if let v = try? JSONDecoder().decode(Peek.self, from: data).version, v > LightShow.currentVersion { throw ShowError.newerVersion(v) }
            return try JSONDecoder().decode(LightShow.self, from: data)
        } catch let e as ShowError { throw e } catch { throw ShowError.unreadable("\(error)") }
    }

    /// Schreibt atomar. Eine vorhandene Datei bleibt als `.bak` erhalten.
    public static func save(_ show: LightShow, to url: URL) throws {
        let data = try encode(show)
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            let bak = url.appendingPathExtension("bak")
            try? fm.removeItem(at: bak)
            try? fm.copyItem(at: url, to: bak)
        }
        try data.write(to: url, options: .atomic)
    }

    public static func load(from url: URL) throws -> LightShow { try decode(Data(contentsOf: url)) }
}
