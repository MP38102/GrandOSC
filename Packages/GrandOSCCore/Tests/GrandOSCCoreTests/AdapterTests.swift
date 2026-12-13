import Testing
import Foundation
@testable import GrandOSCCore

private let ma3 = GrandMA3Adapter()

@Test func ma3CommandMapsToCmd() throws {
    #expect(try ma3.messages(for: .command("Go+ Executor 1.1")) == [OSCMessage("/cmd", [.string("Go+ Executor 1.1")])])
    #expect(throws: AdapterError.self) { try ma3.messages(for: .command("")) }
}

@Test func ma3FaderScalesAndClamps() throws {
    #expect(try ma3.messages(for: .fader(page: 1, number: 201, value: 0.5)) == [OSCMessage("/Page1/Fader201", [.int(50)])])
    #expect(try ma3.messages(for: .fader(page: 2, number: 3, value: 1.7)) == [OSCMessage("/Page2/Fader3", [.int(100)])])
    #expect(try ma3.messages(for: .fader(page: 2, number: 3, value: -1)) == [OSCMessage("/Page2/Fader3", [.int(0)])])
    #expect(throws: AdapterError.self) { try ma3.messages(for: .fader(page: 0, number: 1, value: 0)) }
}

@Test func ma3KeyMapsPressRelease() throws {
    #expect(try ma3.messages(for: .key(page: 1, number: 101, pressed: true)) == [OSCMessage("/Page1/Key101", [.int(1)])])
    #expect(try ma3.messages(for: .key(page: 1, number: 101, pressed: false)) == [OSCMessage("/Page1/Key101", [.int(0)])])
}

@Test func ma3PrefixAndNamesAreConfigurable() throws {
    let p = GrandMA3Profile(prefix: "/gma3/", pageName: "Seite", faderName: "F", keyName: "K", faderRange: 255)
    #expect(p.prefix == "gma3")
    let a = GrandMA3Adapter(profile: p)
    #expect(try a.messages(for: .command("x")).first?.address == "/gma3/cmd")
    #expect(try a.messages(for: .fader(page: 2, number: 7, value: 1)) == [OSCMessage("/gma3/Seite2/F7", [.int(255)])])
    #expect(try a.messages(for: .key(page: 2, number: 7, pressed: true)) == [OSCMessage("/gma3/Seite2/K7", [.int(1)])])
}

@Test func ma3NeverEmitsBundles() throws {
    let d = OSCCodec.encode(try ma3.messages(for: .command("x"))[0])
    #expect(d.first == 0x2f)   // "/" statt "#bundle"
}

@Test func ma3ParsesDocumentedFeedbackFormats() {
    // sif: Handle-Typ 3 = physischer Fader, 0..100
    let sif = OSCMessage("/13.13.1.6.1", [.string("FaderMaster"), .int(3), .float(63.5)])
    #expect(ma3.feedback(from: sif) == .playbackFader(object: "/13.13.1.6.1", function: "FaderMaster", handle: 3, value: 0.635))
    // sis: Funktion, 0 oder 1, Label
    let sis = OSCMessage("/13.13.1.6.1", [.string("Flash"), .int(1), .string("Strobe 1 Cue 1")])
    #expect(ma3.feedback(from: sis) == .playbackState(object: "/13.13.1.6.1", function: "Flash", active: true, label: "Strobe 1 Cue 1"))
    // sii: Drehregler, Delta
    let sii = OSCMessage("/13.13.1.6.4", [.string("Knob"), .int(0), .int(-12)])
    #expect(ma3.feedback(from: sii) == .encoderDelta(object: "/13.13.1.6.4", function: "Knob", handle: 0, delta: -12))
    // Master-Adressen
    let master = OSCMessage("/13.12.3.1", [.string("Master"), .int(3), .float(100)])
    #expect(ma3.feedback(from: master) == .playbackFader(object: "/13.12.3.1", function: "Master", handle: 3, value: 1))
}

@Test func ma3BindingsMapObjectsToWidgets() {
    let a = GrandMA3Adapter(profile: .simulationDemo)
    let f = OSCMessage("/13.13.1.6.1", [.string("Fader"), .int(3), .float(40)])
    #expect(a.feedback(from: f) == .fader(page: 1, number: 201, value: 0.4))
    let k = OSCMessage("/13.13.1.6.2", [.string("Key"), .int(1), .string("x")])
    #expect(a.feedback(from: k) == .key(page: 1, number: 101, pressed: true))
}

@Test func ma3DoesNotInventEchoOfInputAddresses() {
    let echo = OSCMessage("/Page1/Fader201", [.int(80)])
    #expect(ma3.feedback(from: echo) == .unrecognized(echo))
}

@Test func ma3FeedbackBasesAreConfigurable() {
    let m = OSCMessage("/13.14.1.6.1", [.string("F"), .int(3), .float(10)])
    #expect(ma3.feedback(from: m) == .unrecognized(m))
    var p = GrandMA3Profile.default
    p.feedbackObjectBases = ["/13.14.1.6"]
    #expect(GrandMA3Adapter(profile: p).feedback(from: m) == .playbackFader(object: "/13.14.1.6.1", function: "F", handle: 3, value: 0.1))
}

@Test func ma3ProfileIsCodable() throws {
    let data = try JSONEncoder().encode(GrandMA3Profile.simulationDemo)
    #expect(try JSONDecoder().decode(GrandMA3Profile.self, from: data) == .simulationDemo)
}

@Test func ma3RejectsNamedKeys() {
    #expect(throws: AdapterError.unsupported) { try ma3.messages(for: .namedKey(name: "Go_0", pressed: true)) }
}

@Test func ma3LivenessIsHeuristicOnly() {
    #expect(ma3.liveness == .lastReceived(staleAfter: 10))
}

private struct NoKeysAdapter: ConsoleAdapter {
    let id = "x", displayName = "x"
    let capabilities: ConsoleCapabilities = [.faders]
    let defaultTransport: TransportSpec = .udp(listenPort: nil)
    func messages(for action: ConsoleAction) throws -> [OSCMessage] {
        try checkSupport(action)
        return []
    }
    func feedback(from message: OSCMessage) -> ConsoleFeedback { .unrecognized(message) }
}

@Test func capabilitiesGateActions() throws {
    let a = NoKeysAdapter()
    #expect(throws: AdapterError.unsupported) { try a.messages(for: .key(page: 1, number: 1, pressed: true)) }
    #expect(throws: AdapterError.unsupported) { try a.messages(for: .command("x")) }
    #expect(try a.messages(for: .fader(page: 1, number: 1, value: 0)).isEmpty)
}

// MARK: Eos

private let eos = EosAdapter()

@Test func eosMapsActions() throws {
    #expect(try eos.messages(for: .command("Chan 1 At 50")) == [OSCMessage("/eos/cmd", [.string("Chan 1 At 50#")])])
    #expect(try eos.messages(for: .command("Go#")) == [OSCMessage("/eos/cmd", [.string("Go#")])])
    #expect(try eos.messages(for: .fader(page: 1, number: 3, value: 0.5)) == [OSCMessage("/eos/fader/1/3", [.float(0.5)])])
    #expect(try eos.messages(for: .fader(page: 0, number: 1, value: 2)) == [OSCMessage("/eos/fader/0/1", [.float(1)])])
    #expect(try eos.messages(for: .namedKey(name: "Go_0", pressed: true)) == [OSCMessage("/eos/key/Go_0", [.float(1)])])
    #expect(try eos.messages(for: .namedKey(name: "Go_0", pressed: false)) == [OSCMessage("/eos/key/Go_0", [.float(0)])])
    #expect(throws: AdapterError.unsupported) { try eos.messages(for: .key(page: 1, number: 1, pressed: true)) }
    #expect(throws: AdapterError.self) { try eos.messages(for: .namedKey(name: "a/b", pressed: true)) }
    #expect(throws: AdapterError.self) { try eos.messages(for: .fader(page: -1, number: 1, value: 0)) }
}

@Test func eosUserPrefixAndHandshake() throws {
    let a = EosAdapter(profile: EosProfile(userNumber: 2, faderBanks: [1: 10, 0: 2],
                                           subscribedParameters: ["intens"], terminateCommands: false))
    #expect(try a.messages(for: .command("Go")) == [OSCMessage("/eos/user/2/cmd", [.string("Go")])])
    #expect(a.handshakeMessages() == [
        OSCMessage("/eos/user/2/fader/0/config/2"),
        OSCMessage("/eos/user/2/fader/1/config/10"),
        OSCMessage("/eos/user/2/subscribe/param/intens", [.int(1)]),
    ])
    #expect(eos.handshakeMessages().isEmpty)
}

@Test func eosFeedbackAndPing() {
    #expect(eos.feedback(from: OSCMessage("/eos/out/ping", [.string("grandosc")])) == .heartbeat)
    #expect(eos.feedback(from: OSCMessage("/eos/out/cmd", [.string("Chan 1")])) == .consoleText("Chan 1"))
    let other = OSCMessage("/eos/out/active/cue", [.int(1)])
    #expect(eos.feedback(from: other) == .unrecognized(other))
    #expect(eos.feedback(from: OSCMessage("/x")) == .unrecognized(OSCMessage("/x")))
    guard case .ping(let m, _, _) = eos.liveness else { Issue.record("kein Ping"); return }
    #expect(m.address == "/eos/ping")
    #expect(eos.defaultPort == 3032)
    #expect(eos.defaultTransport == .tcp(framing: .lengthPrefixed))
}

/// Pakete, wie sie grandMA3 onPC 2.5.1.1 am 2026-12-13 gesendet hat.
@Test func grandMA3FeedbackAsSeenOnOnPC() {
    let ma3 = GrandMA3Adapter()
    let master = OSCMessage("/14.13.2.1", [.string("FaderMaster"), .int(1), .float(90)])
    #expect(ma3.feedback(from: master) == .value(control: "master/1", value: 0.9))
    let go = OSCMessage("/14.14.1.7.4", [.string("Go+"), .int(1), .string("Sequence 4;1 Cue")])
    #expect(ma3.feedback(from: go) == .playbackState(object: "/14.14.1.7.4", function: "Go+", active: true, label: "Sequence 4;1 Cue"))
    let fader = OSCMessage("/14.14.1.7.4", [.string("FaderMaster"), .int(1), .float(70), .string("Sequence 4")])
    #expect(ma3.feedback(from: fader) == .playbackFader(object: "/14.14.1.7.4", function: "FaderMaster", handle: 1, value: 0.7))
}
