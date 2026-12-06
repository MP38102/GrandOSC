import Foundation
import Testing
@testable import GrandOSCCore

@Suite struct SettingsBackupTests {
    private func sample() -> SettingsBackup {
        SettingsBackup(adapterID: "chimp", host: "192.168.0.20", port: "8000", listenPort: "9000", section: "left",
                       midiMap: ["A1B2": MIDIKey(kind: .note, channel: 1, number: 36)], keyMap: ["C3D4": "q"])
    }
    @Test func rundreise() throws {
        let b = sample()
        let back = try SettingsBackup.decode(try b.encoded(), knownAdapters: ["chimp", "eos"])
        #expect(back.host == b.host && back.midiMap == b.midiMap && back.keyMap == b.keyMap && back.section == "left")
    }
    @Test func fehlerfaelle() throws {
        #expect(throws: SettingsBackup.BackupError.unreadable) { try SettingsBackup.decode(Data("x".utf8), knownAdapters: ["chimp"]) }
        #expect(throws: SettingsBackup.BackupError.unknownAdapter("chimp")) { try SettingsBackup.decode(try sample().encoded(), knownAdapters: ["eos"]) }
        var newer = sample(); newer.version = 99
        #expect(throws: SettingsBackup.BackupError.newerVersion(99)) { try SettingsBackup.decode(try newer.encoded(), knownAdapters: ["chimp"]) }
    }
}
