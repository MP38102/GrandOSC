import Foundation

/// Funktion eines DMX-Kanals. Herstellerneutral, die Zuordnung steht im Profil.
public enum ChannelFunction: String, Codable, Sendable, CaseIterable, Hashable {
    case dimmer, red, green, blue, white, amber, uv
    case pan, panFine, tilt, tiltFine
    case strobe, gobo, colorWheel, zoom, focus, speed, control, generic

    /// Farbkanaele, die ohne eigenen Dimmer vom Master skaliert werden.
    public var isEmitter: Bool {
        switch self {
        case .red, .green, .blue, .white, .amber, .uv: true
        default: false
        }
    }
}

public struct FixtureChannel: Codable, Sendable, Equatable {
    public var function: ChannelFunction
    public var defaultValue: UInt8
    public init(_ function: ChannelFunction, defaultValue: UInt8 = 0) {
        self.function = function
        self.defaultValue = defaultValue
    }
}

public struct FixtureProfile: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var manufacturer: String
    public var name: String
    public var channels: [FixtureChannel]
    public init(id: String, manufacturer: String, name: String, channels: [FixtureChannel]) {
        self.id = id
        self.manufacturer = manufacturer
        self.name = name
        self.channels = channels
    }
    public var channelCount: Int { channels.count }
    public var hasDimmer: Bool { channels.contains { $0.function == .dimmer } }
    public func index(of function: ChannelFunction) -> Int? { channels.firstIndex { $0.function == function } }
}

/// Kleine eingebaute Bibliothek. Die Daslight-Bibliothek (rund 20.000 Profile) ist damit NICHT ersetzt, siehe docs/DASLIGHT.md.
public enum FixtureLibrary {
    public static let builtIn: [FixtureProfile] = [
        FixtureProfile(id: "generic.dimmer", manufacturer: "Generic", name: "Dimmer 1 Kanal", channels: [.init(.dimmer)]),
        FixtureProfile(id: "generic.rgb", manufacturer: "Generic", name: "RGB 3 Kanal", channels: [.init(.red), .init(.green), .init(.blue)]),
        FixtureProfile(id: "generic.rgbd", manufacturer: "Generic", name: "RGB + Dimmer 4 Kanal", channels: [.init(.dimmer), .init(.red), .init(.green), .init(.blue)]),
        FixtureProfile(id: "generic.rgbw", manufacturer: "Generic", name: "RGBW 4 Kanal", channels: [.init(.red), .init(.green), .init(.blue), .init(.white)]),
        FixtureProfile(id: "generic.mover8", manufacturer: "Generic", name: "Mover 8 Kanal", channels: [
            .init(.pan), .init(.panFine), .init(.tilt), .init(.tiltFine), .init(.dimmer), .init(.strobe), .init(.colorWheel), .init(.gobo),
        ]),
    ]
    public static func profile(id: String) -> FixtureProfile? { builtIn.first { $0.id == id } }
}

/// Grenzen und Korrekturen je Geraet (Daslight: Bewegungs- und Dimmer-Limitierung, Invertieren, Tauschen).
public struct FixtureLimits: Codable, Sendable, Equatable {
    public var panMin = 0.0, panMax = 1.0
    public var tiltMin = 0.0, tiltMax = 1.0
    public var dimmerMin = 0.0, dimmerMax = 1.0
    public var invertPan = false, invertTilt = false, swapPanTilt = false
    public init() {}
}

public struct PatchedFixture: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var profileID: String
    /// 0-basiert, 0 bis 99 (Daslight: bis 100 Universen).
    public var universe: Int
    /// 1 bis 512
    public var address: Int
    public var limits = FixtureLimits()
    /// Lage fuer 2D- und 3D-Ansicht in Metern (x rechts, y hoch, z zum Publikum). Reine Darstellung.
    public var x = 0.0, y = 3.0, z = 0.0
    public init(id: UUID = UUID(), name: String, profileID: String, universe: Int, address: Int) {
        self.id = id
        self.name = name
        self.profileID = profileID
        self.universe = universe
        self.address = address
    }
}

public struct FixtureGroup: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var fixtureIDs: [UUID]
    public init(id: UUID = UUID(), name: String, fixtureIDs: [UUID]) {
        self.id = id
        self.name = name
        self.fixtureIDs = fixtureIDs
    }
}

public enum PatchError: Error, Equatable {
    case unknownProfile(String)
    case outOfRange
    case overlap(with: String)
}

public struct Patch: Codable, Sendable, Equatable {
    public static let maxUniverses = 100
    public private(set) var fixtures: [PatchedFixture] = []
    public var groups: [FixtureGroup] = []
    public var profiles: [FixtureProfile]

    public init(profiles: [FixtureProfile] = FixtureLibrary.builtIn) { self.profiles = profiles }

    public func profile(for fixture: PatchedFixture) -> FixtureProfile? { profiles.first { $0.id == fixture.profileID } }
    public func fixture(_ id: UUID) -> PatchedFixture? { fixtures.first { $0.id == id } }

    public func check(_ f: PatchedFixture, ignoring: UUID? = nil) throws {
        guard let p = profile(for: f) else { throw PatchError.unknownProfile(f.profileID) }
        guard (0..<Patch.maxUniverses).contains(f.universe), f.address >= 1, f.address + p.channelCount - 1 <= 512 else { throw PatchError.outOfRange }
        for o in fixtures where o.universe == f.universe && o.id != f.id && o.id != ignoring {
            guard let op = profile(for: o) else { continue }
            if f.address < o.address + op.channelCount && o.address < f.address + p.channelCount { throw PatchError.overlap(with: o.name) }
        }
    }

    public mutating func add(_ f: PatchedFixture) throws {
        try check(f)
        fixtures.append(f)
    }

    public mutating func update(_ f: PatchedFixture) throws {
        try check(f)
        if let i = fixtures.firstIndex(where: { $0.id == f.id }) { fixtures[i] = f }
    }

    public mutating func remove(_ id: UUID) {
        fixtures.removeAll { $0.id == id }
        for i in groups.indices { groups[i].fixtureIDs.removeAll { $0 == id } }
    }

    /// Naechste freie Startadresse fuer `channels` Kanaele im Universum, sonst nil.
    public func nextFreeAddress(universe: Int, channels: Int) -> Int? {
        var addr = 1
        let used = fixtures.filter { $0.universe == universe }.compactMap { f in profile(for: f).map { (f.address, f.address + $0.channelCount) } }.sorted { $0.0 < $1.0 }
        for (s, e) in used {
            if addr + channels <= s { return addr }
            addr = max(addr, e)
        }
        return addr + channels - 1 <= 512 ? addr : nil
    }
}
