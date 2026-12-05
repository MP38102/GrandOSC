import Testing
import Foundation
@testable import GrandOSCCore

/// Steuerbarer Fake-Transport fuer Verbindungslogik ohne Netzwerk.
private final class FakeTransport: OSCTransport, @unchecked Sendable {
    let events: AsyncStream<TransportEvent>
    let continuation: AsyncStream<TransportEvent>.Continuation
    let failStart: Bool
    init(failStart: Bool) {
        self.failStart = failStart
        (events, continuation) = AsyncStream.makeStream()
    }
    func start() async throws {
        if failStart { throw TransportError.failed("fake") }
    }
    func send(_ data: Data) async throws {}
    func stop() { continuation.finish() }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> Int { lock.lock(); defer { lock.unlock() }; n += 1; return n }
}

private func waitFor(_ timeout: Double = 3, _ cond: @escaping @Sendable () async -> Bool) async -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        if await cond() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

@Test func managerRetriesUntilTransportWorks() async {
    let counter = Counter()
    let mgr = ConnectionManager(backoff: Backoff(base: 0.02, factor: 2, maximum: 0.1)) {
        FakeTransport(failStart: counter.next() < 3)   // Versuche 1 und 2 scheitern
    }
    await mgr.connect()
    let ok = await waitFor { await mgr.state == .connected }
    #expect(ok)
    await mgr.disconnect()
    #expect(await mgr.state == .disconnected)
}

@Test func managerDisconnectStopsRetrying() async {
    let counter = Counter()
    let mgr = ConnectionManager(backoff: Backoff(base: 0.02, factor: 1, maximum: 0.02)) {
        _ = counter.next()
        return FakeTransport(failStart: true)
    }
    await mgr.connect()
    _ = await waitFor { counter.next() > 3 }
    await mgr.disconnect()
    let before = counter.next()
    try? await Task.sleep(for: .milliseconds(150))
    let after = counter.next()
    #expect(after == before + 1)   // kein weiterer Versuch nach disconnect
    #expect(await mgr.state == .disconnected)
}

@Test func managerSendRequiresConnection() async {
    let mgr = ConnectionManager { FakeTransport(failStart: false) }
    await #expect(throws: TransportError.notStarted) { try await mgr.send(OSCMessage("/a")) }
}

@Test func managerLivenessTimeoutMarksLost() async {
    let mgr = ConnectionManager(backoff: Backoff(base: 5, factor: 1, maximum: 5), liveness: .silenceIsLoss(timeout: 0.05)) {
        FakeTransport(failStart: false)
    }
    await mgr.connect()
    let lost = await waitFor {
        if case .lost = await mgr.state { return true }
        return false
    }
    #expect(lost)
    await mgr.disconnect()
}

// MARK: Loopback mit echtem UDP (Network.framework), gegen das Mock-Pult (SIMULATION)

@Test func loopbackEchoThroughMockConsole() async throws {
    let server = MockConsoleServer()
    let port = try await server.start()
    let session = ConsoleSession(
        adapter: GrandMA3Adapter(profile: .simulationDemo),
        connection: ConnectionManager { UDPTransport(host: "127.0.0.1", port: port) }
    )
    await session.start()
    let connected = await waitFor { await session.connection.state == .connected }
    #expect(connected)

    try await session.perform(.fader(page: 1, number: 201, value: 0.75))
    try await session.perform(.key(page: 1, number: 101, pressed: true))
    try await session.perform(.command("Go+ Executor 1.1"))

    let arrived = await waitFor { await server.received.count == 3 }
    #expect(arrived)
    let got = await server.received
    #expect(got[0] == OSCMessage("/Page1/Fader201", [.int(75)]))
    #expect(got[1] == OSCMessage("/Page1/Key101", [.int(1)]))
    #expect(got[2] == OSCMessage("/cmd", [.string("Go+ Executor 1.1")]))

    var feedback: [ConsoleFeedback] = []
    for await f in session.feedback {
        feedback.append(f)
        if feedback.count == 2 { break }
    }
    // Mock antwortet im dokumentierten Objektformat (sif, sis), Bindung macht daraus Fader und Taste
    #expect(feedback == [.fader(page: 1, number: 201, value: 0.75), .key(page: 1, number: 101, pressed: true)])

    await session.stop()
    await server.stop()
}

@Test func transportReceivesOnListenPort() async throws {
    let t = UDPTransport(host: "127.0.0.1", port: 9, listenPort: 0)
    try await t.start()
    guard let lp = t.actualListenPort else { Issue.record("kein Listen-Port"); return }
    let sender = UDPTransport(host: "127.0.0.1", port: lp)
    try await sender.start()
    try await sender.send(OSCCodec.encode(OSCMessage("/ping", [.int(1)])))
    var received: Data?
    for await e in t.events {
        if case .received(let d) = e { received = d; break }
    }
    #expect(received.flatMap { try? OSCCodec.decode($0) } == OSCMessage("/ping", [.int(1)]))
    t.stop(); sender.stop()
}
