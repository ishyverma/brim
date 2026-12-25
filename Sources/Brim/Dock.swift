import AppKit
import BrimCore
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

/// Puts the Dock out of sight while Brim runs and gives it back as it was.
///
/// With the bar at the bottom the Dock stays, under the bar and as tall as the room the bar needs, so macOS itself keeps
/// every window above it. Otherwise it hides itself, with a wait so long that it never comes back by accident. What the
/// settings were is written down first, and a small keeper process puts them back if Brim should crash.
nonisolated enum SystemDock {
    private static var domain: CFString { "com.apple.dock" as CFString }
    private static var note: URL { URL.applicationSupportDirectory.appending(path: "Brim/dock-before.plist") }
    private static var owner: URL { URL.applicationSupportDirectory.appending(path: "Brim/dock-owner") }
    static var isAway: Bool { FileManager.default.fileExists(atPath: note.path) }
    /// It is there, below the bar.
    nonisolated(unsafe) private(set) static var isUnder = false
    /// How much taller than its icons the Dock is, with the gap below it.
    static let around: CGFloat = 20
    /// Which settings the note speaks of. One that was not set is not in the note, and has to be told from one nobody looked at.
    private static let list = "brim-keys", first = ["autohide", "autohide-delay"]

    /// `room` is what the bar needs at the bottom, or nil when it is somewhere else.
    static func hide(room: CGFloat?) {
        try? "\(getpid())".write(to: owner, atomically: true, encoding: .utf8)
        keep()
        var want: [String: NSObject] = ["autohide": (room == nil) as NSNumber, "autohide-delay": 1000.0 as NSNumber]
        if let room {
            // Nothing of it may rise over the bar: no hopping, no growing icons.
            want["tilesize"] = Double(max(16, room - around)) as NSNumber
            want["launchanim"] = false as NSNumber; want["no-bouncing"] = true as NSNumber; want["magnification"] = false as NSNumber
            want["orientation"] = "bottom" as NSString
            // And only what is open is on it, so that it is always narrower than the apps on the bar, and lies right behind them.
            want["static-only"] = true as NSNumber; want["show-recents"] = false as NSNumber; want["minimize-to-application"] = true as NSNumber
        }
        // Still away from last time: the note holds what came before that, and only learns what it did not know.
        var before = read() ?? [list: [String]()]
        var listed = before[list] as? [String] ?? first
        for k in want.keys where !listed.contains(k) { listed.append(k); if let v = CFPreferencesCopyAppValue(k as CFString, domain) { before[k] = v } }
        before[list] = listed
        guard let data = try? PropertyListSerialization.data(fromPropertyList: before, format: .xml, options: 0), (try? data.write(to: note, options: .atomic)) != nil else { return }
        isUnder = room != nil
        var changed = false
        for (k, v) in want where !v.isEqual(CFPreferencesCopyAppValue(k as CFString, domain)) { CFPreferencesSetAppValue(k as CFString, v, domain); changed = true }
        if changed { restart() }
    }
    private static func read() -> [String: Any]? { (try? Data(contentsOf: note)).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] } }

    static func restore() {
        isUnder = false
        guard let before = read() else { return }
        for k in before[list] as? [String] ?? first { CFPreferencesSetAppValue(k as CFString, before[k] as CFPropertyList?, domain) }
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

/// Two things the window server is told directly. Both are private, and looked up by name: without them windows can
/// run under the bar, and the menu bar stays where it is.
nonisolated enum WindowServer {
    nonisolated(unsafe) private static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static func function<T>(_ name: String, as type: T.Type) -> T? { handle.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: type) } }
    private static let me = function("SLSMainConnectionID", as: (@convention(c) () -> Int32).self)?() ?? 0
    private static let set = function("SLSSetDockRectWithReason", as: (@convention(c) (Int32, CGRect, Int32) -> Int32).self)
    private static let get = function("SLSGetDockRectWithReason", as: (@convention(c) (Int32, UnsafeMutablePointer<CGRect>, UnsafeMutablePointer<Int32>) -> Int32).self)
    private static let alpha = function("SLSSetMenuBarInsetAndAlpha", as: (@convention(c) (Int32, Double, Double, Float) -> Int32).self)
    static let canHideMenuBar = alpha != nil
    private typealias Heard = @convention(c) (UInt32, UnsafeMutableRawPointer?, Int, UnsafeMutableRawPointer?, Int32) -> Void
    private static let listen = function("SLSRegisterConnectionNotifyProc", as: (@convention(c) (Int32, Heard, UInt32, UnsafeMutableRawPointer?) -> Int32).self)

    /// Where the Dock is, from the top left. Without height it is hidden.
    static var dock: CGRect? { var now = CGRect.zero, reason: Int32 = 0; return get.flatMap { $0(me, &now, &reason) == 0 ? now : nil } }
    /// For when the Dock is hidden and the bar is not in its place: apps that start from now on leave this free.
    static func keep(_ r: CGRect) {
        guard let set, let get else { return }
        var now = CGRect.zero, reason: Int32 = 0
        if get(me, &now, &reason) == 0, now == r { return }
        _ = set(me, r, r.height > 0 ? 1 : 5)
    }
    private static let make = function("SLSSpaceCreate", as: (@convention(c) (Int32, Int32, CFDictionary?) -> UInt64).self)
    private static let raise = function("SLSSpaceSetAbsoluteLevel", as: (@convention(c) (Int32, UInt64, Int32) -> Int32).self)
    private static let show = function("SLSShowSpaces", as: (@convention(c) (Int32, CFArray) -> Int32).self)
    private static let add = function("SLSAddWindowsToSpaces", as: (@convention(c) (Int32, CFArray, CFArray) -> Int32).self)
    private static let active = function("SLSGetActiveSpace", as: (@convention(c) (Int32) -> UInt64).self)
    private static let kind = function("SLSSpaceGetType", as: (@convention(c) (Int32, UInt64) -> Int32).self)
    /// A space of Brim's own, always shown, at the same height as the desktops.
    private static let place: UInt64? = {
        guard let make, let raise, let show, add != nil else { return nil }
        let s = make(me, 1, nil)
        guard s != 0 else { return nil }
        _ = raise(me, s, 0); _ = show(me, [s] as CFArray)
        return s
    }()
    /// Fixes a window to the screen as the Dock is: desktops slide past below it. Without this it would slide along with
    /// them and leave the Dock bare. macOS forgets it when the window is ordered in again.
    @MainActor static func pin(_ w: NSWindow) { if let place, let add, w.windowNumber > 0 { _ = add(me, [w.windowNumber] as CFArray, [place] as CFArray) } }
    /// A full-screen app is a space of its own, and Brim's has to be above it for the bar to come up there.
    static func lift(_ on: Bool) { if let place { _ = raise?(me, place, on ? 1 : 0) } }
    /// Another app has the whole screen.
    static var isFullScreen: Bool { guard let active, let kind else { return false }; return kind(me, active(me)) == 4 }

    /// Every window that comes to a desktop or leaves one, by its number: true when it comes.
    @MainActor static func hear(_ tell: @escaping @MainActor (Bool, CGWindowID) -> Void) {
        guard let listen else { return }
        told = tell
        for event in [came, went] {
            _ = listen(me, { event, data, size, _, _ in
                guard let data, size >= 12 else { return }
                let id = data.loadUnaligned(fromByteOffset: 8, as: UInt32.self)
                MainActor.assumeIsolated { WindowServer.told?(event == WindowServer.came, id) }
            }, event, nil)
        }
    }
    @MainActor private static var told: (@MainActor (Bool, CGWindowID) -> Void)?
    private static let came: UInt32 = 1325, went: UInt32 = 1326

    /// Lasts only as long as Brim does: when it ends, however it ends, the menu bar is back.
    static func showMenuBar(_ on: Bool) { _ = alpha?(me, 0, 1, on ? 1 : 0) }
    /// Too faint to see, but there: a click goes through what is wholly invisible.
    static func hintMenuBar() { _ = alpha?(me, 0, 1, 0.08) }
}

/// The Dock lies under the bar, so windows stop above it by themselves. In full screen the bar is not there at all, until
/// the pointer goes to the edge and calls it, as the Dock would come.
@Observable final class Room {
    static let shared = Room()
    /// The bar is past the screen's edge.
    private(set) var tucked = false
    @ObservationIgnored private var wanted = false
    @ObservationIgnored private var peeking = false
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var coming: Task<Void, Never>?
    @ObservationIgnored private var looking: Task<Void, Never>?
    /// Another app has the whole screen.
    @ObservationIgnored private(set) var isFull = false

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
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Room.shared.hear(); Room.shared.look() }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Room.shared.spaceChanged() }
        }
        // For windows that move by themselves or by a shortcut.
        for name in [NSWorkspace.willLaunchApplicationNotification, NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Room.shared.chase() } }
        }
        let t = Timer(timeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { Room.shared.keep(); Room.shared.hear(); Room.shared.look() } }
        t.tolerance = 0.6
        RunLoop.main.add(t, forMode: .common)
        spaceChanged()
    }

    // MARK: Space

    /// The apps' island is exactly as tall as the Dock is drawn, and in the same place: 4.5 points up, and 15 taller than its icons.
    var reach: CGFloat { 4.5 + Island.shared.barHeight + Island.taller + 0.5 }
    /// Only where the Dock cannot lie under the bar: then the room is asked for here, and apps hear of it as they start.
    func keep() {
        guard !Demo.isOn, !SystemDock.isUnder, let screen = Panel.screen, let main = NSScreen.screens.first else { return }
        let f = screen.frame, on = Prefs.shared.replacesDock && !Prefs.shared.atTop && SystemDock.isAway
        guard on || holds else { return }
        holds = on
        WindowServer.keep(CGRect(x: f.minX, y: main.frame.maxY - f.minY - (on ? reach : 0), width: f.width, height: on ? reach : 0))
    }
    @ObservationIgnored private var holds = false

    /// Asks for the windows away from the main thread; only the answer comes back to it.
    func look() {
        looking?.cancel()
        looking = Task {
            let all = await Self.read()
            guard !Task.isCancelled, let screen = Panel.screen, let main = NSScreen.screens.first, !isFull else { return }
            let frame = CGRect(x: screen.frame.minX, y: main.frame.maxY - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height)
            let mine = getpid(), others = all.filter { $0.pid != mine }
            // One desktop is still sliding over another. What is seen now is true of neither.
            if others.contains(where: { $0.bounds.width >= frame.width - 1 && abs($0.bounds.minX - frame.minX) > 1 }) {
                try? await Task.sleep(for: .milliseconds(120))
                if !Task.isCancelled { look() }
                return
            }
            Lining.shared.place(among: others)
            guard NSEvent.pressedMouseButtons == 0 else { return }
            // Something that fills the screen without being in full screen, a game or a film, is left to it once it has sent the Dock away.
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier, first = others.first { $0.pid == front }
            let fills = first.map { Fit.fills(top: $0.bounds.minY, bottom: $0.bounds.maxY, screen: (frame.minY, frame.maxY)) && $0.bounds.width >= frame.width - 1 } ?? false
            settle(!Prefs.shared.atTop && fills && (!SystemDock.isUnder || (WindowServer.dock?.height ?? 0) < 8))
        }
    }
    func mouseUp() { look() }

    /// The window in front tells when it moves or changes size, so that what the bar lies on is right at once. Brim only
    /// listens: where a window goes is between its app and macOS.
    @ObservationIgnored private var hearing: (observer: AXObserver, pid: pid_t)?
    @ObservationIgnored private var soon: Task<Void, Never>?
    private func hear() {
        guard !Demo.isOn, SystemDock.isUnder, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid(), hearing?.pid != pid, AXIsProcessTrusted() else { return }
        if let o = hearing?.observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .commonModes); hearing = nil }
        var made: AXObserver?
        guard AXObserverCreate(pid, { _, _, _, _ in MainActor.assumeIsolated { Room.shared.stirred() } }, &made) == .success, let made else { return }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        for n in [kAXWindowResizedNotification, kAXWindowMovedNotification, kAXWindowCreatedNotification, kAXWindowMiniaturizedNotification, kAXFocusedWindowChangedNotification] { AXObserverAddNotification(made, app, n as CFString, nil) }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .commonModes)
        hearing = (made, pid)
    }
    /// At most some twenty times a second, however often it is told.
    private func stirred() {
        guard soon == nil else { return }
        soon = Task { look(); try? await Task.sleep(for: .milliseconds(45)); soon = nil; look() }
    }

    /// The Dock grows and shrinks with the apps that are open. The bar moves with it, so that nothing of it looks out.
    private func chase() {
        chasing?.cancel()
        chasing = Task {
            for _ in 0..<60 where !Task.isCancelled && !isFull {
                if SystemDock.isUnder, let d = WindowServer.dock, d.height >= 8, d != Lining.shared.under { Lining.shared.place(among: nil) }
                try? await Task.sleep(for: .milliseconds(25))
            }
        }
    }
    @ObservationIgnored private var chasing: Task<Void, Never>?

    private func settle(_ tuck: Bool) {
        wanted = tuck; update()
        guard tuck else { glancing?.cancel(); glancing = nil; return }
        guard glancing == nil else { return }
        // Not every app that fills the screen passes on where the pointer goes, so while the bar is away Brim looks for itself.
        glancing = Task { while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(80)); if !Task.isCancelled { Panel.shared.glance() } } }
    }
    @ObservationIgnored private var glancing: Task<Void, Never>?
    private func update() {
        // In full screen search and the switcher come alone, and the bar does not come with them.
        let quiet = switch Island.shared.surface { case .rest: true; case .search, .switcher, .notice: isFull; default: false }
        let t = wanted && !peeking && quiet && Island.shared.carried == nil && !Panel.shared.hasKeys
        if t != tucked { tucked = t; Bar.shared.apply(t ? Motion.closing : Motion.opening) }
    }
    func surfaceChanged() { update() }

    // MARK: Full screen

    private func spaceChanged() {
        coming?.cancel(); coming = nil
        leaving?.cancel(); leaving = nil
        let full = WindowServer.isFullScreen
        if full != isFull { peeking = false; WindowServer.lift(full) }
        isFull = full
        Crown.shared.spaceChanged(full: full)
        if full { settle(true); Lining.shared.place(among: nil); return }
        settle(false)
        keep()
        // The windows of this desktop, and once more when the last of them has come to rest.
        Task { for wait in [0, 120, 400] { try? await Task.sleep(for: .milliseconds(wait)); if !isFull { look() } } }
    }

    /// The pointer at the very edge calls the bar back.
    func pointer(atEdge: Bool, near: Bool) {
        guard wanted else { peeking = false; return }
        if atEdge || (peeking && near) {
            leaving?.cancel(); leaving = nil
            guard !peeking, coming == nil else { return }
            // Brushing past the edge is not asking for it.
            coming = Task {
                try? await Task.sleep(for: .milliseconds(90))
                guard !Task.isCancelled else { return }
                coming = nil
                guard wanted, Panel.shared.isAtEdge else { return }
                peeking = true; update()
            }
            return
        }
        coming?.cancel(); coming = nil
        guard peeking, leaving == nil else { return }
        leaving = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            leaving = nil
            // Something is open: stay until it is not.
            while Island.shared.surface != .rest || Bar.shared.peek.isUp { try? await Task.sleep(for: .milliseconds(200)); if Task.isCancelled { return } }
            peeking = false; update()
        }
    }
}
