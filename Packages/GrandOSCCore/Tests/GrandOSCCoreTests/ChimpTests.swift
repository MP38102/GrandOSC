import Testing
import Foundation
@testable import GrandOSCCore

private let chimp = ChimpAdapter()

@Test func chimpKeysUseDocumentedPaths() throws {
    #expect(try chimp.messages(for: .namedKey(name: "fader/3/go", pressed: true)) == [OSCMessage("/chimp/fader/3/go", [.float(1)])])
    #expect(try chimp.messages(for: .namedKey(name: "fader/3/go", pressed: false)) == [OSCMessage("/chimp/fader/3/go", [.float(0)])])
    #expect(try chimp.messages(for: .namedKey(name: "executor/10/flash", pressed: true)).first?.address == "/chimp/executor/10/flash")
    #expect(try chimp.messages(for: .namedKey(name: "programmer/keypad/record", pressed: true)).first?.address == "/chimp/programmer/keypad/record")
    #expect(try chimp.messages(for: .namedKey(name: "programmer/blind/btn", pressed: true)).first?.address == "/chimp/programmer/blind/btn")
    #expect(try chimp.messages(for: .namedKey(name: "programmer/feature/select/color", pressed: true)).first?.address == "/chimp/programmer/feature/select/color")
    #expect(try chimp.messages(for: .namedKey(name: "programmer/encoder/2/btn", pressed: true)).first?.address == "/chimp/programmer/encoder/2/btn")
    #expect(try chimp.messages(for: .namedKey(name: "fader/page/next", pressed: true)).first?.address == "/chimp/fader/page/next")
    #expect(try chimp.messages(for: .namedKey(name: "virtual_executor/128/flash", pressed: true)).first?.address == "/chimp/virtual_executor/128/flash")
    #expect(try chimp.messages(for: .namedKey(name: "sync", pressed: true)).first?.address == "/chimp/sync")
}

@Test func chimpRejectsPathsNotInTheManual() {
    for bad in ["fader/0/go", "fader/31/go", "fader/1/value", "master/5/flash", "executor/11/flash",
                "virtual_executor/129/flash", "programmer/keypad/foo", "programmer/blind/led", "foo", "",
                "programmer/encoder/5/btn", "fader/page/last"] {
        #expect(throws: AdapterError.self) { try chimp.messages(for: .namedKey(name: bad, pressed: true)) }
    }
}

@Test func chimpFadersScaleToDocumentedRange() throws {
    #expect(try chimp.messages(for: .namedFader(name: "fader/30", value: 0.5)) == [OSCMessage("/chimp/fader/30/value", [.float(500)])])
    #expect(try chimp.messages(for: .namedFader(name: "master/4", value: 3)) == [OSCMessage("/chimp/master/4/value", [.float(1000)])])
    #expect(throws: AdapterError.self) { try chimp.messages(for: .namedFader(name: "master/5", value: 0)) }
    #expect(throws: AdapterError.self) { try chimp.messages(for: .namedFader(name: "executor/1", value: 0)) }
    // Seite/Nummer-Abbildung der Oberflaeche
    #expect(try chimp.messages(for: .fader(page: 1, number: 7, value: 1)).first?.address == "/chimp/fader/7/value")
    #expect(try chimp.messages(for: .fader(page: 2, number: 1, value: 1)).first?.address == "/chimp/master/1/value")
    #expect(try chimp.messages(for: .key(page: 2, number: 4, pressed: true)).first?.address == "/chimp/executor/4/flash")
    #expect(throws: AdapterError.self) { try chimp.messages(for: .fader(page: 9, number: 1, value: 1)) }
}

@Test func chimpNumberFormatAndRangeAreProfileSettings() throws {
    let a = ChimpAdapter(profile: ChimpProfile(numberFormat: .int, faderMax: 255))
    #expect(try a.messages(for: .namedFader(name: "fader/1", value: 1)) == [OSCMessage("/chimp/fader/1/value", [.int(255)])])
    #expect(try a.messages(for: .namedKey(name: "sync", pressed: true)) == [OSCMessage("/chimp/sync", [.int(1)])])
}

@Test func chimpEncoderClampsToDocumentedRange() throws {
    #expect(try chimp.messages(for: .encoder(index: 1, delta: 3)) == [OSCMessage("/chimp/programmer/encoder/1/inc", [.float(3)])])
    #expect(try chimp.messages(for: .encoder(index: 4, delta: -99)) == [OSCMessage("/chimp/programmer/encoder/4/inc", [.float(-5)])])
    #expect(throws: AdapterError.self) { try chimp.messages(for: .encoder(index: 0, delta: 1)) }
}

@Test func chimpHonestCapabilities() {
    #expect(!chimp.capabilities.contains(.commandLine))   // kein Text-Eingang laut Handbuch
    #expect(!chimp.capabilities.contains(.ping))          // keine Ping-Antwort dokumentiert
    #expect(chimp.capabilities.contains([.faders, .keys, .encoders, .feedback]))
    #expect(throws: AdapterError.unsupported) { try chimp.messages(for: .command("Go")) }
    #expect(chimp.defaultPort == 8000)
    #expect(chimp.defaultTransport == .udpSharedPort(localPort: 9000))
}

@Test func chimpNeverDisconnectsOnSilence() {
    let chimp = ChimpAdapter()
    #expect(chimp.liveness == .lastReceived(staleAfter: 15))
    #expect(chimp.keepAlive == KeepAlive(message: OSCMessage("/ping"), interval: 5))
    #expect(ChimpAdapter(profile: ChimpProfile(sendPing: false)).keepAlive == nil)
}

@Test func chimpFeedbackParsing() {
    #expect(chimp.feedback(from: OSCMessage("/chimp/fader/3/name", [.string("Strobe")])) == .label(control: "fader/3", text: "Strobe"))
    #expect(chimp.feedback(from: OSCMessage("/chimp/programmer/blind/led", [.float(1)])) == .led(control: "programmer/blind", on: true))
    #expect(chimp.feedback(from: OSCMessage("/chimp/programmer/clear/led", [.int(0)])) == .led(control: "programmer/clear", on: false))
    #expect(chimp.feedback(from: OSCMessage("/chimp/programmer/commandline/content", [.string("Fixture 1 At 50")])) == .consoleText("Fixture 1 At 50"))
    #expect(chimp.feedback(from: OSCMessage("/chimp/programmer/commandline/error_led", [.float(1)])) == .led(control: "programmer/commandline/error", on: true))
    #expect(chimp.feedback(from: OSCMessage("/chimp/programmer/encoder/1/text1", [.string("Dimmer")])) == .label(control: "programmer/encoder/1/text1", text: "Dimmer"))
    #expect(chimp.feedback(from: OSCMessage("/chimp/master/1/value", [.float(500)])) == .value(control: "master/1", value: 0.5))
    let other = OSCMessage("/eos/out/ping")
    #expect(chimp.feedback(from: other) == .unrecognized(other))
    let noArg = OSCMessage("/chimp/fader/3/name")
    #expect(chimp.feedback(from: noArg) == .unrecognized(noArg))
}

// SIMULATION: Mock-Chimp ueber UDP-Loopback. Zeigt den Weg Adapter -> UDP -> Antwort, nicht das Pultverhalten.
@Test func chimpSessionAgainstMock() async throws {
    let server = MockConsoleServer(kind: .udp, responder: MockResponders.chimp())
    let port = try await server.start()
    let adapter = ChimpAdapter(profile: ChimpProfile(pingInterval: 0.1))
    let session = ConsoleSession(
        adapter: adapter,
        connection: ConnectionManager(adapter: adapter) { UDPTransport(host: "127.0.0.1", port: port) })
    await session.start()
    let end = Date().addingTimeInterval(4)
    while Date() < end, await session.connection.state != .connected { try await Task.sleep(for: .milliseconds(10)) }
    #expect(await session.connection.state == .connected)

    try await session.perform(.namedKey(name: "programmer/blind/btn", pressed: true))
    try await session.perform(.namedKey(name: "programmer/keypad/1", pressed: true))
    try await session.perform(.namedFader(name: "fader/2", value: 0.25))

    var saw: Set<String> = []
    for await f in session.feedback {
        switch f {
        case .led(let c, true) where c == "programmer/blind": saw.insert("led")
        case .consoleText("SIM 1"): saw.insert("text")
        case .label("fader/2", _): saw.insert("name")
        default: break
        }
        if saw.count == 3 { break }
    }
    #expect(saw == ["led", "text", "name"])

    try await Task.sleep(for: .milliseconds(250))
    let got = await server.received
    #expect(got.filter { $0.address == "/ping" }.count >= 2)   // Ping sofort und wiederholt
    #expect(got.contains(OSCMessage("/chimp/fader/2/value", [.float(250)])))
    await session.stop()
    await server.stop()
}

private func chimpWait(_ timeout: Double = 4, _ cond: @escaping @Sendable () async -> Bool) async -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        if await cond() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

// SIMULATION: ein Pult, das nie antwortet. Trotzdem sofort sendebereit, nie "verloren", Befehle gehen raus.
@Test func chimpSilentConsoleStillSendsAndStaysConnected() async throws {
    let silent = MockConsoleServer(kind: .udp, responder: MockResponders.chimp())
    await silent.setResponding(false)
    let port = try await silent.start()
    let adapter = ChimpAdapter(profile: ChimpProfile(pingInterval: 0.05, staleAfter: 0.2))
    let mgr = ConnectionManager(adapter: adapter, noReplyAfter: 0.1) { UDPTransport(host: "127.0.0.1", port: port) }
    let session = ConsoleSession(adapter: adapter, connection: mgr)
    await session.start()
    #expect(await chimpWait { await mgr.state == .connected })
    try await Task.sleep(for: .milliseconds(500))
    #expect(await mgr.state == .connected)
    #expect(await mgr.peerActivity() == .never)

    try await session.perform(.namedKey(name: "programmer/keypad/1", pressed: true))
    #expect(await chimpWait { await silent.received.contains(OSCMessage("/chimp/programmer/keypad/1", [.float(1)])) })
    #expect(await silent.received.filter { $0.address == "/ping" }.count >= 2)
    let traffic = await mgr.traffic
    #expect(traffic.sent >= 3)
    #expect(traffic.received == 0)
    await session.stop()
    await silent.stop()
}

@Test func chimpReplyCountsAsActivity() async throws {
    let server = MockConsoleServer(kind: .udp, responder: MockResponders.chimp())
    let port = try await server.start()
    let adapter = ChimpAdapter(profile: ChimpProfile(pingInterval: 0.05))
    let mgr = ConnectionManager(adapter: adapter) { UDPTransport(host: "127.0.0.1", port: port) }
    await mgr.connect()
    #expect(await chimpWait { await mgr.peerActivity() == .recent })
    #expect(await mgr.traffic.lastReceivedAddress == "/ping")
    await mgr.disconnect()
    await server.stop()
}

@Test func chimpIntegerFormatSendsInts() throws {
    let adapter = ChimpAdapter(profile: ChimpProfile(numberFormat: .int))
    #expect(try adapter.messages(for: .namedKey(name: "programmer/keypad/1", pressed: true))
            == [OSCMessage("/chimp/programmer/keypad/1", [.int(1)])])
}

@Test func oscReferenceBytes() {
    #expect([UInt8](OSCCodec.encode(OSCMessage("/ping"))) == Array("/ping\0\0\0,\0\0\0".utf8))
    #expect([UInt8](OSCCodec.encode(OSCMessage("/ping"), omitEmptyTypeTag: true)) == Array("/ping\0\0\0".utf8))
    #expect([UInt8](OSCCodec.encode(OSCMessage("/chimp/fader/1/value", [.float(500)])))
            == Array("/chimp/fader/1/value\0\0\0\0,f\0\0".utf8) + [0x43, 0xFA, 0, 0])
}

@Test func chimpVariantsCycle() {
    #expect(ChimpVariant.all.count == 8)
    var v = ChimpVariant()
    for _ in ChimpVariant.all { v = v.next }
    #expect(v == ChimpVariant())
    #expect(ChimpAdapter(profile: ChimpProfile(variant: ChimpVariant(ping: .off))).keepAlive == nil)
    #expect(ChimpAdapter(profile: ChimpProfile(variant: ChimpVariant(sendFromListenPort: false))).defaultTransport
            == .udp(listenPort: 9000))
    #expect(ChimpAdapter().defaultTransport == .udpSharedPort(localPort: 9000))
}

/// Echter UDP-Loopback: die Gegenstelle sieht genau den lokalen Port als Absender und kann dorthin antworten.
@Test func sharedPortSendsFromListenPort() async throws {
    let listener = UDPListener()
    let port = try await listener.start(loopbackOnly: true)
    let local = UInt16.random(in: 40000...60000)
    let transport = SharedPortUDPTransport(host: "127.0.0.1", port: port, localPort: local)
    try await transport.start()
    try await transport.send(OSCCodec.encode(OSCMessage("/ping")))
    var datagrams = listener.datagrams.makeAsyncIterator()
    let got = await datagrams.next()
    got?.reply(Data("zurueck".utf8))
    var events = transport.events.makeAsyncIterator()
    #expect(await events.next() == .received(Data("zurueck".utf8)))
    transport.stop()
    listener.stop()
}

@Test func chimpSegmentLength() {
    #expect(ChimpCommandLine.segmentLength("") == 1)
    #expect(ChimpCommandLine.segmentLength("Fixture 12") == 3)        // " 12" mit Leerzeichen davor
    #expect(ChimpCommandLine.segmentLength("Fixture 12 ") == 4)
    #expect(ChimpCommandLine.segmentLength("Fixture") == 7)
    #expect(ChimpCommandLine.segmentLength("Record Cue") == 4)
    #expect(ChimpCommandLine.segmentLength("1.5") == 3)
}

@Test func chimpFeedbackNamesPagesAndTexts() {
    let a = ChimpAdapter()
    #expect(a.feedback(from: OSCMessage("/chimp/fader/page/name", [.string("Bühne")])) == .label(control: "fader/page", text: "Bühne"))
    #expect(a.feedback(from: OSCMessage("/chimp/executor/3/name", [.string("Fog")])) == .label(control: "executor/3", text: "Fog"))
    #expect(a.feedback(from: OSCMessage("/chimp/programmer/encoder/2/text1", [.string("Pan")]))
            == .label(control: "programmer/encoder/2/text1", text: "Pan"))
    #expect(a.feedback(from: OSCMessage("/chimp/programmer/commandline/error_led", [.int(1)]))
            == .led(control: "programmer/commandline/error", on: true))
}
