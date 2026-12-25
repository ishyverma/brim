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

    /// The bar in small: a pill between two islands. macOS colours it for a light or a dark menu bar.
    static let sign: NSImage = {
        let i = NSImage(size: CGSize(width: 20, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            for r in [CGRect(x: 1, y: 7, width: 4, height: 4), CGRect(x: 6.5, y: 5.75, width: 7, height: 6.5), CGRect(x: 15, y: 7, width: 4, height: 4)] { NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill() }
            return true
        }
        i.isTemplate = true
        return i
    }()
}
