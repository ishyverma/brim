import AppKit
import Observation
import SwiftUI

// MARK: The apps in the bar

/// The apps and folders you keep, in your order, then whatever else is running.
@Observable final class AppBar {
    static let shared = AppBar()
    struct Item: Identifiable, Equatable {
        let path: String, name: String
        var kept: Bool, pid: pid_t?
        var id: String { path }
        var isApp: Bool { path.hasSuffix(".app") }
    }
    private(set) var items: [Item] = []
    @ObservationIgnored private(set) var active: pid_t?
    /// Clicked, and not up yet. These hop.
    @ObservationIgnored private(set) var launching: Set<String> = []
    @ObservationIgnored private(set) var badges: [String: String] = [:]
    @ObservationIgnored private var kept: [String] = []

    func start() {
        kept = Demo.isOn ? Self.samples : Disk.load([String].self, "apps") ?? Self.fromDock()
        read()
        guard !Demo.isOn else {
            active = nil
            if items.count > 3 { badges[items[3].path] = "4" }
            return
        }
        let centre = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didActivateApplicationNotification] {
            centre.addObserver(forName: name, object: nil, queue: .main) { n in
                let path = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleURL?.path
                MainActor.assumeIsolated {
                    if let path { AppBar.shared.launching.remove(path) }
                    AppBar.shared.read()
                }
            }
        }
        let t = Timer(timeInterval: 3, repeats: true) { _ in MainActor.assumeIsolated { AppBar.shared.readBadges() } }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
    }

    /// Pictures show these, and not what happens to be on this Mac.
    private static let samples = ["/System/Library/CoreServices/Finder.app"] + ["Calendar", "Mail", "Messages", "Notes", "Maps", "Photos", "System Settings"].map { "/System/Applications/\($0).app" }

    /// The first time, the bar has what the Dock has.
    private static func fromDock() -> [String] {
        let tiles = UserDefaults(suiteName: "com.apple.dock")?.array(forKey: "persistent-apps") as? [[String: Any]] ?? []
        let paths = tiles.compactMap { t -> String? in
            guard let data = (t["tile-data"] as? [String: Any])?["file-data"] as? [String: Any], let s = data["_CFURLString"] as? String else { return nil }
            return URL(string: s).map { $0.isFileURL ? $0.path : s }
        }
        return ["/System/Library/CoreServices/Finder.app"] + paths
    }

    private func read() {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleURL != nil }
        let pids = Dictionary(running.map { ($0.bundleURL!.path, $0.processIdentifier) }, uniquingKeysWith: { a, _ in a })
        let mine = kept.filter { FileManager.default.fileExists(atPath: $0) }
        let guests = Demo.isOn ? [] : running.filter { !kept.contains($0.bundleURL!.path) }.sorted { ($0.launchDate ?? .distantPast) < ($1.launchDate ?? .distantPast) }.map { $0.bundleURL!.path }
        var seen = Set<String>()
        let next = (mine + guests).filter { seen.insert($0).inserted }.map {
            Item(path: $0, name: FileManager.default.displayName(atPath: $0).replacing(/\.app$/, with: ""), kept: kept.contains($0), pid: Demo.isOn ? ($0.count % 2 == 0 ? 1 : nil) : pids[$0])
        }
        active = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let changed = next != items
        if changed { items = next }
        Bar.shared.apps.refresh()
        if changed { Bar.shared.apply(Motion.making) }
    }
    private func readBadges() {
        var next: [String: String] = [:]
        if Prefs.shared.badges { for i in items { if let p = i.pid { let b = Badges.read(p); if !b.isEmpty { next[i.path] = b } } } }
        if next != badges { badges = next; Bar.shared.apps.refresh() }
    }

    // MARK: What a click does

    func click(_ i: Item) {
        guard !Demo.isOn else { return }
        guard let pid = i.pid, let app = NSRunningApplication(processIdentifier: pid) else { launch(i); return }
        let hasWindow = Room.windows().contains { $0.pid == pid }
        if app.isHidden { app.unhide(); app.activate(); return }
        // With nothing on screen, opening it again is what brings back a minimised window or makes a new one.
        if hasWindow { app.activate() } else { open(i) }
    }
    func bringForward(_ i: Item) { if let p = i.pid, let a = NSRunningApplication(processIdentifier: p) { if a.isHidden { a.unhide() }; a.activate() } }
    private func launch(_ i: Item) {
        if i.isApp {
            launching.insert(i.path); Bar.shared.apps.refresh()
            Task { try? await Task.sleep(for: .seconds(12)); if launching.remove(i.path) != nil { Bar.shared.apps.refresh() } }
        }
        open(i)
    }
    private func open(_ i: Item) {
        guard i.isApp else { NSWorkspace.shared.open(URL(fileURLWithPath: i.path)); return }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: i.path), configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if error != nil { Task { @MainActor in AppBar.shared.launching.remove(i.path); Bar.shared.apps.refresh() } }
        }
    }
    func open(_ files: [URL], with i: Item) {
        NSWorkspace.shared.open(files, withApplicationAt: URL(fileURLWithPath: i.path), configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    // MARK: Arranging

    /// Moves one to a place while it is in the hand. True when that changed anything.
    func place(_ path: String, at to: Int) -> Bool {
        guard let from = items.firstIndex(where: { $0.path == path }), from != to, items.indices.contains(to) else { return false }
        items.insert(items.remove(at: from), at: to)
        return true
    }
    func keep(_ path: String) {
        if !items.contains(where: { $0.path == path }) { kept.append(path); save(); return }
        // The order on the bar is the order kept; anything let go of among them stays too.
        kept = items.filter { $0.kept || $0.path == path }.map(\.path)
        save()
    }
    func unkeep(_ path: String) { kept.removeAll { $0 == path }; save() }
    private func save() { Disk.save(kept, "apps"); read() }

    func hide(_ i: Item) { i.pid.flatMap { NSRunningApplication(processIdentifier: $0) }?.hide() }
    func quit(_ i: Item) { i.pid.flatMap { NSRunningApplication(processIdentifier: $0) }?.terminate() }
    static func trash(_ files: [URL]) { NSWorkspace.shared.recycle(files, completionHandler: nil) }
    static func openTrash() { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")) }
}

// MARK: The system's Dock

/// Puts the Dock away while Brim runs and gives it back as it was.
///
/// The Dock can hide itself; Brim turns that on, with a wait so long that it never comes back by accident. What
/// the settings were is written down first, and a small keeper process puts them back if Brim should crash.
nonisolated enum SystemDock {
    private static var domain: CFString { "com.apple.dock" as CFString }
    private static let keys = ["autohide", "autohide-delay"]
    private static var note: URL { URL.applicationSupportDirectory.appending(path: "Brim/dock-before.plist") }
    private static var owner: URL { URL.applicationSupportDirectory.appending(path: "Brim/dock-owner") }
    static var isAway: Bool { FileManager.default.fileExists(atPath: note.path) }

    static func hide() {
        try? "\(getpid())".write(to: owner, atomically: true, encoding: .utf8)
        keep()
        guard !isAway else { return } // Still away from last time, and the note holds what came before that.
        var before: [String: Any] = [:]
        for k in keys { if let v = CFPreferencesCopyAppValue(k as CFString, domain) { before[k] = v } }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: before, format: .xml, options: 0), (try? data.write(to: note, options: .atomic)) != nil else { return }
        CFPreferencesSetAppValue("autohide" as CFString, kCFBooleanTrue, domain)
        CFPreferencesSetAppValue("autohide-delay" as CFString, 1000.0 as CFNumber, domain)
        restart()
    }

    static func restore() {
        guard let data = try? Data(contentsOf: note), let before = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return }
        for k in keys { CFPreferencesSetAppValue(k as CFString, before[k] as CFPropertyList?, domain) }
        try? FileManager.default.removeItem(at: note)
        restart()
    }

    private static func restart() {
        CFPreferencesAppSynchronize(domain)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/killall"); p.arguments = ["Dock"]
        try? p.run(); p.waitUntilExit()
    }

    // MARK: The keeper

    nonisolated(unsafe) private static var line: Pipe?

    /// Starts a second Brim that only waits for this one to end. The pipe closes when it does, however it does.
    private static func keep() {
        guard line == nil, let me = Bundle.main.executableURL else { return }
        let p = Process(), pipe = Pipe()
        p.executableURL = me; p.arguments = ["--keep-dock", "\(getpid())"]
        p.standardInput = pipe; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return }
        line = pipe
    }
    static func runKeeper(for pid: String) {
        signal(SIGINT, SIG_IGN)
        _ = try? FileHandle.standardInput.readToEnd()
        // After an update the next Brim may already have taken over.
        sleep(2)
        if (try? String(contentsOf: owner, encoding: .utf8)) == pid { restore() }
    }
}

// MARK: Room for the bar

/// macOS keeps space free for its own Dock only. With the Accessibility permission Brim shortens a window that
/// would run under the bar; without it the bar steps aside. In full screen it is not there at all: the panel does
/// not join those spaces, so macOS slides it away with the desktop and Brim has nothing to do.
@Observable final class Room {
    static let shared = Room()
    /// The bar is past the screen's edge.
    private(set) var tucked = false
    @ObservationIgnored private var wanted = false
    @ObservationIgnored private var peeking = false
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var looking: Task<Void, Never>?
    @ObservationIgnored private var fitted: (window: CGWindowID, tries: Int) = (0, 0)

    nonisolated struct Window: Sendable { let id: CGWindowID, pid: pid_t, bounds: CGRect }
    /// Ordinary windows on screen, front to back, in Quartz coordinates.
    nonisolated static func windows() -> [Window] {
        (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, (w[kCGWindowAlpha as String] as? Double ?? 0) > 0.05,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, let id = w[kCGWindowNumber as String] as? CGWindowID,
                  let b = (w[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), b.width > 80, b.height > 60 else { return nil }
            return Window(id: id, pid: pid, bounds: b)
        }
    }
    @concurrent private static func read() async -> [Window] { windows() }

    func start() {
        guard !Demo.isOn else { return }
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Room.shared.look() }
            }
        }
        // For windows that move by themselves or by a shortcut.
        let t = Timer(timeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { Room.shared.look() } }
        t.tolerance = 0.6
        RunLoop.main.add(t, forMode: .common)
        look()
    }

    /// Asks for the windows away from the main thread; only the answer comes back to it.
    func look() {
        looking?.cancel()
        looking = Task {
            let all = await Self.read()
            guard !Task.isCancelled, NSEvent.pressedMouseButtons == 0, let screen = Panel.screen, let main = NSScreen.screens.first, Panel.shared.isOnActiveSpace else { return }
            guard let front = NSWorkspace.shared.frontmostApplication?.processIdentifier, let w = all.first(where: { $0.pid == front }) else { return settle(false) }
            // Only where there are islands: a small window in a corner bothers nobody.
            let bar = Island.shared.homes.values.reduce(CGRect.null) { $0.union($1) }.offsetBy(dx: screen.frame.minX, dy: 0)
            guard !bar.isNull, w.bounds.maxX > bar.minX, w.bounds.minX < bar.maxX else { return settle(false) }
            let reach = Island.shared.margin + Island.shared.barHeight + 6, canvasTop = main.frame.maxY - Panel.shared.frame.maxY
            if Prefs.shared.atTop {
                // Nothing goes above the menu bar, so a window there can only make room by moving down, which is its owner's business.
                return settle(w.bounds.minY < canvasTop + reach - 2)
            }
            let top = main.frame.maxY - screen.frame.minY - reach
            guard w.bounds.maxY > top + 2, w.bounds.minY < top + reach else { return settle(false) }
            // A window that will not get shorter is left alone after two tries.
            if AXIsProcessTrusted(), !(fitted.window == w.id && fitted.tries >= 2) {
                fitted = (w.id, fitted.window == w.id ? fitted.tries + 1 : 1)
                if await Self.shorten(w, to: top) { fitted.tries = 0; return settle(false) }
            }
            settle(true)
        }
    }

    private func settle(_ tuck: Bool) { wanted = tuck; update() }
    private func update() {
        let t = wanted && !peeking && Island.shared.surface == .rest && Island.shared.carried == nil && !Panel.shared.hasKeys
        if t != tucked { tucked = t; Bar.shared.apply(t ? Motion.closing : Motion.opening) }
    }
    func surfaceChanged() { update() }

    /// The pointer at the very edge calls the bar back, at once.
    func pointer(atEdge: Bool, near: Bool) {
        guard wanted else { peeking = false; return }
        if atEdge || (peeking && near) {
            leaving?.cancel(); leaving = nil
            if !peeking { peeking = true; update() }
        } else if peeking, leaving == nil {
            leaving = Task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                leaving = nil; peeking = false; update()
            }
        }
    }

    /// Off the main thread: an app that has hung answers late, and the bar must not wait with it.
    @concurrent private static func shorten(_ w: Window, to top: CGFloat) async -> Bool {
        let height = top - w.bounds.minY
        guard height > 240, let f = dlsym(dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY), "_AXUIElementGetWindow") else { return false }
        let windowNumber = unsafeBitCast(f, to: (@convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError).self)
        let app = AXUIElementCreateApplication(w.pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var list: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &list) == .success, let all = list as? [AXUIElement] else { return false }
        for x in all {
            var id = CGWindowID(0), full: CFTypeRef?
            guard windowNumber(x, &id) == .success, id == w.id else { continue }
            if AXUIElementCopyAttributeValue(x, "AXFullScreen" as CFString, &full) == .success, full as? Bool == true { return false }
            var size = CGSize(width: w.bounds.width, height: height)
            guard let v = AXValueCreate(.cgSize, &size), AXUIElementSetAttributeValue(x, kAXSizeAttribute as CFString, v) == .success else { return false }
            var got: CFTypeRef?, now = CGSize.zero
            guard AXUIElementCopyAttributeValue(x, kAXSizeAttribute as CFString, &got) == .success, let got, AXValueGetValue(got as! AXValue, .cgSize, &now) else { return false }
            return now.height <= height + 2
        }
        return false
    }
}
