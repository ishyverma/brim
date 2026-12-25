import AppKit
import Observation
import SwiftUI

/// Draws the bar. SwiftUI lays out what is inside an island, once, at its final size; everything that moves is a
/// Core Animation layer on a spring, so no frame of a movement waits for Brim.
final class Bar: NSView {
    static let shared = Bar()
    /// Everything but the card and the labels. It fades out where a row runs past the screen.
    private let strip = NSView(), fade = CALayer(), edge = CAGradientLayer(), above = CALayer()
    /// Below every island, so that no shadow falls on a neighbour.
    private let ground = CALayer()
    private var isles: [Widget: IsleView] = [:]
    private var faces: [Face: FaceView] = [:]
    private lazy var card = CardView()
    private lazy var tip = TipView()
    private(set) var peek = PeekView()
    private var lit: Widget?
    private var fading: Task<Void, Never>?
    var apps: AppsView { isles[.apps]!.apps! }

    private init() {
        super.init(frame: .zero)
        wantsLayer = true
        strip.wantsLayer = true; strip.autoresizingMask = [.width, .height]
        addSubview(strip)
        strip.layer?.addSublayer(ground)
        ground.zPosition = -1
        for w in Widget.allCases { let i = IsleView(w, on: ground); isles[w] = i; strip.addSubview(i) }
        strip.addSubview(card)
        strip.addSubview(tip)
        addSubview(peek)
        isles[.apps]!.apps!.tip = tip
        edge.startPoint = CGPoint(x: 0, y: 0.5); edge.endPoint = CGPoint(x: 1, y: 0.5)
        above.backgroundColor = .black
        fade.addSublayer(edge); fade.addSublayer(above)
        setAccessibilityElement(false)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func start() {
        paint(animated: false)
        apply(nil)
        followLayout(); followColours()
        // Every island first learns how wide it is. Nobody needs to see that: the bar then arrives in one piece.
        strip.alphaValue = 0
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            apply(nil)
            isSettled = true
            strip.alphaValue = 1
            strip.layer?.fade(from: 0, over: 0.35)
            Glide(response: 0.55, damping: 0.8).add("transform.translation.y", from: Prefs.shared.atTop ? 46 : -46, to: strip.layer)
        }
    }
    private var isSettled = false

    // MARK: Layout

    /// Moves everything to where it belongs now. Nothing here waits, measures text or lays out a panel twice.
    func apply(_ wanted: Glide?) {
        let island = Island.shared, old = island.frames, last = island.card
        island.arrange()
        // One card open and another asked for: a page turns, and everything keeps to its pace.
        let turns = card.isUp && last != nil && island.card != nil && last?.face != island.card?.face, glide = isSettled ? turns ? Motion.turning : wanted : nil
        CATransaction.begin(); CATransaction.setDisableActions(true)
        ground.frame = CGRect(origin: .zero, size: island.canvas)
        let content = island.openFace.map(self.face)
        for (w, isle) in isles {
            guard let f = island.frames[w], let home = island.homes[w] else {
                isle.leave(into: nearest(to: isle.body, in: island.frames), glide)
                continue
            }
            let isPill = w == .pill, held = w == island.carried?.widget
            // The open pill covers its neighbours; the icons may rise over theirs.
            isle.layer?.zPosition = isPill && content != nil ? 3 : held ? 4 : w == .apps ? 2 : 1
            if !isle.here, let from = nearest(to: f, in: old) { isle.bud(from: from) }
            isle.place(f, home: home, face: isPill ? content : nil, covered: island.card.map { $0.grows && $0.root == w } ?? false, glide: held ? nil : glide)
        }
        if let c = island.card {
            let way: CGFloat = turns ? ((island.homes[c.from]?.midX ?? 0) - (last.flatMap { island.homes[$0.from]?.midX } ?? 0)).sign(of: 1) : 0
            card.show(face(c.face), at: c.frame, from: c.grows ? old[c.root] ?? island.homes[c.root] : nil, way: way, glide, quick: c.face == .search || c.face == .switcher)
            card.from = c.grows ? c.root : nil
        } else { card.hide(into: card.from.flatMap { island.frames[$0] }, glide) }
        card.layer?.zPosition = 5; tip.layer?.zPosition = 6
        if island.isOpen || island.carried != nil { light(nil); apps.pointer(nil) }
        fadeEdges(island.overflows)
        CATransaction.commit()
        Panel.shared.updateThrough()
    }
    private func nearest(to r: CGRect, in frames: [Widget: CGRect]) -> CGRect? { frames.values.min { abs($0.midX - r.midX) < abs($1.midX - r.midX) } }

    /// Where the row runs past the screen it dissolves instead of being cut. Only the band the bar is in: a card above it is whole.
    private func fadeEdges(_ on: Bool) {
        fading?.cancel()
        let size = Island.shared.canvas, band = Island.shared.barHeight + Island.shared.margin + 22, top = Prefs.shared.atTop
        fade.frame = CGRect(origin: .zero, size: size)
        edge.frame = CGRect(x: 0, y: top ? size.height - band : 0, width: size.width, height: band)
        // A little over each other: where they only met, a thin line showed.
        above.frame = CGRect(x: 0, y: top ? 0 : band - 1, width: size.width, height: size.height - band + 1)
        let w = 72 / max(size.width, 1), solid = CGColor(gray: 0, alpha: 1)
        edge.locations = [0, NSNumber(value: w * 0.45), NSNumber(value: w), NSNumber(value: 1 - w), NSNumber(value: 1 - w * 0.45), 1]
        let colors = on ? [0, 0.4, 1, 1, 0.4, 0].map { CGColor(gray: 0, alpha: $0) } : [CGColor](repeating: solid, count: 6)
        if on, strip.layer?.mask == nil { edge.colors = [CGColor](repeating: solid, count: 6); strip.layer?.mask = fade }
        guard strip.layer?.mask != nil else { return }
        let a = CABasicAnimation(keyPath: "colors"); a.fromValue = edge.presentation()?.colors ?? edge.colors; a.toValue = colors; a.duration = 0.25
        edge.colors = colors
        edge.add(a, forKey: "colors")
        // A mask costs a pass over the whole strip, so it is there only while it does something.
        if !on { fading = Task { try? await Task.sleep(for: .milliseconds(600)); if !Task.isCancelled { strip.layer?.mask = nil } } }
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
            for f in [Face.tab(.today), .search, .tab(.controls), .switcher, .tab(.wifi), .tab(.music), .tab(.focus), .tab(.notes), .tab(.bluetooth), .tab(.ai), .tab(.github), .tab(.screen), .tab(.settings), .tab(.shelf), .tab(.tasks), .tab(.vitals), .tab(.world), .tab(.ports), .tab(.colours), .notice] {
                try? await Task.sleep(for: .milliseconds(120))
                let v = face(f)
                if v.superview == nil { card.park(v) }
                v.layoutSubtreeIfNeeded()
                if f == .search { Panel.shared.warmText(); Search.shared.warm(); v.layoutSubtreeIfNeeded(); try? await Task.sleep(for: .milliseconds(40)); Search.shared.warm(done: true) }
            }
            Switcher.shared.checkPermissions()
            Crown.shared.warm()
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
        for i in isles.values { i.paint(); i.dress() }
        card.paint(); card.dress(); peek.paint(); tip.paint(); apps.paint(); Lining.shared.dress()
        CATransaction.commit()
    }
    private func followColours() {
        withObservationTracking { _ = (Theme.shared.body, Theme.shared.accent, Theme.shared.glow, Prefs.shared.look) } onChange: {
            Task { @MainActor in Bar.shared.paint(animated: true); Bar.shared.followColours() }
        }
    }
    /// The island under the pointer brightens a little.
    func light(_ w: Widget?) {
        guard w != lit else { return }
        CATransaction.begin(); CATransaction.setAnimationDuration(0.14)
        if let lit { isles[lit]?.light(false) }
        if let w { isles[w]?.light(true) }
        CATransaction.commit()
        lit = w
    }

    // MARK: The mouse

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = superview.map { convert(point, from: $0) } ?? point, island = Island.shared
        if peek.holds(p) { return peek.hitTest(p) ?? self }
        if let c = island.card, c.frame.contains(p) { return card.hit(p) ?? self }
        guard let w = island.widget(at: p), let isle = isles[w] else { return nil }
        if w == .apps { return isle.apps }
        if w == .pill, let f = isle.face { return f.hitTest(isle.clip.convert(p, from: self)) ?? self }
        return self
    }

    private var pressed: (widget: Widget, at: CGPoint, grab: CGFloat)?
    var isCarrying: Bool { pressed != nil && Island.shared.carried != nil }

    private func closed(at p: CGPoint) -> Widget? {
        let island = Island.shared
        if let c = island.card, c.frame.contains(p) { return nil }
        guard let w = island.widget(at: p), !(w == .pill && island.openFace != nil && island.isOpen) else { return nil }
        return w
    }
    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        guard let w = closed(at: p) else { return }
        pressed = (w, p, p.x - Island.shared.frames[w]!.midX)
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
        let p = convert(e.locationInWindow, from: nil)
        guard let w = closed(at: p) else { return }
        Menu.bar(w).popUp(positioning: nil, at: p, in: self)
    }
    override func scrollWheel(with e: NSEvent) {
        let d = abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) ? e.scrollingDeltaX : e.scrollingDeltaY
        Island.shared.scrolled(by: e.hasPreciseScrollingDeltas ? d : d * 12, ended: e.phase == .ended || e.momentumPhase == .ended || (e.phase == [] && e.momentumPhase == []))
    }

    /// Whether everything has come to rest where it should be, and shows what it should.
    func mistakes() -> [String] {
        isles.values.compactMap { $0.mistake(Island.shared.frames[$0.widget], face: $0.widget == .pill ? Island.shared.openFace : nil) } + [card.mistake(Island.shared.card.map { ($0.face, $0.frame) }), tip.mistake].compactMap { $0 }
    }
}

/// What an island and a card have in common: a shadow, a body in the islands' colour, and a window onto the canvas that
/// content shows through. The three move as one.
class BodyView: NSView {
    let clip = NSView(), blob = CALayer()
    private let under = CALayer()
    private var glass: Glass?
    /// Where the body is, and which part of the canvas shows through it.
    private(set) var body = CGRect.zero, local = CGRect.zero
    private static let spread: CGFloat = 44

    /// `ground` takes the shadow, if it should not fall on what lies next to it.
    init(on ground: CALayer? = nil) {
        super.init(frame: .zero)
        wantsLayer = true
        autoresizingMask = [.width, .height]
        under.contents = Self.shade; under.contentsScale = 2; under.anchorPoint = .zero; under.opacity = 0
        under.contentsCenter = CGRect(x: 0.49, y: 0.49, width: 0.02, height: 0.02)
        blob.anchorPoint = .zero; blob.cornerCurve = .continuous; blob.isHidden = true
        (ground ?? layer)?.addSublayer(under)
        layer?.addSublayer(blob)
        clip.wantsLayer = true
        clip.layer?.masksToBounds = true; clip.layer?.cornerCurve = .continuous
        addSubview(clip)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_: NSPoint) -> NSView? { nil }

    /// `centred` keeps what shows in the middle while the width changes; otherwise the canvas stays still and the window moves over it.
    func move(to f: CGRect, showing l: CGRect, radius: CGFloat, shadow: Float, centred: Bool, _ glide: Glide?) {
        let was = body, old = local, before = blob.cornerRadius, dark = under.opacity
        body = f; local = l
        if clip.frame != f { clip.frame = f }
        clip.setBoundsOrigin(l.origin)
        clip.layer?.cornerRadius = radius
        blob.bounds = CGRect(origin: .zero, size: f.size); blob.position = f.origin; blob.cornerRadius = radius
        under.bounds = CGRect(origin: .zero, size: CGSize(width: f.width + 2 * Self.spread, height: f.height + 2 * Self.spread))
        under.position = CGPoint(x: f.minX - Self.spread, y: f.minY - Self.spread)
        under.opacity = shadow
        guard let glide else { return }
        for l in [clip.layer, blob, under] {
            glide.add("position.x", from: was.minX - f.minX, to: l)
            glide.add("position.y", from: was.minY - f.minY, to: l)
            glide.add("bounds.size.width", from: was.width - f.width, to: l)
            glide.add("bounds.size.height", from: was.height - f.height, to: l)
        }
        glide.add("bounds.origin.x", from: centred ? (f.width - was.width) / 2 : old.minX - l.minX, to: clip.layer)
        glide.add("bounds.origin.y", from: centred ? 0 : old.minY - l.minY, to: clip.layer)
        glide.add("cornerRadius", from: before - radius, to: clip.layer)
        glide.add("cornerRadius", from: before - radius, to: blob)
        under.fade(from: dark, over: 0.25)
    }
    /// Its colour and its edge. Plain colour costs the window server next to nothing; only the clear look asks it for glass.
    func dress() {
        let look = Look.now, r = look.rim
        clip.layer?.borderWidth = r > 0 ? 0.5 : 0; clip.layer?.borderColor = CGColor(gray: 1, alpha: r)
        guard look.isGlass else {
            glass?.layer.removeFromSuperlayer(); glass = nil
            blob.masksToBounds = false; blob.backgroundColor = NSColor(Theme.shared.body).cgColor
            return
        }
        let g = glass ?? Glass("body")
        if glass == nil { glass = g; blob.addSublayer(g.layer); g.frame = CGRect(x: 0, y: 0, width: 1100, height: 900) }
        blob.masksToBounds = true; blob.backgroundColor = nil
        g.paint()
    }
    /// Where it is going, it now is.
    func still() { for l in [clip.layer, blob, under] { l?.removeAllAnimations() } }
    /// Puts the body somewhere without anyone seeing it move.
    func set(_ f: CGRect, radius: CGFloat) {
        still()
        move(to: f, showing: f, radius: radius, shadow: 0, centred: false, nil)
    }

    func drift(from want: CGRect, showing origin: CGPoint) -> String? {
        guard let p = clip.layer?.presentation(), let b = blob.presentation() else { return "is not drawn" }
        for (name, l) in [("window", p), ("body", b)] {
            let r = CGRect(origin: l.position, size: l.bounds.size)
            if abs(r.minX - want.minX) > 1 || abs(r.minY - want.minY) > 1 || abs(r.width - want.width) > 1 || abs(r.height - want.height) > 1 { return "\(name) drawn \(r), should be \(want)" }
        }
        if abs(p.bounds.minX - origin.x) > 1 || abs(p.bounds.minY - origin.y) > 1 { return "looks at \(p.bounds.origin), should be \(origin)" }
        return nil
    }

    /// Gives under the finger on the way down.
    func press(_ down: Bool) {
        guard !Motion.reduced else { return }
        let s: CGFloat = down ? 0.965 : 1, to = CATransform3DScale(CATransform3DMakeTranslation(body.width / 2 * (1 - s), body.height / 2 * (1 - s), 0), s, s, 1)
        for x in [clip.layer!, blob] {
            let a = CASpringAnimation(perceptualDuration: down ? 0.1 : 0.34, bounce: down ? 0 : 0.35)
            a.keyPath = "transform"; a.fromValue = x.presentation()?.transform ?? x.transform; a.toValue = to
            x.transform = to
            x.add(a, forKey: "press")
        }
    }

    /// A soft shadow, drawn once and stretched from its middle. Small enough for the smallest bar, and a little
    /// inside the body it belongs to, so that only the softness shows.
    private static let shade: CGImage? = {
        let side = 126, c = CGContext(data: nil, width: side * 2, height: side * 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        c?.scaleBy(x: 2, y: 2)
        c?.setShadow(offset: CGSize(width: 0, height: -14), blur: 48, color: CGColor(gray: 0, alpha: 0.42))
        c?.setFillColor(.black); c?.addPath(CGPath(roundedRect: CGRect(x: spread + 4, y: spread + 4, width: 30, height: 30), cornerWidth: 15, cornerHeight: 15, transform: nil)); c?.fillPath()
        // Nothing of it under the body itself: that is glass, and would show it.
        c?.setShadow(offset: .zero, blur: 0, color: nil); c?.setBlendMode(.clear)
        c?.addPath(CGPath(roundedRect: CGRect(x: spread, y: spread, width: 38, height: 38), cornerWidth: 19, cornerHeight: 19, transform: nil)); c?.fillPath()
        return c?.makeImage()
    }()
}

/// An open panel's background, with the wallpaper's light in it.
final class Depths {
    private let dark = CAGradientLayer(), glow = CALayer()
    private var isOn = false
    init(in l: CALayer?) { for x in [dark, glow] { x.opacity = 0; l?.addSublayer(x) } }
    private var light: Float { Look.now.glow }
    func paint() {
        glow.contents = Theme.shared.glow
        dark.colors = Look.now.depths
        dark.locations = [0, 0.24, 0.55, 1]
        if isOn { glow.opacity = light }
    }
    func set(_ on: Bool, in f: CGRect?, top hangs: Bool? = nil, _ glide: Glide? = nil) {
        let a = dark.opacity, was = dark.frame
        isOn = on
        dark.opacity = on ? 1 : 0; glow.opacity = on ? light : 0
        let top = hangs ?? Prefs.shared.atTop
        dark.startPoint = CGPoint(x: 0.5, y: top ? 1 : 0); dark.endPoint = CGPoint(x: 0.5, y: top ? 0 : 1)
        if let f {
            dark.frame = f; glow.frame = f
            // Already on show, it changes shape together with the card it lies in.
            if a > 0, let glide { for l in [dark, glow] {
                glide.add("position.x", from: was.midX - f.midX, to: l); glide.add("position.y", from: was.midY - f.midY, to: l)
                glide.add("bounds.size.width", from: was.width - f.width, to: l); glide.add("bounds.size.height", from: was.height - f.height, to: l)
            } }
        }
        dark.fade(from: a, over: 0.22); glow.fade(from: a * light, over: 0.3)
    }
}

/// One island, with what it shows at rest and, in the pill's case, what it opens into.
final class IsleView: BodyView {
    let widget: Widget
    private let rest: RestHost?, depths: Depths, shine = CALayer(), line: TimerLine?
    let apps: AppsView?
    private(set) var face: FaceView?
    private(set) var here = false
    private var isCovered = false

    init(_ w: Widget, on ground: CALayer) {
        widget = w
        apps = w == .apps ? AppsView() : nil
        rest = w == .apps ? nil : RestHost(w)
        line = w == .pill ? TimerLine() : nil
        let holder = CALayer()
        depths = Depths(in: holder)
        super.init(on: ground)
        clip.layer?.addSublayer(holder)
        shine.backgroundColor = CGColor(gray: 1, alpha: 0.07); shine.opacity = 0
        clip.layer?.addSublayer(shine)
        if let rest { clip.addSubview(rest) }
        if let apps { addSubview(apps) }
        if let line { layer?.addSublayer(line.layer) }
        alphaValue = 0
        if w != .apps { setAccessibilityElement(true); setAccessibilityRole(.button); setAccessibilityLabel(w.name) }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func isAccessibilityElement() -> Bool { here && widget != .apps }
    override func accessibilityPerformPress() -> Bool { Island.shared.clicked(widget); return true }
    override func accessibilityFrame() -> NSRect { window.map { $0.convertToScreen(convert(body, to: nil)) } ?? .zero }
    override func accessibilityChildren() -> [Any]? { face.map { [$0] } ?? [] }

    /// Starts inside its neighbour, to part from it like a drop.
    func bud(from f: CGRect) { set(f, radius: f.height / 2); alphaValue = 0 }

    func place(_ f: CGRect, home: CGRect, face next: FaceView?, covered: Bool, glide: Glide?) {
        let opened = face, first = !here
        if first { here = true; blob.isHidden = false; alphaValue = 1; layer?.fade(from: 0, over: 0.3) }
        let open = next != nil, tall = f.height > 80
        // An open island looks out on the canvas where it is; a closed one always on its own home, wherever it has been pushed.
        move(to: f, showing: open ? f : CGRect(origin: home.origin, size: f.size), radius: tall ? 24 : f.height / 2, shadow: tall ? 1 : 0.6, centred: !open && opened == nil && !first, first && glide == nil ? nil : glide)
        if let rest, rest.frame != home { rest.frame = home }
        shine.frame = home
        if let apps {
            let old = apps.place(f)
            glide?.add("position.x", from: old.x, to: apps.layer); glide?.add("position.y", from: old.y, to: apps.layer)
        }
        if next !== opened {
            let quick = (glide?.response ?? 0) < 0.25
            opened?.leave(quick: quick)
            face = next
            if let rest {
                let a = Float(rest.alphaValue)
                rest.alphaValue = open ? 0 : 1
                rest.layer?.fade(from: a, over: open ? 0.09 : 0.26)
                if !open, !quick { rest.layer?.focus(from: 7, over: 0.32) }
            }
            if let next {
                if next.superview !== clip { clip.addSubview(next) }
                next.settle(in: f)
                next.arrive(quick: quick)
            }
        } else { next?.settle(in: f) }
        // Its card has grown out of it and lies over it.
        if next == nil, opened == nil, covered != isCovered, let rest {
            let a = Float(rest.alphaValue)
            rest.alphaValue = covered ? 0 : 1
            rest.layer?.fade(from: a, over: covered ? 0.08 : 0.22)
            if !covered { rest.layer?.focus(from: 6, over: 0.3) }
        }
        isCovered = covered
        // Search starts as a single line and grows, so the depths follow the size and not the opening.
        depths.set(open && tall, in: open ? f : nil)
        line?.follow(f, shown: !open, glide)
    }

    /// Sinks back into its neighbour.
    func leave(into f: CGRect?, _ glide: Glide?) {
        guard here else { return }
        here = false
        alphaValue = 0
        layer?.fade(from: 1, over: 0.12)
        if let f { move(to: f, showing: f, radius: f.height / 2, shadow: 0, centred: false, glide) }
        Task { try? await Task.sleep(for: .milliseconds(420)); if !here { blob.isHidden = true } }
    }

    func paint() { depths.paint(); line?.paint() }
    func light(_ on: Bool) { shine.opacity = on ? 1 : 0 }

    func mistake(_ want: CGRect?, face f: Face?) -> String? {
        guard let want else { return alphaValue == 0 ? nil : "\(widget) should have left" }
        if let d = drift(from: want, showing: f == nil ? Island.shared.homes[widget]!.origin : want.origin) { return "\(widget) \(d)" }
        if face?.face != f { return "\(widget) shows \(String(describing: face?.face)), should show \(String(describing: f))" }
        if let l = face?.layer?.presentation(), l.opacity < 0.98 { return "\(widget)'s panel is at \(l.opacity)" }
        if let l = rest?.layer?.presentation(), abs(l.opacity - (f == nil && !isCovered ? 1 : 0)) > 0.02 { return "\(widget)'s resting content is at \(l.opacity)" }
        return nil
    }
}

/// What an island opens into. The island itself seems to grow: the card starts as the very same shape in the same place,
/// and closes back into it. Cards with no island under them come up where they are.
final class CardView: BodyView {
    private let depths: Depths
    private var face: FaceView?
    private var going: Task<Void, Never>?
    var from: Widget?
    private(set) var isUp = false
    /// Hangs from the strip beside the notch, whatever side the bar is on.
    private let hangs: Bool?
    private let pages = Reel()

    init(hangs h: Bool? = nil) {
        let holder = CALayer()
        depths = Depths(in: holder); hangs = h
        super.init()
        clip.layer?.addSublayer(holder)
        clip.addSubview(pages)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    /// Only what is open can be read out. The others wait in here, ready.
    override func accessibilityChildren() -> [Any]? { isUp ? face.map { [$0] } ?? [] : [] }
    func hit(_ p: CGPoint) -> NSView? { superview.flatMap { s in face?.hitTest(pages.convert(p, from: s)) } }
    func paint() { depths.paint() }
    func park(_ v: FaceView) { v.show(false); pages.addSubview(v) }

    /// `isle` is the island it grows out of, if there is one. `way` is 1 when this card belongs to the right of the one
    /// that is up, and -1 to the left: the new page comes from that side and pushes the old one out at the other.
    func show(_ next: FaceView, at f: CGRect, from isle: CGRect?, way: CGFloat = 0, _ glide: Glide?, quick: Bool) {
        let turns = isUp && face != nil
        going?.cancel(); going = nil
        layer?.removeAnimation(forKey: "gone"); alphaValue = 1
        if !isUp {
            isUp = true
            if blob.isHidden {
                if let isle { set(isle, radius: isle.height / 2) } else { set(Self.small(f, top: hangs ?? Prefs.shared.atTop), radius: 22); layer?.fade(from: 0, over: 0.12) }
            }
            blob.isHidden = false
        }
        move(to: f, showing: f, radius: 24, shadow: 1, centred: false, glide)
        depths.set(true, in: f, top: hangs, glide)
        let slides = turns && next !== face && way != 0 && !quick && !Motion.reduced
        if !turns { pages.stand(at: f.minX) }
        let x = pages.turn(to: next, width: f.width, way: slides ? way : 0, edge: f.minX, turns ? glide : nil)
        let place = CGRect(x: x, y: f.minY, width: f.width, height: f.height)
        if next !== face {
            if slides { face?.turnAway(); next.turnUp(in: place) } else {
                face?.leave(quick: quick)
                next.settle(in: place)
                next.arrive(quick: quick)
            }
            face = next
        } else { next.settle(in: place) }
    }
    /// Almost as large as it will be, and nearer to the bar.
    static func small(_ f: CGRect, top: Bool) -> CGRect {
        let h = (f.height * 0.88).rounded(), w = (f.width * 0.96).rounded()
        return CGRect(x: f.midX - w / 2, y: top ? f.maxY - h : f.minY, width: w, height: h)
    }
    func hide(into isle: CGRect?, _ glide: Glide?) {
        guard isUp else { return }
        isUp = false
        face?.leave(quick: isle == nil); face = nil
        depths.set(false, in: nil, top: hangs)
        let f = isle ?? Self.small(body, top: hangs ?? Prefs.shared.atTop)
        move(to: f, showing: f, radius: isle == nil ? 22 : f.height / 2, shadow: 0, centred: false, glide)
        // By the time it is the island again, the island's own words have to show through it.
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 1; a.toValue = 0; a.duration = (isle == nil ? 0.1 : 0.14) * Demo.slow
        a.beginTime = (layer?.convertTime(CACurrentMediaTime(), from: nil) ?? 0) + (isle == nil ? 0 : 0.16) * Demo.slow
        a.fillMode = .both; a.isRemovedOnCompletion = false
        layer?.add(a, forKey: "gone")
        going = Task {
            try? await Task.sleep(for: .seconds((isle == nil ? 0.12 : 0.32) * Demo.slow))
            guard !Task.isCancelled else { return }
            // All of it: the body has gone, and its thin edge would be left standing.
            blob.isHidden = true; alphaValue = 0; layer?.removeAnimation(forKey: "gone")
        }
    }
    func mistake(_ want: (face: Face, frame: CGRect)?) -> String? {
        guard let want else { return isUp || !blob.isHidden || (alphaValue > 0 && body != .zero) ? "the card should have gone" : nil }
        if let d = drift(from: want.frame, showing: want.frame.origin) { return "card \(d)" }
        if face?.face != want.face { return "the card shows \(String(describing: face?.face)), should show \(want.face)" }
        if let l = face?.layer?.presentation(), l.opacity < 0.98 { return "the card's panel is at \(l.opacity)" }
        if let x = pages.drawn, abs(x - want.frame.minX) > 1 { return "the card's page is at \(x), should be \(want.frame.minX)" }
        return nil
    }
}

/// A timer runs round the pill's own edge, and drains as it goes. One animation for the whole of it.
final class TimerLine {
    let layer = CAShapeLayer()
    private var run: Countdown.Run?
    init() {
        layer.fillColor = nil; layer.lineWidth = 2; layer.lineCap = .round; layer.opacity = 0; layer.zPosition = 2
    }
    func paint() { layer.strokeColor = NSColor(Theme.shared.accent).cgColor }
    func follow(_ f: CGRect, shown: Bool, _ glide: Glide?) {
        let now = Countdown.shared.run, on = shown && now != nil, was = layer.opacity
        let r = f.insetBy(dx: 1, dy: 1), k = r.height / 2, p = CGMutablePath()
        // From the middle of the top, all the way round.
        p.move(to: CGPoint(x: r.midX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX - k, y: r.maxY))
        p.addArc(center: CGPoint(x: r.maxX - k, y: r.midY), radius: k, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: r.minX + k, y: r.minY))
        p.addArc(center: CGPoint(x: r.minX + k, y: r.midY), radius: k, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        if on, was > 0, let glide, !Motion.reduced {
            let a = CASpringAnimation(perceptualDuration: glide.response, bounce: 1 - glide.damping); a.keyPath = "path"; a.fromValue = layer.presentation()?.path ?? layer.path; a.toValue = p
            layer.add(a, forKey: "path")
        }
        layer.path = p
        layer.opacity = on ? 1 : 0
        layer.fade(from: was, over: on ? 0.3 : 0.08)
        guard now != run else { return }
        run = now
        layer.removeAnimation(forKey: "drain")
        guard let now, now.total > 0 else { return }
        let left = Countdown.shared.left(), part = min(1, left / now.total)
        layer.strokeEnd = part
        guard now.pausedWith == nil else { return }
        let a = CABasicAnimation(keyPath: "strokeEnd"); a.fromValue = part; a.toValue = 0; a.duration = left; a.isRemovedOnCompletion = false; a.fillMode = .forwards
        layer.add(a, forKey: "drain")
    }
}

/// Lets a panel know whether it is on show, without building it again.
@Observable final class Showing { var on = false }
private struct Shown<Content: View>: View {
    let showing: Showing, content: Content, onStrip: Bool
    var body: some View {
        content.font(.fig(13)).environment(\.live, showing.on).environment(\.onStrip, onStrip).environment(\.colorScheme, .dark).tint(Theme.shared.accent)
    }
}

/// SwiftUI resets the pointer's picture on every layout, which costs more than drawing the panel does.
private final class Quiet: NSHostingView<AnyView> {
    override func cursorUpdate(with _: NSEvent) {}
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
}

final class FaceView: NSView {
    let face: Face
    private let showing = Showing(), host: NSView
    /// The side its bar is on, if that is not where the big one is.
    private let hangs: Bool?
    private var top: Bool { hangs ?? Prefs.shared.atTop }
    init(_ f: Face, hangs h: Bool? = nil) {
        face = f; hangs = h
        let content: AnyView? = switch f {
        case .tab(.today): AnyView(TodayView())
        case .tab(.tasks): AnyView(TasksView())
        case .tab(.shelf): AnyView(ShelfView())
        case .tab(.settings): AnyView(SettingsView())
        case .tab(.controls): AnyView(ControlsView())
        case .tab(.vitals): AnyView(VitalsView())
        case .tab(.github): AnyView(GitHubView())
        case .tab(.world): AnyView(WorldView())
        case .tab(.ai): AnyView(AIView())
        case .tab(.screen): AnyView(ScreenTimeView())
        case .tab(.ports): AnyView(PortsView())
        case .tab(.colours): AnyView(ColoursView())
        case .tab(.wifi): AnyView(WiFiView())
        case .tab(.bluetooth): AnyView(DevicesView())
        case .tab(.sound): AnyView(SoundView())
        case .tab(.battery): AnyView(BatteryView())
        case .tab(.music): AnyView(MusicView())
        case .tab(.focus): AnyView(FocusView())
        case .tab(.notes): AnyView(NotesView())
        case .notice: AnyView(NoticeHost())
        case .search: AnyView(SearchView())
        case .switcher: nil
        case .drop: AnyView(DropView())
        case .welcome: AnyView(WelcomeView())
        }
        if let content {
            let h = Quiet(rootView: AnyView(Shown(showing: showing, content: content, onStrip: h != nil)))
            h.sizingOptions = []; h.safeAreaRegions = []
            host = h
        } else { host = Switcher.shared.board }
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(host)
        alphaValue = 0
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Panels have one size for good. Those that grow with what is in them are as tall as they can get, and show the end by the bar.
    private var size: CGSize? {
        switch face {
        case .tab(let t): Island.shared.fitted(t)
        case .search: CGSize(width: SearchView.width, height: Search.tallest)
        case .drop, .welcome, .notice, .switcher: nil
        }
    }
    func settle(in f: CGRect) {
        let s = size ?? f.size
        let r = CGRect(x: f.midX - s.width / 2, y: top ? f.maxY - s.height : f.minY, width: s.width, height: s.height)
        if frame != r { frame = r }
        if host.frame.size != s { host.frame = CGRect(origin: .zero, size: s) }
    }
    /// Comes into focus as the shape opens round it. From the keyboard it is simply there.
    func arrive(quick: Bool) {
        let a = Float(alphaValue)
        show(true)
        layer?.removeAnimation(forKey: "focus")
        layer?.fade(from: a, over: quick ? 0.05 : 0.24)
        guard !quick else { return }
        layer?.focus(from: 12, over: 0.36)
        Motion.opening.add("transform.translation.y", from: top ? 16 : -16, to: layer)
    }
    /// The strip takes this one out at the side.
    func turnAway() {
        let a = Float(alphaValue)
        show(false)
        layer?.fade(from: a, over: 0.22)
    }
    /// And this one in at the other. Called back before it was quite gone, it is simply there again.
    func turnUp(in f: CGRect) {
        let a = Float(alphaValue)
        if !Reel.isSeen(self) { layer?.removeAllAnimations(); layer?.filters = nil }
        settle(in: f)
        show(true)
        layer?.fade(from: a, over: 0.1)
    }
    func leave(quick: Bool) {
        let a = Float(alphaValue)
        show(false)
        layer?.fade(from: a, over: quick ? 0.05 : 0.12)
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
        m.addItem(item("Settings…", "gearshape") { Island.shared.open(.settings) })
        m.addItem(item(prefs.replacesDock ? "Bring Back the Dock" : "Put the Dock Away", "dock.rectangle") { prefs.replacesDock.toggle(); Panel.shared.applyDock() })
        m.addItem(.separator())
        m.addItem(item("Quit Brim", "power") { NSApp.terminate(nil) })
        return m
    }
}
