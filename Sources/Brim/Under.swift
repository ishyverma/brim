import AppKit

/// The wallpaper as it is on the screen. macOS will name a picture for it, but for a plain colour, a film or a
/// wallpaper of its own that is some other picture; what is drawn is always right.
enum Paper {
    /// What is needed of one: a band along the lower edge and one along the upper, and its colours.
    nonisolated struct Sheet: @unchecked Sendable { let band: CGImage, top: CGImage, palette: Palette? }
    nonisolated static let band: CGFloat = 96
    /// As tall as a menu bar can be.
    nonisolated static let brow: CGFloat = 48
    private static var known: [UInt64: (sheet: Sheet, stamp: Date, at: Date)] = [:]
    private static var reading: Task<Void, Never>?

    private nonisolated(unsafe) static let light = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private nonisolated static let picture = dlsym(dlopen(nil, RTLD_LAZY), "CGWindowListCreateImage").map { unsafeBitCast($0, to: (@convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?).self) }
    private nonisolated static let connection = dlsym(light, "SLSMainConnectionID").map { unsafeBitCast($0, to: (@convention(c) () -> Int32).self)() } ?? 0
    private nonisolated static let activeSpace = dlsym(light, "SLSGetActiveSpace").map { unsafeBitCast($0, to: (@convention(c) (Int32) -> UInt64).self) }
    /// macOS writes this down whenever a wallpaper is changed, so nothing has to be drawn to find out.
    private static var stamp: Date { ((try? FileManager.default.attributesOfItem(atPath: NSHomeDirectory() + "/Library/Application Support/com.apple.wallpaper/Store/Index.plist"))?[.modificationDate] as? Date) ?? .distantPast }

    /// Each desktop can have its own, so they are remembered: coming back to one shows it at once.
    static func look() {
        guard let s = Panel.screen, NSScreen.screens.count == 1 else { return Theme.shared.named() }
        let space = activeSpace?(connection) ?? 0, now = stamp, had = known[space]
        if let had { use(had.sheet) }
        // Some change with the hour, so one is not trusted for ever.
        guard had == nil || had!.stamp != now || had!.at.timeIntervalSinceNow < -3600 else { return }
        let size = s.frame.size
        reading?.cancel()
        reading = Task {
            // While one desktop slides over another both are there.
            for wait in [had == nil && !known.isEmpty ? 350 : 60, 700, 1500] {
                try? await Task.sleep(for: .milliseconds(wait))
                guard !Task.isCancelled else { return }
                if let sheet = await read(size) {
                    guard !Task.isCancelled, (activeSpace?(connection) ?? 0) == space else { return }
                    known[space] = (sheet, now, .now)
                    return use(sheet)
                }
            }
            if known.isEmpty { Theme.shared.named() }
        }
    }
    private static func use(_ s: Sheet) { Lining.shared.paper = s.band; Crown.shared.view.paper = s.top; if let p = s.palette { Theme.shared.saw(p) } }

    @concurrent private static func read(_ size: CGSize) async -> Sheet? {
        guard let picture else { return nil }
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let mine = all.filter { w in
            guard ["Wallpaper", "WindowManager"].contains(w[kCGWindowOwnerName as String] as? String), (w[kCGWindowLayer as String] as? Int ?? 0) < -2_147_483_610,
                  let b = (w[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return false }
            return b == CGRect(origin: .zero, size: size)
        }
        // Two processes draw it between them, so it is taken as it lies, from the upper one down.
        guard let id = mine.first?[kCGWindowNumber as String] as? UInt32,
              let whole = picture(CGRect(origin: .zero, size: size), 12, id, 1)?.takeRetainedValue(), whole.width > 100 else { return nil }
        let k = CGFloat(whole.width) / size.width
        guard let low = strip(of: whole, from: CGFloat(whole.height) - (band * k).rounded(), high: (band * k).rounded()), let top = strip(of: whole, from: 0, high: (brow * k).rounded()) else { return nil }
        return Sheet(band: low, top: top, palette: PaletteReader.read(whole))
    }
    /// Copied, or it would keep the whole picture in memory.
    private nonisolated static func strip(of whole: CGImage, from y: CGFloat, high: CGFloat) -> CGImage? {
        guard let cut = whole.cropping(to: CGRect(x: 0, y: y, width: CGFloat(whole.width), height: high)),
              let c = CGContext(data: nil, width: cut.width, height: cut.height, bitsPerComponent: 8, bytesPerRow: 0, space: whole.colorSpace ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        c.draw(cut, in: CGRect(x: 0, y: 0, width: cut.width, height: cut.height))
        return c.makeImage()
    }
}

/// Lies between the Dock and the bar, and cannot be seen.
///
/// The Dock stays on, because only the Dock can tell every app where its windows end. It is small enough to lie wholly
/// behind the apps on the bar. This keeps the pointer from it, or it would name its apps. Only while an open card has pushed
/// the apps aside is there something to hide: then the few points that have come bare show the wallpaper.
final class Lining: NSPanel {
    static let shared = Lining()
    private let picture = CALayer(), tray = CALayer(), shadows = CALayer()
    private var above: [(rect: CGRect, front: Bool)] = []
    var paper: CGImage? { didSet { if paper !== oldValue { dress() } } }
    private var dock = CGRect.zero, isBusy = false
    /// Where the Dock was when it was last looked for.
    var under: CGRect { dock }
    /// An island is rounder than the Dock, so its last few points hide less than the Dock's whole height.
    static let ends: CGFloat = 14
    /// Where the Dock is drawn, across the screen.
    private(set) var span: ClosedRange<CGFloat>?
    /// The parts of that which nothing of the bar lies over.
    private var bare: [ClosedRange<CGFloat>] = [], bareSoon: Task<Void, Never>?
    private let patches = CALayer(), cut = CALayer()
    /// The Dock is on its way, and has no place yet.
    private var expected: (rect: CGRect, until: Date)?

    private init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 100, height: 58), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        collectionBehavior = Panel.everywhere
        isMovable = false; hidesOnDeactivate = false; isReleasedWhenClosed = false; animationBehavior = .none
        let v = Quiet()
        v.wantsLayer = true
        contentView = v
        v.layer?.masksToBounds = true
        picture.contentsGravity = .resize
        tray.cornerCurve = .continuous
        v.layer?.addSublayer(patches); patches.mask = cut
        patches.addSublayer(tray); patches.addSublayer(picture); patches.addSublayer(shadows)
        // Said aloud: otherwise clicks and the pointer go through whatever is clear.
        ignoresMouseEvents = false; acceptsMouseMovedEvents = true
        v.setAccessibilityElement(false)
    }
    /// The pointer ends here, or the Dock would name its apps through the gaps.
    private final class Quiet: NSView {
        override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if trackingAreas.isEmpty { addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)) }
        }
        // What moves over this moves over the bar.
        override func mouseMoved(with _: NSEvent) { Panel.shared.glance() }
        override func mouseEntered(with _: NSEvent) { Panel.shared.glance() }
        override func mouseExited(with _: NSEvent) { Panel.shared.glance() }
        override func rightMouseDown(with e: NSEvent) { NSMenu.popUpContextMenu(Menu.bar(.pill), with: e, for: self) }
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Before the Dock comes, so that it never flashes up.
    func expect(_ r: CGRect?) { expected = r.map { ($0, .now + 5) }; place(among: r == nil ? nil : []) }

    /// `among`: the windows on screen, in Quartz coordinates. Nil when nobody has looked.
    func place(among windows: [Room.Window]?) {
        guard !Demo.isOn, !Room.shared.isFull, SystemDock.isUnder || (expected?.until ?? .distantPast) > .now, let screen = Panel.screen else { if isVisible { orderOut(nil) }; if !SystemDock.isUnder { span = nil }; return }
        var r = WindowServer.dock ?? .zero
        if r.height < 8 || r.width < 8 {
            // An app that has put the Dock away for itself, for a film or a game, gets the whole screen.
            guard let e = expected, e.until > .now else { if isVisible { orderOut(nil) }; return }
            r = e.rect
        }
        if let windows {
            // A window that ends just above throws its shadow down here, and the real one is below the cover.
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier, lead = windows.first { $0.pid == front }?.id
            above = windows.filter { $0.bounds.maxY > r.minY - 60 && $0.bounds.maxY <= r.minY + 3 }.map { ($0.bounds, $0.id == lead) }
            // One as tall as the screen is in full screen and only sliding past.
            isBusy = windows.contains { $0.bounds.maxY > r.minY + 3 && $0.bounds.height < screen.frame.height - 1 && $0.bounds.maxX > r.minX && $0.bounds.minX < r.maxX }
        }
        dock = r
        Hush.area = r.insetBy(dx: -40, dy: -12); Hush.shared.listen()
        let now = (r.minX - screen.frame.minX)...(r.maxX + 0.5 - screen.frame.minX)
        if span != now { span = now; Task { Bar.shared.apply(Motion.making) } }
        let wide = r.insetBy(dx: -24, dy: 0), f = CGRect(x: max(screen.frame.minX, wide.minX), y: screen.frame.minY, width: min(wide.width, screen.frame.width), height: r.height)
        if frame != f { setFrame(f, display: false) }
        dress()
        if !isVisible { order(.below, relativeTo: Panel.shared.windowNumber); WindowServer.pin(self) }
    }
    /// The bar has just been put in front of everything of its level, and this belongs right under it.
    func follow() { if isVisible { order(.below, relativeTo: Panel.shared.windowNumber); WindowServer.pin(self) } }

    /// Told by the bar where its tall islands and the open card are going to be. What comes bare is hidden at once; what is
    /// covered again stays hidden until that is on its place.
    func cover(with rects: [CGRect]) {
        guard let span else { return }
        var left = span.lowerBound - 1, holes: [ClosedRange<CGFloat>] = []
        for r in rects.map({ $0.insetBy(dx: Self.ends, dy: 0) }).sorted(by: { $0.minX < $1.minX }) where r.maxX > left {
            if r.minX > left, left < span.upperBound { holes.append(left...min(r.minX, span.upperBound + 1)) }
            left = max(left, r.maxX)
        }
        if left < span.upperBound { holes.append(left...(span.upperBound + 1)) }
        // Both are rounded, each in its own way. Less than a point is no hole.
        holes.removeAll { $0.upperBound - $0.lowerBound < 1.5 }
        bareSoon?.cancel()
        guard holes != bare else { return }
        bare = holes + bare
        dress()
        bareSoon = Task { try? await Task.sleep(for: .milliseconds(600)); if !Task.isCancelled { bare = holes; dress() } }
    }

    func dress() {
        guard let l = contentView?.layer, let screen = Panel.screen else { return }
        patches.isHidden = bare.isEmpty
        guard !bare.isEmpty else { return }
        let start = frame.minX - screen.frame.minX, bare = !isBusy && paper != nil
        CATransaction.begin(); CATransaction.setDisableActions(true)
        patches.frame = l.bounds; cut.frame = l.bounds
        cut.sublayers = self.bare.map { h in let c = CALayer(); c.backgroundColor = .black; c.frame = CGRect(x: h.lowerBound - start, y: 0, width: h.upperBound - h.lowerBound, height: l.bounds.height); return c }
        picture.isHidden = !bare; tray.isHidden = bare
        if picture.contents == nil || (picture.contents as! CGImage) !== paper { picture.contents = paper }
        picture.contentsScale = screen.backingScaleFactor
        picture.frame = CGRect(x: screen.frame.minX - frame.minX, y: 0, width: screen.frame.width, height: Paper.band)
        tray.frame = CGRect(x: 0, y: 4, width: l.bounds.width, height: l.bounds.height - 5)
        tray.cornerRadius = min(20, tray.frame.height / 2)
        tray.backgroundColor = NSColor(Theme.shared.body).cgColor
        shadows.isHidden = !bare
        if bare { throwShadows(l.bounds.height) }
        CATransaction.commit()
    }

    /// How deep a window's shadow is, by the distance below it: measured, for the one in front and for the others.
    private static let deep: [(CGFloat, CGFloat)] = [(0, 0.56), (4, 0.533), (8, 0.481), (12, 0.428), (16, 0.37), (20, 0.324), (24, 0.269), (28, 0.215), (32, 0.161), (36, 0.129), (40, 0.097), (44, 0.064), (48, 0.043), (52, 0.032), (56, 0.021), (64, 0)]
    private static let faint: [(CGFloat, CGFloat)] = [(0, 0.37), (4, 0.285), (7, 0.22), (10, 0.15), (13, 0.098), (16, 0.053), (19, 0.027), (22, 0.008), (25, 0)]
    private func throwShadows(_ height: CGFloat) {
        let old = (shadows.sublayers ?? []) as! [CAGradientLayer], n = min(6, above.count)
        for l in old.dropFirst(n) { l.removeFromSuperlayer() }
        for (i, w) in above.prefix(n).enumerated() {
            let l = i < old.count ? old[i] : CAGradientLayer(), stops = w.front ? Self.deep : Self.faint, far = stops.last!.0
            if i >= old.count { l.mask = { let m = CAGradientLayer(); m.startPoint = CGPoint(x: 0, y: 0.5); m.endPoint = CGPoint(x: 1, y: 0.5); m.colors = [0, 1, 1, 0].map { CGColor(gray: 0, alpha: $0) }; return m }(); shadows.addSublayer(l) }
            // From the window's lower edge down; the soft ends lie half outside it.
            let soft: CGFloat = w.front ? 22 : 9, screen = Panel.screen?.frame.minX ?? 0
            l.frame = CGRect(x: w.rect.minX + screen - frame.minX - soft, y: height + (dock.minY - w.rect.maxY) - far, width: w.rect.width + 2 * soft, height: far)
            l.startPoint = CGPoint(x: 0.5, y: 1); l.endPoint = CGPoint(x: 0.5, y: 0)
            l.colors = stops.map { CGColor(gray: 0, alpha: $0.1) }; l.locations = stops.map { NSNumber(value: $0.0 / far) }
            l.mask?.frame = l.bounds
            let e = NSNumber(value: min(0.5, 2 * soft / l.bounds.width)); (l.mask as? CAGradientLayer)?.locations = [0, e, NSNumber(value: 1 - e.doubleValue), 1]
        }
    }
}

/// Keeps the pointer from the Dock.
///
/// The Dock is behind the bar, and yet it is told whenever the pointer passes over it, whatever lies on top, and then it names
/// its apps. So Brim stands in between: of what macOS sends to the Dock, and to nobody else, it holds back the pointer's
/// comings and goings around the bar. It takes the Accessibility permission, and ends with Brim.
final class Hush {
    static let shared = Hush()
    private var tap: CFMachPort?, source: CFRunLoopSource?, pid: pid_t = 0
    /// Where the Dock is not to hear of the pointer, from the top left of the screen. Read from the tap.
    nonisolated(unsafe) static var area = CGRect.null
    nonisolated(unsafe) static var port: CFMachPort?

    /// 1 to 7 are clicks and movement, 8 and 9 the pointer coming and going. Swipes between desktops go to the Dock too, and
    /// are none of Brim's business: they never pass through here.
    private static let wanted = (1...9).reduce(CGEventMask(0)) { $0 | 1 << CGEventMask($1) }

    /// The Dock starts anew now and then, and is somebody else each time.
    func listen() {
        let on = SystemDock.isUnder && AXIsProcessTrusted()
        let now = on ? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier ?? 0 : 0
        guard now != pid || (tap.map { !CGEvent.tapIsEnabled(tap: $0) } ?? false) else { return }
        end()
        guard now != 0 else { return }
        let made = CGEvent.tapCreateForPid(pid: now, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: Self.wanted, callback: { _, type, event, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { if let p = Hush.port { CGEvent.tapEnable(tap: p, enable: true) }; return nil }
            return Hush.area.contains(event.location) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: nil)
        guard let made else { return }
        pid = now; tap = made; Self.port = made
        source = CFMachPortCreateRunLoopSource(nil, made, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: made, enable: true)
    }
    func end() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil; source = nil; Self.port = nil; pid = 0
    }
}
