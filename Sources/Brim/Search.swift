import AppKit
import BrimCore
import CoreServices
import Observation
import SwiftUI

struct Result: Identifiable {
    enum Icon { case file(String), symbol(String, Color), image(NSImage) }
    let id: String
    var title: String
    var subtitle: String
    var icon: Icon
    var hint = "Open"
    var score: Int32 = 0
    var path: String?
    /// Sums and actions are drawn larger, in the accent colour.
    var isAnswer = false
    /// Not worth learning from.
    var isPassing = false
    var run: () -> Void
}

@Observable final class Search {
    static let shared = Search()
    var query = "" { didSet { if query != oldValue { update() } } }
    private(set) var results: [Result] = []
    var selected = 0
    enum Mode { case all, clips }
    private(set) var mode = Mode.all
    /// How long the last search took, start to finish.
    private(set) var took = 0.0
    private(set) var fileCount = 0
    private(set) var indexing = false

    @ObservationIgnored private let index = FileIndex()
    @ObservationIgnored private var apps: [App] = []
    @ObservationIgnored private var running = Set<String>()
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var habits = Disk.load(Habits.self, "habits") ?? Habits()

    struct App { let name: String, path: String, id: String }
    static let rowHeight: CGFloat = 46
    static let tallest: CGFloat = 58 + 8 * rowHeight + 40
    var height: CGFloat { 58 + CGFloat(results.count) * Self.rowHeight + (results.isEmpty ? 4 : 40) }

    // MARK: Habits

    /// What gets opened, and what was typed to get there. Brim leans towards both.
    struct Habits: Codable {
        struct Use: Codable { var count: Double, last: Date }
        var uses: [String: Use] = [:]
        var chosen: [String: String] = [:]
        func bonus(_ id: String, _ query: String) -> Int32 {
            var b = 0.0
            if let u = uses[id] { b += min(220, 55 * log2(1 + u.count)) * exp(-Date.now.timeIntervalSince(u.last) / 86400 / 21) }
            if !query.isEmpty, chosen[query] == id { b += 320 }
            return Int32(b)
        }
        mutating func record(_ id: String, _ query: String) {
            uses[id] = Use(count: (uses[id]?.count ?? 0) + 1, last: .now)
            if !query.isEmpty { chosen[query] = id }
            if uses.count > 600 { uses = Dictionary(uniqueKeysWithValues: uses.sorted { $0.value.last > $1.value.last }.prefix(400).map { ($0.key, $0.value) }) }
            if chosen.count > 800 { chosen = chosen.filter { uses[$0.value] != nil } }
        }
    }

    // MARK: Getting ready

    static let personal = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music"].map { NSHomeDirectory() + "/" + $0 }

    func start() {
        Task { await loadApps() }
        followRunningApps()
        reindex()
    }

    /// Asking macOS what is running takes longer than searching every file, so Brim keeps its own list.
    private func followRunningApps() {
        readRunningApps()
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Search.shared.readRunningApps() }
            }
        }
    }
    private func readRunningApps() {
        running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.activationPolicy == .regular ? $0.bundleURL?.path : nil })
    }

    func reindex() {
        indexing = true
        let skip = Prefs.shared.personalFolders ? [] : Set(Self.personal), index = index
        Task {
            await Self.build(index, skipping: skip)
            fileCount = index.count; indexing = false
            watcher = FolderWatcher(path: NSHomeDirectory(), index: index, excluding: skip) { Search.shared.fileCount = index.count }
        }
    }
    @concurrent private static func build(_ index: FileIndex, skipping: Set<String>) async { index.rebuild(roots: [NSHomeDirectory()], excluding: skipping) }

    func loadApps() async {
        let found = await Self.findApps()
        apps = found
        await Icons.warm(found.map(\.path))
    }

    @concurrent private static func findApps() async -> [App] {
        let fm = FileManager.default
        var paths = ["/System/Library/CoreServices/Finder.app"]
        for folder in ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
            for name in (try? fm.contentsOfDirectory(atPath: folder)) ?? [] {
                let path = folder + "/" + name
                if name.hasSuffix(".app") { paths.append(path) } else if folder == "/Applications", name != "Utilities", !name.hasPrefix(".") {
                    // Suites keep their apps one folder down.
                    paths += ((try? fm.contentsOfDirectory(atPath: path)) ?? []).filter { $0.hasSuffix(".app") }.map { path + "/" + $0 }
                }
            }
        }
        return paths.map { App(name: fm.displayName(atPath: $0).replacing(/\.app$/, with: ""), path: $0, id: "app:" + $0) }
    }

    func prepareForDemo() async {
        followRunningApps()
        await loadApps()
        await Self.build(index, skipping: Set(Self.personal))
        fileCount = index.count
    }

    /// Draws a full list once while nobody looks, so that the first letter finds its rows ready.
    func warm(done: Bool = false) {
        guard Island.shared.surface != .search else { return }
        results = done ? [] : (0..<8).map { Result(id: "warm\($0)", title: "Terminal", subtitle: "Application", icon: .symbol("globe", .white)) {} }
    }

    func reset(_ m: Mode = .all) { SearchView.Hovering.last = NSEvent.mouseLocation; mode = m; query = ""; selected = 0; update(); if m == .all { Task { await loadApps() }; if Crown.shared.isOn { Menus.shared.readAhead() } } }

    // MARK: Searching

    private func update() {
        let clock = ContinuousClock.now
        let text = query.trimmingCharacters(in: .whitespaces), q = Matcher.normalise(text)
        var out: [Result] = []

        if mode == .clips { out = clips(text) } else if q.isEmpty {
            out = apps.map { ($0, habits.bonus($0.id, "")) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(5).map { app($0.0, 0) }
        } else {
            let key = String(decoding: q, as: UTF8.self)
            let answers = answers(text)
            var found = apps.compactMap { a in Matcher.score(a.name, query: q).map { app(a, $0 + 260 + habits.bonus(a.id, key)) } }
            found += Self.places.compactMap { p in Matcher.score(p.title, query: q).map { var p = p; p.score = $0 + 60 + habits.bonus(p.id, key); return p } }
            if text.count >= 2 {
                // What the app in front can do, from its own menus.
                found += Menus.shared.commands.compactMap { c in
                    Matcher.score(c.entry.title, query: q).map { n in
                        Result(id: "menu:\(c.menu)/\(c.entry.title)", title: c.entry.title.trimmingCharacters(in: ["…"]), subtitle: "\(Menus.shared.name), \(c.menu)" + (c.entry.keys.isEmpty ? "" : "  \(c.entry.keys)"), icon: .symbol("filemenu.and.selection", .white.opacity(0.8)), hint: "Do it", score: n + 30, isPassing: true) { Menus.shared.press(c.entry.ref) }
                    }
                }
                found += index.search(text, limit: 8).map { h in
                    Result(id: "file:" + h.path, title: h.name, subtitle: Self.short(h.path), icon: .file(h.path), score: h.score + habits.bonus("file:" + h.path, key), path: h.path) {
                        NSWorkspace.shared.open(URL(fileURLWithPath: h.path))
                    }
                }
            }
            out = answers + found.sorted { $0.score > $1.score }.prefix(7 - answers.count)
            out.append(Result(id: "web", title: "Search the web for “\(text)”", subtitle: "Google", icon: .symbol("globe", .white.opacity(0.7)), hint: "Search") {
                var c = URLComponents(string: "https://www.google.com/search")!
                c.queryItems = [.init(name: "q", value: text)]
                if let u = c.url { NSWorkspace.shared.open(u) }
            })
        }
        let t = clock.duration(to: .now)
        took = Double(t.components.attoseconds) / 1e15 + Double(t.components.seconds) * 1000
        let resize = out.count != results.count && Island.shared.surface == .search
        results = out; selected = 0
        if resize { Bar.shared.apply(Motion.summoning) }
    }

    private func clips(_ text: String) -> [Result] {
        guard Prefs.shared.clips else {
            return [Result(id: "clips on", title: "Remember what I copy", subtitle: "In memory only, gone when Brim quits. Passwords are left out.", icon: .symbol("doc.on.clipboard", Theme.shared.accent), hint: "Turn on") { Prefs.shared.clips = true; Island.shared.announceSoon(.added("Remembering from now on")) }]
        }
        let paste = Switcher.shared.canReach
        return Clips.shared.all.lazy.filter { text.isEmpty || $0.words.localizedCaseInsensitiveContains(text) || $0.app.localizedCaseInsensitiveContains(text) }.prefix(8).map { c in
            let icon: Result.Icon = switch c.content { case .text(let s): DevTools.colour(s).map { .symbol("circle.fill", Color(.sRGB, red: $0[0], green: $0[1], blue: $0[2])) } ?? .symbol(s.hasPrefix("http") ? "link" : "text.alignleft", .white.opacity(0.8)); case .image(let i, _): .image(i); case .files(let f): .file(f[0].path) }
            let ago = Date.now.timeIntervalSince(c.at) < 60 ? "just now" : c.at.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))
            return Result(id: c.id.uuidString, title: c.title, subtitle: [c.app, ago].filter { !$0.isEmpty }.joined(separator: ", "), icon: icon, hint: paste ? "Paste" : "Copy", isPassing: true) { Clips.shared.use(c) }
        }
    }

    private static func short(_ path: String) -> String {
        let parent = (path as NSString).deletingLastPathComponent
        return parent.replacing(NSHomeDirectory(), with: "~", maxReplacements: 1)
    }

    private func app(_ a: App, _ score: Int32) -> Result {
        let running = running.contains(a.path)
        return Result(id: a.id, title: a.name, subtitle: running ? "Application, running" : "Application", icon: .file(a.path), hint: running ? "Switch" : "Open", score: score, path: a.path) {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: a.path), configuration: .init())
        }
    }

    private func answers(_ text: String) -> [Result] {
        let accent = Theme.shared.accent
        func copy(_ s: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string); Island.shared.announceSoon(.added("Copied \(s)")) }
        if let v = Calculator.evaluate(text) {
            let s = Calculator.format(v)
            return [Result(id: "sum", title: s, subtitle: text + (text.hasSuffix("=") ? "" : " ="), icon: .symbol("equal", accent), hint: "Copy", isAnswer: true) { copy(s) }]
        }
        if let c = Calculator.convert(text) {
            let s = Calculator.format((c.value * 1000).rounded() / 1000) + " " + c.unit
            return [Result(id: "units", title: s, subtitle: text, icon: .symbol("arrow.left.arrow.right", accent), hint: "Copy", isAnswer: true) { copy(s) }]
        }
        let tools = DevTools.answers(text)
        if !tools.isEmpty {
            return tools.map { a in Result(id: "tool:" + a.id, title: a.value, subtitle: a.detail, icon: a.colour.map { .symbol("circle.fill", Color(.sRGB, red: $0[0], green: $0[1], blue: $0[2])) } ?? .symbol("chevron.left.forwardslash.chevron.right", accent), hint: "Copy", isAnswer: true) { copy(a.value) } }
        }
        let word = text.lowercased()
        if word == "json" {
            return [Result(id: "json", title: "Tidy the JSON you copied", subtitle: "Puts it back on the clipboard, laid out to be read", icon: .symbol("curlybraces", accent), hint: "Tidy", isAnswer: true) {
                guard let s = NSPasteboard.general.string(forType: .string).flatMap(DevTools.tidy) else { return Island.shared.announceSoon(.trouble("What you copied is not JSON")) }
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string); Island.shared.announceSoon(.added("Tidied, and copied"))
            }]
        }
        if word == "ip", let ip = System.address {
            return [Result(id: "ip", title: ip, subtitle: "This Mac on your network", icon: .symbol("network", accent), hint: "Copy", isAnswer: true) { copy(ip) }]
        }
        if let m = word.wholeMatch(of: /(kill|stop|port|localhost|:)[ :]*(\d{2,5})?/), m.1 != ":" || m.2 != nil {
            let found = Ports.shared.servers.filter { s in m.2.map { String(s.port).hasPrefix($0) } ?? true }.prefix(4), stops = m.1 == "kill" || m.1 == "stop"
            if !found.isEmpty {
                return found.map { s in
                    Result(id: "port\(s.port)", title: (stops ? "Stop " : "Open ") + "localhost:\(s.port)", subtitle: [s.name, s.folder].filter { !$0.isEmpty }.joined(separator: " in "), icon: .symbol(stops ? "stop.circle.fill" : "network", stops ? .red : accent), hint: stops ? "Stop" : "Open", isAnswer: true) {
                        if stops { Ports.shared.stop(s); Island.shared.announceSoon(.added("Stopped localhost:\(s.port)")) } else { Ports.shared.open(s) }
                    }
                }
            }
        }
        if "join".hasPrefix(word), word.count > 1 || word == "j", let e = Agenda.shared.call, let u = e.join {
            return [Result(id: "join", title: "Join \(e.title)", subtitle: e.start.formatted(date: .omitted, time: .shortened), icon: .symbol("video.fill", accent), hint: "Join", isAnswer: true) { if !Demo.isOn { NSWorkspace.shared.open(u) } }]
        }
        switch Phrase.parse(text) {
        case .timer(let seconds, let label):
            return [Result(id: "timer", title: label.isEmpty ? "Start a timer" : "Time “\(label)”", subtitle: Countdown.clock(Double(seconds)), icon: .symbol("timer", accent), hint: "Start", isAnswer: true) { Countdown.shared.start(seconds: seconds, label: label) }]
        case .focus(let minutes):
            return [Result(id: "focus", title: "Focus for \(minutes) minutes", subtitle: "A quiet countdown in the pill", icon: .symbol("moon.fill", accent), hint: "Start", isAnswer: true) { Countdown.shared.start(seconds: minutes * 60, focus: true) }]
        case .todo(let t):
            return [Result(id: "todo", title: t, subtitle: "Add to your to-dos", icon: .symbol("checkmark.circle", accent), hint: "Add", isAnswer: true) { Todos.shared.add(t); Island.shared.announceSoon(.added(t)) }]
        case .event(let title, let start):
            return [Result(id: "event", title: title, subtitle: start.formatted(.dateTime.weekday(.wide).day().month().hour().minute()), icon: .symbol("calendar.badge.plus", accent), hint: "Add", isAnswer: true) {
                if !Agenda.shared.canRead { Agenda.shared.ask() } else if Agenda.shared.add(title, at: start) { Island.shared.announceSoon(.added(title)) }
            }]
        case nil: return []
        }
    }

    private static let places = makePlaces()
    private static func makePlaces() -> [Result] {
        func settings(_ name: String, _ symbol: String, _ pane: String) -> Result {
            Result(id: "set:" + name, title: name, subtitle: "System Settings", icon: .symbol(symbol, .white.opacity(0.8))) { System.openSettings(pane) }
        }
        func action(_ name: String, _ symbol: String, _ detail: String, _ run: @escaping () -> Void) -> Result {
            Result(id: "do:" + name, title: name, subtitle: detail, icon: .symbol(symbol, .white.opacity(0.8)), hint: "Do it", run: run)
        }
        func brim(_ t: Tab) -> Result {
            Result(id: "tab:" + t.rawValue, title: t == .settings ? "Brim settings" : t.name, subtitle: "Brim", icon: .symbol(t.symbol, .white.opacity(0.8)), hint: "Show") { Task { Island.shared.open(t) } }
        }
        return Tab.allCases.map(brim) + personal.map { p in
            Result(id: "file:" + p, title: (p as NSString).lastPathComponent, subtitle: "~", icon: .file(p), path: p) { NSWorkspace.shared.open(URL(fileURLWithPath: p)) }
        } + [
            settings("Wi-Fi", "wifi", "com.apple.wifi-settings-extension"), settings("Bluetooth", "dot.radiowaves.left.and.right", "com.apple.BluetoothSettings"),
            settings("Displays", "display", "com.apple.Displays-Settings.extension"), settings("Sound", "speaker.wave.2.fill", "com.apple.Sound-Settings.extension"),
            settings("Battery", "battery.75percent", "com.apple.Battery-Settings.extension"), settings("Keyboard", "keyboard", "com.apple.Keyboard-Settings.extension"),
            settings("Trackpad", "rectangle.and.hand.point.up.left", "com.apple.Trackpad-Settings.extension"), settings("Notifications", "bell.fill", "com.apple.Notifications-Settings.extension"),
            settings("Privacy & Security", "hand.raised.fill", "com.apple.settings.PrivacySecurity.extension"), settings("Software Update", "arrow.triangle.2.circlepath", "com.apple.Software-Update-Settings.extension"),
            settings("Storage", "internaldrive", "com.apple.settings.Storage"), settings("Appearance", "paintbrush.fill", "com.apple.Appearance-Settings.extension"),
            settings("Wallpaper", "photo", "com.apple.Wallpaper-Settings.extension"),
            action("Lock screen", "lock.fill", "Locks this Mac") { System.shared.lock() },
            action("Dark mode", "circle.lefthalf.filled", "Switches between light and dark") { System.shared.refresh(); System.shared.toggleDark() },
            action("Keep awake", "cup.and.saucer.fill", "Stops the display sleeping, or lets it again") { System.shared.toggleAwake() },
            action("Take a screenshot", "camera.viewfinder", "Opens Apple's screenshot tool") { System.shared.screenshot() },
            action("Sleep", "powersleep", "Puts this Mac to sleep") { System.shared.sleep() },
            action("Clipboard history", "doc.on.clipboard", "What you copied, ⌃⌥V") { Task { Island.shared.toggleClips() } },
            action("Clear the clipboard history", "trash", "Forgets everything you copied") { Clips.shared.clear() },
            action("Pick a colour", "eyedropper.halffull", "From anywhere on the screen") { Swatches.shared.pick() },
            action("Turn off display", "moon.zzz.fill", "The Mac keeps working") { System.shared.sleepDisplay() },
        ] + Arrange.names.map { a in action("Window: \(a.name.lowercased())", a.symbol, a.keys.isEmpty || !Prefs.shared.windowKeys ? "Moves the window you are in" : "Moves the window you are in, \(a.keys)") { Arrange.put(a.place) } }
    }

    // MARK: Keys

    func move(_ by: Int) {
        guard !results.isEmpty else { return }
        withAnimation(Motion.select) { selected = (selected + by + results.count) % results.count }
    }
    func choose(_ i: Int? = nil, reveal: Bool = false) {
        let i = i ?? selected
        guard results.indices.contains(i) else { return }
        let r = results[i]
        if r.id != "web", !r.isAnswer, !r.isPassing { habits.record(r.id, String(decoding: Matcher.normalise(query), as: UTF8.self)); Disk.save(habits, "habits") }
        Island.shared.show(.rest)
        if reveal, let p = r.path { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) } else { r.run() }
    }
}

extension Island {
    /// For things that finish as search folds away.
    func announceSoon(_ n: Notice) { Task { try? await Task.sleep(for: .milliseconds(120)); announce(n) } }
}

/// Small, already-drawn icons. Drawing them while typing is what makes other launchers stutter.
nonisolated enum Icons {
    private final class Box: @unchecked Sendable { let cache = NSCache<NSString, NSImage>(); init() { cache.countLimit = 400 } }
    private static let box = Box() // NSCache does its own locking.

    /// Apps and folders have icons of their own; other files share one with their kind.
    private static func key(_ path: String) -> NSString {
        let ext = (path as NSString).pathExtension.lowercased()
        return (ext.isEmpty || ext == "app" ? path : "." + ext) as NSString
    }
    static func cached(_ path: String) -> NSImage? { box.cache.object(forKey: key(path)) }
    @concurrent static func load(_ path: String) async -> NSImage { now(path) }
    static func now(_ path: String) -> NSImage {
        if let i = cached(path) { return i }
        let i = draw(path)
        box.cache.setObject(i, forKey: key(path))
        return i
    }
    @concurrent static func warm(_ paths: [String]) async {
        for p in paths where cached(p) == nil && !Task.isCancelled { _ = now(p) }
    }
    private static func draw(_ path: String) -> NSImage {
        let source = NSWorkspace.shared.icon(forFile: path), px = 96
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return source }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        source.draw(in: CGRect(x: 0, y: 0, width: px, height: px))
        NSGraphicsContext.restoreGraphicsState()
        rep.size = CGSize(width: 48, height: 48)
        let out = NSImage(size: rep.size)
        out.addRepresentation(rep)
        return out
    }
}

/// Listens to the file system and passes on the folders that changed.
nonisolated final class FolderWatcher {
    private final class Context: Sendable {
        let index: FileIndex, excluding: Set<String>, home: String, done: @MainActor @Sendable () -> Void
        init(index: FileIndex, excluding: Set<String>, home: String, done: @escaping @MainActor @Sendable () -> Void) { self.index = index; self.excluding = excluding; self.home = home; self.done = done }
    }
    private var stream: FSEventStreamRef?

    init(path: String, index: FileIndex, excluding: Set<String>, done: @escaping @MainActor @Sendable () -> Void) {
        let box = Context(index: index, excluding: excluding, home: path, done: done)
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passRetained(box).toOpaque(), retain: nil, release: { Unmanaged<Context>.fromOpaque($0!).release() }, copyDescription: nil)
        stream = FSEventStreamCreate(nil, { _, info, count, paths, _, _ in
            guard let info else { return }
            let c = Unmanaged<Context>.fromOpaque(info).takeUnretainedValue()
            let list = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            var dirty = Set<String>()
            for p in list {
                let p = p.hasSuffix("/") ? String(p.dropLast()) : p
                let parts = p.dropFirst(c.home.count).split(separator: "/")
                if parts.contains(where: { $0.hasPrefix(".") || FileIndex.defaultSkips.contains(String($0)) }) { continue }
                if c.excluding.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) { continue }
                dirty.insert(p)
            }
            guard !dirty.isEmpty else { return }
            // Parents first, so a new folder is found through the one that holds it.
            for p in dirty.sorted(by: { $0.count < $1.count }).prefix(200) { c.index.refresh(directory: p, excluding: c.excluding) }
            Task { @MainActor in c.done() }
        }, &context, [path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.5, FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes))
        if let stream { FSEventStreamSetDispatchQueue(stream, DispatchQueue(label: "app.brim.files", qos: .utility)); FSEventStreamStart(stream) }
    }
    deinit { if let stream { FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream) } }
}
