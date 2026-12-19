import Testing
@testable import GrandOSCCore

@Suite struct DisplayFormatTests {
    @Test func shortCounts() {
        #expect(DisplayFormat.shortCount(0) == "0")
        #expect(DisplayFormat.shortCount(999) == "999")
        #expect(DisplayFormat.shortCount(1000) == "1.0K")
        #expect(DisplayFormat.shortCount(1349) == "1.3K")
        #expect(DisplayFormat.shortCount(12_400) == "12K")
        #expect(DisplayFormat.shortCount(1_250_000) == "1.2M")
        #expect(DisplayFormat.shortCount(-5) == "0")
    }

    @Test func hexRoundtrip() {
        #expect(DisplayFormat.parseHex("#FF9F1C") == 0xFF9F1C)
        #expect(DisplayFormat.parseHex(" 3da5ff ") == 0x3DA5FF)
        #expect(DisplayFormat.parseHex("#FFF") == nil)
        #expect(DisplayFormat.parseHex("zzzzzz") == nil)
        #expect(DisplayFormat.hex(0x3DA5FF) == "#3DA5FF")
        #expect(DisplayFormat.parseHex(DisplayFormat.hex(0x0A0B0C)) == 0x0A0B0C)
    }
}
