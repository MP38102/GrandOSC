import Foundation
import Testing
@testable import GrandOSCCore

private let adapter = GrandMA3RuntimeAdapter(receivePort: nil)

private func feed(_ messages: [OSCMessage], into state: inout ConsoleState) -> Set<StateChange> {
    var changes: Set<StateChange> = []
    // Ueber den Codec, damit auch die Leitungsform geprueft ist.
    for m in messages {
        let decoded = try! OSCCodec.decode(OSCCodec.encode(m))
        changes.formUnion(state.apply(adapter.feedback(from: decoded)))
    }
    return changes
}

@Test func runtimePhasesFollowConnectionSequence() {
    var state = ConsoleState()
    #expect(state.phase == .waitingForRuntime)
    _ = feed([OSCMessage("/cmd", [.string("OK: Clear")])], into: &state)
    #expect(state.phase == .feedbackReceived)
    #expect(state.history == ["OK: Clear"])
    #expect(!state.runtimeAlive())
    _ = feed(MockRuntime().handle(OSCMessage("/gosc/hello", [.int(1), .int(0)])), into: &state)
    #expect(state.phase == .connected)
    #expect(state.runtimeVersion == MockRuntime.version)
    #expect(state.runtimeAlive())
}

@Test func snapshotFillsState() {
    var state = ConsoleState()
    let changes = feed(MockRuntime().handle(OSCMessage("/gosc/refresh")), into: &state)
    #expect(!changes.contains(.needsRefresh))
    #expect(state.executors.count == 60)
    let e = state.executors[ExecutorID(page: 1, number: 201)]
    #expect(e?.name == "SIM Szene 201")
    #expect(e?.color == ConsoleColor(rgb: 0x20C0B0))
    #expect(state.executors[ExecutorID(page: 1, number: 215)]?.assigned == false)
    #expect(state.slots[.group]?.count == 8)
    #expect(state.slots[.layout]?.count == 2)
    #expect(state.layout?.complete == true)
    #expect(state.layout?.cells.count == 100)
    #expect(state.layout?.cells[12]?.label == "212")
    #expect(state.prompt == "Admin[SIM]>")
}

@Test func lostPacketAsksForRefresh() {
    var messages = MockRuntime().handle(OSCMessage("/gosc/refresh"))
    messages.remove(at: 5)
    var state = ConsoleState()
    #expect(feed(messages, into: &state).contains(.needsRefresh))
}

@Test func newRuntimeSessionDropsOldData() {
    var state = ConsoleState()
    let first = MockRuntime(session: 1)
    _ = feed(first.handle(OSCMessage("/gosc/hello")) + first.handle(OSCMessage("/gosc/refresh")), into: &state)
    #expect(!state.executors.isEmpty)
    _ = feed(MockRuntime(session: 2).handle(OSCMessage("/gosc/hello")), into: &state)
    #expect(state.executors.isEmpty)
    #expect(state.layout == nil)
}

@Test func runtimeAdapterBuildsCommands() throws {
    #expect(try adapter.messages(for: .playback(page: 1, number: 201, command: .go))
            == [OSCMessage("/cmd", [.string("Go+ Page 1.201")])])
    #expect(try adapter.messages(for: .recallPreset(3)) == [OSCMessage("/cmd", [.string("At Preset 21.3")])])
    #expect(try adapter.messages(for: .recallGroup(5)) == [OSCMessage("/cmd", [.string("SelectFixtures Group 5")])])
    #expect(try adapter.messages(for: .selectFixtures((1...25).map(String.init))).count == 2)
    #expect(throws: AdapterError.self) { try adapter.messages(for: .selectFixtures(["1; Delete"])) }
    #expect(try adapter.messages(for: .runtime(.loadLayout(slot: 2))) == [OSCMessage("/gosc/layout", [.int(2)])])
    #expect(throws: AdapterError.self) { try GrandMA3Adapter().messages(for: .runtime(.refresh)) }
    #expect(throws: AdapterError.self) { try EosAdapter().messages(for: .recallGroup(1)) }
}

@Test func runtimeParserRejectsBrokenMessages() {
    for m in [OSCMessage("/gosc/exec", [.int(1)]), OSCMessage("/gosc/cells", [.int(1), .int(2)]),
              OSCMessage("/gosc/pong", [.int(99), .int(1), .string("x")]), OSCMessage("/gosc/nix")] {
        #expect(adapter.feedback(from: m) == .unrecognized(m))
    }
}

@Test func codecSkipsUnusedTypes() throws {
    var data = Data("/a\0\0,bNi\0\0\0\0".utf8)
    data.append(contentsOf: [0, 0, 0, 3, 1, 2, 3, 0, 0, 0, 0, 7])
    #expect(try OSCCodec.decode(data) == OSCMessage("/a", [.int(7)]))
}

@Test func widgetIndexFindsOnlyAffectedWidgets() {
    let fader = UUID(), key = UUID(), other = UUID(), named = UUID()
    let index = WidgetIndex([(fader, .fader(page: 1, number: 201)), (key, .key(page: 1, number: 201)),
                             (other, .fader(page: 1, number: 202)), (named, .namedKey("go/btn"))])
    let exec = ExecutorState(id: ExecutorID(page: 1, number: 201), assigned: true, name: "A")
    #expect(Set(index.updates(for: .executor(exec)).map(\.id)) == [fader, key])
    #expect(index.updates(for: .fader(page: 1, number: 202, value: 0.5)).map(\.id) == [other])
    #expect(index.updates(for: .led(control: "go", on: true)).map(\.id) == [named])
    #expect(index.updates(for: .label(control: "go", text: "Go")).map(\.id) == [named])
}

/// Gesamtkette ueber echtes UDP im Loopback: zwei Ziele, zwei SIMULIERTE Server.
@Test func runtimeSessionOverTwoPorts() async throws {
    let runtime = MockRuntime()
    let console = MockConsoleServer(responder: runtime.responder)
    let plugin = MockConsoleServer(responder: runtime.responder)
    let consolePort = try await console.start()
    let pluginPort = try await plugin.start()
    let sim = GrandMA3RuntimeAdapter(receivePort: nil, runtimePort: pluginPort)
    let session = ConsoleSession(adapter: sim, connection: ConnectionManager(adapter: sim) {
        sim.defaultTransport.makeTransport(host: "127.0.0.1", port: consolePort)
    })
    await session.start()

    var state = ConsoleState()
    var iterator = session.feedback.makeAsyncIterator()
    while state.layout?.complete != true || state.executors.count < 60 {
        guard let fb = await iterator.next() else { break }
        state.apply(fb)
    }
    try await session.perform(.playback(page: 1, number: 201, command: .go))
    while state.executors[ExecutorID(page: 1, number: 201)]?.active != true {
        guard let fb = await iterator.next() else { break }
        state.apply(fb)
    }
    #expect(state.phase == .connected)
    let atConsole = await console.received.map(\.address)
    let atPlugin = await plugin.received.map(\.address)
    #expect(atConsole.allSatisfy { !$0.hasPrefix("/gosc/") })
    #expect(atPlugin.allSatisfy { $0.hasPrefix("/gosc/") })
    #expect(atConsole.contains("/cmd"))
    await session.stop()
    await console.stop()
    await plugin.stop()
}
