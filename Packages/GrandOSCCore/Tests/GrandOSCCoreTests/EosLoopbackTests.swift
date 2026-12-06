import Testing
import Foundation
@testable import GrandOSCCore

private func waitFor(_ timeout: Double = 4, _ cond: @escaping @Sendable () async -> Bool) async -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        if await cond() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

// SIMULATION: Mock-Eos ueber echtes TCP auf Loopback. Beweist den Kern, nicht das Verhalten eines Pults.

@Test(arguments: [OSCFraming.lengthPrefixed, .slip])
func eosSessionOverTCPAgainstMock(framing: OSCFraming) async throws {
    let server = MockConsoleServer(kind: .tcp(framing: framing), responder: MockResponders.eos())
    let port = try await server.start()
    let adapter = EosAdapter(
        profile: EosProfile(faderBanks: [1: 10], pingInterval: 0.05, pingTimeout: 1),
        framing: framing)
    let session = ConsoleSession(
        adapter: adapter,
        connection: ConnectionManager(adapter: adapter) { TCPTransport(host: "127.0.0.1", port: port, framing: framing) })
    await session.start()
    #expect(await waitFor { await session.connection.state == .connected })

    try await session.perform(.command("Chan 1 At 50"))
    try await session.perform(.fader(page: 1, number: 2, value: 0.5))
    try await session.perform(.namedKey(name: "Go_0", pressed: true))

    // Handshake kommt zuerst, Pings laufen mit
    let ok = await waitFor {
        let r = await server.received
        return r.contains(OSCMessage("/eos/cmd", [.string("Chan 1 At 50#")]))
            && r.contains(OSCMessage("/eos/fader/1/2", [.float(0.5)]))
            && r.contains(OSCMessage("/eos/key/Go_0", [.float(1)]))
    }
    #expect(ok)
    let got = await server.received
    #expect(got.first == OSCMessage("/eos/fader/1/config/10"))
    #expect(got.contains { $0.address == "/eos/ping" })

    var saw: Set<String> = []
    for await f in session.feedback {
        if f == .heartbeat { saw.insert("pong") }
        if f == .consoleText("Chan 1 At 50#") { saw.insert("cmd") }
        if saw.count == 2 { break }
    }
    #expect(saw == ["pong", "cmd"])

    await session.stop()
    await server.stop()
}

@Test func eosPingTimeoutMarksConnectionLost() async throws {
    let server = MockConsoleServer(kind: .tcp(framing: .lengthPrefixed), responder: MockResponders.eos())
    let port = try await server.start()
    let adapter = EosAdapter(profile: EosProfile(pingInterval: 0.05, pingTimeout: 0.3))
    let mgr = ConnectionManager(adapter: adapter, backoff: Backoff(base: 5, factor: 1, maximum: 5)) {
        TCPTransport(host: "127.0.0.1", port: port)
    }
    await mgr.connect()
    #expect(await waitFor { await mgr.state == .connected })
    try? await Task.sleep(for: .milliseconds(600))
    #expect(await mgr.state == .connected)          // Pong kommt, bleibt verbunden

    await server.setResponding(false)               // stummes Pult
    #expect(await waitFor {
        if case .lost = await mgr.state { return true }
        return false
    })
    await mgr.disconnect()
    await server.stop()
}

@Test func tcpTransportReportsServerShutdown() async throws {
    let server = MockConsoleServer(kind: .tcp(framing: .slip), responder: MockResponders.eos())
    let port = try await server.start()
    let t = TCPTransport(host: "127.0.0.1", port: port, framing: .slip)
    try await t.start()
    try await t.send(OSCCodec.encode(OSCMessage("/eos/ping")))
    var sawPong = false
    for await e in t.events {
        if case .received = e { sawPong = true; break }
    }
    #expect(sawPong)
    await server.stop()
    var failed = false
    for await e in t.events {
        if case .failed = e { failed = true; break }
    }
    #expect(failed)
    t.stop()
}

@Test func tcpConnectToClosedPortThrows() async {
    let t = TCPTransport(host: "127.0.0.1", port: 1)
    await #expect(throws: TransportError.self) { try await t.start() }
    t.stop()
}

@Test func lastReceivedHeuristicTracksPeerActivity() async throws {
    let server = MockConsoleServer()   // MA3-Mock, UDP
    let port = try await server.start()
    let adapter = GrandMA3Adapter(profile: .simulationDemo)
    let mgr = ConnectionManager(adapter: adapter) { UDPTransport(host: "127.0.0.1", port: port) }
    await mgr.connect()
    #expect(await waitFor { await mgr.state == .connected })
    #expect(await mgr.peerActivity() == .never)
    try await mgr.send(try adapter.messages(for: .fader(page: 1, number: 201, value: 0.2))[0])
    #expect(await waitFor { await mgr.peerActivity() == .recent })
    #expect(await mgr.peerActivity(now: Date().addingTimeInterval(60)) == .stale)
    #expect(await mgr.state == .connected)   // Heuristik aendert den Zustand nie
    await mgr.disconnect()
    await server.stop()
}
