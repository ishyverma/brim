import AppKit
import BrimCore
import Observation
import SwiftUI

/// The strip beside the notch: the menus of the app in front on the left, and the Mac's own lights on the right.
///
/// It takes the menu bar's place. The real one is only made invisible, so it goes on working underneath, and is back
/// the moment Brim ends.
@Observable final class Crown {
    static let shared = Crown()
    /// It is up, and the menu bar is not.
    private(set) var isOn = false
    @ObservationIgnored lazy var panel = CrownPanel()
    @ObservationIgnored private(set) lazy var view = CrownView()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var isFull = false

    /// Menus can only be read with the Accessibility permission. Until it is given the menu bar stays, or there would be no menus at all.
    private var may: Bool { Prefs.shared.replacesMenuBar && WindowServer.canHideMenuBar && NSScreen.screens.count == 1 && AXIsProcessTrusted() }

    func start() {
        guard !Demo.isOn, !started else { return }
        started = true
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Crown.shared.close(); Crown.shared.check() }
        }
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.accessibility.api"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { _ = Task { try? await Task.sleep(for: .milliseconds(400)); Crown.shared.check() } }
        }
        let t = Timer(timeInterval: 5, repeats: true) { _ in MainActor.assumeIsolated { Crown.shared.check() } }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        check()
    }

    /// Up or away, as the settings, the screens and the permission allow.
    func check() {
        guard !Demo.isOn else { return }
        let on = may
        if on != isOn {
            isOn = on
            if on { raise() } else { view.close(); panel.orderOut(nil) }
        }
        WindowServer.showMenuBar(!on || called)
        if on { Overview.shared.watch() }
    }
    /// Mission Control draws the menu bar anew when it opens and when it closes, and so does a change of desktop. For as long
    /// as that takes, it is sent away again with every frame.
    @ObservationIgnored private var holding: Task<Void, Never>?
    func hold(for time: Duration = .milliseconds(1200)) {
        guard isOn, !Demo.isOn else { return }
        holding?.cancel()
        WindowServer.showMenuBar(called)
        let end = ContinuousClock.now + time
        holding = Task { while !Task.isCancelled, ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(6)); if !Task.isCancelled, isOn, !view.isLent { WindowServer.showMenuBar(called) } } }
    }
    private func raise() {
        Menus.shared.start(); Extras.shared.start(); WiFi.shared.start()
        place()
        panel.orderFrontRegardless(); WindowServer.pin(panel)
        view.start()
    }
    func demo(real: Bool = false) {
        isOn = true
        if real { Menus.shared.follow(real: true); Extras.shared.look(after: 0, real: true) } else { Menus.shared.demo(); Extras.shared.demo() }
        place(); panel.orderFrontRegardless(); view.start()
    }

    /// In full screen macOS brings its own menu bar down when the pointer goes to the top, and is let. Not before, or it
    /// would show behind the strip while one space slides over another.
    @ObservationIgnored private var called = false
    func spaceChanged(full: Bool) {
        view.close()
        if isOn, full != isFull { if full { panel.orderOut(nil) } else { panel.orderFrontRegardless(); WindowServer.pin(panel) } }
        isFull = full
        hold()
        call(full && NSEvent.mouseLocation.y > (Panel.screen?.frame.maxY ?? 0) - 40)
    }
    private func call(_ on: Bool) { guard isOn, on != called else { return }; called = on; WindowServer.showMenuBar(on) }

    func place() {
        guard isOn, let s = Panel.screen else { return }
        let strip = max(24, s.safeAreaInsets.top, s.frame.maxY - s.visibleFrame.maxY - 1), height = min(s.frame.height - 60, 900)
        let r = CGRect(x: s.frame.minX + (Demo.arguments.contains("--aside") ? s.frame.width - 1 : 0), y: s.frame.maxY - height, width: s.frame.width, height: height)
        if panel.frame != r { panel.setFrame(r, display: true) }
        // The two clear stretches beside the notch. Without a notch, halves of the screen.
        let left = s.auxiliaryTopLeftArea.map { $0.maxX - s.frame.minX } ?? s.frame.width / 2, right = s.auxiliaryTopRightArea.map { $0.minX - s.frame.minX } ?? s.frame.width / 2
        view.fit(r.size, strip: strip, left: left - 10, right: right + 10)
    }

    // MARK: Opening and closing

    var tab: Tab? { if case .tab(let t) = view.spot { t } else { nil } }
    func close() { if isOn { view.close() } }
    func open(_ t: Tab) { view.open(.tab(t)) }
    func moved(_ type: NSEvent.EventType) {
        guard isOn else { return }
        guard isFull else { return view.moved(type) }
        // Its menus hang well below it, so it stays until the pointer is far from them or somewhere else is clicked.
        let far = (Panel.screen?.frame.maxY ?? 0) - NSEvent.mouseLocation.y
        if far < 12 { call(true) } else if called, far > 500 { call(false) }
    }
    func warm() { if isOn { view.warm() } }
    func typed(_ e: NSEvent) -> Bool { if e.keyCode == 53 { close(); return true }; return false }
    func key(_ k: Key) { view.key(k) }
    enum Key: Int { case up = 0, down, left, right, choose, away }
    /// From the keyboard: the first menu after the Apple one.
    func toggleKeys() { if !isOn { return }; if view.spot != nil { close() } else { view.open(.menu(1)); view.key(.down) } }
}

/// Knows when Mission Control comes and goes, from the windows it is made of: one as large as the screen, for as long as it
/// lasts, and the small pictures of windows, which are gone as soon as it begins to close.
final class Overview {
    static let shared = Overview()
    private var isWatching = false, whole: CGWindowID?, small: Set<CGWindowID> = []

    func watch() {
        guard !isWatching else { return }
        isWatching = true
        WindowServer.hear { came, id in came ? Overview.shared.came(id) : Overview.shared.went(id) }
    }
    private func came(_ id: CGWindowID) {
        guard let w = Self.window(id), w.owner == "WindowManager" else { return }
        if w.layer == 19, w.size.width >= (Panel.screen?.frame.width ?? .infinity) { whole = id; small = []; Crown.shared.hold() }
        else if whole != nil, w.layer == 0 { small.insert(id) }
    }
    private func went(_ id: CGWindowID) {
        if id == whole { whole = nil; small = []; Crown.shared.hold(for: .milliseconds(400)); Crown.shared.view.bridge(false); return }
        guard whole != nil, small.contains(id) else { return }
        // They also move from one desktop to another, and are still there then. One that is going can be listed a little longer.
        Task {
            for _ in 0..<5 {
                guard whole != nil, small.contains(id) else { return }
                if Self.window(id) == nil { small.remove(id); Crown.shared.hold(); return Crown.shared.view.bridge(true) }
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
    }
    private static func window(_ id: CGWindowID) -> (owner: String, layer: Int, size: CGSize)? {
        guard let w = (CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]])?.first, let b = (w[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return nil }
        return (w[kCGWindowOwnerName as String] as? String ?? "", w[kCGWindowLayer as String] as? Int ?? 0, b.size)
    }
}

/// Above the menu bar, along the top edge.
final class CrownPanel: NSPanel {
    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 1440, height: 800), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = Panel.everywhere
        isMovable = false; hidesOnDeactivate = false; isReleasedWhenClosed = false
        ignoresMouseEvents = true; acceptsMouseMovedEvents = true
        appearance = NSAppearance(named: .darkAqua); animationBehavior = .none
        contentView = Crown.shared.view
    }
    /// Only for a card with something to type in. A menu must leave the keyboard with the app it belongs to.
    override var canBecomeKey: Bool { Crown.shared.tab != nil }
    override var canBecomeMain: Bool { false }
}

/// One word or sign on the strip.
struct StripCell: Equatable {
    enum Kind: Equatable { case menu(Int), rest, extra(String), fold, brim, tab(Tab) }
    let key: String, kind: Kind, label: String
    /// Changes when it should be drawn again.
    let stamp: String
    let width: CGFloat
    let draw: () -> NSImage
    static func == (a: StripCell, b: StripCell) -> Bool { a.key == b.key && a.stamp == b.stamp && a.width == b.width }
}

/// An island on the strip: a row of cells, and a light that glides from one to the next.
final class StripIsle: BodyView {
    private(set) var cells: [StripCell] = []
    private(set) var places: [CGRect] = []
    private var layers: [String: (layer: CALayer, stamp: String)] = [:]
    private let holder = CALayer(), glow = CALayer()
    private var lit: Int?, strong = false
    static let pad: CGFloat = 5

    override init(on ground: CALayer?) {
        super.init(on: ground)
        glow.cornerCurve = .continuous; glow.opacity = 0; glow.backgroundColor = CGColor(gray: 1, alpha: 0.16)
        clip.layer?.addSublayer(glow); clip.layer?.addSublayer(holder)
        setAccessibilityElement(true); setAccessibilityRole(.group)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    static func width(_ c: [StripCell]) -> CGFloat { c.reduce(0) { $0 + $1.width } + 2 * pad }

    /// `swap` when another app comes forward. That happens all day, so its words are simply there: nothing fades, and nothing
    /// is seen through anything else.
    func set(_ new: [StripCell], at f: CGRect, swap: Bool, _ wanted: Glide?) {
        let first = blob.isHidden, scale = window?.backingScaleFactor ?? 2, glide = first || swap ? nil : wanted
        blob.isHidden = false
        if swap { still() }
        move(to: f, showing: f, radius: f.height / 2, shadow: 0.35, centred: false, glide)
        var x = f.minX + Self.pad, now: [CGRect] = []
        let keep = Set(new.map(\.key))
        for (k, v) in layers where !keep.contains(k) { layers[k] = nil; v.layer.removeFromSuperlayer() }
        for c in new {
            let r = CGRect(x: x, y: f.minY, width: c.width, height: f.height)
            now.append(r); x += c.width
            let had = layers[c.key], l = had?.layer ?? CALayer()
            if had?.stamp != c.stamp {
                let i = c.draw()
                l.contentsScale = scale
                l.contents = i.layerContents(forContentsScale: scale); l.bounds.size = i.size
                layers[c.key] = (l, c.stamp)
            }
            let old = l.position
            l.position = CGPoint(x: r.midX.rounded() + (l.bounds.width.rounded().truncatingRemainder(dividingBy: 2) == 0 ? 0 : 0.5), y: r.midY)
            if had == nil {
                holder.addSublayer(l)
                if glide != nil { l.fade(from: 0, over: 0.14) }
            } else if let glide { glide.add("position.x", from: old.x - l.position.x, to: l) }
        }
        // The light belongs to a sign, not to a number: signs come and go in front of it.
        let under = lit.flatMap { cells.indices.contains($0) ? cells[$0].key : nil }
        if new != cells || places != now { cells = new; places = now; speak() }
        if lit != nil {
            let n = new.firstIndex { $0.key == under }
            if n == nil { mark(nil) } else { lit = nil; mark(n, strong: strong) }
        }
    }

    func cell(at p: CGPoint) -> Int? { places.firstIndex { p.x >= $0.minX && p.x < $0.maxX } ?? (places.isEmpty ? nil : p.x < body.midX ? 0 : places.count - 1) }

    func mark(_ n: Int?, strong s: Bool = false) {
        guard n != lit || s != strong else { return }
        let was = glow.frame, a = glow.opacity
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if let n, places.indices.contains(n) {
            let r = places[n].insetBy(dx: 0, dy: 3)
            glow.frame = r; glow.cornerRadius = r.height / 2; glow.opacity = s ? 1 : 0.65
            if lit != nil {
                let g = Glide(response: 0.22, damping: 0.88)
                g.add("position.x", from: was.midX - r.midX, to: glow); g.add("bounds.size.width", from: was.width - r.width, to: glow)
            }
        } else { glow.opacity = 0 }
        glow.fade(from: a, over: n == nil ? 0.18 : 0.08)
        CATransaction.commit()
        lit = n; strong = s
    }
    func dip(_ n: Int, _ down: Bool) {
        guard cells.indices.contains(n), let l = layers[cells[n].key]?.layer, !Motion.reduced else { return }
        let to = down ? CATransform3DMakeScale(0.92, 0.92, 1) : CATransform3DIdentity, a = CASpringAnimation(perceptualDuration: down ? 0.1 : 0.3, bounce: down ? 0 : 0.4)
        a.keyPath = "transform"; a.fromValue = l.presentation()?.transform ?? l.transform; a.toValue = to
        l.transform = to; l.add(a, forKey: "dip")
    }

    // MARK: For VoiceOver
    private nonisolated final class Spoken: NSAccessibilityElement {
        nonisolated(unsafe) var run: (@MainActor () -> Void)?
        override func accessibilityPerformPress() -> Bool { let r = run; MainActor.assumeIsolated { r?() }; return true }
    }
    /// Kept, because macOS holds on to them only loosely.
    private var spoken: [Spoken] = []
    private func speak() {
        spoken = cells.indices.map { n in
            let e = Spoken(), c = cells[n]
            e.setAccessibilityRole(.menuButton); e.setAccessibilityLabel(c.label); e.setAccessibilityParent(self)
            e.setAccessibilityFrame(window.map { $0.convertToScreen(convert(places[n], to: nil)) } ?? .zero)
            e.run = { Crown.shared.view.chose(c) }
            return e
        }
    }
    override func accessibilityChildren() -> [Any]? { spoken }
}

/// Draws the strip and everything that hangs from it.
final class CrownView: NSView {
    enum Spot: Equatable { case menu(Int), rest, extra(String), brim, tab(Tab) }
    private(set) var spot: Spot?
    private let ground = CALayer()
    private lazy var left = StripIsle(on: ground)
    private lazy var extras = StripIsle(on: ground)
    private lazy var lights = StripIsle(on: ground)
    private lazy var card = CardView(hangs: true)
    private lazy var menus = (0..<4).map { MenuCard(level: $0) }
    private var faces: [Tab: FaceView] = [:]
    private var size = CGSize.zero, strip: CGFloat = 32, clear: (left: CGFloat, right: CGFloat) = (600, 900)
    private var app: pid_t = -1
    private var spare: [Int] = []
    private var pressed: (isle: StripIsle, n: Int, at: CGPoint)?
    private var started = false

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(ground); ground.zPosition = -1
        for v in [left, extras, lights] { addSubview(v) }
        addSubview(card)
        for m in menus { addSubview(m) }
        for (v, n) in [(left, "Menus"), (extras, "Other apps"), (lights, "This Mac")] { v.setAccessibilityLabel(n) }
        setAccessibilityElement(true); setAccessibilityRole(.menuBar); setAccessibilityLabel("Menus and status")
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func fit(_ s: CGSize, strip h: CGFloat, left l: CGFloat, right r: CGFloat) {
        size = s; strip = h; clear = (l, r)
        if started { apply(nil) }
    }
    func start() {
        paint(animated: false)
        apply(nil)
        guard !started else { return }
        started = true
        layer?.fade(from: 0, over: 0.3)
        for (n, v) in [left, extras, lights].enumerated() where !Motion.reduced { Glide(response: 0.5 + 0.05 * Double(n), damping: 0.8).add("transform.translation.y", from: 34, to: v.layer) }
        follow(); followColours()
    }
    func warm() {
        Task {
            for t in [Tab.wifi, .bluetooth, .sound, .battery] { try? await Task.sleep(for: .milliseconds(120)); let v = face(t); if v.superview == nil { card.park(v) }; v.layoutSubtreeIfNeeded() }
        }
    }
    private func face(_ t: Tab) -> FaceView { if let v = faces[t] { return v }; let v = FaceView(.tab(t), hangs: true); faces[t] = v; return v }

    private func follow() {
        withObservationTracking { _ = (cellsLeft(), cellsExtras(), cellsRight()) } onChange: { Task { @MainActor in Crown.shared.view.apply(Motion.making); Crown.shared.view.follow() } }
    }
    private func followColours() {
        withObservationTracking { _ = (Theme.shared.body, Theme.shared.accent, Theme.shared.glow, Prefs.shared.look) } onChange: { Task { @MainActor in Crown.shared.view.paint(animated: true); Crown.shared.view.followColours() } }
    }
    private func paint(animated: Bool) {
        CATransaction.begin(); CATransaction.setAnimationDuration(animated ? 0.8 : 0); CATransaction.setDisableActions(!animated)
        card.paint()
        for v in [left, extras, lights, card] + menus as [BodyView] { v.dress() }
        for m in menus { m.paint() }
        CATransaction.commit()
    }

    /// The upper edge of the wallpaper.
    var paper: CGImage? { didSet { if paper !== oldValue { hangSheet() } } }
    private let sheet = CALayer()
    /// While Mission Control closes, macOS draws its menu bar for a fifth of a second and will not be talked out of it. For
    /// that long, and never otherwise, the wallpaper lies between it and the strip.
    func bridge(_ on: Bool) {
        burning?.cancel()
        let was = sheet.superlayer == nil ? 0 : sheet.presentation()?.opacity ?? sheet.opacity
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard on, paper != nil, size.width > 0, !Room.shared.isFull else {
            if sheet.opacity > 0 { sheet.opacity = 0; sheet.fade(from: was, over: 0.1) }
            return
        }
        hangSheet()
        // Told once for every picture that goes, it still comes up only once.
        if sheet.opacity < 1 { sheet.opacity = 1; sheet.fade(from: was, over: 0.05) }
        // Should the end never be heard of.
        burning = Task { try? await Task.sleep(for: .seconds(1.2)); if !Task.isCancelled { bridge(false) } }
    }
    private var burning: Task<Void, Never>?
    /// In its place and unseen, so that there is nothing left to prepare when it is needed.
    private func hangSheet() {
        guard size.width > 0 else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if sheet.superlayer == nil { sheet.zPosition = -2; sheet.contentsGravity = .resize; sheet.opacity = 0; layer?.addSublayer(sheet) }
        // The picture is as tall as a menu bar can be, and only its upper part is needed.
        let seen = min(strip, Paper.brow) / Paper.brow, r = CGRect(x: 0, y: size.height - strip, width: size.width, height: strip)
        if sheet.contents == nil || (sheet.contents as! CGImage?) !== paper { sheet.contents = paper }
        sheet.contentsRect = CGRect(x: 0, y: 1 - seen, width: 1, height: seen)
        if sheet.frame != r { sheet.frame = r }
        CATransaction.commit()
    }

    // MARK: What is on it

    private func word(_ s: String, bold: Bool = false, dim: CGFloat = 0.9) -> (CGFloat, () -> NSImage) {
        let a = NSAttributedString(string: s, attributes: [.font: NSFont.fig(13, bold ? .bold : .medium).evenDigits, .foregroundColor: NSColor.white.withAlphaComponent(bold ? 0.98 : dim)]), z = a.size()
        let size = CGSize(width: z.width.rounded(.up), height: z.height.rounded(.up))
        return (size.width, { NSImage(size: size, flipped: false) { a.draw(at: CGPoint(x: 0, y: $0.minY)); return true } })
    }
    private func sign(_ s: String, _ points: CGFloat = 13, value: Double? = nil, dim: CGFloat = 0.95) -> () -> NSImage {
        {
            let c = NSImage.SymbolConfiguration(pointSize: points, weight: .semibold).applying(.init(paletteColors: [NSColor.white.withAlphaComponent(dim)]))
            let i = value.map { NSImage(systemSymbolName: s, variableValue: $0, accessibilityDescription: nil) } ?? NSImage(systemSymbolName: s, accessibilityDescription: nil)
            return i?.withSymbolConfiguration(c) ?? NSImage()
        }
    }

    private func cellsLeft() -> [StripCell] {
        let m = Menus.shared, room = clear.left - 8 - 2 * StripIsle.pad
        var out: [StripCell] = [], used: CGFloat = 0
        spare = []
        for (n, t) in m.titles.enumerated() {
            if n == 0 { out.append(StripCell(key: "apple", kind: .menu(0), label: "Apple menu", stamp: "", width: 32, draw: sign("apple.logo", 13.5))); used = 32; continue }
            let (w, d) = word(t, bold: n == 1), wide = w + 18
            // What does not fit beside the notch goes under one last sign.
            if !spare.isEmpty || used + wide > room - (n < m.titles.count - 1 ? 30 : 0) { spare.append(n); continue }
            out.append(StripCell(key: "\(m.pid)/\(n)/\(t)", kind: .menu(n), label: t, stamp: "", width: wide, draw: d)); used += wide
        }
        if !spare.isEmpty { out.append(StripCell(key: "rest", kind: .rest, label: "More menus", stamp: "", width: 30, draw: sign("chevron.right.2", 10.5))) }
        if out.isEmpty { let (w, d) = word(m.name.isEmpty ? "Brim" : m.name, bold: true); out = [StripCell(key: "name" + m.name, kind: .rest, label: m.name, stamp: "", width: w + 18, draw: d)] }
        return out
    }
    private func cellsExtras() -> [StripCell] {
        let items = Extras.shared.items, open = Prefs.shared.showsExtras
        let brim = StripCell(key: "brim", kind: .brim, label: "Brim", stamp: "", width: 32) {
            NSImage(size: MenuBarItem.sign.size, flipped: false) { r in MenuBarItem.sign.draw(in: r); NSColor.white.withAlphaComponent(0.95).setFill(); r.fill(using: .sourceIn); return true }
        }
        guard !items.isEmpty else { return [brim] }
        let fold = StripCell(key: "fold", kind: .fold, label: open ? "Hide the other apps' icons" : "Show the other apps' icons", stamp: open ? "1" : "0", width: 24, draw: sign(open ? "chevron.right" : "chevron.left", 10.5, dim: 0.7))
        // The arrow stays where it is, so that a second click puts the icons away again.
        return (open ? items.prefix(12).map { i in
            StripCell(key: i.id, kind: .extra(i.id), label: i.name, stamp: "", width: 27) {
                NSImage(size: CGSize(width: 18, height: 18), flipped: false) { r in Icons.now(i.path).draw(in: r); return true }
            }
        } : []) + [fold, brim]
    }
    private func cellsRight() -> [StripCell] {
        let s = System.shared, w = WiFi.shared
        var out = [StripCell(key: "bluetooth", kind: .tab(.bluetooth), label: "Bluetooth", stamp: "", width: 27) {
            // macOS has no picture of the Bluetooth sign to lend, so it is drawn.
            NSImage(size: CGSize(width: 9, height: 14), flipped: false) { r in
                let p = NSBezierPath(), x = r.midX - 0.4, a = r.minY + 1, b = r.maxY - 1, q = (b - a) / 4
                p.move(to: CGPoint(x: x - 3.4, y: a + q)); p.line(to: CGPoint(x: x + 3.2, y: b - q)); p.line(to: CGPoint(x: x, y: b)); p.line(to: CGPoint(x: x, y: a)); p.line(to: CGPoint(x: x + 3.2, y: a + q)); p.line(to: CGPoint(x: x - 3.4, y: b - q))
                p.lineWidth = 1.5; p.lineJoinStyle = .round; p.lineCapStyle = .round
                NSColor.white.withAlphaComponent(0.95).setStroke(); p.stroke()
                return true
            }
        }]
        let quiet = s.muted || s.volume == 0, loud = s.volume < 0.34 ? 1 : s.volume < 0.67 ? 2 : 3
        out.append(StripCell(key: "sound", kind: .tab(.sound), label: "Sound", stamp: quiet ? "0" : "\(loud)", width: 31, draw: sign(quiet ? "speaker.slash.fill" : "speaker.wave.\(loud).fill", 12.5)))
        let bars = w.bars
        out.append(StripCell(key: "wifi", kind: .tab(.wifi), label: "Wi-Fi", stamp: w.isOn ? "\(bars)" : "off", width: 30, draw: w.isOn ? sign("wifi", 13, value: Double(max(1, bars)) / 3) : sign("wifi.slash", 13, dim: 0.5)))
        if let b = s.battery {
            let charging = s.charging, (tw, text) = word("\(b)%")
            out.append(StripCell(key: "battery", kind: .tab(.battery), label: "Battery, \(b) percent", stamp: "\(b)\(charging)", width: tw + 49) {
                NSImage(size: CGSize(width: tw + 33, height: 17), flipped: false) { r in
                    let t = text(); t.draw(at: CGPoint(x: 0, y: ((r.height - t.size.height) / 2).rounded()), from: .zero, operation: .sourceOver, fraction: 1)
                    let box = CGRect(x: tw + 5, y: 2.5, width: 24, height: 12)
                    NSColor.white.withAlphaComponent(0.45).setStroke(); let o = NSBezierPath(roundedRect: box.insetBy(dx: 0.6, dy: 0.6), xRadius: 3.6, yRadius: 3.6); o.lineWidth = 1.2; o.stroke()
                    NSColor.white.withAlphaComponent(0.45).setFill(); NSBezierPath(roundedRect: CGRect(x: box.maxX + 1.2, y: 6, width: 1.8, height: 5), xRadius: 0.9, yRadius: 0.9).fill()
                    (charging ? NSColor.systemGreen : b <= 15 ? .systemRed : .white).setFill()
                    NSBezierPath(roundedRect: CGRect(x: box.minX + 2.3, y: box.minY + 2.3, width: max(2, (box.width - 4.6) * CGFloat(b) / 100), height: box.height - 4.6), xRadius: 2, yRadius: 2).fill()
                    if charging, let i = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 7.5, weight: .bold).applying(.init(paletteColors: [.black]))) { i.draw(at: CGPoint(x: box.midX - i.size.width / 2, y: box.midY - i.size.height / 2), from: .zero, operation: .sourceOver, fraction: 0.85) }
                    return true
                }
            })
        }
        let time = Minute.shared.now.formatted(date: .omitted, time: .shortened), (cw, clock) = word(time)
        out.append(StripCell(key: "clock", kind: .tab(.today), label: time, stamp: time, width: cw + 18, draw: clock))
        return out
    }

    // MARK: Layout

    /// macOS shows a dot in the upper right corner while the screen, the camera or the microphone is in use. Nothing may lie under it.
    private static let corner: CGFloat = 28
    private var high: CGFloat { min(26, strip - 3) }
    private var line: CGFloat { (size.height - strip + (strip - high) / 2).rounded() }

    func apply(_ glide: Glide?) {
        guard size.width > 0 else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        ground.frame = CGRect(origin: .zero, size: size)
        let a = cellsLeft(), b = cellsExtras(), c = cellsRight(), swap = Menus.shared.pid != app, y = line, h = high
        app = Menus.shared.pid
        left.set(a, at: CGRect(x: 8, y: y, width: StripIsle.width(a).rounded(.up), height: h), swap: swap, glide)
        let wide = StripIsle.width(c).rounded(.up), r = CGRect(x: size.width - Self.corner - wide, y: y, width: wide, height: h)
        lights.set(c, at: r, swap: false, glide)
        let w = StripIsle.width(b).rounded(.up)
        extras.set(b, at: CGRect(x: r.minX - 10 - w, y: y, width: w, height: h), swap: false, glide)
        for (n, v) in [left, extras, lights].enumerated() { v.layer?.zPosition = CGFloat(n) * 0.1 }
        card.layer?.zPosition = 5; for (n, m) in menus.enumerated() { m.layer?.zPosition = 6 + CGFloat(n) }
        CATransaction.commit()
        updateThrough()
        // What lies under a resting pointer may be something else now.
        if !Demo.isOn, wasNear, spot == nil, pressed == nil { moved(.mouseMoved) }
    }

    // MARK: Opening

    private func anchor(_ s: Spot) -> (StripIsle, Int)? {
        for i in [left, extras, lights] {
            if let n = i.cells.firstIndex(where: { c in switch (c.kind, s) { case (.menu(let a), .menu(let b)): a == b; case (.extra(let a), .extra(let b)): a == b; case (.rest, .rest), (.brim, .brim): true; case (.tab(let a), .tab(let b)): a == b; default: false } }) { return (i, n) }
        }
        // A page reached from another card stays under the clock.
        if case .tab = s { return (lights, lights.cells.count - 1) }
        return nil
    }

    func open(_ s: Spot) {
        guard s != spot, let (isle, n) = anchor(s) else { return }
        let was = spot
        spot = s
        HotKey.menuKeys(true)
        for i in [left, extras, lights] { i.mark(i === isle ? n : nil, strong: true) }
        if Island.shared.isOpen { Island.shared.show(.rest) }
        let place = isle.places[n]
        switch s {
        case .menu(let m):
            closeCard()
            hang(Menus.shared.entries(m), under: place, moved: was != nil) { await Menus.shared.load(m) }
        case .extra(let id):
            closeCard()
            hang(Extras.shared.known[id], under: place, moved: was != nil) { await Extras.shared.load(id) }
        case .brim:
            closeCard()
            showMenu(MenuBarItem.shared.lines, under: place, moved: was != nil)
        case .rest:
            closeCard()
            // The menus that did not fit, each as a line with its own list.
            let list = spare.isEmpty ? [] : spare.map { MenuEntry(title: Menus.shared.titles[$0], hasMore: true, ref: Menus.shared.ref($0)) }
            showMenu(list, under: place, moved: was != nil)
        case .tab(let t):
            closeMenus()
            let v = face(t), z = t.size, h = min(z.height, size.height - strip - 20)
            let f = CGRect(x: min(max(place.midX - z.width / 2, 8), size.width - 8 - z.width).rounded(), y: line - Island.gap - h, width: z.width, height: h)
            CATransaction.begin(); CATransaction.setDisableActions(true)
            card.show(v, at: f, from: nil, way: card.isUp ? (place.midX - openAt).sign(of: 1) : 0, card.isUp ? Motion.turning : Motion.opening, quick: false)
            openAt = place.midX
            CATransaction.commit()
            Island.prepare(t)
        }
        updateThrough()
    }

    /// Where the word or sign is that was opened last. The next one is to the left or the right of it.
    private var openAt: CGFloat = 0

    /// Shown at once from memory, and put right a moment later if something has changed.
    private func hang(_ known: [MenuEntry]?, under p: CGRect, moved: Bool, _ load: @escaping () async -> [MenuEntry]) {
        let s = spot
        if let known { showMenu(known, under: p, moved: moved) }
        Task {
            let fresh = await load()
            guard spot == s else { return }
            if menus[0].isUp, menus[0].owner == s { menus[0].renew(fresh) } else { showMenu(fresh, under: p, moved: moved) }
        }
    }

    private func showMenu(_ list: [MenuEntry], under p: CGRect, moved: Bool) {
        guard !list.isEmpty else { return closeMenus() }
        closeMenus(from: 1)
        menus[0].owner = spot
        menus[0].show(list, corner: CGPoint(x: max(8, p.minX - 4), y: line - Island.gap), in: size, way: menus[0].isUp ? (p.midX - openAt).sign(of: 1) : 0, quick: moved)
        openAt = p.midX
        updateThrough()
    }
    private func closeCard() { if card.isUp { CATransaction.begin(); CATransaction.setDisableActions(true); card.hide(into: nil, Motion.closing); CATransaction.commit() }; if panel?.isKeyWindow == true { panel?.makeFirstResponder(nil); Panel.shared.giveBack() } }
    private var panel: NSPanel? { window as? NSPanel }
    private func closeMenus(from n: Int = 0) { for m in menus[n...] where m.isUp { m.hide() } }

    func close() {
        guard spot != nil else { return }
        spot = nil
        toward?.cancel(); toward = nil
        HotKey.menuKeys(false)
        for i in [left, extras, lights] { i.mark(nil) }
        closeMenus(); closeCard()
        updateThrough()
        // The pointer may still be on a word.
        moved(.mouseMoved)
    }

    // MARK: The pointer

    private var local: CGPoint { let p = NSEvent.mouseLocation, f = window?.frame ?? .zero; return CGPoint(x: p.x - f.minX, y: p.y - f.minY) }
    /// The whole strip is Brim's, or a click between two islands would land on the invisible menu bar.
    private func holds(_ p: CGPoint) -> Bool { p.y >= size.height - strip && p.x >= 0 && p.x <= size.width || card.isUp && card.body.contains(p) || menus.contains { $0.isUp && $0.body.contains(p) } }
    private func updateThrough() {
        guard !Demo.isOn, !lent, let window else { return }
        let on = pressed != nil || holds(local)
        if window.ignoresMouseEvents == on { window.ignoresMouseEvents = !on }
    }
    private func isle(at p: CGPoint) -> StripIsle? {
        guard p.y >= size.height - strip - 1, p.y < size.height + 4 else { return nil }
        // Thrown at the top edge, the pointer still lands on what is under it.
        return [left, extras, lights].first { !$0.blob.isHidden && p.x >= $0.body.minX - 8 && p.x <= $0.body.maxX + 8 }
    }
    private var wasNear = false, last = CGPoint.zero

    func moved(_ type: NSEvent.EventType) {
        let p = local, near = p.y > size.height - strip - 40 && p.x >= 0 && p.x <= size.width && p.y < size.height + 40
        guard near || wasNear || spot != nil || pressed != nil else { last = p; return }
        if near, !wasNear { if p.x < clear.left { Menus.shared.readAhead() } else { Extras.shared.readAhead() } }
        wasNear = near
        updateThrough()
        let on = isle(at: p)
        if lent {
            // The light stays on the icon while its own window is being opened.
        } else if spot == nil {
            for i in [left, extras, lights] { i.mark(i === on ? i.cell(at: p) : nil) }
        } else if let on, let n = on.cell(at: p), on.body.insetBy(dx: -4, dy: -6).contains(p) {
            // With one open, the pointer walks along the others, as in any menu bar.
            switch on.cells[n].kind {
            case .menu(let m): if isMenu { open(.menu(m)) }
            case .rest: if isMenu { open(.rest) }
            case .extra(let id): if isMenu, Extras.shared.known[id]?.isEmpty == false { open(.extra(id)) }
            case .brim: if isMenu { open(.brim) }
            case .tab(let t): if !isMenu, t != .today || spot == .tab(.today) { open(.tab(t)) }
            default: break
            }
        }
        if isMenu { track(p) }
        last = p
    }
    private var isMenu: Bool { switch spot { case .menu, .rest, .extra, .brim: true; default: false } }

    // MARK: Inside a menu

    private var toward: Task<Void, Never>?
    private func track(_ p: CGPoint) {
        guard let m = menus.last(where: { $0.isUp && $0.body.insetBy(dx: -4, dy: 0).contains(p) }) else {
            if let deep = menus.last(where: \.isUp), !menus.contains(where: { $0.isUp && $0.body.insetBy(dx: -10, dy: -4).contains(p) }) { deep.point(nil) }
            return
        }
        let row = m.row(at: p)
        let child = m.level + 1 < menus.count && menus[m.level + 1].isUp ? menus[m.level + 1] : nil
        guard row != m.on else { toward?.cancel(); toward = nil; return }
        if let child {
            // On the way to the list beside it, the pointer may cut across other lines.
            let ahead = child.body.minX > m.body.minX ? p.x - last.x : last.x - p.x
            if ahead > 0.5, abs(p.y - last.y) < ahead * 2.2 {
                toward?.cancel()
                toward = Task { try? await Task.sleep(for: .milliseconds(160)); if !Task.isCancelled { settle(m, m.row(at: local)) } }
                return
            }
        }
        toward?.cancel(); toward = nil
        settle(m, row)
    }
    private func settle(_ m: MenuCard, _ row: Int?) {
        guard m.isUp else { return }
        m.point(row)
        guard row != m.opened else { return }
        closeMenus(from: m.level + 1)
        m.opened = nil
        if let row, m.list[row].hasMore { openMore(m, row) }
    }
    private func openMore(_ m: MenuCard, _ row: Int, first: Bool = false) {
        guard m.level + 1 < menus.count else { return }
        m.opened = row
        let next = menus[m.level + 1], ref = m.list[row].ref
        Task {
            let list = await Menus.load(ref)
            guard m.isUp, m.opened == row, !list.isEmpty else { return }
            let r = m.frame(of: row)
            next.owner = nil
            next.show(list, corner: CGPoint(x: m.body.maxX + 9, y: r.maxY + MenuCard.pad), in: size, beside: m.body, quick: next.isUp)
            if first { next.step(1) }
            updateThrough()
        }
    }
    private func run(_ m: MenuCard, _ row: Int) {
        let e = m.list[row]
        guard e.isEnabled, !e.isLine else { return }
        if e.hasMore { if m.opened != row { settle(m, row) }; return }
        close()
        Menus.shared.press(e.ref)
    }

    // MARK: Clicks

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = superview.map { convert(point, from: $0) } ?? point
        if card.isUp, card.body.contains(p) { return card.hit(p) ?? self }
        return self
    }
    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        guard let i = isle(at: p), let n = i.cell(at: p) else { if menus.allSatisfy({ !$0.isUp || !$0.body.contains(p) }) { close() }; return }
        pressed = (i, n, p)
        i.dip(n, true)
        let c = i.cells[n]
        // Down opens a menu, so that press, drag and let go works too.
        switch c.kind {
        case .menu(let m): toggle(.menu(m))
        case .rest: toggle(.rest)
        case .brim: toggle(.brim)
        case .extra(let id): if Extras.shared.known[id]?.isEmpty == false { toggle(.extra(id)) } else { close() }
        default: break
        }
    }
    private func toggle(_ s: Spot) {
        guard s == spot else { return open(s) }
        if let was = pressed { was.isle.dip(was.n, false) }
        pressed = nil
        close()
    }
    override func mouseDragged(with _: NSEvent) { moved(.leftMouseDragged) }
    override func mouseUp(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), was = pressed
        pressed = nil
        if let was { was.isle.dip(was.n, false) }
        if isMenu, let m = menus.last(where: { $0.isUp && $0.body.contains(p) }) { if let r = m.row(at: p) { run(m, r) }; return }
        guard let was, let i = isle(at: p), i === was.isle, i.cell(at: p) == was.n, i.cells.indices.contains(was.n) else { return }
        chose(i.cells[was.n], fromMouse: true)
        updateThrough()
    }
    func chose(_ c: StripCell, fromMouse: Bool = false) {
        switch c.kind {
        case .menu(let m): if !fromMouse { open(.menu(m)) }
        case .rest: if !fromMouse { open(.rest) }
        case .tab(let t): if spot == .tab(t) { close() } else { open(.tab(t)) }
        case .brim: if !fromMouse { open(.brim) }
        case .fold: close(); Prefs.shared.showsExtras.toggle()
        case .extra(let id):
            // Already open since the button went down.
            guard spot != .extra(id) else { return }
            close()
            Task {
                // A menu is drawn here, under its icon. Only what has none is asked to open its own window.
                let list = await Extras.shared.load(id)
                guard spot == nil, let r = Extras.shared.ref(id) else { return }
                if list.isEmpty { tap(r, extras.cells.firstIndex { $0.key == id }) } else { open(.extra(id)) }
            }
        }
    }
    /// Many of these icons open something of their own instead of a menu, and that only answers to a real click. The menu
    /// bar is still there, unseen, so the icon gets one where it really is, and the pointer is back before it is missed.
    private func tap(_ r: MenuRef, _ cell: Int?) {
        guard !Demo.isOn, !lent else { return }
        Task {
            let there = await Menus.place(r)
            guard let there, let window, there.midY < strip + 4, there.minX > 0, there.maxX <= size.width, there.midX < clear.left || there.midX > clear.right else { return Menus.shared.press(r) }
            let c = CGPoint(x: there.midX, y: there.midY), flat = NSPoint(x: c.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - c.y)
            lent = true; window.ignoresMouseEvents = true
            extras.mark(cell, strong: true)
            WindowServer.hintMenuBar()
            // Never a click into the blue: only once the menu bar is what lies under that point.
            var ready = false
            for _ in 0..<12 where !ready { try? await Task.sleep(for: .milliseconds(12)); ready = Self.isMenuBar(at: flat) }
            if ready {
                let home = CGEvent(source: nil)?.location ?? c
                for kind in [CGEventType.leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: c, mouseButton: .left)?.post(tap: .cghidEventTap) }
                try? await Task.sleep(for: .milliseconds(45))
                CGWarpMouseCursorPosition(home); CGAssociateMouseAndMouseCursorPosition(1)
                try? await Task.sleep(for: .milliseconds(180))
            } else { Menus.shared.press(r) }
            Crown.shared.check()
            lent = false; updateThrough()
            // The pointer has been away and back without anyone hearing of it, so the light is put right by hand.
            wasNear = true; moved(.mouseMoved)
        }
    }
    private static func isMenuBar(at p: NSPoint) -> Bool {
        let n = NSWindow.windowNumber(at: p, belowWindowWithWindowNumber: 0)
        guard n > 0, let w = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(n)) as? [[String: Any]])?.first, let l = w[kCGWindowLayer as String] as? Int else { return false }
        return (Int(CGWindowLevelForKey(.mainMenuWindow))...Int(CGWindowLevelForKey(.statusWindow))).contains(l)
    }
    private var lent = false
    var isLent: Bool { lent }

    override func rightMouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        guard isle(at: p) != nil else { return }
        if spot == .brim { close() } else { open(.brim) }
    }
    override func scrollWheel(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), d = e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 1 : 10)
        if let m = menus.last(where: { $0.isUp && $0.body.contains(p) }) { m.scroll(by: d); m.point(m.row(at: p)); return }
        // Over the speaker, the wheel is the volume.
        if let i = isle(at: p), let n = i.cell(at: p), i.cells[n].kind == .tab(.sound) { System.shared.setVolume(min(1, max(0, System.shared.volume + Float(d * (e.isDirectionInvertedFromDevice ? -1 : 1)) / 260))) }
    }

    // MARK: Keys

    /// The keyboard stays with the app in front; these few keys come here only while something is open.
    func key(_ k: Crown.Key) {
        guard spot != nil else { return }
        if k == .away { return close() }
        guard isMenu, let m = menus.last(where: { $0.isUp && $0.on != nil }) ?? menus.first, m.isUp else { return }
        switch k {
        case .down: m.step(1)
        case .up: m.step(-1)
        case .choose: if let r = m.on { if m.list[r].hasMore { openMore(m, r, first: true) } else { run(m, r) } }
        case .right:
            if let r = m.on, m.list[r].hasMore { closeMenus(from: m.level + 1); openMore(m, r, first: true) } else { walk(1) }
        case .left: if m.level > 0 { m.hide(); menus[m.level - 1].opened = nil; updateThrough() } else { walk(-1) }
        case .away: break
        }
    }
    private func walk(_ by: Int) {
        let all = (left.cells + extras.cells).compactMap { c -> Spot? in
            switch c.kind { case .menu(let m): .menu(m); case .rest: .rest; case .brim: .brim; case .extra(let id): Extras.shared.known[id]?.isEmpty == false ? .extra(id) : nil; default: nil }
        }
        guard !all.isEmpty else { return }
        open(all[((all.firstIndex { $0 == spot } ?? 0) + by + all.count) % all.count])
    }

    // MARK: For pictures and checks

    func show(extra id: String) { open(id == "brim" ? .brim : .extra(id)) }
    func show(menu n: Int, row: Int?) {
        open(.menu(n))
        if let row { menus[0].point(row); if menus[0].list[row].hasMore { openMore(menus[0], row, first: true) } }
    }
    func mistakes() -> [String] {
        [left.drift(from: left.body, showing: left.body.origin).map { "menus \($0)" }, lights.drift(from: lights.body, showing: lights.body.origin).map { "lights \($0)" }].compactMap { $0 }
            + [extras.drift(from: extras.body, showing: extras.body.origin).map { "icons \($0)" }].compactMap { $0 } + menus.compactMap(\.mistake) + (card.isUp == (Crown.shared.tab != nil) ? [] : ["the strip's card should \(card.isUp ? "have gone" : "be up")"])
    }
}

/// The time, once a minute, for what is not SwiftUI.
@Observable final class Minute {
    static let shared = Minute()
    private(set) var now = Date.now
    private init() { wait() }
    private func wait() {
        let next = Calendar.current.nextDate(after: .now, matching: DateComponents(second: 0), matchingPolicy: .nextTime) ?? .now.addingTimeInterval(60)
        let t = Timer(fire: next, interval: 0, repeats: false) { _ in MainActor.assumeIsolated { Minute.shared.now = .now; Minute.shared.wait() } }
        RunLoop.main.add(t, forMode: .common)
    }
}
