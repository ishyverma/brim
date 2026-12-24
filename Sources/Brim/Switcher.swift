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

/// Every window as a card. Hold Option, press Tab, let go.
@Observable final class Switcher {
    static let shared = Switcher()
    private(set) var shown: [Win] = []
    private(set) var filter = ""
    var selected = 0
    private(set) var pictures: [CGWindowID: NSImage] = [:]
    private(set) var canSee = CGPreflightScreenCaptureAccess()
    /// Whether one exact window can be raised, or only its app.
    private(set) var canReach = AXIsProcessTrusted()

    @ObservationIgnored private var all: [Win] = []
    @ObservationIgnored private var active = false
    @ObservationIgnored private var held: Timer?
    @ObservationIgnored private var reveal: Task<Void, Never>?
    @ObservationIgnored private var recent: [pid_t] = []

    static let card = CGSize(width: 188, height: 150)
    static let perRow = 5
    var columns: Int { max(3, min(Self.perRow, shown.count)) }
    private var rows: Int { max(1, min(3, (shown.count + Self.perRow - 1) / Self.perRow)) }
    var size: CGSize { CGSize(width: CGFloat(columns) * (Self.card.width + 8) + 28, height: CGFloat(rows) * (Self.card.height + 8) + 62) }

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
        filter = ""; shown = all
        selected = by > 0 ? min(1, all.count - 1) : all.count - 1
        checkPermissions()
        // A quick tap swaps two windows without drawing anything at all.
        reveal = Task {
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, active else { return }
            Island.shared.show(.switcher)
            await takePictures()
        }
        let t = Timer(timeInterval: 1 / 120, repeats: true) { _ in
            MainActor.assumeIsolated { if !CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate) { Switcher.shared.commit() } }
        }
        RunLoop.main.add(t, forMode: .common)
        held = t
    }

    func move(_ by: Int) {
        guard !shown.isEmpty else { return }
        withAnimation(Motion.select) { selected = (selected + by + shown.count) % shown.count }
    }

    /// Option is still down, so letters are read without it.
    func typed(_ e: NSEvent) -> Bool {
        switch e.keyCode {
        case 53: cancel()
        case 36, 76: commit()
        case 48: move(e.modifierFlags.contains(.shift) ? -1 : 1)
        case 123: move(-1)
        case 124: move(1)
        case 125: move(columns)
        case 126: move(-columns)
        case 51: if !filter.isEmpty { filter.removeLast(); narrow() }
        default:
            guard let c = e.characters(byApplyingModifiers: [])?.first else { return true }
            if filter.isEmpty, let n = c.wholeNumberValue, (1...9).contains(n), n <= shown.count { selected = n - 1; commit(); return true }
            if c.isLetter || c.isNumber || c == " " { filter.append(c); narrow() }
        }
        return true
    }

    private func narrow() {
        let q = Matcher.normalise(filter)
        let next = q.isEmpty ? all : all.compactMap { w -> (Win, Int32)? in
            let s = max(Matcher.score(w.app, query: q) ?? .min, Matcher.score(w.title, query: q) ?? .min)
            return s == .min ? nil : (w, s)
        }.sorted { $0.1 > $1.1 }.map(\.0)
        withAnimation(Motion.summon) { shown = next; selected = 0 }
        Island.shared.lookAgain(Motion.summon)
    }

    func commit() {
        guard active else { return }
        let choice = shown.indices.contains(selected) ? shown[selected] : nil
        finish()
        if let choice { Self.bringForward(choice) }
    }
    func cancel() { if active { finish() } }
    func pick(_ w: Win) { finish(); Self.bringForward(w) }

    private func finish() {
        active = false
        held?.invalidate(); held = nil
        reveal?.cancel(); reveal = nil
        if Island.shared.surface == .switcher { Island.shared.show(.rest) }
        if pictures.count > 30 { let live = Set(all.map(\.window)); pictures = pictures.filter { live.contains($0.key) } }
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
            out.append(Win(window: id, pid: pid, title: title.isEmpty ? name : title, app: name, path: app.bundleURL?.path ?? ""))
            seen.insert(pid)
        }
        // Apps that are hidden, minimised, or on another Space get one card each.
        let rest = running.filter { !seen.contains($0.processIdentifier) && $0.bundleIdentifier != "com.apple.finder" }
            .sorted { (recent.firstIndex(of: $0.processIdentifier) ?? .max) < (recent.firstIndex(of: $1.processIdentifier) ?? .max) }
        out += rest.map { Win(window: 0, pid: $0.processIdentifier, title: $0.localizedName ?? "App", app: $0.isHidden ? "Hidden" : "Elsewhere", path: $0.bundleURL?.path ?? "") }
        return Array(out.prefix(Self.perRow * 3))
    }

    private func takePictures() async {
        guard canSee, let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) else { return }
        let byID = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { a, _ in a })
        for w in shown where w.window != 0 {
            guard active, let s = byID[w.window] else { continue }
            let c = SCStreamConfiguration(), scale = min(1, 376 / max(s.frame.width, 1))
            c.width = max(1, Int(s.frame.width * scale)); c.height = max(1, Int(s.frame.height * scale)); c.showsCursor = false; c.ignoreShadowsSingleWindow = true
            guard let shot = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: s), configuration: c) else { continue }
            let isNew = pictures[w.window] == nil
            withAnimation(isNew ? .easeOut(duration: 0.12) : nil) { pictures[w.window] = NSImage(cgImage: shot, size: CGSize(width: shot.width / 2, height: shot.height / 2)) }
        }
    }

    func checkPermissions() { canSee = CGPreflightScreenCaptureAccess(); canReach = AXIsProcessTrusted() }
    func askToSee() { finish(); CGRequestScreenCaptureAccess() }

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
        if w.window != 0, AXIsProcessTrusted() { raise(w) }
        app.activate()
    }

    private static func raise(_ w: Win) {
        guard let windowNumber else { return }
        let app = AXUIElementCreateApplication(w.pid)
        AXUIElementSetMessagingTimeout(app, 0.25) // An app that has hung must not hang Brim.
        var list: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &list) == .success, let windows = list as? [AXUIElement] else { return }
        for x in windows {
            var id = CGWindowID(0)
            guard windowNumber(x, &id) == .success, id == w.window else { continue }
            AXUIElementSetAttributeValue(x, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(x, kAXRaiseAction as CFString)
            return
        }
    }

    func askToReach() {
        finish()
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func demo() {
        canSee = true; canReach = true
        let list = [("The Starry Night", "Preview"), ("Clair de lune", "Music"), ("Trip to Lyon", "Notes"), ("Inbox", "Mail"), ("Week 52", "Calendar"), ("Paris to Lyon", "Maps")]
        shown = list.enumerated().map { Win(window: UInt32($0.offset + 1), pid: 1, title: $0.element.0, app: $0.element.1, path: "/System/Applications/\($0.element.1).app") }
        if let u = Demo.wallpaper, let i = NSImage(contentsOf: u) { pictures[1] = i }
        selected = 1
    }
}
