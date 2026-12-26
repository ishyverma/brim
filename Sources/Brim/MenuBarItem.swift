import AppKit

/// Brim in the menu bar: the plain place to find it, set it and stop it.
final class MenuBarItem: NSObject, NSMenuDelegate {
    static let shared = MenuBarItem()
    private var item: NSStatusItem?

    func show() {
        let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        i.button?.image = Self.sign
        i.button?.toolTip = "Brim"
        i.button?.setAccessibilityLabel("Brim")
        let m = NSMenu()
        m.delegate = self
        i.menu = m
        item = i
    }

    /// The same menu for the strip, which draws it like all the others.
    var lines: [MenuEntry] {
        let m = NSMenu(); menuNeedsUpdate(m)
        return m.items.enumerated().map { n, i in i.isSeparatorItem ? MenuEntry(isLine: true) : MenuEntry(title: i.title, ref: MenuRef(nil) { m.performActionForItem(at: n) }) }
    }

    /// Filled when it opens, so it always says how things are now.
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        let prefs = Prefs.shared
        m.addItem(Menu.item("Search", "magnifyingglass") { Island.shared.toggleSearch() })
        m.addItem(Menu.item("Settings…", "gearshape") { Island.shared.open(.settings) })
        m.addItem(Menu.item(prefs.replacesDock ? "Bring Back the Dock" : "Put the Dock Away", "dock.rectangle") { prefs.replacesDock.toggle(); Panel.shared.applyDock() })
        m.addItem(Menu.item(prefs.replacesMenuBar ? "Bring Back the Menu Bar" : "Take the Menu Bar’s Place", "menubar.rectangle") { prefs.replacesMenuBar.toggle(); if prefs.replacesMenuBar, !AXIsProcessTrusted() { Switcher.shared.askToReach() } })
        m.addItem(.separator())
        m.addItem(Menu.item("Stop Brim", "power") { NSApp.terminate(nil) })
    }

    /// Brim in small, looking over the edge. macOS colours it for a light or a dark menu bar.
    static let sign: NSImage = {
        let i = NSImage(size: CGSize(width: 20, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            let p = NSBezierPath()
            p.move(to: CGPoint(x: 3.5, y: 6)); p.line(to: CGPoint(x: 3.5, y: 9))
            p.curve(to: CGPoint(x: 10, y: 15.5), controlPoint1: CGPoint(x: 3.5, y: 13.2), controlPoint2: CGPoint(x: 5.8, y: 15.5))
            p.curve(to: CGPoint(x: 16.5, y: 9), controlPoint1: CGPoint(x: 14.2, y: 15.5), controlPoint2: CGPoint(x: 16.5, y: 13.2))
            p.line(to: CGPoint(x: 16.5, y: 6)); p.close()
            for x in [7.0, 11.0] { p.append(NSBezierPath(ovalIn: CGRect(x: x, y: 8.2, width: 2, height: 3.4))) }
            p.windingRule = .evenOdd
            p.fill()
            NSBezierPath(roundedRect: CGRect(x: 1, y: 3, width: 18, height: 2), xRadius: 1, yRadius: 1).fill()
            return true
        }
        i.isTemplate = true
        return i
    }()
}
