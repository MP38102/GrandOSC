import Foundation

/// Lokale Kommandozeile fuer Pulte, die Tastendruecke nicht einzeln annehmen (grandMA3 per OSC kennt nur `/cmd`).
/// Ziffern und Schluesselwoerter werden gesammelt und erst mit "Please" als ganzer Befehl gesendet.
public struct CommandBuffer: Equatable, Sendable {
    public private(set) var text: String = ""

    public init(_ text: String = "") { self.text = text }

    public var isEmpty: Bool { text.isEmpty }

    /// Haengt ein Stueck an. Ziffern und Punkt kleben aneinander, alles andere bekommt ein Leerzeichen davor.
    public mutating func append(_ token: String) {
        let t = token.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        if let last = text.last, !text.isEmpty {
            let glue = (last.isNumber || last == ".") && (t.allSatisfy { $0.isNumber || $0 == "." })
            text += glue ? t : " " + t
        } else {
            text = t
        }
    }

    /// Letztes Zeichen bzw. letztes Wort loeschen (Wort, wenn es kein Zahlenende ist).
    public mutating func backspace() {
        guard !text.isEmpty else { return }
        if let last = text.last, last.isNumber || last == "." { text.removeLast() }
        else if let i = text.lastIndex(of: " ") { text = String(text[..<i]) }
        else { text = "" }
        text = text.trimmingCharacters(in: .whitespaces)
    }

    public mutating func clear() { text = "" }

    /// Freitext aus der Tastatur.
    public mutating func set(_ value: String) { text = value }
}

/// Hilfen fuer die Kommandozeile des Chimp, die das Pult als Text meldet (`commandline/content`).
public enum ChimpCommandLine {
    /// Anzahl Backspace-Anschlaege, die den letzten Abschnitt entfernen: das letzte Wort samt Leerzeichen davor.
    /// Zahlen am Ende zaehlen als eigener Abschnitt ("Fixture 12" -> 2 Zeichen, nicht 10).
    /// Ohne bekannten Text (leer) bleibt es bei einem Anschlag.
    public static func segmentLength(_ line: String) -> Int {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return 1 }
        var count = 0
        var chars = Array(line)
        while chars.last == " " { chars.removeLast(); count += 1 }
        guard let last = chars.last else { return max(count, 1) }
        let digits: (Character) -> Bool = { $0.isNumber || $0 == "." }
        if digits(last) {
            while let c = chars.last, digits(c) { chars.removeLast(); count += 1 }
        } else {
            while let c = chars.last, c != " ", !digits(c) || chars.count == 1 { chars.removeLast(); count += 1 }
        }
        // Trennleerzeichen davor mitnehmen
        while chars.last == " " { chars.removeLast(); count += 1 }
        return max(count, 1)
    }
}
