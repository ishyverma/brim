import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// One clear window across the bottom of the screen, always there. Opening an island only
/// redraws inside it, so nothing has to be created when a shortcut is pressed.
final class Panel: NSPanel {
    static let shared = Panel()
    static let canvas = CGSize(width: 1440, height: 660)
    private var monitors: [Any] = []
    private var dragCount = NSPasteboard(name: .drag).changeCount

    static var screen: NSScreen? { NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    private init() {
        super.init(contentRect: CGRect(origin: .zero, size: Self.canvas), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        appearance = NSAppearance(named: .darkAqua)
        animationBehavior = .none
        let host = Host(rootView: IslandView())
        host.sizingOptions = []
        host.safeAreaRegions = []
        contentView = host
    }

    /// SwiftUI resets the pointer's picture on every layout, which costs more than drawing the island does.
    private final class Host: NSHostingView<IslandView> {
        override func cursorUpdate(with _: NSEvent) {}
    }

    func show() {
        place()
        orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Panel.shared.place() }
        }
        guard !Demo.isOn else { return }
        watch()
    }

    private func place() {
        guard let s = Self.screen else { return }
        // The Dock, if it is still there, keeps its place and the bar floats above it.
        let dock = max(0, s.visibleFrame.minY - s.frame.minY)
        Island.shared.fit(width: s.frame.width, margin: Demo.isOn || dock < 12 ? 8 : dock + 6)
        setFrame(CGRect(x: s.frame.minX, y: s.frame.minY, width: s.frame.width, height: Self.canvas.height + dock), display: true)
    }

    // MARK: Pointer

    private func local(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - frame.minX, y: p.y - frame.minY) }
    /// Everywhere but on an island the window lets the pointer through.
    private func contains(_ p: CGPoint, margin: CGFloat = 0) -> Bool {
        !Room.shared.tucked && Island.shared.isle(at: local(p), margin: margin) != nil
    }

    private func watch() {
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        let downs: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: moves) { e in Panel.shared.moved(e.type) },
            NSEvent.addGlobalMonitorForEvents(matching: downs) { _ in
                Panel.shared.dragCount = NSPasteboard(name: .drag).changeCount
                Island.shared.clickedOutside()
            },
            NSEvent.addLocalMonitorForEvents(matching: moves) { e in Panel.shared.moved(e.type); return e },
            NSEvent.addLocalMonitorForEvents(matching: downs) { e in
                guard e.window === Panel.shared else { return e }
                if Panel.shared.contains(NSEvent.mouseLocation) { Panel.shared.pressed(e) } else { Island.shared.clickedOutside() }
                return e
            },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in Panel.shared.typed(e) ? nil : e },
        ].compactMap { $0 }
    }

    private func moved(_ type: NSEvent.EventType) {
        let p = NSEvent.mouseLocation, at = local(p), island = Island.shared, room = Room.shared
        let onScreen = frame.contains(p) || (at.x >= 0 && at.x <= frame.width && at.y >= -1 && at.y < frame.height)
        room.pointer(atEdge: onScreen && at.y <= 2, near: onScreen && at.y < island.margin + Island.barHeight + 26)
        if ignoresMouseEvents == contains(p), island.surface != .drop { ignoresMouseEvents = !contains(p) }
        let isle = room.tucked ? nil : island.isle(at: at, margin: island.isOpen ? 10 : 0)
        AppBar.shared.pointer = isle == .apps ? at.x - island.frames[.apps]!.minX : nil
        switch type {
        case .leftMouseDragged: dragged(p, isle)
        case .leftMouseUp:
            room.lookSoon()
            if island.surface == .drop { Task { try? await Task.sleep(for: .milliseconds(250)); if island.surface == .drop { island.show(.rest) } } }
        default: island.pointer(on: isle)
        }
    }

    /// A file brought to the pill makes it open to catch it.
    private func dragged(_ p: CGPoint, _ isle: Isle?) {
        let island = Island.shared
        if island.surface == .drop {
            if !contains(p, margin: 50) { island.show(.rest) }
            return
        }
        guard isle == .pill, !island.isOpen else { return }
        let board = NSPasteboard(name: .drag)
        guard board.changeCount != dragCount, board.types?.contains(.fileURL) == true else { return }
        ignoresMouseEvents = false
        island.show(.drop)
    }

    private func pressed(_ e: NSEvent) {
        let island = Island.shared
        guard let isle = island.isle(at: local(NSEvent.mouseLocation)) else { return }
        if e.type == .rightMouseDown {
            // The apps have menus of their own.
            guard !island.isOpen, isle != .apps else { return }
            let menu = NSMenu()
            menu.addItem(withTitle: "Settings", action: #selector(openSettings), keyEquivalent: "").target = self
            menu.addItem(withTitle: Prefs.shared.replacesDock ? "Bring Back the Dock" : "Put the Dock Away", action: #selector(toggleDock), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Brim", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
            if let view = contentView { menu.popUp(positioning: nil, at: view.convert(e.locationInWindow, from: nil), in: view) }
            return
        }
        island.clicked(isle)
    }

    // MARK: Keys

    func surfaceChanged() {
        let island = Island.shared
        switch island.surface {
        case .search, .switcher:
            if Demo.takesKeys { makeKeyAndOrderFront(nil) }
            makeFirstResponder(island.surface == .search ? Field.Input.search : nil)
        case .rest, .notice:
            makeFirstResponder(nil)
            if isKeyWindow { resignToOthers() }
        default: break
        }
        guard !Demo.isOn else { return }
        let through = !contains(NSEvent.mouseLocation)
        if island.surface != .drop { ignoresMouseEvents = through }
    }

    /// Hands the keyboard back to whichever app had it. Hiding and showing again is what does that for a panel.
    private func resignToOthers() {
        orderOut(nil)
        orderFrontRegardless()
    }

    private func typed(_ e: NSEvent) -> Bool {
        let island = Island.shared
        if island.surface == .switcher { return Switcher.shared.typed(e) }
        if e.keyCode == 53 { island.close(); return true }
        // Typing with a tab open goes straight to search.
        if case .panel = island.surface, !(firstResponder is NSText), e.modifierFlags.intersection([.command, .control]).isEmpty,
           let c = e.characters, c.first?.isLetter == true || c.first?.isNumber == true {
            Search.shared.reset()
            Search.shared.query = c
            island.show(.search)
            return true
        }
        return false
    }

    @objc private func openSettings() { Island.shared.open(.settings, pin: true) }
    @objc private func toggleDock() { Prefs.shared.replacesDock.toggle(); applyDock() }
    /// The Dock takes a moment to come or go, and the bar then finds its place again.
    func applyDock() {
        let away = Prefs.shared.replacesDock
        Task {
            await Self.setDock(away: away)
            for _ in 0..<6 { try? await Task.sleep(for: .milliseconds(500)); place() }
        }
    }
    @concurrent private static func setDock(away: Bool) async { if away { SystemDock.hide() } else { SystemDock.restore() } }
}
