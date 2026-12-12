import Foundation

/// Einmal je Layout gebaut: Rueckmeldung -> betroffene Widgets, ohne alle Widgets zu durchlaufen.
public struct WidgetIndex: Sendable {
    private enum Key: Hashable {
        case fader(Int, Int), key(Int, Int), executor(Int, Int), namedFader(String), namedKey(String)
    }

    private var entries: [Key: [(id: UUID, target: WidgetTarget)]] = [:]

    public init(_ widgets: [(id: UUID, target: WidgetTarget)]) {
        for w in widgets {
            let keys: [Key] = switch w.target {
            case .fader(let p, let n): [.fader(p, n), .executor(p, n)]
            case .key(let p, let n): [.key(p, n), .executor(p, n)]
            case .namedFader(let s): [.namedFader(s)]
            case .namedKey(let s): [.namedKey(s)]
            default: []
            }
            for k in keys { entries[k, default: []].append(w) }
        }
    }

    public func updates(for feedback: ConsoleFeedback) -> [(id: UUID, update: WidgetTarget.Update)] {
        candidates(for: feedback).compactMap { w in
            w.target.update(for: feedback).map { (w.id, $0) }
        }
    }

    private func candidates(for feedback: ConsoleFeedback) -> [(id: UUID, target: WidgetTarget)] {
        let keys: [Key] = switch feedback {
        case .fader(let p, let n, _): [.fader(p, n)]
        case .key(let p, let n, _): [.key(p, n)]
        case .executor(let e): [.executor(e.id.page, e.id.number)]
        case .value(let c, _): [.namedFader(c)]
        case .led(let c, _): [.namedKey(c), .namedKey(c + "/btn")]
        // Tastenbeschriftungen gelten fuer alles unterhalb des Namens (`name.hasPrefix(c + "/")`).
        case .label(let c, _): [.namedFader(c)] + entries.keys.filter {
            if case .namedKey(let s) = $0 { s.hasPrefix(c + "/") } else { false }
        }
        default: []
        }
        return keys.flatMap { entries[$0] ?? [] }
    }
}
