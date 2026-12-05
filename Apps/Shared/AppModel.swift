import SwiftUI
import GrandOSCCore

@MainActor
@Observable
final class AppModel {
    // Eingaben
    var host = "192.168.0.10"
    var portText = "8000"
    var listenPortText = ""
    var demoMode = true

    // Fester Belegungsvorschlag fuer den ersten Test
    let page = 1
    let faderNumber = 201
    let keyNumber = 101

    // Zustand
    private(set) var connection: ConnectionState = .disconnected
    private(set) var faderValue = 0.0
    private(set) var faderConfirmed: Double?
    private(set) var keyPressed = false
    private(set) var keyConfirmed: Bool?
    private(set) var lastError: String?
    private(set) var log: [String] = []

    private var session: ConsoleSession?
    private var mock: MockConsoleServer?
    private var tasks: [Task<Void, Never>] = []
    private var lastSentFader: Int32?

    var isActive: Bool { connection != .disconnected }

    var statusText: String {
        switch connection {
        case .disconnected: "Getrennt"
        case .connecting(let n): n > 1 ? "Verbinde (Versuch \(n))" : "Verbinde"
        case .connected: demoMode ? "Verbunden mit Mock-Pult" : "Transport bereit"
        case .lost(let s, _): "Verbindung verloren, neuer Versuch in \(String(format: "%.1f", s)) s"
        }
    }

    var statusColor: Color {
        switch connection {
        case .disconnected: Theme.textMuted
        case .connecting: Theme.warning
        case .connected: Theme.ok
        case .lost: Theme.error
        }
    }

    func connect() async {
        guard session == nil else { return }
        lastError = nil
        var targetHost = host
        var targetPort = UInt16(portText) ?? 0
        if demoMode {
            let server = MockConsoleServer()
            do {
                targetPort = try await server.start()
            } catch {
                lastError = "Mock-Pult startet nicht: \(error)"
                return
            }
            targetHost = "127.0.0.1"
            mock = server
        } else if targetPort == 0 {
            lastError = "Ungueltiger Port"
            return
        }
        let listen = UInt16(listenPortText)
        let h = targetHost, p = targetPort
        let manager = ConnectionManager(livenessTimeout: nil) {
            UDPTransport(host: h, port: p, listenPort: listen)
        }
        let s = ConsoleSession(adapter: GrandMA3Adapter(), connection: manager)
        session = s

        tasks.append(Task { [weak self] in
            for await state in manager.stateUpdates {
                self?.connection = state
                self?.append("Status: \(state)")
            }
        })
        tasks.append(Task { [weak self] in
            for await fb in s.feedback { self?.apply(fb) }
        })
        await s.start()
    }

    func disconnect() async {
        await session?.stop()
        await mock?.stop()
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        session = nil
        mock = nil
        connection = .disconnected
        faderConfirmed = nil
        keyConfirmed = nil
        lastSentFader = nil
    }

    func setFader(_ value: Double) {
        faderValue = min(max(value, 0), 1)
        let step = Int32((faderValue * 100).rounded())
        guard step != lastSentFader else { return }
        lastSentFader = step
        send(.fader(page: page, number: faderNumber, value: faderValue))
    }

    func setKey(_ pressed: Bool) {
        guard pressed != keyPressed else { return }
        keyPressed = pressed
        send(.key(page: page, number: keyNumber, pressed: pressed))
    }

    private func send(_ action: ConsoleAction) {
        guard let session else { return }
        Task { [weak self] in
            do {
                try await session.perform(action)
            } catch {
                self?.lastError = "Senden fehlgeschlagen: \(error)"
            }
        }
    }

    private func apply(_ fb: ConsoleFeedback) {
        switch fb {
        case .fader(let p, let n, let v) where p == page && n == faderNumber:
            faderConfirmed = v
        case .key(let p, let n, let down) where p == page && n == keyNumber:
            keyConfirmed = down
        default:
            append("Rueckmeldung: \(fb)")
        }
    }

    private func append(_ line: String) {
        log.append(line)
        if log.count > 50 { log.removeFirst(log.count - 50) }
    }
}
