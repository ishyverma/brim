import AppKit
import BrimCore
import Observation
import ScreenCaptureKit
import SwiftUI

struct Win: Identifiable, Equatable {
    /// 0 stands for an app whose windows are all somewhere else.
    let window: CGWindowID, pid: pid_t
    let title: String, app: String, path: String
    var id: String { "\(pid)-\(window)" }
}

/// Hold Option, press Tab, let go.
@Observable final class Switcher {
    static let shared = Switcher()
    private(set) var filter = ""
    private(set) var canSee = CGPreflightScreenCaptureAccess()
    /// Whether one exact window can be raised, or only its app.
    private(set) var canReach = AXIsProcessTrusted()
    /// How many cards this round began with. The board keeps that size while typing narrows them.
    private(set) var started = 0

    @ObservationIgnored private(set) var shown: [Win] = []
    @ObservationIgnored private(set) var selected = 0
    @ObservationIgnored private(set) var pictures: [CGWindowID: (image: CGImage, at: Date)] = [:]
    @ObservationIgnored private var all: [Win] = []
    @ObservationIgnored private var active = false
    @ObservationIgnored private var held: Timer?
    @ObservationIgnored private var reveal: Task<Void, Never>?
    @ObservationIgnored private var recent: [pid_t] = []
    @ObservationIgnored lazy var board = SwitcherBoard()

    private typealias B = SwitcherBoard
    var columns: Int { max(2, min(B.perRow, started)) }
    private var rows: Int { max(1, min(3, (started + B.perRow - 1) / B.perRow)) }
    var size: CGSize {
        CGSize(width: CGFloat(columns) * (B.card.width + B.gap) - B.gap + 2 * B.pad, height: CGFloat(rows) * (B.card.height + B.gap) - B.gap + B.pad + B.foot + 4)
    }

    func start() {
        recent = NSWorkspace.shared.frontmostApplication.map { [$0.processIdentifier] } ?? []
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
            guard let pid = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier else { return }
            MainActor.assumeIsolated { Switcher.shared.recent.removeAll { $0 == pid }; Switcher.shared.recent.insert(pid, at: 0) }
        }
    }

    // MARK: The keys

    func step(_ by: Int) {
        if active { return move(by) }
        all = list()
        guard !all.isEmpty else { return }
        active = true
        filter = ""; shown = all; started = all.count
        selected = by > 0 ? min(1, all.count - 1) : all.count - 1
        // A quick tap swaps two windows without drawing anything at all.
        reveal = Task {
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled, active else { return }
            present()
            checkPermissions()
            await takePictures()
        }
        let t = Timer(timeInterval: 1 / 120, repeats: true) { _ in
            MainActor.assumeIsolated { if !CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate) { Switcher.shared.commit() } }
        }
        RunLoop.main.add(t, forMode: .common)
        held = t
    }
    private func present() {
        board.settleMouse()
        Island.shared.show(.switcher)
        board.update(fresh: true)
    }

    func move(_ by: Int) { if !shown.isEmpty { select((selected + by + shown.count) % shown.count) } }
    func select(_ i: Int) {
        guard i != selected, shown.indices.contains(i) else { return }
        selected = i
        board.choose(animated: true)
    }

    /// Option is still down, so letters are read without it.
    func typed(_ e: NSEvent) -> Bool {
        switch e.keyCode {
        case 53: if filter.isEmpty { cancel() } else { filter = ""; narrow() }
        case 36, 76: commit()
        case 48: move(e.modifierFlags.contains(.shift) ? -1 : 1)
        case 123: move(-1)
        case 124: move(1)
        case 125: move(columns)
        case 126: move(-columns)
        case 51: if filter.isEmpty { close() } else { filter.removeLast(); narrow() }
        default:
            guard let c = e.characters(byApplyingModifiers: [])?.first else { return true }
            if filter.isEmpty, let n = c.wholeNumberValue, (1...9).contains(n), n <= shown.count { selected = n - 1; commit(); return true }
            if c.isLetter || c.isNumber || c == " " { filter.append(c); narrow() }
        }
        return true
    }

    private func narrow() {
        let q = Matcher.normalise(filter)
        shown = q.isEmpty ? all : all.compactMap { w -> (Win, Int32)? in
            let s = max(Matcher.score(w.app, query: q) ?? .min, Matcher.score(w.title, query: q) ?? .min)
            return s == .min ? nil : (w, s)
        }.sorted { $0.1 > $1.1 }.map(\.0)
        selected = 0
        board.update(fresh: false)
    }

    func commit() {
        guard active else { return }
        let choice = shown.indices.contains(selected) ? shown[selected] : nil
        finish()
        if let choice { Self.bringForward(choice) }
    }
    func cancel() { if active { finish() } else { Island.shared.show(.rest) } }
    func pick(_ i: Int) { guard shown.indices.contains(i) else { return }; let w = shown[i]; finish(); Self.bringForward(w) }

    /// Presses the window's own close button, so an app can still ask about unsaved work.
    private func close() {
        guard shown.indices.contains(selected), shown[selected].window != 0, canReach else { return }
        let w = shown[selected]
        if let x = Self.element(w) {
            var button: CFTypeRef?
            if AXUIElementCopyAttributeValue(x, kAXCloseButtonAttribute as CFString, &button) == .success, let button { AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString) }
        }
        all.removeAll { $0 == w }; shown.removeAll { $0 == w }
        if all.isEmpty { return finish() }
        selected = min(selected, max(0, shown.count - 1))
        board.update(fresh: false)
    }

    private func finish() {
        active = false
        held?.invalidate(); held = nil
        reveal?.cancel(); reveal = nil
        if Island.shared.surface == .switcher { Island.shared.show(.rest) }
        if pictures.count > 40 { let live = Set(all.map(\.window)); pictures = pictures.filter { live.contains($0.key) } }
    }

    // MARK: Windows

    private func list() -> [Win] {
        let own = ProcessInfo.processInfo.processIdentifier
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != own }
        let apps = Dictionary(running.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [Win] = [], seen = Set<pid_t>()
        // Front to back is also most recent first.
        for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] {
            guard w[kCGWindowLayer as String] as? Int == 0, (w[kCGWindowAlpha as String] as? Double ?? 0) > 0.05,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, let app = apps[pid], let id = w[kCGWindowNumber as String] as? CGWindowID,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat], b["Width"] ?? 0 > 120, b["Height"] ?? 0 > 90 else { continue }
            let name = app.localizedName ?? "App", title = w[kCGWindowName as String] as? String ?? ""
            out.append(Win(window: id, pid: pid, title: title.isEmpty ? name : title, app: title.isEmpty ? "Open" : name, path: app.bundleURL?.path ?? ""))
            seen.insert(pid)
        }
        // Apps that are hidden, minimised, or on another Space get one card each.
        let rest = running.filter { !seen.contains($0.processIdentifier) && $0.bundleIdentifier != "com.apple.finder" }
            .sorted { (recent.firstIndex(of: $0.processIdentifier) ?? .max) < (recent.firstIndex(of: $1.processIdentifier) ?? .max) }
        out += rest.map { Win(window: 0, pid: $0.processIdentifier, title: $0.localizedName ?? "App", app: $0.isHidden ? "Hidden" : "On another desktop, or minimised", path: $0.bundleURL?.path ?? "") }
        return Array(out.prefix(B.perRow * 3))
    }

    /// The pictures from last time are up at once; new ones are taken side by side and slip in as they arrive.
    private func takePictures() async {
        guard canSee, let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) else { return }
        let wanted = Set(all.map(\.window))
        await withTaskGroup(of: (CGWindowID, CGImage?).self) { g in
            for w in content.windows where wanted.contains(w.windowID) { let s = Shot(w, width: 420); g.addTask { await s.take() } }
            for await (id, image) in g { if let image { pictures[id] = (image, .now); if active { board.picture(id) } } }
        }
    }

    /// Asking macOS takes a while the first time, and nobody should have to wait for the answer.
    func checkPermissions() {
        guard !Demo.isOn else { return }
        Task {
            let (see, reach) = await Self.permissions()
            if see != canSee { canSee = see }
            if reach != canReach { canReach = reach }
        }
    }
    @concurrent private static func permissions() async -> (Bool, Bool) { (CGPreflightScreenCaptureAccess(), AXIsProcessTrusted()) }
    func askToSee() { finish(); CGRequestScreenCaptureAccess() }
    func askToReach() {
        finish()
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
    func finishSetup() { if canSee { askToReach() } else { askToSee() } }

    // MARK: Bringing one forward

    private static let windowNumber = dlsym(dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY), "_AXUIElementGetWindow")
        .map { unsafeBitCast($0, to: (@convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError).self) }

    /// Any app may bring another app forward, but macOS then shows the window that app used last. Choosing
    /// which one takes the Accessibility permission.
    ///
    /// It always names the running process, never the app's identifier: two copies of one app can share
    /// that, and macOS might start the other one.
    static func bringForward(_ w: Win) {
        guard let app = NSRunningApplication(processIdentifier: w.pid) else { return }
        if app.isHidden { app.unhide() }
        if w.window != 0, AXIsProcessTrusted(), let x = element(w) {
            AXUIElementSetAttributeValue(x, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(x, kAXRaiseAction as CFString)
        }
        app.activate()
        // Nothing of it on screen: opening it again is what brings back a minimised window.
        if w.window == 0, !app.isHidden, let u = app.bundleURL { NSWorkspace.shared.openApplication(at: u, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil) }
    }

    private static func element(_ w: Win) -> AXUIElement? {
        guard let windowNumber else { return nil }
        let app = AXUIElementCreateApplication(w.pid)
        AXUIElementSetMessagingTimeout(app, 0.25) // An app that has hung must not hang Brim.
        var list: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &list) == .success, let windows = list as? [AXUIElement] else { return nil }
        return windows.first { var id = CGWindowID(0); return windowNumber($0, &id) == .success && id == w.window }
    }

    func demo(present now: Bool = true) {
        let bare = Demo.arguments.contains("--bare")
        canSee = !bare; canReach = !bare; pictures = [:]
        let list = [("The Starry Night", "Preview"), ("Clair de lune, first movement", "Music"), ("Trip to Lyon", "Notes"), ("Inbox", "Mail"), ("Week 52", "Calendar"), ("Paris to Lyon by train", "Maps"), ("Ideas for the spring collection", "Freeform")]
        all = list.enumerated().map { Win(window: UInt32($0.offset + 1), pid: 1, title: $0.element.0, app: $0.element.1, path: "/System/Applications/\($0.element.1).app") }
        shown = all; started = all.count; filter = ""; selected = 1
        if !bare, let u = Demo.wallpaper, let i = NSImage(contentsOf: u)?.cgImage(forProposedRect: nil, context: nil, hints: nil) { pictures[1] = (i, .now); if let p = i.cropping(to: CGRect(x: 0, y: i.height / 3, width: i.width / 2, height: i.height / 3)) { pictures[3] = (p, .now); pictures[6] = (p, .now) } }
        if now { present() }
    }
    /// The same, with other windows and their pictures.
    func demo(_ windows: [(title: String, app: String, picture: CGImage?)]) {
        demo(present: false)
        pictures = [:]
        all = windows.enumerated().map { Win(window: UInt32($0.offset + 1), pid: 1, title: $0.element.title, app: $0.element.app, path: "/System/Applications/\($0.element.app).app") }
        for (n, w) in windows.enumerated() { if let p = w.picture { pictures[UInt32(n + 1)] = (p, .now) } }
        shown = all; started = all.count; selected = 1
        present()
    }
    /// The windows that are really there, and how long finding them takes.
    func demoReal() {
        let t = ContinuousClock.now
        all = list()
        let took = t.duration(to: .now)
        shown = all; started = all.count; filter = ""; selected = min(1, all.count - 1)
        present()
        print("found \(all.count) windows in \(took)"); fflush(stdout)
    }
    func demoType(_ s: String) { filter = s; narrow() }
}
