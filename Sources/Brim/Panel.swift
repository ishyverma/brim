import AppKit
import SwiftUI

/// One clear window along the edge of the screen, always there. Opening an island only moves layers inside it,
/// so nothing has to be created when a shortcut is pressed.
final class Panel: NSPanel {
    static let shared = Panel()
    private var monitors: [Any] = []
    private var dragCount = NSPasteboard(name: .drag).changeCount
    private var wasNear = false
    /// Takes the keyboard for a moment when the bar is done with it. When it leaves, macOS gives the keyboard back
    /// to the window that had it, and the bar itself never has to blink.
    private let usher = Usher(contentRect: CGRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private final class Usher: NSPanel { override var canBecomeKey: Bool { true } }

    static var screen: NSScreen? { NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first }

    private var wantsKeys = false
    override var canBecomeKey: Bool { wantsKeys || Island.shared.isOpen }
    override var canBecomeMain: Bool { false }

    /// On every desktop, and in no full-screen space.
    private static let atHome: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
    /// Search and the switcher still work there. They come alone, and the bar does not come with them.
    private static let visiting: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    private var isVisiting = false

    private init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 1440, height: 760), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        collectionBehavior = Self.atHome
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        appearance = NSAppearance(named: .darkAqua)
        animationBehavior = .none
        contentView = Bar.shared
        usher.isOpaque = false; usher.backgroundColor = .clear; usher.alphaValue = 0; usher.ignoresMouseEvents = true
        usher.collectionBehavior = Self.visiting; usher.animationBehavior = .none; usher.isReleasedWhenClosed = false
    }

    func show() {
        place()
        Bar.shared.start()
        orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Panel.shared.place() }
        }
        guard !Demo.isOn else { return }
        watch()
    }

    func place() {
        guard let s = Self.screen else { return }
        let height = min(760, s.frame.height - 40), top = Prefs.shared.atTop
        // The Dock, if it is still there, keeps its place and the bar floats above it.
        let dock = max(0, s.visibleFrame.minY - s.frame.minY), menu = max(24, s.frame.maxY - s.visibleFrame.maxY)
        let r = CGRect(x: s.frame.minX, y: top ? s.frame.maxY - menu - height : s.frame.minY, width: s.frame.width, height: height)
        if frame != r { setFrame(r, display: true) }
        Island.shared.fit(r.size, margin: top ? 6 : Demo.isOn || dock < 12 ? 8 : dock + 6)
    }

    /// The Dock takes a moment to come or go, and the bar then finds its place again.
    func applyDock() {
        let away = Prefs.shared.replacesDock
        Task {
            await Self.setDock(away: away)
            for _ in 0..<6 { try? await Task.sleep(for: .milliseconds(500)); place() }
        }
    }
    @concurrent private static func setDock(away: Bool) async { if away { SystemDock.hide() } else { SystemDock.restore() } }

    // MARK: Pointer

    private var local: CGPoint { let p = NSEvent.mouseLocation; return CGPoint(x: p.x - frame.minX, y: p.y - frame.minY) }
    var isPressed: Bool { NSEvent.pressedMouseButtons != 0 }
    var isOverPeek: Bool { Bar.shared.peek.holds(local) }

    /// Everywhere but on an island the window lets the pointer through.
    func updateThrough() {
        guard !Demo.isOn else { return }
        let p = local, on = isOverPeek || Bar.shared.isCarrying || Bar.shared.apps.isHolding || Island.shared.surface == .drop || Island.shared.card?.frame.contains(p) == true || (!Room.shared.tucked && Island.shared.widget(at: p) != nil)
        if ignoresMouseEvents == on { ignoresMouseEvents = !on }
    }

    private func watch() {
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        let downs: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: moves) { e in Panel.shared.moved(e.type) },
            NSEvent.addGlobalMonitorForEvents(matching: downs) { _ in
                Panel.shared.dragCount = NSPasteboard(name: .drag).changeCount
                Panel.shared.stopKeys()
                Island.shared.clickedOutside()
            },
            NSEvent.addLocalMonitorForEvents(matching: moves) { e in Panel.shared.moved(e.type); return e },
            NSEvent.addLocalMonitorForEvents(matching: downs) { e in
                guard e.window === Panel.shared else { return e }
                let island = Island.shared, p = Panel.shared.local, on = island.widget(at: p)
                if island.isOpen {
                    let within = island.card?.frame.contains(p) == true || (on == .pill && island.openFace != nil)
                    if !within, on == nil || on == .apps { island.clickedOutside() }
                }
                return e
            },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in Panel.shared.typed(e) ? nil : e },
        ].compactMap { $0 }
    }

    private func moved(_ type: NSEvent.EventType) {
        let p = local, island = Island.shared, room = Room.shared
        let reach = island.margin + island.barHeight + 30
        let depth = Prefs.shared.atTop ? frame.height - p.y : p.y, inside = p.x >= 0 && p.x <= frame.width
        // Most of the pointer's life is spent nowhere near the bar, and costs it nothing.
        let near = inside && depth < reach && depth > -40
        guard near || wasNear || island.isOpen || Bar.shared.peek.isUp || type == .leftMouseUp else { return }
        wasNear = near
        room.pointer(atEdge: inside && depth <= 2 && depth > -40, near: near)
        updateThrough()
        let on = room.tucked || island.card?.frame.contains(p) == true ? nil : island.widget(at: p)
        if !Bar.shared.isCarrying {
            Bar.shared.apps.pointer(on == .apps && !island.isOpen ? p.x - island.frames[.apps]!.minX : nil)
            if Bar.shared.peek.isUp, on != .apps, !isOverPeek { Bar.shared.peek.leaveSoon() }
        }
        switch type {
        case .leftMouseDragged: dragged(p, on)
        case .leftMouseUp:
            room.look()
            if island.surface == .drop { Task { try? await Task.sleep(for: .milliseconds(250)); if island.surface == .drop { island.show(.rest) } } }
        default: island.pointer(on: on)
        }
    }

    /// A file brought to the pill makes it open to catch it.
    private func dragged(_ p: CGPoint, _ on: Widget?) {
        let island = Island.shared
        if island.surface == .drop {
            if !island.isInside(p, margin: 50) { island.show(.rest) }
            return
        }
        guard on == .pill, !island.isOpen, !Bar.shared.isCarrying else { return }
        let board = NSPasteboard(name: .drag)
        guard board.changeCount != dragCount, board.types?.contains(.fileURL) == true else { return }
        ignoresMouseEvents = false
        island.show(.drop)
    }

    // MARK: Keys

    /// Arrow keys along the apps.
    private(set) var hasKeys = false
    func startKeys() {
        guard !hasKeys, isOnActiveSpace else { return stopKeys() }
        Island.shared.show(.rest)
        hasKeys = true; wantsKeys = true
        Room.shared.surfaceChanged()
        makeKeyAndOrderFront(nil); makeFirstResponder(nil)
        Bar.shared.apps.startKeys()
    }
    func stopKeys() {
        guard hasKeys else { return }
        hasKeys = false; wantsKeys = false
        Bar.shared.apps.stopKeys()
        giveBack()
        Room.shared.surfaceChanged()
    }

    func surfaceChanged() {
        let island = Island.shared
        switch island.surface {
        case .search, .switcher:
            if !isOnActiveSpace, !isVisiting { visit(true) }
            wantsKeys = Demo.takesKeys
            if Demo.takesKeys { makeKeyAndOrderFront(nil) }
            makeFirstResponder(island.surface == .search ? Field.Input.search : nil)
        case .rest, .notice:
            wantsKeys = false
            makeFirstResponder(nil)
            if isKeyWindow { giveBack() }
            if isVisiting { Task { try? await Task.sleep(for: .milliseconds(220)); if !Island.shared.isOpen { visit(false) } } }
        default: break
        }
    }

    /// Into a full-screen space and out again, with only the open island to be seen.
    private func visit(_ on: Bool) {
        isVisiting = on
        collectionBehavior = on ? Self.visiting : Self.atHome
        Bar.shared.alone(on)
        orderFrontRegardless()
    }

    // MARK: Text

    /// The first click into any field makes macOS build its text editor, with spelling and grammar, which froze the
    /// first search for a tenth of a second. So Brim clicks into one itself, unseen, just after launch.
    func warmText() {
        guard let f = Field.Input.search, !isKeyWindow, Island.shared.surface == .rest else { return }
        makeFirstResponder(f)
        if let t = f.currentEditor() as? NSTextView {
            // A name or a sum has no spelling to check.
            t.isContinuousSpellCheckingEnabled = false; t.isGrammarCheckingEnabled = false; t.isAutomaticSpellingCorrectionEnabled = false; t.isAutomaticTextCompletionEnabled = false
            t.isAutomaticQuoteSubstitutionEnabled = false; t.isAutomaticDashSubstitutionEnabled = false; t.isAutomaticTextReplacementEnabled = false; t.inlinePredictionType = .no; t.writingToolsBehavior = .none
        }
        makeFirstResponder(nil)
    }

    private func giveBack() {
        usher.makeKeyAndOrderFront(nil)
        usher.orderOut(nil)
    }

    private func typed(_ e: NSEvent) -> Bool {
        let island = Island.shared
        if hasKeys { return Bar.shared.apps.key(e) }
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
}
