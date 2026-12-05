import Foundation

/// Was ein MIDI-Ereignis an einem Widget bewirken soll. Die App fuehrt es wie eine Bedienung per Finger aus.
public enum MIDIWidgetEvent: Equatable, Sendable {
    case setValue(Double)   // 0...1
    case press(Bool)
    case toggle
    case turn(Int)          // relative Schritte
}

/// Verbindet einen MIDI-Eingang (Note oder Controller) mit einem Widget. Wird mit dem Widget im Layout gespeichert.
public struct MIDIBinding: Codable, Equatable, Sendable {
    public var key: MIDIKey

    public init(key: MIDIKey) { self.key = key }

    /// Bildet eine eingehende Nachricht auf ein Widget-Ereignis ab, oder nil, wenn sie nicht passt.
    /// Annahmen, die an echter Hardware zu pruefen sind:
    /// - Absolute Ziele: Controllerwert 0 bis 127 -> 0 bis 1.
    /// - Relative Encoder (Ziel `encoderTurn`): Controller im Vorzeichenformat, 1 bis 63 vorwaerts, 65 bis 127 rueckwaerts (Wert minus 64).
    /// - Tasten: Note an/aus oder Controller ab 64 gilt als gedrueckt.
    public func event(for message: MIDIMessage, kind: WidgetKind, target: WidgetTarget) -> MIDIWidgetEvent? {
        guard message.key == key else { return nil }
        switch kind {
        case .fader, .encoder:
            if case .encoderTurn = target {
                guard case .controlChange(_, _, let v) = message else { return nil }
                switch v {
                case 1...63: return .turn(Int(v))
                case 65...127: return .turn(-(Int(v) - 64))
                default: return nil
                }
            }
            guard target.isFaderLike else { return nil }
            switch message {
            case .controlChange(_, _, let v), .noteOn(_, _, let v): return .setValue(Double(v) / 127)
            case .noteOff: return .setValue(0)
            }
        case .button:
            switch message {
            case .noteOn: return .press(true)
            case .noteOff: return .press(false)
            case .controlChange(_, _, let v): return .press(v >= 64)
            }
        case .toggle:
            switch message {
            case .noteOn: return .toggle
            case .controlChange(_, _, let v): return v >= 64 ? .toggle : nil
            case .noteOff: return nil
            }
        case .label:
            return nil
        }
    }

    /// Rueckmeldung an ein Geraet (Motorfader, LED-Taste): Wert 0 bis 1 als Controller oder Anschlagstaerke.
    public func message(forValue v: Double) -> MIDIMessage {
        let x = UInt8((min(max(v, 0), 1) * 127).rounded())
        switch key.kind {
        case .cc: return .controlChange(channel: key.channel, controller: key.number, value: x)
        case .note: return x == 0 ? .noteOff(channel: key.channel, note: key.number)
                                  : .noteOn(channel: key.channel, note: key.number, velocity: x)
        }
    }

    /// Rueckmeldung fuer Tasten und Schalter: an oder aus.
    public func message(forLit on: Bool) -> MIDIMessage { message(forValue: on ? 1 : 0) }
}

public extension MIDIMessage {
    /// Schluessel fuer MIDI Learn: Noten zaehlen nur bei "an", damit das Loslassen nichts ueberschreibt.
    var learnKey: MIDIKey? {
        if case .noteOff = self { return nil }
        return key
    }
}
