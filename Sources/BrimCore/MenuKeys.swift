/// Writes a menu item's shortcut the way macOS does, from what the accessibility interface says about it.
public enum MenuKeys {
    /// `modifiers` counts from Command: 1 adds Shift, 2 Option, 4 Control, and 8 takes Command away.
    public static func text(character: String?, modifiers: Int, virtualKey: Int?, glyph: Int?) -> String {
        guard let key = glyph.flatMap({ glyphs[$0] }) ?? virtualKey.flatMap({ keys[$0] }) ?? character.flatMap(written) else { return "" }
        return (modifiers & 4 != 0 ? "⌃" : "") + (modifiers & 2 != 0 ? "⌥" : "") + (modifiers & 1 != 0 ? "⇧" : "") + (modifiers & 8 != 0 ? "" : "⌘") + key
    }
    private static func written(_ s: String) -> String? {
        guard let c = s.unicodeScalars.first else { return nil }
        switch c.value {
        case 0x08, 0x7F: return "⌫"
        case 0x09: return "⇥"
        case 0x03, 0x0D: return "↩"
        case 0x1B: return "⎋"
        case 0x20: return "Space"
        case 0xF700: return "↑"
        case 0xF701: return "↓"
        case 0xF702: return "←"
        case 0xF703: return "→"
        case 0xF704...0xF717: return "F\(c.value - 0xF703)"
        // The globe and the microphone come as colour pictures, which look out of place here.
        case 0..<0x20, 0xE000...0xF8FF, 0x1F000...: return nil
        default: return s.uppercased()
        }
    }
    private static let glyphs: [Int: String] = {
        var g = [2: "⇥", 3: "⇤", 4: "⌤", 9: "Space", 10: "⌦", 11: "↩", 23: "⌫", 27: "⎋", 98: "⇞", 100: "←", 101: "→", 102: "↖", 104: "↑", 105: "↘", 106: "↓", 107: "⇟"]
        for n in 1...12 { g[110 + n] = "F\(n)" }
        return g
    }()
    private static let keys: [Int: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 76: "⌤", 115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
}

/// What to do about a window that reaches under the bar.
public enum Fit {
    /// As big as the whole screen, not just all of it that the bars leave free.
    public static func fills(top: Double, bottom: Double, screen: (top: Double, bottom: Double)) -> Bool { top <= screen.top + 1 && bottom >= screen.bottom - 1 }
}
