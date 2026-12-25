import AppKit
import ScreenCaptureKit
import SwiftUI

/// The apps on the bar. The icons are plain layers: following the pointer only moves pictures, and takes no layout at all.
final class AppsView: NSView {
    enum Slot: Equatable { case search, app(AppBar.Item), trash
        var key: String { switch self { case .search: "search"; case .app(let i): i.path; case .trash: "trash" } }
        var name: String { switch self { case .search: "Search"; case .app(let i): i.name; case .trash: "Trash" } }
        var item: AppBar.Item? { if case .app(let i) = self { i } else { nil } }
    }
    private var slots: [Slot] = []
    private var icons: [String: IconView] = [:]
    weak var tip: TipView?
    /// Room above the bar for icons that rise.
    private static let headroom: CGFloat = 30
    private static let inset: CGFloat = 6

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(true); setAccessibilityRole(.toolbar); setAccessibilityLabel("Apps")
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
    override func hitTest(_ p: NSPoint) -> NSView? { frame.contains(p) ? self : nil }

    // MARK: Where the icons go

    private var pitch: CGFloat { Island.shared.pitch }
    private var side: CGFloat { min(Prefs.shared.size.icon, pitch - 3) }
    private var bar: CGFloat { Island.shared.barHeight + Island.taller }
    private var top: Bool { Prefs.shared.atTop }
    private func middle(_ n: Int) -> CGFloat { Self.inset + pitch * (CGFloat(n) + 0.5) }
    private var floor: CGFloat { (top ? Self.headroom : 0) + (bar - side) / 2 + 1 }

    /// Returns how far it was moved.
    func place(_ f: CGRect) -> CGPoint {
        let old = frame.origin
        let r = CGRect(x: f.minX, y: f.minY - (top ? Self.headroom : 0), width: f.width, height: f.height + Self.headroom)
        if frame != r { frame = r }
        fill()
        return old == .zero ? .zero : CGPoint(x: old.x - r.minX, y: old.y - r.minY)
    }

    /// Matches the icons to the apps. Those that stay glide to their new places; new ones grow in, others shrink away.
    private func fill() {
        slots = [.search] + AppBar.shared.items.map(Slot.app) + [.trash]
        let keys = Set(slots.map(\.key))
        for (k, v) in icons where !keys.contains(k) { icons[k] = nil; v.leave() }
        for (n, s) in slots.enumerated() {
            let r = CGRect(x: middle(n) - side / 2, y: floor, width: side, height: side)
            if let v = icons[s.key] {
                v.slot = s
                guard s.key != held?.key, v.frame != r else { continue }
                let old = v.frame
                v.frame = r
                Motion.making.add("position.x", from: old.minX - r.minX, to: v.layer)
                Motion.making.add("position.y", from: old.minY - r.minY, to: v.layer)
            } else {
                let v = IconView(s)
                v.frame = r
                icons[s.key] = v
                addSubview(v)
                v.arrive()
            }
        }
        refresh()
        if amount > 0 { magnify() }
    }
    func paint() { icons.values.forEach { $0.paint() } }
    /// Dots, badges and hops.
    func refresh() {
        for s in slots { if let i = s.item { icons[s.key]?.show(running: i.pid != nil, active: i.pid != nil && i.pid == AppBar.shared.active, badge: AppBar.shared.badges[i.path] ?? "", hopping: AppBar.shared.launching.contains(i.path)) } }
    }

    // MARK: Following the pointer

    private var pointed: CGFloat?
    /// How much of the swell is there, 0 to 1. Following the pointer has no lag; only arriving and leaving are eased.
    private var amount: CGFloat = 0
    private var lastX: CGFloat = 0
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval = 0
    /// The icon the arrow keys are on.
    private(set) var focus: Int? { didSet { if let f = focus { pointer(middle(f)); NSAccessibility.post(element: icons[slots[f].key] as Any, notification: .focusedUIElementChanged) } else { pointer(nil) } } }

    func pointer(_ x: CGFloat?) {
        guard held == nil else { return }
        if x == nil, focus != nil { return }
        guard x != nil || pointed != nil else { return }
        pointed = x
        if let x { lastX = x }
        let n = x.map(index)
        if n != named { named = n; label(); peekSoon() }
        guard Prefs.shared.magnifies, !Motion.reduced else { return }
        if x != nil, amount >= 1 { magnify(); return }
        guard link == nil else { return }
        lastTick = CACurrentMediaTime()
        let l = displayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
    }
    @objc private func tick(_ l: CADisplayLink) {
        let now = CACurrentMediaTime(), dt = min(0.05, now - lastTick)
        lastTick = now
        let goal: CGFloat = pointed == nil ? 0 : 1
        amount += (goal - amount) * (1 - exp(-dt * (goal == 1 ? 26 : 20)))
        if abs(goal - amount) < 0.004 { amount = goal; l.invalidate(); link = nil }
        magnify()
    }
    private func magnify() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (n, s) in slots.enumerated() where s.key != held?.key {
            let w = lean(n)
            icons[s.key]?.grow(w.scale, w.shift, top: top)
        }
        if let n = named { tip?.move(to: tipPoint(n)) }
        CATransaction.commit()
    }
    /// The nearest icon rises most, and its neighbours lean away to give it room.
    private func lean(_ n: Int) -> (scale: CGFloat, shift: CGFloat) {
        guard amount > 0 else { return (1, 0) }
        let d = (middle(n) - lastX) / pitch
        // Towards the ends there is less room to lean into.
        let beyond = CGFloat(d > 0 ? slots.count - 1 - n : n), room = min(1, (beyond + 0.3) / 1.6)
        return (1 + 0.38 * amount * exp(-d * d / 1.6), 0.32 * pitch * amount * d * exp(-d * d / 4) * room)
    }
    private func index(_ x: CGFloat) -> Int { min(slots.count - 1, max(0, Int((x - Self.inset) / pitch))) }

    // MARK: Its name, and its windows

    private var named: Int?
    private var peeking: Task<Void, Never>?
    private func tipPoint(_ n: Int) -> CGPoint {
        let rise = amount * 0.38 * side
        return CGPoint(x: frame.minX + middle(n) + lean(n).shift, y: top ? frame.maxY - bar - 11 - rise : frame.minY + bar + 11 + rise)
    }
    private func label() {
        guard let n = named, slots.indices.contains(n), !Island.shared.isOpen, pressedAt == nil || held != nil else { tip?.hide(); return }
        tip?.show(slots[n].name, at: tipPoint(n), below: top)
    }
    private func peekSoon() {
        peeking?.cancel()
        let peek = Bar.shared.peek
        guard let n = named, slots.indices.contains(n), let item = slots[n].item, let pid = item.pid, !Island.shared.isOpen else {
            // Time to cross the gap from the icon to its windows.
            if named == nil { peek.leaveSoon() } else { peek.hide() }
            return
        }
        // Once one app's windows are showing, the next one's come at once.
        let wait = peek.isUp ? 110 : 450
        peeking = Task {
            try? await Task.sleep(for: .milliseconds(wait))
            guard !Task.isCancelled, named == n, held == nil else { return }
            let found = await peek.look(pid, item.path)
            guard !Task.isCancelled, named == n, held == nil, !found.isEmpty else { peek.hide(); return }
            tip?.hide()
            peek.show(found, over: CGPoint(x: frame.minX + middle(n), y: top ? frame.maxY - bar - 10 : frame.minY + bar + 10), below: top)
        }
    }

    /// For pictures: the windows of the app at a place, as if the pointer had rested there.
    func peekDemo(_ n: Int) {
        guard slots.indices.contains(n), let item = slots[n].item else { return }
        Task { let peek = Bar.shared.peek, found = await peek.look(1, item.path); peek.show(Array(found.prefix(n % 4 == 0 ? 1 : 2)), over: CGPoint(x: frame.minX + middle(n), y: frame.minY + bar + 10), below: false) }
    }

    // MARK: Clicks, and moving icons about

    private struct Held { let key: String, grab: CGPoint; var out = false }
    private var held: Held?
    private var pressedAt: (n: Int, p: CGPoint)?
    var isHolding: Bool { held != nil }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), n = index(p.x)
        focus = nil; pointer(p.x)
        pressedAt = (n, p)
        tip?.hide(); peeking?.cancel(); Bar.shared.peek.hide()
        icons[slots[n].key]?.dim(true)
    }
    override func mouseDragged(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if held == nil, let g = pressedAt, hypot(p.x - g.p.x, p.y - g.p.y) > 5, slots[g.n].item != nil, let v = icons[slots[g.n].key] {
            // Its place under the pointer is where it was grabbed.
            held = Held(key: slots[g.n].key, grab: CGPoint(x: g.p.x - v.frame.midX, y: g.p.y - v.frame.midY))
            pointed = nil; amount = 0; link?.invalidate(); link = nil
            CATransaction.begin(); CATransaction.setAnimationDuration(0.15)
            for i in icons.values where i !== v { i.grow(1, 0, top: top) }
            v.lift(true)
            CATransaction.commit()
        }
        guard var h = held, let v = icons[h.key] else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        v.frame.origin = CGPoint(x: p.x - h.grab.x - side / 2, y: p.y - h.grab.y - side / 2)
        CATransaction.commit()
        let far = top ? p.y < frame.height - bar - 56 : p.y > bar + 56
        if far != h.out {
            h.out = far; held = h
            v.fadeForRemoval(far)
        }
        if far { tip?.show("Remove", at: CGPoint(x: frame.minX + v.frame.midX, y: frame.minY + v.frame.maxY + 14), below: false) } else {
            tip?.hide()
            let to = min(AppBar.shared.items.count - 1, max(0, index(v.frame.midX) - 1))
            if AppBar.shared.place(h.key, at: to) { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now); fill() }
        }
    }
    override func mouseUp(with e: NSEvent) {
        let g = pressedAt
        pressedAt = nil
        if let h = held {
            held = nil
            let v = icons[h.key]
            v?.dim(false); v?.lift(false); v?.fadeForRemoval(false)
            tip?.hide()
            if h.out { AppBar.shared.unkeep(h.key) } else { AppBar.shared.keep(h.key) }
            land(v, h.key)
            return
        }
        guard let g, slots.indices.contains(g.n) else { return }
        icons[slots[g.n].key]?.dim(false)
        if index(convert(e.locationInWindow, from: nil).x) == g.n { press(g.n) }
    }
    /// Lets go: from wherever it is in the air to its place.
    private func land(_ v: IconView?, _ key: String) {
        guard let v, icons[key] != nil, let n = slots.firstIndex(where: { $0.key == key }) else { return }
        let old = v.frame, r = CGRect(x: middle(n) - side / 2, y: floor, width: side, height: side)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        v.frame = r
        Motion.landing.add("position.x", from: old.minX - r.minX, to: v.layer)
        Motion.landing.add("position.y", from: old.minY - r.minY, to: v.layer)
        CATransaction.commit()
        fill()
    }
    private func press(_ n: Int) {
        switch slots[n] {
        case .search: Island.shared.toggleSearch()
        case .app(let i): AppBar.shared.click(i)
        case .trash: AppBar.openTrash()
        }
    }
    func pressFromAccessibility(_ key: String) { if let n = slots.firstIndex(where: { $0.key == key }) { press(n) } }

    override func rightMouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), bar = AppBar.shared
        tip?.hide(); peeking?.cancel(); Bar.shared.peek.hide()
        guard let i = slots[index(p.x)].item else { Menu.bar(.apps).popUp(positioning: nil, at: p, in: self); return }
        let m = NSMenu()
        if i.pid == nil { m.addItem(Menu.item("Open", "arrow.up.forward.app") { bar.click(i) }) } else {
            m.addItem(Menu.item("Bring Forward", "macwindow") { bar.bringForward(i) })
            m.addItem(Menu.item("Hide", "eye.slash") { bar.hide(i) })
            let move = NSMenuItem(title: "Move Window", action: nil, keyEquivalent: ""), sub = NSMenu()
            move.image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: nil)
            for a in Arrange.names { sub.addItem(Menu.item(a.name, a.symbol) { bar.bringForward(i); Arrange.put(a.place, of: i.pid) }) }
            move.submenu = sub; m.addItem(move)
        }
        m.addItem(.separator())
        m.addItem(Menu.item("Keep on the Bar", "pin", on: i.kept) { if i.kept { bar.unkeep(i.path) } else { bar.keep(i.path) } })
        m.addItem(Menu.item("Show in Finder", "folder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: i.path)]) })
        if i.pid != nil, i.name != "Finder" { m.addItem(.separator()); m.addItem(Menu.item("Quit", "xmark.circle") { bar.quit(i) }) }
        m.popUp(positioning: nil, at: p, in: self)
    }

    // MARK: The keyboard

    func startKeys() { focus = slots.firstIndex { $0.item?.pid != nil && $0.item?.pid == AppBar.shared.active } ?? 0 }
    func stopKeys() { focus = nil }
    func key(_ e: NSEvent) -> Bool {
        guard let f = focus else { return false }
        switch e.keyCode {
        case 123: focus = (f + slots.count - 1) % slots.count
        case 124, 48: focus = (f + 1) % slots.count
        case 36, 76, 49: Panel.shared.stopKeys(); press(f)
        case 53: Panel.shared.stopKeys()
        default:
            // The first letter jumps to the next app that starts with it.
            guard let c = e.charactersIgnoringModifiers?.lowercased(), !c.isEmpty else { return true }
            if let n = (1...slots.count).map({ (f + $0) % slots.count }).first(where: { slots[$0].name.lowercased().hasPrefix(c) }) { focus = n }
        }
        return true
    }

    // MARK: Files dropped on it

    private func files(_ i: NSDraggingInfo) -> [URL] { i.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [] }
    private var target: String? { didSet { if target != oldValue { if let o = oldValue { icons[o]?.dim(false) }; if let t = target { icons[t]?.dim(true) } } } }
    /// Apps and folders are kept on the bar; other files are opened with the app under them.
    private func keeps(_ u: [URL]) -> Bool { u.allSatisfy { $0.pathExtension == "app" || $0.hasDirectoryPath } }
    override func draggingUpdated(_ i: NSDraggingInfo) -> NSDragOperation {
        let p = convert(i.draggingLocation, from: nil), n = index(p.x), u = files(i)
        named = nil; tip?.hide()
        if case .trash = slots[n] { target = "trash"; tip?.show("Move to Trash", at: tipPoint(n), below: top); return .delete.union(.generic) }
        if keeps(u) { target = nil; tip?.show("Keep here", at: CGPoint(x: frame.minX + p.x, y: tipPoint(n).y), below: top); return .copy.union(.generic) }
        guard let item = slots[n].item, item.isApp else { target = nil; return [] }
        target = item.path
        tip?.show("Open with \(item.name)", at: tipPoint(n), below: top)
        return .copy.union(.generic)
    }
    override func draggingEntered(_ i: NSDraggingInfo) -> NSDragOperation { draggingUpdated(i) }
    override func draggingExited(_: NSDraggingInfo?) { target = nil; tip?.hide() }
    override func performDragOperation(_ i: NSDraggingInfo) -> Bool {
        let u = files(i), n = index(convert(i.draggingLocation, from: nil).x)
        target = nil; tip?.hide()
        guard !u.isEmpty else { return false }
        if case .trash = slots[n] { AppBar.trash(u); return true }
        if keeps(u) { for x in u { AppBar.shared.keep(x.path); _ = AppBar.shared.place(x.path, at: max(0, min(n - 1, AppBar.shared.items.count - 1))) }; return true }
        guard let item = slots[n].item, item.isApp else { return false }
        AppBar.shared.open(u, with: item)
        return true
    }

    override func accessibilityChildren() -> [Any]? { slots.compactMap { icons[$0.key] } }
}

/// One icon with its dot and badge.
final class IconView: NSView {
    var slot: AppsView.Slot { didSet { if slot != oldValue { setAccessibilityLabel(slot.name) } } }
    private let picture = CALayer(), dot = CALayer(), badge = CALayer(), count = CATextLayer()
    private var shown = (running: false, active: false, badge: "", hopping: false)

    init(_ s: AppsView.Slot) {
        slot = s
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        picture.contentsGravity = .resizeAspect; picture.minificationFilter = .trilinear
        layer?.addSublayer(picture)
        dot.cornerRadius = 1.75; dot.opacity = 0
        layer?.addSublayer(dot)
        badge.backgroundColor = CGColor(srgbRed: 1, green: 0.27, blue: 0.23, alpha: 1); badge.cornerRadius = 8; badge.opacity = 0
        count.font = NSFont.systemFont(ofSize: 10.5, weight: .bold); count.fontSize = 10.5; count.alignmentMode = .center; count.contentsScale = 2; count.foregroundColor = .white
        badge.addSublayer(count)
        layer?.addSublayer(badge)
        setAccessibilityElement(true); setAccessibilityRole(.button); setAccessibilityLabel(s.name)
        load()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_: NSPoint) -> NSView? { nil }
    override func accessibilityPerformPress() -> Bool { Bar.shared.apps.pressFromAccessibility(slot.key); return true }

    private func load() {
        switch slot {
        case .search: picture.contents = Self.symbol("magnifyingglass", NSColor(Theme.shared.accent)); picture.name = "accent"
        case .trash: picture.contents = Self.symbol("trash.fill", .white)
        case .app(let i):
            if let c = Icons.cached(i.path) { picture.contents = c } else { Task { picture.contents = await Icons.load(i.path) } }
        }
    }
    /// The bar's own buttons, drawn like icons: the same tile, a plain sign.
    private static func symbol(_ name: String, _ color: NSColor) -> NSImage {
        NSImage(size: CGSize(width: 48, height: 48), flipped: false) { r in
            color.withAlphaComponent(0.17).setFill()
            NSBezierPath(roundedRect: r.insetBy(dx: 4, dy: 4), xRadius: 10, yRadius: 10).fill()
            let s = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 19, weight: .bold).applying(.init(paletteColors: [color.withAlphaComponent(0.95)])))
            if let s { s.draw(in: CGRect(x: r.midX - s.size.width / 2, y: r.midY - s.size.height / 2, width: s.size.width, height: s.size.height)) }
            return true
        }
    }
    func paint() { if case .search = slot { load() }; colour() }
    private func colour() { dot.backgroundColor = shown.active ? NSColor(Theme.shared.accent).cgColor : CGColor(gray: 1, alpha: 0.6) }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        picture.frame = bounds
        placeDot(); placeBadge()
        CATransaction.commit()
    }
    private func placeDot() {
        let w: CGFloat = shown.active ? 14 : 4
        dot.frame = CGRect(x: (bounds.width - w) / 2, y: -5, width: w, height: 3.5)
    }
    private func placeBadge() {
        let w = max(16, CGFloat(shown.badge.count) * 6.5 + 9)
        badge.frame = CGRect(x: bounds.width - w + 5, y: bounds.height - 13, width: w, height: 16)
        count.frame = CGRect(x: 0, y: 1, width: w, height: 14)
    }

    func show(running: Bool, active: Bool, badge text: String, hopping: Bool) {
        let old = shown
        guard old != (running, active, text, hopping) else { return }
        shown = (running, active, text, hopping)
        CATransaction.begin(); CATransaction.setAnimationDuration(0.22)
        dot.opacity = running ? 1 : 0; colour(); placeDot()
        if !text.isEmpty { count.string = text }
        badge.opacity = text.isEmpty ? 0 : 1; placeBadge()
        CATransaction.commit()
        if text != old.badge, !text.isEmpty, !Motion.reduced {
            let a = CASpringAnimation(perceptualDuration: 0.35, bounce: 0.45); a.keyPath = "transform.scale"; a.fromValue = 0.4; a.toValue = 1
            badge.add(a, forKey: "pop")
        }
        setAccessibilityValue([active ? "In front" : running ? "Running" : "", text.isEmpty ? "" : "\(text) unread"].filter { !$0.isEmpty }.joined(separator: ", "))
        if hopping != old.hopping { hop(hopping) }
    }
    /// Hops until the app is up, and finishes the hop it is in.
    private func hop(_ on: Bool) {
        guard !Motion.reduced else { return }
        guard on else { if let a = layer?.animation(forKey: "hop")?.copy() as? CAKeyframeAnimation { a.repeatCount = 1; layer?.removeAnimation(forKey: "hop") }; return }
        let a = CAKeyframeAnimation(keyPath: "position.y")
        a.values = [0, 15, 0, 0]; a.keyTimes = [0, 0.4, 0.8, 1]
        a.timingFunctions = [CAMediaTimingFunction(controlPoints: 0.1, 0.7, 0.4, 1), CAMediaTimingFunction(controlPoints: 0.6, 0, 0.9, 0.3), CAMediaTimingFunction(name: .linear)]
        a.duration = 0.62; a.repeatCount = 20; a.isAdditive = true
        layer?.add(a, forKey: "hop")
    }

    /// Bigger from the bar's edge, and a little to the side.
    func grow(_ s: CGFloat, _ shift: CGFloat, top: Bool) {
        let w = bounds.width
        layer?.transform = CATransform3DScale(CATransform3DMakeTranslation(shift + w * (1 - s) / 2, top ? w * (1 - s) : 0, 0), s, s, 1)
    }
    func dim(_ on: Bool) { CATransaction.begin(); CATransaction.setAnimationDuration(on ? 0.04 : 0.2); picture.opacity = on ? 0.6 : 1; CATransaction.commit() }
    func lift(_ on: Bool) {
        layer?.zPosition = on ? 5 : 0
        let s: CGFloat = on ? 1.16 : 1, w = bounds.width
        let to = CATransform3DScale(CATransform3DMakeTranslation(w * (1 - s) / 2, w * (1 - s) / 2, 0), s, s, 1)
        let a = CASpringAnimation(perceptualDuration: 0.22, bounce: 0.2); a.keyPath = "transform"; a.fromValue = layer?.presentation()?.transform; a.toValue = to
        layer?.transform = to; layer?.add(a, forKey: "lift")
        layer?.shadowColor = .black; layer?.shadowRadius = 8; layer?.shadowOffset = CGSize(width: 0, height: -5); layer?.shadowOpacity = on ? 0.4 : 0
        dot.isHidden = on
    }
    func fadeForRemoval(_ on: Bool) { CATransaction.begin(); CATransaction.setAnimationDuration(0.15); layer?.opacity = on ? 0.55 : 1; CATransaction.commit() }
    func arrive() {
        guard !Motion.reduced else { return }
        let w = Prefs.shared.size.icon
        let a = CASpringAnimation(perceptualDuration: 0.36, bounce: 0.25); a.keyPath = "transform"
        a.fromValue = CATransform3DScale(CATransform3DMakeTranslation(w * 0.35, w * 0.35, 0), 0.3, 0.3, 1); a.toValue = CATransform3DIdentity
        layer?.add(a, forKey: "arrive")
        layer?.fade(from: 0, over: 0.2)
    }
    func leave() {
        let w = bounds.width
        CATransaction.begin(); CATransaction.setAnimationDuration(0.16)
        CATransaction.setCompletionBlock { [weak self] in MainActor.assumeIsolated { self?.removeFromSuperview() } }
        let a = CABasicAnimation(keyPath: "transform"); a.toValue = CATransform3DScale(CATransform3DMakeTranslation(w * 0.35, w * 0.35, 0), 0.3, 0.3, 1); a.fillMode = .forwards; a.isRemovedOnCompletion = false
        let o = CABasicAnimation(keyPath: "opacity"); o.toValue = 0; o.fillMode = .forwards; o.isRemovedOnCompletion = false
        layer?.add(a, forKey: "leave"); layer?.add(o, forKey: "gone")
        CATransaction.commit()
        setAccessibilityElement(false)
    }
}

/// The name over an icon. It comes up out of the bar once, and then follows the pointer along.
final class TipView: NSView {
    private let text = NSTextField(labelWithString: "")
    private var up = false, below = false
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerCurve = .continuous; layer?.cornerRadius = 15
        text.font = .fig(13); text.textColor = .white; text.alignment = .center
        addSubview(text)
        alphaValue = 0
        setAccessibilityHidden(true)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_: NSPoint) -> NSView? { nil }
    func paint() { layer?.backgroundColor = NSColor(Theme.shared.body).cgColor; layer?.borderWidth = 0.5; layer?.borderColor = CGColor(gray: 1, alpha: 0.13) }

    func show(_ s: String, at p: CGPoint, below b: Bool) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        below = b
        if text.stringValue != s || frame.isEmpty {
            text.stringValue = s
            let w = min(320, text.intrinsicContentSize.width.rounded(.up)) + 28, h = text.intrinsicContentSize.height
            setFrameSize(CGSize(width: w, height: 30))
            text.frame = CGRect(x: 0, y: (30 - h) / 2, width: w, height: h)
        }
        place(p)
        if !up {
            up = true
            let a = Float(alphaValue)
            alphaValue = 1
            layer?.fade(from: a, over: 0.12)
            Glide(response: 0.24, damping: 0.86).add("position.y", from: b ? 8 : -8, to: layer)
        }
        CATransaction.commit()
    }
    /// Follows its icon. Once it is on its way back it follows nothing.
    func move(to p: CGPoint) { if up { place(p) } }
    private func place(_ p: CGPoint) { setFrameOrigin(CGPoint(x: (p.x - frame.width / 2).rounded(), y: below ? p.y - frame.height : p.y)) }
    func hide() {
        guard up else { return }
        up = false; alphaValue = 0
        layer?.fade(from: 1, over: 0.08)
    }
    /// For the check: put away means put away.
    var mistake: String? { up == (alphaValue > 0) ? nil : "a label was left behind" }
}

/// An app's windows, over its icon. Click one to go there.
final class PeekView: NSView {
    struct Pane: Identifiable, Equatable { let win: Win, picture: NSImage; var id: CGWindowID { win.window } }
    @Observable final class Content { var panes: [Pane] = [] }
    /// One app's windows. There are a few of these, and they take turns.
    private final class Page: NSHostingView<Panes> {
        let content = Content()
        var path = ""
        init() { super.init(rootView: Panes(content: content)); sizingOptions = []; safeAreaRegions = []; wantsLayer = true; alphaValue = 0 }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        @available(*, unavailable) required init(rootView: Panes) { fatalError() }
        override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
    }
    private lazy var pages = (0..<4).map { _ in Page() }
    private var page: Page?
    private let frameView = NSView(), reel = Reel()
    private(set) var isUp = false
    private var leaving: Task<Void, Never>?, overAt: CGFloat = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        frameView.wantsLayer = true
        frameView.layer?.masksToBounds = true; frameView.layer?.cornerCurve = .continuous; frameView.layer?.cornerRadius = 20
        addSubview(frameView); frameView.addSubview(reel)
        layer?.cornerCurve = .continuous; layer?.cornerRadius = 20; layer?.borderWidth = 1; layer?.borderColor = CGColor(gray: 1, alpha: 0.12)
        layer?.shadowColor = .black; layer?.shadowOpacity = 0.45; layer?.shadowRadius = 20; layer?.shadowOffset = CGSize(width: 0, height: -8)
        alphaValue = 0
        setAccessibilityHidden(true)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    private let glass = Glass("peek")
    func paint() {
        if glass.layer.superlayer == nil { glass.layer.masksToBounds = true; glass.layer.cornerCurve = .continuous; glass.layer.cornerRadius = 20; glass.layer.zPosition = -1; glass.layer.anchorPoint = .zero; layer?.addSublayer(glass.layer) }
        glass.paint(extra: 0.2)
    }
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }

    /// The way from the icon counts as part of it.
    func holds(_ p: CGPoint) -> Bool { isUp && frame.insetBy(dx: 0, dy: -16).contains(p) }

    func look(_ pid: pid_t, _ path: String) async -> [Pane] {
        guard Switcher.shared.canSee, !Demo.isOn else { return Demo.isOn ? demo(path) : [] }
        guard let all = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true), !Task.isCancelled else { return [] }
        let mine = Array(all.windows.filter { $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 120 && $0.frame.height > 90 }.prefix(4))
        // A picture a few seconds old will do. New ones are taken side by side, not one after another.
        let fresh = kept.filter { $0.value.at.timeIntervalSinceNow > -4 }
        kept = fresh
        await withTaskGroup(of: (CGWindowID, CGImage?).self) { group in
            for w in mine where fresh[w.windowID] == nil {
                let shot = Shot(w, width: 400)
                group.addTask { await shot.take() }
            }
            for await (id, shot) in group { if let shot { kept[id] = (NSImage(cgImage: shot, size: CGSize(width: shot.width / 2, height: shot.height / 2)), .now) } }
        }
        return mine.compactMap { w in
            let app = w.owningApplication?.applicationName ?? ""
            return kept[w.windowID].map { Pane(win: Win(window: w.windowID, pid: pid, title: w.title?.isEmpty == false ? w.title! : app, app: app, path: path), picture: $0.picture) }
        }
    }
    private var kept: [CGWindowID: (picture: NSImage, at: Date)] = [:]
    private func demo(_ path: String) -> [Pane] {
        guard let u = Demo.wallpaper, let i = NSImage(contentsOf: u) else { return [] }
        return [("Trip to Lyon", 1), ("The Starry Night", 2)].map { Pane(win: Win(window: $0.1, pid: 1, title: $0.0, app: "", path: path), picture: i) }
    }

    static let pane = CGSize(width: 196, height: 150)
    func show(_ p: [Pane], over at: CGPoint, below: Bool) {
        leaving?.cancel(); leaving = nil
        let size = CGSize(width: CGFloat(p.count) * (Self.pane.width + 6) + 14, height: Self.pane.height + 20), path = p.first?.win.path ?? ""
        let x = min(max(10, at.x - size.width / 2), Island.shared.canvas.width - 10 - size.width).rounded()
        let old = frame, turns = isUp, glide = Motion.turning, way = turns ? (at.x - overAt).sign(of: 1) : 0, last = page
        overAt = at.x
        // Its own page if it is still about, or else one that nobody can see.
        let next = turns && last?.path == path ? last! : pages.first { $0.path == path && Reel.isSeen($0) } ?? pages.first { $0 !== last && !Reel.isSeen($0) } ?? pages.first { $0 !== last }!
        CATransaction.begin(); CATransaction.setDisableActions(true)
        next.path = path; next.content.panes = p
        frame = CGRect(origin: CGPoint(x: x, y: below ? at.y - size.height : at.y), size: size)
        frameView.frame = bounds; glass.layer.frame = bounds; glass.frame = CGRect(x: 0, y: 0, width: 1000, height: size.height)
        if !turns { reel.stand(at: 0) }
        let slot = reel.turn(to: next, width: size.width, way: Motion.reduced ? 0 : way, edge: 0, turns ? glide : nil)
        if next !== last || !turns {
            if !Reel.isSeen(next) { next.layer?.removeAllAnimations() }
            if let last, last !== next { let a = Float(last.alphaValue); last.alphaValue = 0; last.layer?.fade(from: a, over: 0.2) }
            let a = Float(next.alphaValue)
            next.alphaValue = 1; next.layer?.fade(from: turns ? a : 1, over: 0.1)
        }
        next.frame = CGRect(x: slot, y: 0, width: size.width, height: size.height)
        page = next
        let shape = CGPath(roundedRect: bounds, cornerWidth: 20, cornerHeight: 20, transform: nil)
        if turns {
            glide.add("position.x", from: old.minX - frame.minX, to: layer)
            for l in [layer, frameView.layer, glass.layer] { glide.add("bounds.size.width", from: old.width - frame.width, to: l) }
            let s = CASpringAnimation(perceptualDuration: glide.response * Demo.slow, bounce: 1 - glide.damping)
            s.keyPath = "shadowPath"; s.fromValue = layer?.presentation()?.shadowPath ?? layer?.shadowPath; s.toValue = shape
            layer?.add(s, forKey: "shadowPath")
        } else {
            isUp = true; alphaValue = 1
            layer?.fade(from: 0, over: 0.12)
            Motion.making.add("transform.translation.y", from: below ? 8 : -8, to: layer)
        }
        layer?.shadowPath = shape
        CATransaction.commit()
        Panel.shared.updateThrough()
    }
    func leaveSoon() {
        guard isUp, leaving == nil else { return }
        leaving = Task {
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled else { return }
            leaving = nil
            if !Panel.shared.isOverPeek { hide() }
        }
    }
    func hide() {
        leaving?.cancel(); leaving = nil
        guard isUp else { return }
        isUp = false; alphaValue = 0
        layer?.fade(from: 1, over: 0.1)
        Panel.shared.updateThrough()
    }

    struct Panes: View {
        let content: Content
        var body: some View {
            HStack(spacing: 6) {
                ForEach(content.panes) { p in
                    Button { Bar.shared.peek.hide(); Switcher.bringForward(p.win) } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(p.win.title).font(.fig(12, .semibold)).lineLimit(1).padding(.horizontal, 4)
                            Image(nsImage: p.picture).resizable().interpolation(.high).aspectRatio(contentMode: .fit).clipShape(.rect(cornerRadius: 8, style: .continuous)).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .padding(8).frame(width: PeekView.pane.width, height: PeekView.pane.height)
                    }
                    .buttonStyle(Lit(radius: 13))
                }
            }
            .padding(10).environment(\.colorScheme, .dark)
        }
    }
}
