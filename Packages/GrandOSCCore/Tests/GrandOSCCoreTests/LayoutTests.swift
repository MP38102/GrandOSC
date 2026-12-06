import Testing
import Foundation
@testable import GrandOSCCore

private func emptyLayout() -> ConsoleLayout {
    ConsoleLayout(adapterID: "grandma3", columns: 6, rows: 4, pages: [LayoutPage(name: "A")])
}

@Test func rectGeometry() {
    let a = GridRect(col: 0, row: 0, cols: 2, rows: 2)
    #expect(a.intersects(GridRect(col: 1, row: 1, cols: 2, rows: 2)))
    #expect(!a.intersects(GridRect(col: 2, row: 0, cols: 2, rows: 2)))   // nur Kante
    #expect(!a.intersects(GridRect(col: 0, row: 2, cols: 1, rows: 1)))
    #expect(a.fits(columns: 2, rows: 2))
    #expect(!a.fits(columns: 1, rows: 2))
    #expect(!GridRect(col: -1, row: 0, cols: 1, rows: 1).fits(columns: 5, rows: 5))
    #expect(!GridRect(col: 0, row: 0, cols: 0, rows: 1).fits(columns: 5, rows: 5))
}

@Test func addWidgetFindsFreeSlotsAndFillsGrid() {
    var l = emptyLayout()
    let p = l.pages[0].id
    let a = l.addWidget(kind: .button, toPage: p)
    let b = l.addWidget(kind: .button, toPage: p)
    #expect(a?.rect == GridRect(col: 0, row: 0, cols: 2, rows: 2))
    #expect(b?.rect == GridRect(col: 2, row: 0, cols: 2, rows: 2))
    let r1 = l.addWidget(kind: .button, toPage: p) != nil   // dritte Spalte
    #expect(r1)
    let r2 = l.addWidget(kind: .button, toPage: p) != nil   // zweite Reihe
    #expect(r2)
    _ = l.addWidget(kind: .button, toPage: p)
    _ = l.addWidget(kind: .button, toPage: p)
    let r3 = l.addWidget(kind: .button, toPage: p) == nil   // voll
    #expect(r3)
    #expect((try? l.validate()) != nil)
}

@Test func moveAndResizeRespectBoundsAndCollisions() {
    var l = emptyLayout()
    let p = l.pages[0].id
    let a = l.addWidget(kind: .button, toPage: p)!
    let b = l.addWidget(kind: .button, toPage: p)!
    let r4 = !l.move(b.id, toCol: 1, row: 0)     // ueberlappt a
    #expect(r4)
    let r5 = !l.move(b.id, toCol: 5, row: 0)     // ragt raus
    #expect(r5)
    let r6 = l.move(b.id, toCol: 4, row: 2)
    #expect(r6)
    #expect(l.widget(b.id)?.rect == GridRect(col: 4, row: 2, cols: 2, rows: 2))
    let r7 = l.resize(a.id, cols: 4, rows: 4)
    #expect(r7)
    let r8 = !l.resize(a.id, cols: 5, rows: 4)   // wuerde b treffen
    #expect(r8)
    let r9 = !l.resize(a.id, cols: 0, rows: 1)
    #expect(r9)
    #expect(l.widget(a.id)?.rect.cols == 4)
}

@Test func updateCannotChangeGeometry() {
    var l = emptyLayout()
    let w = l.addWidget(kind: .fader, toPage: l.pages[0].id)!
    l.update(w.id) { $0.title = "Neu"; $0.rect.col = 5; $0.target = .fader(page: 1, number: 9) }
    #expect(l.widget(w.id)?.title == "Neu")
    #expect(l.widget(w.id)?.rect == w.rect)
    #expect(l.widget(w.id)?.target == .fader(page: 1, number: 9))
}

@Test func pagesKeepAtLeastOne() {
    var l = emptyLayout()
    let first = l.pages[0].id
    let r10 = !l.removePage(first)
    #expect(r10)
    let second = l.addPage(named: "B")
    l.renamePage(second.id, to: "Bühne")
    #expect(l.pages[1].name == "Bühne")
    let r11 = l.removePage(first)
    #expect(r11)
    #expect(l.pages.count == 1)
    let r12 = l.addWidget(kind: .label, toPage: first) == nil   // Seite existiert nicht mehr
    #expect(r12)
}

@Test func removeWidgetFreesSpace() {
    var l = emptyLayout()
    let p = l.pages[0].id
    let w = l.addWidget(kind: .button, toPage: p)!
    l.removeWidget(w.id)
    #expect(l.widget(w.id) == nil)
    #expect(l.canPlace(w.rect, onPage: p))
}

@Test func jsonRoundTripAndValidation() throws {
    var l = ConsoleLayout.starter(adapterID: "chimp", compact: false)
    l.pages[0].widgets[0].offCommand = "x"
    #expect(try ConsoleLayout.decode(l.encoded()) == l)

    var bad = l
    bad.pages[0].widgets[0].rect = GridRect(col: 50, row: 0, cols: 1, rows: 1)
    #expect(throws: LayoutError.self) { try ConsoleLayout.decode(bad.encoded()) }

    var overlap = l
    overlap.pages[0].widgets[1].rect = overlap.pages[0].widgets[0].rect
    #expect(throws: LayoutError.self) { try ConsoleLayout.decode(overlap.encoded()) }

    var future = l
    future.version = 99
    #expect(throws: LayoutError.unsupportedVersion(99)) { try ConsoleLayout.decode(future.encoded()) }
    #expect(throws: (any Error).self) { try ConsoleLayout.decode(Data("kaputt".utf8)) }
}

@Test(arguments: ["grandma3", "eos", "chimp"], [true, false])
func starterLayoutsAreValidAndUseOnlyAdapterFriendlyTargets(adapterID: String, compact: Bool) throws {
    let l = ConsoleLayout.starter(adapterID: adapterID, compact: compact)
    try l.validate()
    #expect(l.pages[0].widgets.count >= 6)
    let kinds = Set(l.pages[0].widgets.map(\.kind))
    #expect(kinds == [.fader, .button, .toggle, .encoder, .label])
    // jedes Ziel laesst sich vom passenden Adapter in OSC uebersetzen
    let adapter: any ConsoleAdapter = switch adapterID {
    case "grandma3": GrandMA3Adapter()
    case "eos": EosAdapter()
    default: ChimpAdapter()
    }
    for w in l.pages[0].widgets {
        switch w.kind {
        case .fader:
            #expect(try !adapter.messages(for: w.target.action(forValue: 0.5)!).isEmpty)
        case .button, .toggle:
            #expect(try !adapter.messages(for: w.target.action(pressed: true)!).isEmpty)
        case .encoder:
            if let a = w.target.action(turn: 1) ?? w.target.action(forValue: 0.5) {
                #expect(try !adapter.messages(for: a).isEmpty)
            }
        case .label: break
        }
    }
}

@Test func storeSavesLoadsAndQuarantinesBrokenFiles() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("grandosc-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = LayoutStore(directory: dir)
    #expect(store.load(adapterID: "eos", compact: false) == nil)
    let l = ConsoleLayout.starter(adapterID: "eos", compact: false)
    try store.save(l, compact: false)
    #expect(store.load(adapterID: "eos", compact: false) == l)
    #expect(store.load(adapterID: "eos", compact: true) == nil)   // getrennt nach Groesse

    let u = store.url(adapterID: "eos", compact: false)
    try Data("{kaputt".utf8).write(to: u)
    #expect(store.load(adapterID: "eos", compact: false) == nil)
    #expect(FileManager.default.fileExists(atPath: u.appendingPathExtension("broken").path))
    #expect(!FileManager.default.fileExists(atPath: u.path))
}

@Test func targetActions() {
    #expect(WidgetTarget.fader(page: 1, number: 2).action(forValue: 0.5) == .fader(page: 1, number: 2, value: 0.5))
    #expect(WidgetTarget.namedFader("fader/3").action(forValue: 1) == .namedFader(name: "fader/3", value: 1))
    #expect(WidgetTarget.key(page: 1, number: 2).action(pressed: true) == .key(page: 1, number: 2, pressed: true))
    #expect(WidgetTarget.namedKey("go_0").action(pressed: false) == .namedKey(name: "go_0", pressed: false))
    #expect(WidgetTarget.encoderTurn(index: 2).action(turn: -3) == .encoder(index: 2, delta: -3))
    #expect(WidgetTarget.command("Go").action(command: true) == .command("Go"))
    #expect(WidgetTarget.none.action(forValue: 1) == nil)
    #expect(WidgetTarget.fader(page: 1, number: 1).action(pressed: true) == nil)
}

@Test func feedbackIsRoutedToMatchingTargetsOnly() {
    let f = WidgetTarget.fader(page: 1, number: 201)
    #expect(f.update(for: .fader(page: 1, number: 201, value: 0.4)) == .value(0.4))
    #expect(f.update(for: .fader(page: 1, number: 202, value: 0.4)) == nil)
    #expect(f.update(for: .key(page: 1, number: 201, pressed: true)) == nil)
    #expect(WidgetTarget.key(page: 1, number: 101).update(for: .key(page: 1, number: 101, pressed: true)) == .pressed(true))
    #expect(WidgetTarget.namedFader("master/1").update(for: .value(control: "master/1", value: 0.5)) == .value(0.5))
    #expect(WidgetTarget.namedFader("fader/3").update(for: .label(control: "fader/3", text: "Strobe")) == .label("Strobe"))
    let blind = WidgetTarget.namedKey("programmer/blind/btn")
    #expect(blind.update(for: .led(control: "programmer/blind", on: true)) == .pressed(true))
    #expect(blind.update(for: .led(control: "programmer/clear", on: true)) == nil)
    #expect(WidgetTarget.namedKey("fader/3/go").update(for: .label(control: "fader/3", text: "X")) == .label("X"))
    #expect(WidgetTarget.namedKey("fader/30/go").update(for: .label(control: "fader/3", text: "X")) == nil)
    #expect(WidgetTarget.none.update(for: .heartbeat) == nil)
}

@Test func addWidgetShrinksToFitFreeSpace() throws {
    var l = ConsoleLayout(adapterID: "t", columns: 2, rows: 1, pages: [LayoutPage(name: "P")])
    let pid = l.pages[0].id
    // Der Fader belegt eine Spalte, danach ist nur noch eine 1x1-Zelle frei
    let f = l.addWidget(kind: .fader, toPage: pid)
    #expect(f != nil)
    let w = l.addWidget(kind: .button, toPage: pid)
    #expect(w != nil)
    if let w { #expect(w.rect.cols == 1 && w.rect.rows == 1) }
    try l.validate()
    // Jetzt ist wirklich voll
    #expect(l.addWidget(kind: .label, toPage: pid) == nil)
}

@Test func starterRegularFillsTwelveColumns() throws {
    for id in ["grandma3", "eos", "chimp"] {
        let l = ConsoleLayout.starter(adapterID: id, compact: false)
        try l.validate()
        let maxCol = l.pages[0].widgets.map { $0.rect.col + $0.rect.cols }.max() ?? 0
        #expect(maxCol == l.columns)
    }
}

@Test func storeCreatesThrottledBackupsAndKeepsNewest() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("grandosc-bk-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = LayoutStore(directory: dir, backupInterval: 100, keepBackups: 2)
    var l = ConsoleLayout.starter(adapterID: "eos", compact: false)
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    try store.save(l, compact: false, now: t0)                       // erste Datei, kein Backup
    #expect(store.backups(adapterID: "eos", compact: false).isEmpty)
    l.pages[0].name = "A"
    try store.save(l, compact: false, now: t0.addingTimeInterval(10)) // Backup 1
    l.pages[0].name = "B"
    try store.save(l, compact: false, now: t0.addingTimeInterval(20)) // gedrosselt
    #expect(store.backups(adapterID: "eos", compact: false).count == 1)
    l.pages[0].name = "C"
    try store.save(l, compact: false, now: t0.addingTimeInterval(200)) // Backup 2
    l.pages[0].name = "D"
    try store.save(l, compact: false, now: t0.addingTimeInterval(400)) // Backup 3, aeltestes faellt weg
    let b = store.backups(adapterID: "eos", compact: false)
    #expect(b.count == 2)
    #expect(b[0].date > b[1].date)
    #expect(store.loadBackup(b[0])?.pages[0].name == "C")
    #expect(store.load(adapterID: "eos", compact: false)?.pages[0].name == "D")
    #expect(store.backups(adapterID: "eos", compact: true).isEmpty)
}

@Test(arguments: ["grandma3", "eos", "chimp"], [true, false])
func surfacesAreValidStableAndTranslatable(adapterID: String, compact: Bool) throws {
    let l = ConsoleLayout.surface(adapterID: adapterID, compact: compact)
    try l.validate()
    #expect(l.pages.map(\.name) == (!compact ? (adapterID == "chimp" || adapterID == "grandma3" ? ["Pult"] : ["Executors", "Programmer"]) : ["Playback", "Programmer", "Befehle"]))
    #expect(l == ConsoleLayout.surface(adapterID: adapterID, compact: compact))   // stabile IDs
    let adapter: any ConsoleAdapter = switch adapterID {
    case "grandma3": GrandMA3Adapter()
    case "eos": EosAdapter()
    default: ChimpAdapter()
    }
    for w in l.pages.flatMap(\.widgets) {
        switch w.kind {
        case .fader:
            if let a = w.target.action(forValue: 0.5) { _ = try adapter.messages(for: a) }
        case .button, .toggle:
            if let a = w.target.action(pressed: true) { _ = try adapter.messages(for: a) }
        case .encoder:
            if let a = w.target.action(turn: 1) { _ = try adapter.messages(for: a) }
        case .label: break
        }
    }
    let c = l.surfaceBindingCounts
    #expect(c.bound > 0)
    if adapterID == "chimp" && compact { #expect(c.arrangementOnly == 0) }
}

@Test func demoModeIsOffByDefault() {
    #expect(AppDefaults.demoMode == false)
}

@Suite("MA3 Kommandozeile")
struct CommandBufferTests {
    @Test func buildsCommandFromKeys() {
        var b = CommandBuffer()
        for t in ["Fixture", "1", "Thru", "4", "At", "1", "0", "0"] { b.append(t) }
        #expect(b.text == "Fixture 1 Thru 4 At 100")
        b.backspace(); b.backspace()
        #expect(b.text == "Fixture 1 Thru 4 At 1")
        b.backspace(); b.backspace()
        #expect(b.text == "Fixture 1 Thru 4")
        b.clear()
        #expect(b.isEmpty)
    }

    @Test func decimalPointGluesToDigits() {
        var b = CommandBuffer()
        for t in ["At", "1", "2", ".", "5"] { b.append(t) }
        #expect(b.text == "At 12.5")
    }

    @Test func ma3KeypadKeysFillBufferInsteadOfSendingSingly() {
        let all = ConsoleLayout.surface(adapterID: "grandma3", compact: false).pages.flatMap(\.widgets)
        func target(_ t: String) -> WidgetTarget? { all.first { $0.kind == .button && $0.title == t }?.target }
        #expect(target("7") == .cmdToken("7"))
        #expect(target("At") == .cmdToken("At"))
        #expect(target("Fixture") == .cmdToken("Fixture"))
        #expect(target("Please") == .cmdEnter)
        #expect(target("Go +") == .command("Go+"))
    }

    @Test func ma3EncodersTurnAttributesRelatively() throws {
        let t = WidgetTarget.attribute("Pan", step: 5)
        #expect(t.action(turn: 2) == .command("Attribute \"Pan\" At + 10"))
        #expect(t.action(turn: -1) == .command("Attribute \"Pan\" At - 5"))
        #expect(WidgetTarget.attribute("", step: 2).action(turn: 3) == .command("At + 6"))
        let all = ConsoleLayout.surface(adapterID: "grandma3", compact: false).pages.flatMap(\.widgets)
        #expect(all.filter { $0.kind == .encoder && $0.target != .none }.count >= 5)
        #expect(all.contains { $0.kind == .label && $0.title == "@cmdline" })
    }
}

@Suite("Drehregler-Rechnung")
struct KnobMathTests {
    @Test func wrapAroundAtPi() {
        // Von knapp +180 Grad nach knapp -180 Grad ist eine kleine Drehung im Uhrzeigersinn, kein Sprung.
        let d = KnobMath.wrappedDelta(from: 179 * .pi / 180, to: -179 * .pi / 180)
        #expect(abs(d - 2 * .pi / 180) < 1e-9)
        let e = KnobMath.wrappedDelta(from: -179 * .pi / 180, to: 179 * .pi / 180)
        #expect(abs(e + 2 * .pi / 180) < 1e-9)
    }

    @Test func clockwiseQuarterTurnAroundCenter() {
        // Mittelpunkt (10,10): oben (10,0) nach rechts (20,10) ist +90 Grad (Bildschirmkoordinaten, y nach unten).
        let a = KnobMath.angle(x: 10, y: 0, centerX: 10, centerY: 10)
        let b = KnobMath.angle(x: 20, y: 10, centerX: 10, centerY: 10)
        #expect(abs(KnobMath.wrappedDelta(from: a, to: b) - .pi / 2) < 1e-9)
    }

    @Test func stepsAreCountedOnce() {
        let step = 10 * Double.pi / 180
        #expect(KnobMath.newSteps(totalAngle: 25 * .pi / 180, stepAngle: step, alreadySent: 0) == 2)
        #expect(KnobMath.newSteps(totalAngle: 25 * .pi / 180, stepAngle: step, alreadySent: 2) == 0)
        #expect(KnobMath.newSteps(totalAngle: -15 * .pi / 180, stepAngle: step, alreadySent: 2) == -3)
    }
}
