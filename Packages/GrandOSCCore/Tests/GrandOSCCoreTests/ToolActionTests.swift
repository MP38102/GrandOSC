import Testing
@testable import GrandOSCCore

@Suite struct ToolActionTests {
    @Test func chimpMerkmalUndPanTilt() throws {
        let a = ChimpAdapter()
        let f = try a.messages(for: .tool(.feature("gobo")))
        #expect(f.first?.address == "/chimp/programmer/feature/select/gobo")
        let p = try a.messages(for: .tool(.panTilt(pan: 0.25, tilt: 0.75)))
        #expect(p.first?.address == "/chimp/programmer/pan_tilt")
        #expect(p.first?.arguments.count == 2)
        #expect(!a.supports(tool: .tapTempo))
        #expect(!a.supports(tool: .color))
        #expect(throws: AdapterError.self) { try a.messages(for: .tool(.feature("nonsense"))) }
    }
    @Test func eosNutztKommandozeile() throws {
        let a = EosAdapter()
        let c = try a.messages(for: .tool(.color(red: 0, green: 0, blue: 1)))
        #expect(c.first?.address == "/eos/cmd")
        #expect(c.first?.arguments == [.string("Hue 240 Saturation 100#")])
        let p = try a.messages(for: .tool(.panTilt(pan: 0.5, tilt: 1)))
        #expect(p.first?.arguments == [.string("Pan At 50 Tilt At 100#")])
        #expect(!a.supports(tool: .feature) && !a.supports(tool: .tapTempo))
    }
    @Test func ma3Framing() throws {
        let a = GrandMA3Adapter()
        let m = try a.messages(for: .tool(.framing(.bladeA(2), 0.5)))
        #expect(m.first?.arguments == [.string("Attribute \"Blade2A\" At 0.50")])
        let r = try a.messages(for: .tool(.framing(.shaperRotation, 1)))
        #expect(r.first?.arguments == [.string("Attribute \"ShaperRot\" At 45.0")])
        #expect(throws: AdapterError.self) { try a.messages(for: .tool(.framing(.bladeB(5), 0))) }
        #expect(!ChimpAdapter().supports(tool: .framing))
        #expect(ChimpAdapter.framingTarget(.bladeB(3))! == (page: 1, encoder: 2))
        #expect(ChimpAdapter.framingTarget(.shaperRotation)! == (page: 2, encoder: 1))
        #expect(ChimpAdapter.framingTarget(.bladeRotation(1)) == nil)
        #expect(ChimpAdapter.framingPage(label: "Frame 3a") == 1)
    }
    @Test func ma3SendetAttributeUeberCmd() throws {
        let a = GrandMA3Adapter()
        let c = try a.messages(for: .tool(.color(red: 1, green: 0.5, blue: 0)))
        #expect(c.map(\.address) == ["/cmd", "/cmd", "/cmd"])
        #expect(c[1].arguments == [.string("Attribute \"ColorRGB_G\" At 50")])
        #expect(a.supports(tool: .panTilt) && !a.supports(tool: .tapTempo))
    }
}
