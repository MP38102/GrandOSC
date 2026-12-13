import Foundation
import GrandOSCCore

/// Pult-Auswahl der App. Hier steht nur, welcher Adapter und welches Mock-Pult zu welcher Wahl gehoeren.
enum AdapterChoice: String, CaseIterable, Identifiable {
    case grandma3, chimp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grandma3: "grandMA3"
        case .chimp: "Infinity Chimp"
        }
    }

    var defaultPort: UInt16 {
        switch self {
        case .grandma3: 8000   // Beispielwert, am Pult frei waehlbar
        case .chimp: 8000
        }
    }

    var defaultListenPort: UInt16? {
        switch self {
        case .chimp: 9000
        case .grandma3: nil
        }
    }

    var usesTCP: Bool { false }

    func makeAdapter(demo: Bool, chimp: ChimpVariant = ChimpVariant()) -> any ConsoleAdapter {
        switch self {
        case .grandma3: GrandMA3Adapter(profile: demo ? .simulationDemo : .default)
        case .chimp: ChimpAdapter(profile: ChimpProfile(variant: chimp))
        }
    }

    /// SIMULATION: das passende Mock-Pult fuer den Demo-Modus.
    func makeMock() -> MockConsoleServer {
        switch self {
        case .grandma3: MockConsoleServer(kind: .udp, responder: MockResponders.grandMA3())
        case .chimp: MockConsoleServer(kind: .udp, responder: MockResponders.chimp())
        }
    }
}
