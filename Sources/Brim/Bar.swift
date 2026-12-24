import AppKit
import Observation
import SwiftUI

/// Draws the bar. SwiftUI lays out what is inside an island, once, at its final size; everything that moves is a
/// Core Animation layer on a spring, so no frame of a movement waits for Brim.
final class Bar: NSView {
    static let shared = Bar()
    private var isles: [Widget: IsleView] = [:]
    private var faces: [Face: FaceView] = [:]
    private let tip = TipView()
    private(set) var peek = PeekView()
    private var lit: Widget?
    var apps: AppsView { isles[.apps]!.apps! }

    private init() {
        super.init(frame: .zero)
        wantsLayer = true
        for w in Widget.allCases { let i = IsleView(w); isles[w] = i; addSubview(i) }
        addSubview(peek)
        addSubview(tip)
        isles[.apps]!.apps!.tip = tip
        setAccessibilityElement(false)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func start() {
        paint(animated: false)
        apply(nil)
        followLayout(); followColours()
    }

    // MARK: Layout

    /// Moves everything to where it belongs now. Nothing here waits, measures text or lays out a panel twice.
    func apply(_ glide: Glide?) {
        let island = Island.shared
        island.arrange()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let open = island.openWidget, face = island.openFace, h = island.barHeight
        let content = face.map(self.face)
        for (w, isle) in isles {
            guard let f = island.frames[w], let home = island.homes[w] else { isle.leave(); continue }
            let isOpen = w == open
            // The one that is open covers its neighbours; the icons may rise over theirs.
            isle.layer?.zPosition = isOpen ? 3 : w == island.carried?.widget ? 4 : w == .apps ? 2 : 1
            let held = w == island.carried?.widget
            isle.place(f, home: home, face: isOpen ? content : nil, height: h, glide: held ? nil : glide)
        }
        tip.layer?.zPosition = 10; peek.layer?.zPosition = 9
        if open != nil || island.carried != nil { light(nil); apps.pointer(nil) }
        CATransaction.commit()
        Panel.shared.updateThrough()
    }

    /// With only the pill to be seen, for when it visits a full-screen space.
    func alone(_ on: Bool) {
        for (w, i) in isles where w != .pill { i.isHidden = on }
    }

    private func followLayout() {
        withObservationTracking { Island.shared.watch() } onChange: {
            // It speaks up just before the change, so look a turn later.
            Task { @MainActor in Bar.shared.apply(Motion.making); Bar.shared.followLayout() }
        }
    }

    /// Builds panels in the quiet after launch, one at a time, so none is made while someone waits for it.
    func warm() {
        Task {
            for f in [Face.tab(.today), .search, .tab(.controls), .switcher, .tab(.github), .tab(.vitals), .tab(.settings), .tab(.shelf), .tab(.tasks), .tab(.paintings), .tab(.world), .notice] {
                try? await Task.sleep(for: .milliseconds(120))
                let v = face(f)
                if v.superview == nil { isles[.pill]!.park(v) }
                v.layoutSubtreeIfNeeded()
            }
        }
    }
    private func face(_ f: Face) -> FaceView {
        if let v = faces[f] { return v }
        let v = FaceView(f)
        faces[f] = v
        return v
    }

    // MARK: Colour

    private func paint(animated: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(animated ? 0.8 : 0)
        CATransaction.setDisableActions(!animated)
        for i in isles.values { i.paint(lit: i.widget == lit) }
        apps.paint()
        tip.paint(); peek.paint()
        CATransaction.commit()
    }
    private func followColours() {
        withObservationTracking { _ = (Theme.shared.body, Theme.shared.accent, Theme.shared.glow) } onChange: {
            Task { @MainActor in Bar.shared.paint(animated: true); Bar.shared.followColours() }
        }
    }
    /// The island under the pointer brightens a little.
    func light(_ w: Widget?) {
        guard w != lit else { return }
        let old = lit
        lit = w
        CATransaction.begin(); CATransaction.setAnimationDuration(0.14)
        for x in [old, w].compactMap({ $0 }) { isles[x]?.paint(lit: x == w) }
        CATransaction.commit()
    }

    // MARK: The mouse

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = superview.map { convert(point, from: $0) } ?? point
        if peek.holds(p) { return peek.hitTest(p) ?? self }
        guard let w = Island.shared.widget(at: p), let isle = isles[w] else { return nil }
        if w == .apps { return isle.apps }
        if w == Island.shared.openWidget, let f = isle.face { return f.hitTest(isle.clip.convert(p, from: self)) ?? self }
        return self
    }

    private var pressed: (widget: Widget, at: CGPoint, grab: CGFloat)?
    var isCarrying: Bool { pressed != nil && Island.shared.carried != nil }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), island = Island.shared
        guard let w = island.widget(at: p), !(w == island.openWidget && island.isOpen) else { return }
        pressed = (w, p, p.x - island.frames[w]!.midX)
        isles[w]?.press(true)
    }
    override func mouseDragged(with e: NSEvent) {
        guard let g = pressed else { return }
        let p = convert(e.locationInWindow, from: nil)
        guard Island.shared.carried != nil || abs(p.x - g.at.x) > 5 else { return }
        if Island.shared.isOpen { Island.shared.show(.rest) }
        Island.shared.carry(g.widget, to: p.x - g.grab)
    }
    override func mouseUp(with _: NSEvent) {
        guard let g = pressed else { return }
        pressed = nil
        isles[g.widget]?.press(false)
        if Island.shared.carried != nil { Island.shared.putDown() } else { Island.shared.clicked(g.widget) }
    }
    override func rightMouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), island = Island.shared
        guard let w = island.widget(at: p), !(w == island.openWidget && island.isOpen) else { return }
        Menu.bar(w).popUp(positioning: nil, at: p, in: self)
    }

    /// Whether every island has come to rest where it should be, and shows what it should.
    func mistakes() -> [String] {
        isles.values.compactMap { $0.mistake(Island.shared.frames[$0.widget], face: $0.widget == Island.shared.openWidget ? Island.shared.openFace : nil) }
    }
}

/// Holds panels in place by their middle and the bar's edge, whatever size the opening around them has.
final class ClipView: NSView {
    override var isFlipped: Bool { false }
}

/// One island: a shadow, a body that clips, what it shows at rest, and the panel it is showing.
final class IsleView: NSView {
    let widget: Widget
    let clip = ClipView()
    private let under = CALayer(), glow = CALayer()
    private let rest: RestHost?
    let apps: AppsView?
    private(set) var face: FaceView?
    /// Where the body is on the bar, and which part of the canvas shows through it.
    private var body = CGRect.zero, local = CGRect.zero
    private var here = false
    private static let spread: CGFloat = 44

    init(_ w: Widget) {
        widget = w
        apps = w == .apps ? AppsView() : nil
        rest = w == .apps ? nil : RestHost(w)
        super.init(frame: .zero)
        wantsLayer = true
        autoresizingMask = [.width, .height]
        under.contents = Self.shade; under.contentsScale = 2; under.anchorPoint = .zero
        under.contentsCenter = CGRect(x: 0.49, y: 0.49, width: 0.02, height: 0.02)
        layer?.addSublayer(under)
        clip.wantsLayer = true
        clip.layer?.masksToBounds = true; clip.layer?.cornerCurve = .continuous
        clip.layer?.borderWidth = 1; clip.layer?.borderColor = CGColor(gray: 1, alpha: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 0.5 : 0.1)
        addSubview(clip)
        glow.opacity = 0
        clip.layer?.addSublayer(glow)
        if let rest { clip.addSubview(rest) }
        if let apps { addSubview(apps) }
        alphaValue = 0
        if w != .apps {
            setAccessibilityElement(true); setAccessibilityRole(.button)
            setAccessibilityLabel(w.name)
        }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_: NSPoint) -> NSView? { nil }
    override func accessibilityPerformPress() -> Bool { Island.shared.clicked(widget); return true }
    override func accessibilityFrame() -> NSRect { window.map { $0.convertToScreen(convert(body, to: nil)) } ?? .zero }
    override func accessibilityChildren() -> [Any]? { face.map { [$0] } ?? [] }

    func place(_ f: CGRect, home: CGRect, face next: FaceView?, height h: CGFloat, glide: Glide?) {
        let was = body, old = local, opened = face, first = !here
        if first { here = true; alphaValue = 1; layer?.fade(from: 0, over: 0.2) }
        // An open island looks out on the canvas where it is; a closed one always on its own home, wherever it has been pushed.
        body = f
        local = next != nil ? f : CGRect(origin: home.origin, size: f.size)
        if clip.frame != body { clip.frame = body }
        clip.setBoundsOrigin(local.origin)
        under.bounds = CGRect(origin: .zero, size: CGSize(width: f.width + 2 * Self.spread, height: f.height + 2 * Self.spread))
        under.position = CGPoint(x: f.minX - Self.spread, y: f.minY - Self.spread)
        under.opacity = next == nil ? 0.62 : 1
        let radius = next == nil || f.height <= h ? h / 2 : 28, before = clip.layer?.cornerRadius ?? radius
        clip.layer?.cornerRadius = radius
        if let rest, rest.frame != home { rest.frame = home }
        apps?.place(f)

        if next !== opened { swap(to: next, in: f, from: opened, quick: (glide?.response ?? 0) < 0.25) } else if let next { next.settle(in: f) }
        // Search starts as a single line and grows, so the light follows the size and not the opening.
        let g = glow.opacity
        glow.opacity = next == nil || f.height < 100 ? 0 : 1
        if next != nil { glow.frame = f }
        glow.fade(from: g, over: 0.25)

        guard let glide, !first else { return }
        let layers = [clip.layer, under]
        for l in layers {
            glide.add("position.x", from: was.minX - f.minX, to: l)
            glide.add("position.y", from: was.minY - f.minY, to: l)
            glide.add("bounds.size.width", from: was.width - f.width, to: l)
            glide.add("bounds.size.height", from: was.height - f.height, to: l)
        }
        let closed = next == nil && opened == nil
        glide.add("bounds.origin.x", from: closed ? (f.width - was.width) / 2 : old.minX - local.minX, to: clip.layer)
        glide.add("bounds.origin.y", from: closed ? 0 : old.minY - local.minY, to: clip.layer)
        glide.add("cornerRadius", from: before - radius, to: clip.layer)
        glide.add("position.x", from: was.minX - f.minX, to: apps?.layer)
        glide.add("position.y", from: was.minY - f.minY, to: apps?.layer)
    }

    private func swap(to next: FaceView?, in f: CGRect, from old: FaceView?, quick: Bool) {
        if let old {
            let a = Float(old.alphaValue)
            old.show(false)
            old.layer?.fade(from: a, over: 0.1)
        }
        face = next
        let hidden = next == nil
        if let rest {
            let a = Float(rest.alphaValue)
            rest.alphaValue = hidden ? 1 : 0
            rest.layer?.fade(from: a, over: hidden ? 0.24 : 0.08)
        }
        guard let next else { return }
        if next.superview !== clip { clip.addSubview(next) }
        next.settle(in: f)
        let a = Float(next.alphaValue)
        next.show(true)
        // From the keyboard it is simply there. Under the pointer it rises with the shape.
        if quick { next.layer?.fade(from: a, over: 0.06) } else {
            next.layer?.fade(from: a, over: 0.2)
            Motion.opening.add("transform.translation.y", from: Prefs.shared.atTop ? 14 : -14, to: next.layer)
        }
    }

    /// Keeps a panel ready, unseen.
    func park(_ v: FaceView) { v.show(false); clip.addSubview(v, positioned: .below, relativeTo: rest) }

    func leave() {
        guard here else { return }
        here = false
        alphaValue = 0
        layer?.fade(from: 1, over: 0.16)
    }

    func paint(lit: Bool) {
        let t = Theme.shared, c = NSColor(t.body)
        clip.layer?.backgroundColor = (lit ? c.blended(withFraction: 0.09, of: .white) ?? c : c).cgColor
        if let g = t.glow, glow.contents == nil || !lit { glow.contents = g }
    }

    /// Gives under the finger on the way down.
    func press(_ down: Bool) {
        guard let l = clip.layer, !Motion.reduced else { return }
        let s: CGFloat = down ? 0.965 : 1, w = body.width / 2, h = body.height / 2
        let to = CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(w * (1 - s) / 1, h * (1 - s), 0), s, s, 1), 0, 0, 0)
        for x in [l] {
            let a = CASpringAnimation(perceptualDuration: down ? 0.1 : 0.3, bounce: down ? 0 : 0.3)
            a.keyPath = "transform"; a.fromValue = x.presentation()?.transform ?? x.transform; a.toValue = to
            x.transform = to
            x.add(a, forKey: "press")
        }
    }

    func mistake(_ want: CGRect?, face f: Face?) -> String? {
        guard let want else { return alphaValue == 0 ? nil : "\(widget) should have left" }
        guard let p = clip.layer?.presentation() else { return "\(widget) is not drawn" }
        let shown = CGRect(origin: p.position, size: p.bounds.size)
        if abs(shown.minX - want.minX) > 1 || abs(shown.minY - want.minY) > 1 || abs(shown.width - want.width) > 1 || abs(shown.height - want.height) > 1 { return "\(widget) drawn \(shown), should be \(want)" }
        if face?.face != f { return "\(widget) shows \(String(describing: face?.face)), should show \(String(describing: f))" }
        if let l = face?.layer?.presentation(), l.opacity < 0.98 { return "\(widget)'s panel is at \(l.opacity)" }
        if let l = rest?.layer?.presentation(), abs(l.opacity - (f == nil ? 1 : 0)) > 0.02 { return "\(widget)'s resting content is at \(l.opacity)" }
        let origin = f == nil ? Island.shared.homes[widget]!.origin : want.origin
        if abs(p.bounds.minX - origin.x) > 1 || abs(p.bounds.minY - origin.y) > 1 { return "\(widget) looks at \(p.bounds.origin), should be \(origin)" }
        return nil
    }

    /// A soft shadow, drawn once and stretched from its middle. Small enough for the smallest bar, and a little
    /// inside the body it belongs to, so that only the softness shows.
    private static let shade: CGImage? = {
        let side = 126, c = CGContext(data: nil, width: side * 2, height: side * 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        c?.scaleBy(x: 2, y: 2)
        let shape = CGPath(roundedRect: CGRect(x: spread + 4, y: spread + 4, width: 30, height: 30), cornerWidth: 15, cornerHeight: 15, transform: nil)
        for (blur, drop, alpha) in [(24.0, 7.0, 0.42)] {
            c?.setShadow(offset: CGSize(width: 0, height: -drop * 2), blur: blur * 2, color: CGColor(gray: 0, alpha: alpha))
            c?.setFillColor(.black); c?.addPath(shape); c?.fillPath()
        }
        return c?.makeImage()
    }()
}

/// Lets a panel know whether it is on show, without building it again.
@Observable final class Showing { var on = false }
private struct Shown<Content: View>: View {
    let showing: Showing, content: Content
    var body: some View {
        content.environment(\.live, showing.on).environment(\.colorScheme, .dark).tint(Theme.shared.accent)
    }
}

/// SwiftUI resets the pointer's picture on every layout, which costs more than drawing the panel does.
private final class Quiet: NSHostingView<AnyView> {
    override func cursorUpdate(with _: NSEvent) {}
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
}

final class FaceView: NSView {
    let face: Face
    private let showing = Showing(), host: Quiet
    init(_ f: Face) {
        face = f
        let content: AnyView = switch f {
        case .tab(.today): AnyView(TodayView())
        case .tab(.tasks): AnyView(TasksView())
        case .tab(.shelf): AnyView(ShelfView())
        case .tab(.settings): AnyView(SettingsView())
        case .tab(.controls): AnyView(ControlsView())
        case .tab(.vitals): AnyView(VitalsView())
        case .tab(.paintings): AnyView(PaintingsView())
        case .tab(.github): AnyView(GitHubView())
        case .tab(.world): AnyView(WorldView())
        case .notice: AnyView(NoticeHost())
        case .search: AnyView(SearchView())
        case .switcher: AnyView(SwitcherView())
        case .drop: AnyView(DropView())
        case .welcome: AnyView(WelcomeView())
        }
        host = Quiet(rootView: AnyView(Shown(showing: showing, content: content)))
        host.sizingOptions = []; host.safeAreaRegions = []
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(host)
        alphaValue = 0
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Panels have one size for good. Those that grow with what is in them are as tall as they can get, and show the end by the bar.
    private var size: CGSize? {
        switch face {
        case .tab(let t): CGSize(width: t.size.width, height: min(t.size.height, Island.shared.canvas.height - Island.shared.margin - 40))
        case .search: CGSize(width: SearchView.width, height: Search.tallest)
        case .drop, .welcome, .notice, .switcher: nil
        }
    }
    func settle(in f: CGRect) {
        let s = size ?? f.size
        let r = CGRect(x: f.midX - s.width / 2, y: Prefs.shared.atTop ? f.maxY - s.height : f.minY, width: s.width, height: s.height)
        if frame != r { frame = r }
        if host.frame.size != s { host.frame = CGRect(origin: .zero, size: s) }
    }
    func show(_ on: Bool) {
        alphaValue = on ? 1 : 0
        if showing.on != on { showing.on = on }
        setAccessibilityHidden(!on)
        if on, frame.size == .zero, let size { setFrameSize(size); host.setFrameSize(size) }
    }
    override func layout() {
        super.layout()
        if frame.size == .zero, let size { setFrameSize(size); host.setFrameSize(size) }
    }
}

/// What an island shows at rest.
final class RestHost: NSView {
    private let host: Quiet
    init(_ w: Widget) {
        host = Quiet(rootView: AnyView(RestView(widget: w).environment(\.colorScheme, .dark)))
        host.sizingOptions = []; host.safeAreaRegions = []
        super.init(frame: .zero)
        wantsLayer = true
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        setAccessibilityHidden(true)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_: NSPoint) -> NSView? { nil }
}

/// Menus built from closures.
enum Menu {
    private final class Runner: NSObject {
        let run: () -> Void
        init(_ run: @escaping () -> Void) { self.run = run }
        @objc func go() { run() }
    }
    static func item(_ title: String, _ symbol: String? = nil, on: Bool = false, _ run: @escaping () -> Void) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: #selector(Runner.go), keyEquivalent: ""), r = Runner(run)
        i.target = r; i.representedObject = r // A menu item does not keep its target alive.
        i.state = on ? .on : .off
        if let symbol { i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return i
    }

    static func bar(_ w: Widget) -> NSMenu {
        let m = NSMenu(), prefs = Prefs.shared
        if w != .pill, w != .apps { m.addItem(item("Remove \(w.name)", "minus.circle") { prefs.toggle(w) }) }
        let add = NSMenuItem(title: "Islands", action: nil, keyEquivalent: ""), sub = NSMenu()
        add.image = NSImage(systemSymbolName: "square.on.square.dashed", accessibilityDescription: nil)
        for x in Widget.allCases where x != .pill && x != .apps { sub.addItem(item(x.name, x.symbol, on: prefs.row.contains(x)) { prefs.toggle(x) }) }
        add.submenu = sub; m.addItem(add)
        let sizes = NSMenuItem(title: "Size", action: nil, keyEquivalent: ""), s = NSMenu()
        sizes.image = NSImage(systemSymbolName: "arrow.up.left.and.arrow.down.right", accessibilityDescription: nil)
        for x in Prefs.Size.allCases { s.addItem(item(x.name, on: prefs.size == x) { prefs.size = x }) }
        sizes.submenu = s; m.addItem(sizes)
        m.addItem(item(prefs.atTop ? "Move to the Bottom" : "Move to the Top", prefs.atTop ? "arrow.down.to.line" : "arrow.up.to.line") { prefs.atTop.toggle(); Panel.shared.place() })
        m.addItem(.separator())
        m.addItem(item("Settings…", "gearshape") { Island.shared.open(.settings, pin: true) })
        m.addItem(item(prefs.replacesDock ? "Bring Back the Dock" : "Put the Dock Away", "dock.rectangle") { prefs.replacesDock.toggle(); Panel.shared.applyDock() })
        m.addItem(.separator())
        m.addItem(item("Quit Brim", "power") { NSApp.terminate(nil) })
        return m
    }
}
