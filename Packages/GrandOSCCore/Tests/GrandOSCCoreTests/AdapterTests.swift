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

@Test func ma3PrefixIsAppliedBothWays() throws {
    let a = GrandMA3Adapter(prefix: "/ma3")
    #expect(try a.messages(for: .command("x")).first?.address == "/ma3/cmd")
    let msgs = try a.messages(for: .fader(page: 1, number: 5, value: 0.25))
    #expect(a.feedback(from: msgs[0]) == .fader(page: 1, number: 5, value: 0.25))
}

@Test func ma3FeedbackParsing() {
    #expect(ma3.feedback(from: OSCMessage("/Page1/Fader201", [.int(80)])) == .fader(page: 1, number: 201, value: 0.8))
    #expect(ma3.feedback(from: OSCMessage("/Page3/Fader9", [.float(50)])) == .fader(page: 3, number: 9, value: 0.5))
    #expect(ma3.feedback(from: OSCMessage("/Page1/Key101", [.int(1)])) == .key(page: 1, number: 101, pressed: true))
    let odd = OSCMessage("/something/else", [.string("x")])
    #expect(ma3.feedback(from: odd) == .unrecognized(odd))
    let noArg = OSCMessage("/Page1/Fader1")
    #expect(ma3.feedback(from: noArg) == .unrecognized(noArg))
}

private struct NoKeysAdapter: ConsoleAdapter {
    let id = "x", displayName = "x"
    let capabilities: ConsoleCapabilities = [.faders]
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
