import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// One clear window across the top of the screen, always there. Opening the island only
/// redraws inside it, so nothing has to be created when a shortcut is pressed.
final class Panel: NSPanel {
    static let shared = Panel()
    static let canvas = CGSize(width: 1180, height: 640)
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
        if let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            Island.shared.fit(notch: CGSize(width: r.minX - l.maxX, height: s.safeAreaInsets.top), real: true)
        } else {
            Island.shared.fit(notch: CGSize(width: 150, height: max(24, s.frame.maxY - s.visibleFrame.maxY)), real: false)
        }
        setFrame(CGRect(x: s.frame.midX - Self.canvas.width / 2, y: s.frame.maxY - Self.canvas.height, width: Self.canvas.width, height: Self.canvas.height), display: true)
    }

    // MARK: Pointer

    /// The island's outline on screen. Everywhere else the window lets the pointer through.
    private func contains(_ p: CGPoint, margin: CGFloat = 0) -> Bool {
        let s = Island.shared.size
        return CGRect(x: frame.midX - s.width / 2, y: frame.maxY - s.height, width: s.width, height: s.height + 2).insetBy(dx: -margin, dy: -margin).contains(p)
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
        let p = NSEvent.mouseLocation, island = Island.shared
        let inside = contains(p, margin: island.isOpen ? 10 : 0)
        let through = !contains(p)
        if ignoresMouseEvents != through, island.surface != .drop { ignoresMouseEvents = through }
        switch type {
        case .leftMouseDragged: dragged(p)
        case .leftMouseUp:
            if island.surface == .drop { Task { try? await Task.sleep(for: .milliseconds(250)); if island.surface == .drop { island.show(.rest) } } }
        default: island.pointer(inside: inside)
        }
    }

    /// A file on its way up the screen makes the island open to catch it.
    private func dragged(_ p: CGPoint) {
        let near = abs(p.x - frame.midX) < 260 && p.y > frame.maxY - 110
        let island = Island.shared
        if island.surface == .drop {
            if !near, !contains(p, margin: 60) { island.show(.rest) }
            return
        }
        guard near, !island.isOpen else { return }
        let board = NSPasteboard(name: .drag)
        guard board.changeCount != dragCount, board.types?.contains(.fileURL) == true else { return }
        ignoresMouseEvents = false
        island.show(.drop)
    }

    private func pressed(_ e: NSEvent) {
        let island = Island.shared
        if e.type == .rightMouseDown, !island.isOpen {
            let menu = NSMenu()
            menu.addItem(withTitle: "Settings", action: #selector(openSettings), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Brim", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
            if let view = contentView { menu.popUp(positioning: nil, at: view.convert(e.locationInWindow, from: nil), in: view) }
            return
        }
        island.clickedInside()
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
}
