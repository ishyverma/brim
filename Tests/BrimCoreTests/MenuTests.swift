import BrimCore
import Testing

@Suite struct MenuTests {
    @Test func shortcuts() {
        #expect(MenuKeys.text(character: "n", modifiers: 0, virtualKey: nil, glyph: nil) == "⌘N")
        #expect(MenuKeys.text(character: "T", modifiers: 1, virtualKey: nil, glyph: nil) == "⇧⌘T")
        #expect(MenuKeys.text(character: "f", modifiers: 4, virtualKey: nil, glyph: nil) == "⌃⌘F")
        #expect(MenuKeys.text(character: nil, modifiers: 0, virtualKey: 123, glyph: nil) == "⌘←")
        #expect(MenuKeys.text(character: nil, modifiers: 10, virtualKey: nil, glyph: 23) == "⌥⌫")
        #expect(MenuKeys.text(character: nil, modifiers: 8, virtualKey: 96, glyph: nil) == "F5")
        #expect(MenuKeys.text(character: "\u{F703}", modifiers: 2, virtualKey: nil, glyph: nil) == "⌥⌘→")
        #expect(MenuKeys.text(character: nil, modifiers: 0, virtualKey: nil, glyph: nil) == "")
        #expect(MenuKeys.text(character: "🎤", modifiers: 8, virtualKey: nil, glyph: nil) == "")
        #expect(MenuKeys.text(character: "", modifiers: 0, virtualKey: nil, glyph: 0) == "")
    }
    /// A 982 point screen with a 33 point menu bar.
    @Test func whatFillsTheScreen() {
        #expect(Fit.fills(top: 0, bottom: 982, screen: (0, 982)))
        #expect(!Fit.fills(top: 33, bottom: 982, screen: (0, 982))) // Below the menu bar.
        #expect(!Fit.fills(top: 0, bottom: 924, screen: (0, 982))) // Above the bar.
    }
}
