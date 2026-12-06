import Foundation

/// MIDI-1.0-Kanalnachrichten, die GrandOSC kennt: Noten und Controller. Kanaele 0 bis 15 (Anzeige 1 bis 16).
public enum MIDIMessage: Equatable, Sendable {
    case noteOn(channel: UInt8, note: UInt8, velocity: UInt8)
    case noteOff(channel: UInt8, note: UInt8)
    case controlChange(channel: UInt8, controller: UInt8, value: UInt8)

    /// Identifiziert Quelle und Nummer ohne Wert, fuer Bindings und MIDI Learn. Note aus zaehlt wie Note an.
    public var key: MIDIKey {
        switch self {
        case .noteOn(let c, let n, _), .noteOff(let c, let n): MIDIKey(kind: .note, channel: c, number: n)
        case .controlChange(let c, let n, _): MIDIKey(kind: .cc, channel: c, number: n)
        }
    }

    /// Als UMP-Wort (MIDI 1.0 Channel Voice, Gruppe 0).
    public var umpWord: UInt32 {
        let (status, d1, d2): (UInt8, UInt8, UInt8)
        switch self {
        case .noteOn(let c, let n, let v): (status, d1, d2) = (0x90 | (c & 0x0F), n & 0x7F, v & 0x7F)
        case .noteOff(let c, let n): (status, d1, d2) = (0x80 | (c & 0x0F), n & 0x7F, 0)
        case .controlChange(let c, let n, let v): (status, d1, d2) = (0xB0 | (c & 0x0F), n & 0x7F, v & 0x7F)
        }
        return 0x2000_0000 | UInt32(status) << 16 | UInt32(d1) << 8 | UInt32(d2)
    }

    /// Als klassische MIDI-Bytes.
    public var bytes: [UInt8] {
        let w = umpWord
        return [UInt8((w >> 16) & 0xFF), UInt8((w >> 8) & 0xFF), UInt8(w & 0xFF)]
    }

    /// Liest ein einzelnes UMP-Wort. Nur MIDI-1.0-Kanalnachrichten (Typ 2) fuer Note an/aus und Controller.
    /// Note an mit Velocity 0 gilt als Note aus.
    public static func parse(ump w: UInt32) -> MIDIMessage? {
        guard w >> 28 == 0x2 else { return nil }
        let status = UInt8((w >> 16) & 0xFF)
        let d1 = UInt8((w >> 8) & 0x7F), d2 = UInt8(w & 0x7F)
        let ch = status & 0x0F
        switch status & 0xF0 {
        case 0x80: return .noteOff(channel: ch, note: d1)
        case 0x90: return d2 == 0 ? .noteOff(channel: ch, note: d1) : .noteOn(channel: ch, note: d1, velocity: d2)
        case 0xB0: return .controlChange(channel: ch, controller: d1, value: d2)
        default: return nil
        }
    }

    /// Anzahl der Woerter einer UMP-Nachricht nach Nachrichtentyp (Spec: 1, 2, 3 oder 4).
    static func umpWordCount(messageType t: UInt32) -> Int {
        switch t {
        case 0x0, 0x1, 0x2, 0x6, 0x7: 1
        case 0x3, 0x4, 0x8, 0x9, 0xA: 2
        case 0xB, 0xC: 3
        default: 4
        }
    }

    /// Liest eine Folge von UMP-Woertern und ueberspringt Nachrichten, die nicht verstanden werden (zum Beispiel Sysex).
    public static func parse(umpWords words: [UInt32]) -> [MIDIMessage] {
        var out: [MIDIMessage] = []
        var i = 0
        while i < words.count {
            let n = umpWordCount(messageType: words[i] >> 28)
            if let m = parse(ump: words[i]) { out.append(m) }
            i += n
        }
        return out
    }

    /// Liest klassische MIDI-Bytes (Statusbytes, kein Running Status). Unbekannte Nachrichten werden uebersprungen.
    public static func parse(bytes b: [UInt8]) -> [MIDIMessage] {
        var out: [MIDIMessage] = []
        var i = 0
        while i < b.count {
            let s = b[i]
            guard s >= 0x80 else { i += 1; continue }
            let len: Int
            switch s & 0xF0 {
            case 0xC0, 0xD0: len = 2
            case 0xF0: len = 1
            default: len = 3
            }
            if i + len > b.count { break }
            let word: UInt32 = 0x2000_0000 | UInt32(s) << 16 | UInt32(len > 1 ? b[i + 1] : 0) << 8 | UInt32(len > 2 ? b[i + 2] : 0)
            if len == 3, let m = parse(ump: word) { out.append(m) }
            i += len
        }
        return out
    }
}

public enum MIDIKind: String, Codable, Sendable { case note, cc }

/// Quelle eines Bindings: Art, Kanal (0 bis 15), Nummer (0 bis 127).
public struct MIDIKey: Codable, Hashable, Sendable {
    public var kind: MIDIKind
    public var channel: UInt8
    public var number: UInt8

    public init(kind: MIDIKind, channel: UInt8, number: UInt8) {
        self.kind = kind
        self.channel = min(channel, 15)
        self.number = min(number, 127)
    }

    /// Kurzform fuer die Anzeige, Kanal 1 bis 16: "CC 7, Kanal 1" oder "Note 36, Kanal 10".
    public var displayText: String {
        "\(kind == .cc ? "CC" : "Note") \(number), Kanal \(channel + 1)"
    }
}
