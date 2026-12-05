import Foundation

public struct ConsoleCapabilities: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let commandLine = ConsoleCapabilities(rawValue: 1 << 0)
    public static let faders = ConsoleCapabilities(rawValue: 1 << 1)
    public static let keys = ConsoleCapabilities(rawValue: 1 << 2)
    public static let encoders = ConsoleCapabilities(rawValue: 1 << 3)
    public static let feedback = ConsoleCapabilities(rawValue: 1 << 4)
}

/// Herstelleruebergreifende Aktionen der Oberflaeche. Werte der Fader sind normiert 0...1.
public enum ConsoleAction: Equatable, Sendable {
    case command(String)
    case fader(page: Int, number: Int, value: Double)
    case key(page: Int, number: Int, pressed: Bool)

    var requiredCapability: ConsoleCapabilities {
        switch self {
        case .command: .commandLine
        case .fader: .faders
        case .key: .keys
        }
    }
}

public enum ConsoleFeedback: Equatable, Sendable {
    case fader(page: Int, number: Int, value: Double)
    case key(page: Int, number: Int, pressed: Bool)
    case unrecognized(OSCMessage)
}

public enum AdapterError: Error, Equatable {
    case unsupported
    case invalidArgument(String)
}

/// Herstellerlogik lebt nur hier: Aktion -> OSC und OSC -> Rueckmeldung. Kein I/O.
public protocol ConsoleAdapter: Sendable {
    var id: String { get }
    var displayName: String { get }
    var capabilities: ConsoleCapabilities { get }
    func messages(for action: ConsoleAction) throws -> [OSCMessage]
    func feedback(from message: OSCMessage) -> ConsoleFeedback
}

extension ConsoleAdapter {
    func checkSupport(_ action: ConsoleAction) throws {
        guard capabilities.contains(action.requiredCapability) else { throw AdapterError.unsupported }
    }
}
