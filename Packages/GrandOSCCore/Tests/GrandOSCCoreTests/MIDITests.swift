import Testing
import Foundation
@testable import GrandOSCCore

@Test func umpRoundTripAndNoteOnZeroIsOff() {
    let msgs: [MIDIMessage] = [.noteOn(channel: 9, note: 36, velocity: 100), .noteOff(channel: 0, note: 60),
                               .controlChange(channel: 15, controller: 7, value: 127)]
    for m in msgs { #expect(MIDIMessage.parse(ump: m.umpWord) == m) }
    #expect(MIDIMessage.parse(ump: 0x2090_3C00) == .noteOff(channel: 0, note: 60))
    #expect(MIDIMessage.parse(ump: 0x20E0_0000) == nil)   // Pitch Bend wird nicht verstanden
    #expect(MIDIMessage.noteOn(channel: 9, note: 36, velocity: 100).bytes == [0x99, 36, 100])
}

@Test func umpSequenceSkipsUnknownAndMultiWordMessages() {
    // Sysex-Nachricht Typ 3 (2 Woerter), deren zweites Wort wie eine Kanalnachricht aussieht, darf nicht als solche zaehlen
    let words: [UInt32] = [0x3010_0102, 0x2090_3C40, 0x20B0_0764]
    let out = MIDIMessage.parse(umpWords: words)
    #expect(out == [.controlChange(channel: 0, controller: 7, value: 100)])
    let plain = MIDIMessage.parse(umpWords: [0x2090_3C40, 0x20B0_0764])
    #expect(plain == [.noteOn(channel: 0, note: 60, velocity: 64), .controlChange(channel: 0, controller: 7, value: 100)])
}

@Test func classicBytesParse() {
    let b: [UInt8] = [0x90, 60, 100, 0xB1, 7, 64, 0xC0, 5, 0x80, 60, 0]
    #expect(MIDIMessage.parse(bytes: b) == [.noteOn(channel: 0, note: 60, velocity: 100),
                                            .controlChange(channel: 1, controller: 7, value: 64),
                                            .noteOff(channel: 0, note: 60)])
    #expect(MIDIMessage.parse(bytes: [0x90, 60]).isEmpty)   // abgeschnitten
}

@Test func faderBindingScalesControllerAndIgnoresOthers() {
    let b = MIDIBinding(key: MIDIKey(kind: .cc, channel: 0, number: 7))
    let t = WidgetTarget.fader(page: 1, number: 1)
    #expect(b.event(for: .controlChange(channel: 0, controller: 7, value: 127), kind: .fader, target: t) == .setValue(1))
    #expect(b.event(for: .controlChange(channel: 0, controller: 7, value: 0), kind: .fader, target: t) == .setValue(0))
    #expect(b.event(for: .controlChange(channel: 1, controller: 7, value: 64), kind: .fader, target: t) == nil)
    #expect(b.event(for: .controlChange(channel: 0, controller: 8, value: 64), kind: .fader, target: t) == nil)
    #expect(b.event(for: .controlChange(channel: 0, controller: 7, value: 64), kind: .fader, target: .none) == nil)
}

@Test func buttonAndToggleBindings() {
    let nb = MIDIBinding(key: MIDIKey(kind: .note, channel: 9, number: 36))
    #expect(nb.event(for: .noteOn(channel: 9, note: 36, velocity: 90), kind: .button, target: .key(page: 1, number: 1)) == .press(true))
    #expect(nb.event(for: .noteOff(channel: 9, note: 36), kind: .button, target: .key(page: 1, number: 1)) == .press(false))
    #expect(nb.event(for: .noteOn(channel: 9, note: 36, velocity: 90), kind: .toggle, target: .namedKey("blind")) == .toggle)
    #expect(nb.event(for: .noteOff(channel: 9, note: 36), kind: .toggle, target: .namedKey("blind")) == nil)
    let cb = MIDIBinding(key: MIDIKey(kind: .cc, channel: 0, number: 20))
    #expect(cb.event(for: .controlChange(channel: 0, controller: 20, value: 127), kind: .button, target: .key(page: 1, number: 1)) == .press(true))
    #expect(cb.event(for: .controlChange(channel: 0, controller: 20, value: 10), kind: .button, target: .key(page: 1, number: 1)) == .press(false))
    #expect(nb.event(for: .noteOn(channel: 9, note: 36, velocity: 90), kind: .label, target: .none) == nil)
}

@Test func relativeEncoderUsesSignedBitFormat() {
    let b = MIDIBinding(key: MIDIKey(kind: .cc, channel: 0, number: 16))
    let t = WidgetTarget.encoderTurn(index: 1)
    func ev(_ v: UInt8) -> MIDIWidgetEvent? { b.event(for: .controlChange(channel: 0, controller: 16, value: v), kind: .encoder, target: t) }
    #expect(ev(1) == .turn(1))
    #expect(ev(63) == .turn(63))
    #expect(ev(65) == .turn(-1))
    #expect(ev(127) == .turn(-63))
    #expect(ev(0) == nil)
    #expect(ev(64) == nil)
}

@Test func feedbackMessagesMirrorBinding() {
    let cc = MIDIBinding(key: MIDIKey(kind: .cc, channel: 2, number: 7))
    #expect(cc.message(forValue: 0.5) == .controlChange(channel: 2, controller: 7, value: 64))
    #expect(cc.message(forValue: 2) == .controlChange(channel: 2, controller: 7, value: 127))
    let note = MIDIBinding(key: MIDIKey(kind: .note, channel: 0, number: 40))
    #expect(note.message(forLit: true) == .noteOn(channel: 0, note: 40, velocity: 127))
    #expect(note.message(forLit: false) == .noteOff(channel: 0, note: 40))
}

@Test func learnKeyIgnoresNoteOffAndLayoutKeepsBinding() throws {
    #expect(MIDIMessage.noteOff(channel: 0, note: 1).learnKey == nil)
    #expect(MIDIMessage.noteOn(channel: 3, note: 5, velocity: 1).learnKey == MIDIKey(kind: .note, channel: 3, number: 5))
    #expect(MIDIKey(kind: .cc, channel: 0, number: 7).displayText == "CC 7, Kanal 1")
    var l = ConsoleLayout.starter(adapterID: "eos", compact: false)
    let id = l.pages[0].widgets[0].id
    l.update(id) { $0.midi = MIDIBinding(key: MIDIKey(kind: .cc, channel: 0, number: 7)) }
    let back = try ConsoleLayout.decode(try l.encoded())
    #expect(back.pages[0].widgets[0].midi?.key.number == 7)
    // Aeltere Layouts ohne midi-Feld bleiben lesbar
    #expect(ConsoleLayout.starter(adapterID: "eos", compact: false).pages[0].widgets[0].midi == nil)
}

#if canImport(CoreMIDI)
@Test func virtualLoopbackBetweenTwoManagers() async throws {
    let a = MIDIManager(name: "GrandOSC-Test-A-\(UInt32.random(in: 0...99999))")
    let b = MIDIManager(name: "GrandOSC-Test-B-\(UInt32.random(in: 0...99999))")
    do { try a.start(); try b.start() } catch {
        Issue.record("CoreMIDI nicht verfuegbar in dieser Umgebung: \(error)")
        return
    }
    defer { a.stop(); b.stop() }
    b.sendToDevices = true
    let sent = MIDIMessage.controlChange(channel: 3, controller: 21, value: 99)
    let got = Task { () -> Bool in
        for await m in a.incoming where m == sent { return true }
        return false
    }
    // CoreMIDI braucht einen Moment, bis die Endpunkte sichtbar sind
    for _ in 0..<20 {
        b.send(sent)
        try await Task.sleep(for: .milliseconds(100))
    }
    let timeout = Task { try await Task.sleep(for: .seconds(1)); got.cancel() }
    let ok = await got.value
    timeout.cancel()
    #expect(ok)
}
#endif
