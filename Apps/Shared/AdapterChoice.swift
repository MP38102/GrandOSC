import Foundation
import GrandOSCCore

/// Pult-Auswahl der App. Hier steht nur, welcher Adapter und welches Mock-Pult zu welcher Wahl gehoeren.
enum AdapterChoice: String, CaseIterable, Identifiable {
    case grandma3, chimp

    #if LUTTOSC
    /// LuTTOSC zeigt nur den Infinity Chimp zur Auswahl.
    static let allCases: [AdapterChoice] = [.chimp]
    #endif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grandma3: "grandMA3"
        case .chimp: "Infinity Chimp"
        }
    }

    var defaultPort: UInt16 { 8000 }   // grandMA3: frei waehlbar, Chimp: Standard laut Handbuch

    /// grandMA3 sendet die Rueckmeldung an den Port der OSC-Zeile, also denselben, auf den die App sendet.
    var defaultListenPort: UInt16? { self == .chimp ? 9000 : 8000 }

    func makeAdapter(demo: Bool, chimp: ChimpVariant = ChimpVariant(), runtime: Bool = false) -> any ConsoleAdapter {
        switch self {
        case .grandma3 where runtime: GrandMA3RuntimeAdapter(base: GrandMA3Adapter(profile: demo ? .simulationDemo : .default))
        case .grandma3: GrandMA3Adapter(profile: demo ? .simulationDemo : .default)
        case .chimp: ChimpAdapter(profile: ChimpProfile(variant: chimp))
        }
    }

    /// SIMULATION: das passende Mock-Pult fuer den Demo-Modus.
    func makeMock(runtime: Bool = false) -> MockConsoleServer {
        switch self {
        case .grandma3 where runtime: MockConsoleServer(kind: .udp, responder: MockRuntime().responder)
        case .grandma3: MockConsoleServer(kind: .udp, responder: MockResponders.grandMA3())
        case .chimp: MockConsoleServer(kind: .udp, responder: MockResponders.chimp())
        }
    }
}
