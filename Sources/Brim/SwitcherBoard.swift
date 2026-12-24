import AppKit
import ScreenCaptureKit
import SwiftUI

/// Every window as a card. The chosen one is lit and the rest wait in the dark; one frame glides from card to card.
/// Plain layers throughout, so stepping along with Tab held down costs a few pictures moving and nothing else.
final class SwitcherBoard: NSView {
    static let card = CGSize(width: 208, height: 166), gap: CGFloat = 8, pad: CGFloat = 14, foot: CGFloat = 42, perRow = 5
    private static let shot = CGSize(width: 188, height: 108)

    private final class Card {
        let root = CALayer(), back = CALayer(), shot = CALayer(), icon = CALayer(), title = CALayer(), app = CALayer(), number = CALayer(), big = CALayer()
        var win: Win?
        init() {
            root.bounds = CGRect(origin: .zero, size: SwitcherBoard.card); root.anchorPoint = .zero
            back.cornerRadius = 11; back.cornerCurve = .continuous; back.masksToBounds = true; back.backgroundColor = CGColor(gray: 1, alpha: 0.07)
            shot.contentsGravity = .resizeAspect; shot.minificationFilter = .trilinear; shot.opacity = 0
            for l in [back, icon, title, app, number] { root.addSublayer(l) }
            back.addSublayer(big); back.addSublayer(shot)
        }
    }
    private var cards: [String: Card] = [:]
    private let frameLayer = CALayer(), empty = CALayer(), foot: NSHostingView<Foot>
    private var last = CGRect.zero, mouse = CGPoint.zero

    init() {
        foot = NSHostingView(rootView: Foot())
        super.init(frame: .zero)
        wantsLayer = true
        frameLayer.cornerRadius = 18; frameLayer.cornerCurve = .continuous; frameLayer.borderWidth = 2; frameLayer.borderColor = CGColor(gray: 1, alpha: 0.95); frameLayer.backgroundColor = CGColor(gray: 1, alpha: 0.1)
        frameLayer.anchorPoint = .zero
        layer?.addSublayer(frameLayer); layer?.addSublayer(empty)
        foot.sizingOptions = []; foot.safeAreaRegions = []
        addSubview(foot)
        setAccessibilityElement(true); setAccessibilityRole(.list); setAccessibilityLabel("Windows")
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }

    private func spot(_ i: Int) -> CGRect {
        let c = Self.card, n = Switcher.shared.columns
        // Rows start at the top; the canvas counts from the bottom.
        return CGRect(x: Self.pad + CGFloat(i % n) * (c.width + Self.gap), y: bounds.height - Self.pad - c.height - CGFloat(i / n) * (c.height + Self.gap), width: c.width, height: c.height)
    }

    /// Matches the board to the switcher. `fresh` is a new round: everything is simply there.
    func update(fresh: Bool) {
        let s = Switcher.shared, glide = Glide(response: 0.26, damping: 0.9)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        foot.frame = CGRect(x: 0, y: 0, width: bounds.width, height: Self.foot)
        let ids = Set(s.shown.map(\.id))
        for (id, c) in cards where !ids.contains(id) {
            cards[id] = nil
            if fresh { c.root.removeFromSuperlayer() } else { let r = c.root; r.fade(to: 0, over: 0.1); Task { try? await Task.sleep(for: .milliseconds(140)); r.removeFromSuperlayer() } }
        }
        for (i, w) in s.shown.enumerated() {
            let r = spot(i), c = cards[w.id] ?? Card(), isNew = cards[w.id] == nil
            cards[w.id] = c
            if isNew { layer?.addSublayer(c.root) }
            if c.win != w { fill(c, w) }
            number(c, i)
            let old = c.root.position
            c.root.position = r.origin
            if !fresh { if isNew { c.root.fade(from: 0, over: 0.14) } else { glide.add("position.x", from: old.x - r.minX, to: c.root); glide.add("position.y", from: old.y - r.minY, to: c.root) } }
            show(s.pictures[w.window]?.image, on: c, w, animated: false)
        }
        let old = empty.opacity
        if s.shown.isEmpty { Self.write("No window called “\(s.filter)”", .fig(14, .medium), 0.6, 360, on: empty); empty.position = CGPoint(x: bounds.midX, y: bounds.midY + 14) }
        empty.opacity = s.shown.isEmpty ? 1 : 0; empty.fade(from: old, over: 0.12)
        CATransaction.commit()
        choose(animated: !fresh)
    }

    /// Lights the chosen card and takes the frame there.
    func choose(animated: Bool) {
        let s = Switcher.shared
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (i, w) in s.shown.enumerated() { guard let c = cards[w.id] else { continue }; let old = c.root.opacity; c.root.opacity = i == s.selected ? 1 : 0.5; if animated { c.root.fade(from: old, over: 0.14) } }
        let was = last, r = s.shown.isEmpty ? was : spot(s.selected)
        last = r
        frameLayer.bounds = CGRect(origin: .zero, size: r.size); frameLayer.position = r.origin; frameLayer.opacity = s.shown.isEmpty ? 0 : 1
        if animated, was != .zero { let g = Glide(response: 0.2, damping: 0.86); g.add("position.x", from: was.minX - r.minX, to: frameLayer); g.add("position.y", from: was.minY - r.minY, to: frameLayer) }
        CATransaction.commit()
        if s.shown.indices.contains(s.selected) { NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: s.shown[s.selected].title, .priority: NSAccessibilityPriorityLevel.high.rawValue]) }
    }
    /// A picture that came in late.
    func picture(_ id: CGWindowID) { for c in cards.values { if let w = c.win, w.window == id { show(Switcher.shared.pictures[id]?.image, on: c, w, animated: true) } } }

    private func show(_ image: CGImage?, on c: Card, _ w: Win, animated: Bool) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let had = c.shot.contents != nil
        if let image, w.window != 0 {
            c.shot.contents = image; c.shot.opacity = 1; c.big.opacity = 0
            if animated, !had { c.shot.fade(from: 0, over: 0.16); c.big.fade(from: 1, over: 0.16) }
        } else { c.shot.contents = nil; c.shot.opacity = 0; c.big.opacity = 1 }
        CATransaction.commit()
    }
    private func fill(_ c: Card, _ w: Win) {
        c.win = w
        let s = Self.shot, x = (Self.card.width - s.width) / 2, y = Self.card.height - s.height - 10
        c.back.frame = CGRect(x: x, y: y, width: s.width, height: s.height)
        c.shot.frame = c.back.bounds
        c.big.frame = CGRect(x: s.width / 2 - 29, y: s.height / 2 - 29, width: 58, height: 58)
        c.icon.frame = CGRect(x: x + 1, y: 12, width: 25, height: 25)
        let put: (NSImage) -> Void = { i in c.icon.contents = i; c.big.contents = i }
        if let i = Icons.cached(w.path) { put(i) } else { Task { put(await Icons.load(w.path)) } }
        Self.write(w.title, .fig(12.5), 0.97, s.width - 36, on: c.title); c.title.position = CGPoint(x: x + 34, y: 25)
        Self.write(w.app, .fig(11, .medium), 0.55, s.width - 36, on: c.app); c.app.position = CGPoint(x: x + 34, y: 10)
    }
    private func number(_ c: Card, _ i: Int) {
        c.number.opacity = i < 9 ? 1 : 0
        guard i < 9 else { return }
        Self.write("\(i + 1)", .fig(11, .bold), 0.95, 18, on: c.number, plate: true)
        c.number.position = CGPoint(x: 16, y: Self.card.height - 35)
    }

    /// Text as a picture whose end fades if there is too much of it.
    private static func write(_ s: String, _ font: NSFont, _ alpha: CGFloat, _ width: CGFloat, on l: CALayer, plate: Bool = false) {
        let t = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor.white.withAlphaComponent(alpha)]), n = t.size()
        let size = plate ? CGSize(width: 18, height: 18) : CGSize(width: min(width, n.width.rounded(.up) + 1), height: n.height.rounded(.up)), long = !plate && n.width > width
        let i = NSImage(size: size, flipped: false) { r in
            if plate { NSColor.black.withAlphaComponent(0.6).setFill(); NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill(); t.draw(at: CGPoint(x: (18 - n.width) / 2, y: (18 - n.height) / 2)) } else { t.draw(at: .zero) }
            if long, let c = NSGraphicsContext.current?.cgContext, let g = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)] as CFArray, locations: [0, 1]) {
                c.setBlendMode(.destinationIn)
                c.clip(to: CGRect(x: r.maxX - 24, y: 0, width: 24, height: r.height)); c.drawLinearGradient(g, start: CGPoint(x: r.maxX - 24, y: 0), end: CGPoint(x: r.maxX, y: 0), options: [])
            }
            return true
        }
        let centred = width == 360
        l.anchorPoint = centred ? CGPoint(x: 0.5, y: 0.5) : .zero; l.contentsScale = 2; l.bounds = CGRect(origin: .zero, size: size); l.contents = i.layerContents(forContentsScale: 2)
    }

    // MARK: The mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    private func index(_ e: NSEvent) -> Int? { let p = convert(e.locationInWindow, from: nil); return Switcher.shared.shown.indices.first { spot($0).insetBy(dx: -4, dy: -4).contains(p) } }
    override func mouseMoved(with e: NSEvent) {
        // Cards sliding under a pointer that lies still choose nothing.
        guard NSEvent.mouseLocation != mouse else { return }
        mouse = NSEvent.mouseLocation
        if let i = index(e) { Switcher.shared.select(i) }
    }
    override func mouseDown(with e: NSEvent) { if let i = index(e) { Switcher.shared.pick(i) } }
    /// Wherever the pointer lies when the board opens, it has not chosen anything yet.
    func settleMouse() { mouse = NSEvent.mouseLocation }

    private struct Foot: View {
        let s = Switcher.shared, theme = Theme.shared
        var body: some View {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.accent)
                Text(s.filter.isEmpty ? "Type to find a window" : s.filter).foregroundStyle(.white.opacity(s.filter.isEmpty ? 0.5 : 1))
                Spacer()
                if !s.canSee || !s.canReach {
                    Button { s.finishSetup() } label: { Chip(text: s.canSee ? "Allow choosing one window" : "Show pictures of windows", bright: true) }.buttonStyle(Press())
                } else {
                    Key("1–9"); Text("jump"); Key("⌫").padding(.leading, 6); Text("close"); Key("esc").padding(.leading, 6); Text("cancel")
                }
            }
            .font(.fig(12.5)).foregroundStyle(.white.opacity(0.45)).padding(.horizontal, 22).frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 4)
            .environment(\.colorScheme, .dark)
        }
    }
}

extension CALayer { func fade(to v: Float, over s: Double) { let old = opacity; opacity = v; fade(from: old, over: s) } }

/// Pictures of windows, for the switcher and for resting on an app. Made in one place, used once elsewhere, and touched by no one in between.
nonisolated struct Shot: @unchecked Sendable {
    let id: CGWindowID, filter: SCContentFilter, size: SCStreamConfiguration
    init(_ w: SCWindow, width: CGFloat) {
        id = w.windowID; filter = SCContentFilter(desktopIndependentWindow: w)
        let c = SCStreamConfiguration(), s = min(1, width / max(w.frame.width, 1))
        c.width = max(1, Int(w.frame.width * s)); c.height = max(1, Int(w.frame.height * s)); c.showsCursor = false; c.ignoreShadowsSingleWindow = true
        size = c
    }
    func take() async -> (CGWindowID, CGImage?) { (id, try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: size)) }
}
