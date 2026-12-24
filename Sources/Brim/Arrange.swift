import AppKit
import BrimCore

/// Puts windows where they are wanted. Moving another app's window takes the Accessibility permission.
enum Arrange {
    nonisolated static let names: [(place: Place, name: String, symbol: String, keys: String)] = [
        (.left, "Left half", "rectangle.lefthalf.filled", "⌃⌥←"), (.right, "Right half", "rectangle.righthalf.filled", "⌃⌥→"),
        (.top, "Top half", "rectangle.tophalf.filled", "⌃⌥↑"), (.bottom, "Bottom half", "rectangle.bottomhalf.filled", "⌃⌥↓"),
        (.fill, "Fill the screen", "rectangle.fill", "⌃⌥↩"), (.centre, "Centre", "rectangle.center.inset.filled", "⌃⌥C"),
        (.topLeft, "Top left", "rectangle.inset.topleft.filled", ""), (.topRight, "Top right", "rectangle.inset.topright.filled", ""),
        (.bottomLeft, "Bottom left", "rectangle.inset.bottomleft.filled", ""), (.bottomRight, "Bottom right", "rectangle.inset.bottomright.filled", ""),
    ]
    /// Two apps answering the same keys would push one window two ways.
    static let rival: String? = [("com.knollsoft.Rectangle", "Rectangle"), ("com.knollsoft.Hookshot", "Rectangle Pro"), ("com.crowdcafe.windowmagnet", "Magnet"), ("com.manytricks.Moom", "Moom"), ("com.MrKai77.Loop", "Loop")]
        .first { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.0) != nil }?.1

    private static var last: (place: Place, window: CGRect, turn: Int)?

    static func put(_ place: Place, of pid: pid_t? = nil) {
        guard let pid = pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier, !Demo.isOn else { return }
        guard AXIsProcessTrusted() else { return Switcher.shared.askToReach() }
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        // Accessibility counts from the top of the first screen. The bar keeps its own strip.
        let island = Island.shared, strip = island.margin + island.barHeight, atTop = Prefs.shared.atTop, home = Panel.screen
        let areas = NSScreen.screens.map { s -> CGRect in
            var v = s.visibleFrame
            if s == home { if atTop { v.size.height -= strip } else { let floor = max(v.minY, s.frame.minY + strip); v = CGRect(x: v.minX, y: floor, width: v.width, height: v.maxY - floor) } }
            return CGRect(x: v.minX, y: top - v.maxY, width: v.width, height: v.height)
        }
        let before = last
        Task {
            guard let now = await move(pid, areas, place, before) else { return NSSound.beep() }
            last = now
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    /// Off the main thread: another app may take its time to answer.
    @concurrent private static func move(_ pid: pid_t, _ areas: [CGRect], _ place: Place, _ last: (place: Place, window: CGRect, turn: Int)?) async -> (place: Place, window: CGRect, turn: Int)? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.4)
        var found: CFTypeRef?
        if AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &found) != .success { AXUIElementCopyAttributeValue(app, kAXMainWindowAttribute as CFString, &found) }
        guard let found, CFGetTypeID(found) == AXUIElementGetTypeID() else { return nil }
        let w = found as! AXUIElement
        var full: CFTypeRef?
        if AXUIElementCopyAttributeValue(w, "AXFullScreen" as CFString, &full) == .success, full as? Bool == true { return nil }
        guard let was = frame(of: w), let area = areas.max(by: { shared($0, was) < shared($1, was) }) else { return nil }
        let again = last.map { $0.place == place && near($0.window, was) } ?? false, turn = again ? (last!.turn + 1) % 3 : 0
        var r = place.frame(in: area, turn: turn, size: was.size)
        // Size, place, size: a window near an edge will not grow past it until it has moved.
        set(w, kAXSizeAttribute, .cgSize, &r.size); set(w, kAXPositionAttribute, .cgPoint, &r.origin); set(w, kAXSizeAttribute, .cgSize, &r.size)
        return (place, frame(of: w) ?? r, turn)
    }
    nonisolated private static func set<T: BitwiseCopyable>(_ w: AXUIElement, _ key: String, _ type: AXValueType, _ v: inout T) { if let x = AXValueCreate(type, &v) { AXUIElementSetAttributeValue(w, key as CFString, x) } }
    nonisolated private static func frame(of w: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?, r = CGRect.zero
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &p) == .success, AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &s) == .success, let p, let s,
              AXValueGetValue(p as! AXValue, .cgPoint, &r.origin), AXValueGetValue(s as! AXValue, .cgSize, &r.size) else { return nil }
        return r
    }
    nonisolated private static func shared(_ a: CGRect, _ b: CGRect) -> CGFloat { let i = a.intersection(b); return i.isNull ? 0 : i.width * i.height }
    nonisolated private static func near(_ a: CGRect, _ b: CGRect) -> Bool { abs(a.minX - b.minX) < 4 && abs(a.minY - b.minY) < 4 && abs(a.width - b.width) < 4 && abs(a.height - b.height) < 4 }
}
