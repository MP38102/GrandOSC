import Foundation

/// Eigene Tastenfolgen fuer den Chimp ("record cue 1 enter") und Schutz vor Fehlbedienung.
/// Nur Tasten, die das Handbuch unter `programmer/keypad` nennt. Siehe docs/PROTOCOLS.md.
public enum ChimpMacro {
    /// Tastennamen laut Handbuch, ohne Ziffern.
    public static let keyNames: Set<String> = [
        "record", "edit", "delete", "copy", "move", "name", "open", "select", "link", "load", "off", "skip", "goto",
        "time", "fixture", "group", "preset", "cuelist", "cue", "effect", "minus", "plus", "thru", "full", "at",
        "fw_slash", "backspace", "dot", "enter", "shift", "home", "set",
    ]

    private static let aliases: [String: String] = [
        "+": "plus", "-": "minus", ".": "dot", "/": "fw_slash", "ret": "enter", "return": "enter",
        "back": "backspace", "bksp": "backspace", "cl": "cuelist", "fx": "effect", "grp": "group", "fix": "fixture",
    ]

    public enum ParseError: Error, Equatable { case empty, unknown(String), tooLong }

    public static let maxKeys = 60

    /// "Record Cue 12 Enter" -> record, cue, 1, 2, enter. Zahlen werden in einzelne Ziffern zerlegt, Gross und Klein egal.
    public static func keys(from text: String) throws -> [String] {
        var out: [String] = []
        for raw in text.split(whereSeparator: { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" }) {
            let word = raw.lowercased()
            if let name = aliases[word] ?? (keyNames.contains(word) ? word : nil) {
                out.append(name)
            } else if word.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }) {
                out += word.map { $0 == "." ? "dot" : String($0) }
            } else {
                throw ParseError.unknown(String(raw))
            }
        }
        guard !out.isEmpty else { throw ParseError.empty }
        guard out.count <= maxKeys else { throw ParseError.tooLong }
        return out
    }

    /// Entfernt Verfahrenszeichen, die zu keiner Taste gehoeren, damit Namen sauber bleiben.
    public static func cleanName(_ s: String) -> String {
        String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
    }
}

/// Rueckfrage vor Aktionen, die Daten loeschen oder ueberschreiben koennen.
public enum ChimpGuard {
    /// Beginnt die Kommandozeile des Pults mit Delete (oder Move/Copy), braucht Enter eine Bestaetigung.
    public static func needsConfirmation(commandLine: String, key: String) -> Bool {
        guard key == "enter" else { return false }
        let first = commandLine.trimmingCharacters(in: .whitespaces).split(separator: " ").first?.lowercased() ?? ""
        return ["delete", "move"].contains(first)
    }

    /// Eine Tastenfolge, die Delete oder Move enthaelt, wird vor dem Senden bestaetigt.
    public static func needsConfirmation(keys: [String]) -> Bool {
        keys.contains("delete") || keys.contains("move")
    }
}
