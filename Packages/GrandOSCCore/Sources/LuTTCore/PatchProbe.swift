import Foundation

public enum PatchStatus: Equatable, Sendable {
    /// Noch nicht abgefragt oder keine Rueckmeldung vom Pult moeglich.
    case unknown
    case checking
    case patched
    case missing
}

/// Fragt den Chimp ab, ob es ein Fixture oder eine Gruppe mit einer Nummer gibt, so wie ein Mensch es taete:
/// Taste (Fixture, Group), Nummer, Enter. Meldet das Pult einen Fehler (`commandline/error_led`), gibt es das Objekt nicht.
/// Das Pult-Verhalten bei nicht vorhandenen Nummern ist nicht belegt (Annahme, TESTING.md).
@MainActor
public struct PatchProbe {
    /// Taste relativ zu `/chimp/programmer/` kurz druecken, z. B. `keypad/fixture` oder `clear/btn`.
    public var tap: @MainActor (String) -> Void
    /// Brennt die Fehler-LED der Kommandozeile?
    public var errorLit: @MainActor () -> Bool
    /// Text der Kommandozeile des Pults.
    public var lineText: @MainActor () -> String
    public var sleep: @Sendable (Duration) async -> Void
    /// Wie lange nach Enter auf einen Fehler gewartet wird.
    public var settle: Duration
    public var keyGap: Duration

    public init(tap: @escaping @MainActor (String) -> Void,
                errorLit: @escaping @MainActor () -> Bool,
                lineText: @escaping @MainActor () -> String,
                sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) },
                settle: Duration = .milliseconds(350),
                keyGap: Duration = .milliseconds(40)) {
        self.tap = tap; self.errorLit = errorLit; self.lineText = lineText
        self.sleep = sleep; self.settle = settle; self.keyGap = keyGap
    }

    public struct Result: Equatable, Sendable {
        public var status: PatchStatus
        /// Kommandozeile nach der Abfrage (Fehlertext des Pults oder Objektname, falls es ihn dort zeigt).
        public var line: String
    }

    /// Fragt ein Objekt ab. Bei einem Fehler wird die Zeile mit Clear geleert, damit die naechste Abfrage sauber startet.
    public func check(_ object: LuTTObject) async -> Result {
        if errorLit() { tap("clear/btn"); await sleep(.milliseconds(120)) }
        for key in selectionKeys([object]) {
            tap("keypad/" + key)
            await sleep(keyGap)
        }
        // Auf einen Fehler warten, in kurzen Schritten, damit er schnell erkannt wird.
        let step = Duration.milliseconds(50)
        var waited = Duration.zero
        var missing = false
        while waited < settle {
            await sleep(step)
            waited += step
            if errorLit() { missing = true; break }
        }
        let line = lineText()
        if missing {
            tap("clear/btn")
            await sleep(.milliseconds(120))
        }
        return Result(status: missing ? .missing : .patched, line: line)
    }
}
