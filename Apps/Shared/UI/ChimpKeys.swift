import SwiftUI
import GrandOSCCore

/// Symbol und Name jeder Chimp-Taste, damit man sie schneller findet. Pfade siehe docs/PROTOCOLS.md.
enum ChimpKey {
    struct Info { let symbol: String; let title: String }

    static let info: [String: Info] = [
        "record": Info(symbol: "record.circle", title: "Record"),
        "edit": Info(symbol: "pencil", title: "Edit"),
        "delete": Info(symbol: "trash", title: "Delete"),
        "name": Info(symbol: "textformat", title: "Name"),
        "copy": Info(symbol: "doc.on.doc", title: "Copy"),
        "move": Info(symbol: "arrow.up.and.down.and.arrow.left.and.right", title: "Move"),
        "open": Info(symbol: "folder", title: "Open"),
        "load": Info(symbol: "square.and.arrow.down", title: "Load"),
        "fixture": Info(symbol: "lightbulb", title: "Fixture"),
        "group": Info(symbol: "rectangle.3.group", title: "Group"),
        "preset": Info(symbol: "slider.horizontal.3", title: "Preset"),
        "effect": Info(symbol: "wand.and.stars", title: "Effect"),
        "cue": Info(symbol: "list.number", title: "Cue"),
        "cuelist": Info(symbol: "list.bullet", title: "Cuelist"),
        "link": Info(symbol: "link", title: "Link"),
        "off": Info(symbol: "power", title: "Off"),
        "select": Info(symbol: "checkmark.circle", title: "Select"),
        "goto": Info(symbol: "arrow.right.to.line", title: "Goto"),
        "time": Info(symbol: "clock", title: "Time"),
        "skip": Info(symbol: "forward.end", title: "Skip"),
        "shift": Info(symbol: "shift", title: "Shift"),
        "set": Info(symbol: "gearshape", title: "Set"),
        "home": Info(symbol: "house", title: "Home"),
        "fan": Info(symbol: "wind", title: "Fan"),
        "blind": Info(symbol: "eye.slash", title: "Blind"),
        "highlight": Info(symbol: "sun.max", title: "Highlight"),
        "clear": Info(symbol: "xmark.circle", title: "Clear"),
        "enter": Info(symbol: "return", title: "Enter"),
        "backspace": Info(symbol: "delete.left", title: "Back"),
        "thru": Info(symbol: "arrow.left.and.right", title: "Thru"),
        "plus": Info(symbol: "plus", title: "+"),
        "minus": Info(symbol: "minus", title: "-"),
        "full": Info(symbol: "sun.max.fill", title: "Full"),
        "at": Info(symbol: "at", title: "At"),
        "pause": Info(symbol: "pause.fill", title: "Pause"),
        "pgprev": Info(symbol: "chevron.left.2", title: "Pg -"),
        "pgnext": Info(symbol: "chevron.right.2", title: "Pg +"),
        // Auswahlwerkzeuge
        "all_none": Info(symbol: "checklist", title: "All/None"),
        "next": Info(symbol: "chevron.right", title: "Next"),
        "previous": Info(symbol: "chevron.left", title: "Prev"),
        "invert": Info(symbol: "arrow.triangle.swap", title: "Invert"),
        "even_odd": Info(symbol: "circle.lefthalf.filled", title: "Even/Odd"),
        "first_second_half": Info(symbol: "rectangle.split.2x1", title: "Halves"),
        "random": Info(symbol: "dice", title: "Random"),
        "shuffle_selection": Info(symbol: "shuffle", title: "Shuffle"),
        // Merkmale
        "intensity": Info(symbol: "sun.max", title: "Intensity"),
        "position": Info(symbol: "scope", title: "Position"),
        "color": Info(symbol: "paintpalette", title: "Color"),
        "gobo": Info(symbol: "circle.hexagongrid", title: "Gobo"),
        "beam": Info(symbol: "flashlight.on.fill", title: "Beam"),
        "shaper": Info(symbol: "crop", title: "Shaper"),
        "control": Info(symbol: "dial.medium", title: "Control"),
        "special": Info(symbol: "sparkles", title: "Special"),
    ]

    /// Pfad relativ zu `/chimp`.
    static func path(_ k: String) -> String {
        ["clear", "blind", "highlight", "fan"].contains(k) ? "programmer/\(k)/btn" : "programmer/keypad/\(k)"
    }

    /// Wo das Pult eine LED meldet, steht der Pfad ohne `/btn` in `AppModel.lit`.
    static func ledID(_ k: String) -> String? {
        ["clear", "blind", "highlight", "fan"].contains(k) ? "programmer/\(k)" : nil
    }
}
