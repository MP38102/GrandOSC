import Testing
@testable import GrandOSCCore

@Suite struct ChimpMacroTests {
    @Test func parsesWordsAndDigits() throws {
        #expect(try ChimpMacro.keys(from: "Record Cue 12 Enter") == ["record", "cue", "1", "2", "enter"])
        #expect(try ChimpMacro.keys(from: "fixture 1 thru 10 at full enter") == ["fixture", "1", "thru", "1", "0", "at", "full", "enter"])
        #expect(try ChimpMacro.keys(from: "group 3 + 4 - 5") == ["group", "3", "plus", "4", "minus", "5"])
        #expect(try ChimpMacro.keys(from: "fixture 2.5") == ["fixture", "2", "dot", "5"])
    }

    @Test func rejectsWhatIsNotAKey() {
        #expect(throws: ChimpMacro.ParseError.empty) { try ChimpMacro.keys(from: "   ") }
        #expect(throws: ChimpMacro.ParseError.unknown("blah")) { try ChimpMacro.keys(from: "record blah") }
        let long = Array(repeating: "1", count: 61).joined(separator: " ")
        #expect(throws: ChimpMacro.ParseError.tooLong) { try ChimpMacro.keys(from: long) }
    }

    @Test func guardAsksBeforeDestructiveEnter() {
        #expect(ChimpGuard.needsConfirmation(commandLine: "Delete Cue 3", key: "enter"))
        #expect(ChimpGuard.needsConfirmation(commandLine: "  move fixture 1", key: "enter"))
        #expect(!ChimpGuard.needsConfirmation(commandLine: "Record Cue 3", key: "enter"))
        #expect(!ChimpGuard.needsConfirmation(commandLine: "Delete Cue 3", key: "3"))
        #expect(!ChimpGuard.needsConfirmation(commandLine: "", key: "enter"))
        #expect(ChimpGuard.needsConfirmation(keys: ["record", "delete", "enter"]))
        #expect(!ChimpGuard.needsConfirmation(keys: ["record", "cue", "1", "enter"]))
    }
}
