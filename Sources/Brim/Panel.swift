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

    /// Wherever the user goes. Room decides when the bar is to be seen.
    static let everywhere: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

    private init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 1440, height: 760), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        collectionBehavior = Self.everywhere
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        appearance = NSAppearance(named: .darkAqua)
        animationBehavior = .none
        contentView = Bar.shared
        usher.isOpaque = false; usher.backgroundColor = .clear; usher.alphaValue = 0; usher.ignoresMouseEvents = true
        usher.collectionBehavior = Self.everywhere; usher.animationBehavior = .none; usher.isReleasedWhenClosed = false
    }

    func show() {
        place()
        Bar.shared.start()
        orderFrontRegardless()
        WindowServer.pin(self)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Panel.shared.place() }
        }
        guard !Demo.isOn else { return }
        watch()
    }

    func place() {
        guard let s = Self.screen else { return }
        let height = min(760, s.frame.height - 40), top = Prefs.shared.atTop
        // The Dock, if it is still there, keeps its place and the bar floats above it. Once it is away that space is the bar's own.
        let dock = SystemDock.isAway && Prefs.shared.replacesDock ? 0 : max(0, s.visibleFrame.minY - s.frame.minY), menu = max(24, s.frame.maxY - s.visibleFrame.maxY)
        // Pictures and checks can be made out of sight.
        let aside: CGFloat = Demo.arguments.contains("--aside") ? s.frame.width - 1 : 0
        let r = CGRect(x: s.frame.minX + aside, y: top ? s.frame.maxY - menu - height : s.frame.minY, width: s.frame.width, height: height)
        if frame != r { setFrame(r, display: true) }
        Island.shared.fit(r.size, margin: top ? 6 : Demo.isOn || dock < 12 ? 6.5 : dock + 6)
        Room.shared.keep()
        checkDock()
        Crown.shared.place()
    }

    /// The Dock takes a moment to come or go, and the bar then finds its place again.
    func applyDock() {
        let away = Prefs.shared.replacesDock, room = away ? roomBelow : nil
        asked = away ? room ?? 0 : -1
        // The Dock is a third of the screen wide at least; once it is there its real place is known.
        if let room, let s = Self.screen { Lining.shared.expect(CGRect(x: s.frame.width * 0.3, y: s.frame.height - room, width: s.frame.width * 0.4, height: room)) } else { Lining.shared.expect(nil) }
        docking = Task { [docking] in
            await docking?.value
            await Self.setDock(away: away, room: room)
            for _ in 0..<8 { try? await Task.sleep(for: .milliseconds(400)); place(); Lining.shared.place(among: nil) }
        }
    }
    private var docking: Task<Void, Never>?, asked: CGFloat = -1
    /// With more than one screen the Dock goes where the pointer is, and the bar does not, so then it is hidden instead.
    private var roomBelow: CGFloat? { !Prefs.shared.atTop && NSScreen.screens.count == 1 ? Room.shared.reach : nil }
    /// The bar has another size or place, or there is another screen.
    private func checkDock() { if !Demo.isOn, asked >= 0, asked != roomBelow ?? 0 { applyDock() } }
    @concurrent private static func setDock(away: Bool, room: CGFloat?) async { if away { SystemDock.hide(room: room) } else { SystemDock.restore() } }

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
                Crown.shared.close()
            },
            NSEvent.addLocalMonitorForEvents(matching: moves) { e in Panel.shared.moved(e.type); return e },
            NSEvent.addLocalMonitorForEvents(matching: downs) { e in
                guard e.window === Panel.shared else { if e.window === Crown.shared.panel { Panel.shared.stopKeys(); Island.shared.clickedOutside() }; return e }
                Crown.shared.close()
                let island = Island.shared, p = Panel.shared.local, on = island.widget(at: p)
                if island.isOpen {
                    let within = island.card?.frame.contains(p) == true || (on == .pill && island.openFace != nil)
                    if !within, on == nil || on == .apps { island.clickedOutside() }
                }
                return e
            },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in (e.window === Crown.shared.panel ? Crown.shared.typed(e) : Panel.shared.typed(e)) ? nil : e },
        ].compactMap { $0 }
    }

    /// The pointer is on the last line of the screen, on the bar's side.
    var isAtEdge: Bool { let p = local; return p.x >= 0 && p.x <= frame.width && (Prefs.shared.atTop ? frame.height - p.y : p.y) <= 2 }

    private var glanced = CGPoint.zero
    /// The pointer has moved and nobody said so.
    func glance() {
        let p = NSEvent.mouseLocation
        guard p != glanced else { return }
        glanced = p
        moved(.mouseMoved)
    }

    private func moved(_ type: NSEvent.EventType) {
        Crown.shared.moved(type)
        if type == .leftMouseUp { Room.shared.mouseUp() }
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
        guard !hasKeys else { return stopKeys() }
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
            wantsKeys = Demo.takesKeys
            if Demo.takesKeys { makeKeyAndOrderFront(nil) }
            makeFirstResponder(island.surface == .search ? Field.Input.search : nil)
        case .rest, .notice:
            wantsKeys = false
            makeFirstResponder(nil)
            if isKeyWindow { giveBack() }
        default: break
        }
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

    func giveBack() {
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
