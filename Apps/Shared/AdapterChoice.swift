import Foundation
import GrandOSCCore

/// Pult-Auswahl der App. Hier steht nur, welcher Adapter und welches Mock-Pult zu welcher Wahl gehoeren.
enum AdapterChoice: String, CaseIterable, Identifiable {
    case grandma3, eos, chimp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grandma3: "grandMA3"
        case .eos: "ETC Eos"
        case .chimp: "Infinity Chimp"
        }
    }

    var defaultPort: UInt16 {
        switch self {
        case .grandma3: 8000   // Beispielwert, am Pult frei waehlbar
        case .eos: 3032
        case .chimp: 8000
        }
    }

    var defaultListenPort: UInt16? {
        self == .chimp ? 9000 : nil
    }

    var usesTCP: Bool { self == .eos }

    func makeAdapter(demo: Bool, chimp: ChimpVariant = ChimpVariant()) -> any ConsoleAdapter {
        switch self {
        case .grandma3: GrandMA3Adapter(profile: demo ? .simulationDemo : .default)
        case .eos: EosAdapter(profile: EosProfile(pingInterval: 5, pingTimeout: 12))
        case .chimp: ChimpAdapter(profile: ChimpProfile(variant: chimp))
        }
    }

    /// SIMULATION: das passende Mock-Pult fuer den Demo-Modus.
    func makeMock() -> MockConsoleServer {
        switch self {
        case .grandma3: MockConsoleServer(kind: .udp, responder: MockResponders.grandMA3())
        case .eos: MockConsoleServer(kind: .tcp(framing: .lengthPrefixed), responder: MockResponders.eos())
        case .chimp: MockConsoleServer(kind: .udp, responder: MockResponders.chimp())
        }
    }
}
