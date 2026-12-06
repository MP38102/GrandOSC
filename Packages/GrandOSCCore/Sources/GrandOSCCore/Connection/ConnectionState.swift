import Foundation

/// Verbindungszustand. UDP ist verbindungslos: Bei Adaptern mit Ping (`LivenessPolicy.ping`) heisst
/// `connected` erst, wenn das Pult wirklich geantwortet hat. Davor `searching`, nach Timeout `noReply`.
/// Ohne Ping (grandMA3) heisst `connected` nur "Transport bereit".
public enum ConnectionState: Equatable, Sendable {
    case disconnected
    case connecting(attempt: Int)
    /// Transport steht, es wird gepingt, noch keine Antwort vom Pult.
    case searching
    /// Nach dem Timeout ohne Antwort. Es wird weiter gepingt, eine Antwort fuehrt zu `connected`.
    case noReply
    case connected
    case lost(retryIn: TimeInterval, attempt: Int)
}

public enum ConnectionEvent: Equatable, Sendable {
    case connectRequested
    case transportReady
    case transportFailed
    case livenessTimeout
    /// Vom Pult kam eine Nachricht (nur bei `awaitsReply`).
    case peerReplied
    /// Zeit fuer die erste Antwort ist abgelaufen (nur bei `awaitsReply`).
    case replyTimeout
    case retryTimerFired
    case disconnectRequested
}

public struct Backoff: Equatable, Sendable {
    public var base: TimeInterval
    public var factor: Double
    public var maximum: TimeInterval

    public init(base: TimeInterval = 0.5, factor: Double = 2, maximum: TimeInterval = 8) {
        self.base = base
        self.factor = factor
        self.maximum = maximum
    }

    public static let `default` = Backoff()

    /// Wartezeit vor Versuch `attempt + 1`, wenn Versuch `attempt` (ab 1) fehlgeschlagen ist.
    public func delay(afterAttempt attempt: Int) -> TimeInterval {
        let n = max(attempt, 1)
        return min(maximum, base * pow(factor, Double(n - 1)))
    }
}

/// Reiner Zustandsautomat ohne Seiteneffekte, vollstaendig testbar.
public struct ConnectionStateMachine: Sendable {
    public private(set) var state: ConnectionState = .disconnected
    public var backoff: Backoff
    /// true: `transportReady` fuehrt zu `searching`, erst `peerReplied` zu `connected`.
    public var awaitsReply: Bool

    public init(backoff: Backoff = .default, awaitsReply: Bool = false) {
        self.backoff = backoff
        self.awaitsReply = awaitsReply
    }

    @discardableResult
    public mutating func handle(_ event: ConnectionEvent) -> ConnectionState {
        switch (state, event) {
        case (_, .disconnectRequested):
            state = .disconnected
        case (.disconnected, .connectRequested):
            state = .connecting(attempt: 1)
        case (.connecting, .transportReady):
            state = awaitsReply ? .searching : .connected
        case (.searching, .peerReplied), (.noReply, .peerReplied):
            state = .connected
        case (.searching, .replyTimeout):
            state = .noReply
        case (.searching, .transportFailed), (.noReply, .transportFailed):
            state = .lost(retryIn: backoff.delay(afterAttempt: 1), attempt: 1)
        case (.connecting(let n), .transportFailed):
            state = .lost(retryIn: backoff.delay(afterAttempt: n), attempt: n)
        case (.connected, .transportFailed), (.connected, .livenessTimeout):
            state = .lost(retryIn: backoff.delay(afterAttempt: 1), attempt: 1)
        case (.lost(_, let n), .retryTimerFired):
            state = .connecting(attempt: n + 1)
        default:
            break
        }
        return state
    }
}
