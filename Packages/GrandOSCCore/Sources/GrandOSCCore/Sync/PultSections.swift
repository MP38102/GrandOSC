import Foundation

/// Sektion eines grandMA3 full-size, die ein einzelnes Geraet zeigt. Drei Geraete bilden zusammen ein Pult.
public enum PultSection: String, Codable, CaseIterable, Sendable {
    case left, middle, right

    public var title: String {
        switch self {
        case .left: "Links: Executors 1 bis 5"
        case .middle: "Mitte: Executors 6 bis 15"
        case .right: "Rechts: Programmer"
        }
    }

    /// Ausschnitt der Pultseite: Seitenname und Spaltenbereich im Raster der Seite.
    public struct Viewport: Equatable, Sendable {
        public var pageName: String
        public var columns: Range<Int>
    }

    /// Nur fuer die grandMA3-Oberflaeche (Executors/Programmer, Raster 132 Spalten).
    public var viewport: Viewport {
        switch self {
        case .left: Viewport(pageName: "Executors", columns: 0..<46)
        case .middle: Viewport(pageName: "Executors", columns: 46..<132)
        case .right: Viewport(pageName: "Programmer", columns: 0..<132)
        }
    }
}

/// Zustand, den alle gekoppelten Geraete teilen. Nur der Host aendert ihn, alle anderen uebernehmen ihn.
public struct SharedPultState: Codable, Equatable, Sendable {
    public var revision: Int
    public var hostID: String
    /// Gemeinsame Executor-Seite des Pults (nicht die Panelauswahl eines Geraets).
    public var page: Int
    public var assignments: [String: PultSection]

    public init(revision: Int = 0, hostID: String, page: Int = 1, assignments: [String: PultSection] = [:]) {
        self.revision = revision; self.hostID = hostID; self.page = page; self.assignments = assignments
    }
}

public enum SyncMessage: Codable, Equatable, Sendable {
    case join(deviceID: String, section: PultSection)
    case requestPage(deviceID: String, page: Int)
    case state(SharedPultState)
    case rejected(deviceID: String, reason: String)
}

/// Reine Sync-Logik ohne Netzwerk. Der Transport (lokal per Bonjour oder Multipeer) liefert Nachrichten an
/// `receive` und verschickt die zurueckgegebenen. Jede Aenderung laeuft ueber den Host und bekommt eine
/// neue Revision, dadurch kann kein Geraet ungewollt den Stand eines anderen ueberschreiben.
public struct PultSyncNode: Sendable {
    public let deviceID: String
    public private(set) var state: SharedPultState
    public var isHost: Bool { state.hostID == deviceID }

    public init(deviceID: String, section: PultSection, asHost: Bool = false, hostID: String? = nil) {
        self.deviceID = deviceID
        let host = asHost ? deviceID : (hostID ?? "")
        var s = SharedPultState(hostID: host)
        if asHost { s.assignments[deviceID] = section }
        state = s
    }

    /// Ein Nutzer dieses Geraets blaettert die Executor-Seite. Host wendet an, andere fragen beim Host an.
    public mutating func localSetPage(_ page: Int) -> [SyncMessage] {
        guard page >= 1 else { return [] }
        if isHost { return [applyPage(page)] }
        return [.requestPage(deviceID: deviceID, page: page)]
    }

    public mutating func receive(_ message: SyncMessage) -> [SyncMessage] {
        switch message {
        case .join(let id, let section):
            guard isHost else { return [] }
            if let owner = state.assignments.first(where: { $0.value == section && $0.key != id }) {
                return [.rejected(deviceID: id, reason: "Sektion bereits von \(owner.key) belegt")]
            }
            state.assignments[id] = section
            state.revision += 1
            return [.state(state)]
        case .requestPage(let id, let page):
            guard isHost, page >= 1, state.assignments[id] != nil else { return [] }
            return [applyPage(page)]
        case .state(let s):
            guard !isHost, s.revision > state.revision || state.hostID.isEmpty else { return [] }
            state = s
            return []
        case .rejected:
            return []
        }
    }

    private mutating func applyPage(_ page: Int) -> SyncMessage {
        if page != state.page { state.page = page; state.revision += 1 }
        return .state(state)
    }
}
