import AppKit
import BrimCore
import Observation

/// Something in another app's menus. Reading and pressing it goes through the accessibility interface, which takes
/// messages from any thread; the element itself never changes.
nonisolated final class MenuRef: @unchecked Sendable {
    let element: AXUIElement?
    /// For pictures: what would be under it.
    let sample: [MenuEntry]
    /// Brim's own lines do their work here.
    let run: (@MainActor () -> Void)?
    init(_ e: AXUIElement?, sample: [MenuEntry] = [], run: (@MainActor () -> Void)? = nil) { element = e; self.sample = sample; self.run = run }
}
nonisolated struct MenuEntry: Sendable {
    var title = "", keys = "", mark = ""
    var isEnabled = true, isLine = false, hasMore = false
    var ref = MenuRef(nil)
    /// Whether two would be drawn alike.
    func looks(like o: MenuEntry) -> Bool { title == o.title && keys == o.keys && mark == o.mark && isEnabled == o.isEnabled && isLine == o.isLine && hasMore == o.hasMore }
}
nonisolated struct MenuTitle: Sendable { let title: String, ref: MenuRef }

nonisolated enum MenuReader {
    /// Many attributes for the price of one message.
    private static func values(_ e: AXUIElement, _ names: [String]) -> [CFTypeRef?] {
        var out: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(e, names as CFArray, [], &out) == .success, let list = out as? [AnyObject], list.count == names.count else { return names.map { _ in nil } }
        // What an element does not have comes back as an error in a box.
        return list.map { CFGetTypeID($0) == AXValueGetTypeID() || $0 is NSNull ? nil : $0 }
    }
    private static func app(_ pid: pid_t) -> AXUIElement { let a = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(a, 0.6); return a }
    private static func child(_ e: AXUIElement, _ name: String) -> AXUIElement? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success, let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    /// The names along the top. The first is always the Apple menu.
    static func titles(_ pid: pid_t) -> [MenuTitle] {
        guard let bar = child(app(pid), kAXMenuBarAttribute) else { return [] }
        let items = values(bar, [kAXChildrenAttribute])[0] as? [AXUIElement] ?? []
        return items.compactMap { i in (values(i, [kAXTitleAttribute])[0] as? String).flatMap { $0.isEmpty ? nil : MenuTitle(title: $0, ref: MenuRef(i)) } }
    }

    private static let wanted = [kAXTitleAttribute, kAXEnabledAttribute, kAXMenuItemMarkCharAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdModifiersAttribute, kAXMenuItemCmdVirtualKeyAttribute, kAXMenuItemCmdGlyphAttribute, kAXChildrenAttribute, kAXMenuItemPrimaryUIElementAttribute]
    /// What is in a menu, or under an item that has one of its own.
    static func entries(_ r: MenuRef, limit: Int = 160) -> [MenuEntry] {
        guard let e = r.element else { return r.sample }
        guard let menu = (values(e, [kAXChildrenAttribute])[0] as? [AXUIElement])?.first else { return [] }
        let items = values(menu, [kAXChildrenAttribute])[0] as? [AXUIElement] ?? []
        var out: [MenuEntry] = []
        for i in items.prefix(limit) {
            let v = values(i, wanted), title = v[0] as? String ?? ""
            // The one that takes another's place while Option is held. The others name themselves.
            if let first = v[8], !CFEqual(first, i) { continue }
            let more = !((v[7] as? [AXUIElement]) ?? []).isEmpty
            if title.isEmpty, !more { if out.last?.isLine == false { out.append(MenuEntry(isLine: true)) }; continue }
            out.append(MenuEntry(title: title, keys: more ? "" : MenuKeys.text(character: v[3] as? String, modifiers: v[4] as? Int ?? 0, virtualKey: v[5] as? Int, glyph: v[6] as? Int),
                                 mark: v[2] as? String ?? "", isEnabled: v[1] as? Bool ?? true, hasMore: more, ref: MenuRef(i)))
        }
        if out.last?.isLine == true { out.removeLast() }
        return out
    }
    /// For finding out why something does not show.
    static func explain(_ pid: pid_t, extras: Bool) {
        let a = app(pid)
        if extras {
            guard let bar = child(a, "AXExtrasMenuBar") else { return }
            for i in values(bar, [kAXChildrenAttribute])[0] as? [AXUIElement] ?? [] { print("  ", values(i, [kAXTitleAttribute, kAXDescriptionAttribute, kAXIdentifierAttribute, "AXHelp"]).map { ($0 as? String) ?? "-" }) }
            return
        }
        guard let r = titles(pid).dropFirst(2).first?.ref.element, let menu = (values(r, [kAXChildrenAttribute])[0] as? [AXUIElement])?.first else { return }
        for i in (values(menu, [kAXChildrenAttribute])[0] as? [AXUIElement] ?? []).prefix(6) {
            print("  ", zip(wanted, values(i, wanted)).map { "\($0.0.dropFirst(2))=\($0.1.map { v in CFGetTypeID(v) == AXUIElementGetTypeID() ? (CFEqual(v, i) ? "itself" : "another") : "\(v)".prefix(24).replacing("\n", with: " ") } ?? "nil")" })
        }
    }
    static func press(_ r: MenuRef) { if let e = r.element { AXUIElementSetMessagingTimeout(e, 1); AXUIElementPerformAction(e, kAXPressAction as CFString) } }

    /// Where something is on screen, from the top left.
    static func place(_ r: MenuRef) -> CGRect? {
        guard let e = r.element else { return nil }
        AXUIElementSetMessagingTimeout(e, 0.3)
        var a: CFTypeRef?, b: CFTypeRef?, at = CGPoint.zero, size = CGSize.zero
        guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &a) == .success, AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &b) == .success, let a, let b,
              AXValueGetValue(a as! AXValue, .cgPoint, &at), AXValueGetValue(b as! AXValue, .cgSize, &size), size.width > 1 else { return nil }
        return CGRect(origin: at, size: size)
    }

    /// The icons an app keeps at the right of the menu bar.
    static func extras(_ pid: pid_t) -> [MenuRef] {
        let a = app(pid)
        AXUIElementSetMessagingTimeout(a, 0.2)
        guard let bar = child(a, "AXExtrasMenuBar") else { return [] }
        return (values(bar, [kAXChildrenAttribute])[0] as? [AXUIElement] ?? []).map { MenuRef($0) }
    }
}

/// The menus of the app in front, read ahead of the click: the names when the app comes forward, and what is in them
/// when the pointer comes near. Opening one then only draws it.
@Observable final class Menus {
    static let shared = Menus()
    private(set) var name = ""
    private(set) var titles: [String] = []
    @ObservationIgnored private var refs: [MenuRef] = []
    @ObservationIgnored private(set) var pid: pid_t = 0
    @ObservationIgnored private var known: [Int: [MenuEntry]] = [:]
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var ahead: Task<Void, Never>?
    @ObservationIgnored private var readAt = Date.distantPast

    func start() {
        guard !Demo.isOn else { return }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Menus.shared.follow() }
        }
        follow()
    }

    /// An app that has just started builds its menus late, so look again until there is something to see.
    func follow(real: Bool = false) {
        guard !Demo.isOn || real, let app = NSWorkspace.shared.menuBarOwningApplication ?? NSWorkspace.shared.frontmostApplication else { return }
        let id = app.processIdentifier, new = id != pid, called = app.localizedName ?? ""
        if new { known = [:]; ahead?.cancel(); readAt = .distantPast }
        reading?.cancel()
        reading = Task {
            for wait in [0, 150, 500, 1500] {
                try? await Task.sleep(for: .milliseconds(wait))
                guard !Task.isCancelled else { return }
                let found = await Self.titles(id)
                guard !Task.isCancelled else { return }
                if !found.isEmpty || wait == 1500 { take(found, id, called) }
                if !new, !found.isEmpty { return }
            }
        }
    }
    private func take(_ t: [MenuTitle], _ id: pid_t, _ called: String) {
        pid = id; refs = t.map(\.ref)
        if name != called { name = called }
        let words = t.map(\.title)
        if words != titles { titles = words; known = [:] }
    }

    func ref(_ n: Int) -> MenuRef { refs.indices.contains(n) ? refs[n] : MenuRef(nil) }
    func entries(_ n: Int) -> [MenuEntry]? { known[n] }
    /// Fresh from the app: what is ticked or greyed out may have changed since.
    func load(_ n: Int) async -> [MenuEntry] {
        guard refs.indices.contains(n) else { return [] }
        let id = pid, e = await Self.entries(refs[n])
        if id == pid { known[n] = e }
        return e
    }
    static func load(_ r: MenuRef) async -> [MenuEntry] { await entries(r) }

    /// The pointer is on its way.
    func readAhead() {
        guard !Demo.isOn, readAt.timeIntervalSinceNow < -20 else { return }
        readAt = .now
        ahead?.cancel()
        ahead = Task { for n in refs.indices where !Task.isCancelled { _ = await load(n) } }
    }

    /// Everything one click deep, for search.
    var commands: [(menu: String, entry: MenuEntry)] {
        titles.indices.dropFirst().flatMap { n in (known[n] ?? []).filter { !$0.isLine && !$0.hasMore && $0.isEnabled }.map { (titles[n], $0) } }
    }

    func press(_ r: MenuRef) { guard !Demo.isOn else { return }; if let run = r.run { return run() }; Task { await Self.press(r) } }
    @concurrent private static func titles(_ pid: pid_t) async -> [MenuTitle] { MenuReader.titles(pid) }
    @concurrent private static func entries(_ r: MenuRef) async -> [MenuEntry] { MenuReader.entries(r) }
    @concurrent static func place(_ r: MenuRef) async -> CGRect? { MenuReader.place(r) }
    @concurrent private static func press(_ r: MenuRef) async { MenuReader.press(r) }

    func demo() {
        func e(_ t: String, _ k: String = "", on: Bool = true, mark: String = "", sub: [MenuEntry] = []) -> MenuEntry { MenuEntry(title: t, keys: k, mark: mark, isEnabled: on, hasMore: !sub.isEmpty, ref: MenuRef(nil, sample: sub)) }
        let line = MenuEntry(isLine: true)
        let menus: [(String, [MenuEntry])] = [
            ("Apple", [e("About This Mac"), line, e("System Settings…"), e("App Store"), line, e("Recent Items", sub: [e("Trip to Lyon"), e("Ideas for spring"), line, e("Clear Menu")]), line, e("Sleep"), e("Restart…"), e("Shut Down…"), line, e("Lock Screen", "⌃⌘Q"), e("Log Out…", "⇧⌘Q")]),
            ("Notes", [e("About Notes"), line, e("Settings…", "⌘,"), line, e("Hide Notes", "⌘H"), e("Hide Others", "⌥⌘H"), e("Show All", on: false), line, e("Quit Notes", "⌘Q")]),
            ("File", [e("New Note", "⌘N"), e("New Folder", "⇧⌘N"), e("New Smart Folder"), line, e("Close", "⌘W"), line, e("Import to Notes…"), e("Import from iPhone", sub: [e("Take Photo"), e("Scan Documents"), e("Add Sketch")]), e("Export as", sub: [e("PDF…"), e("Markdown…"), e("Pages…")]), line, e("Pin Note"), e("Lock Note", on: false), e("Duplicate Note", "⌘D"), line, e("Print…", "⌘P")]),
            ("Edit", [e("Undo Typing", "⌘Z"), e("Redo", "⇧⌘Z", on: false), line, e("Cut", "⌘X"), e("Copy", "⌘C"), e("Paste", "⌘V"), e("Paste and Match Style", "⌥⇧⌘V"), e("Delete"), e("Select All", "⌘A"), line, e("Attach File…", "⇧⌘A"), e("Add Link…", "⌘K"), line, e("Find", sub: [e("Note List Search…", "⌥⌘F"), e("Find…", "⌘F"), e("Find Next", "⌘G")])]),
            ("Format", [e("Title", "⇧⌘T"), e("Heading", "⇧⌘H"), e("Subheading", "⇧⌘J"), e("Body", "⇧⌘B", mark: "✓"), e("Monostyled", "⇧⌘M"), line, e("Checklist", "⇧⌘L"), e("Table", "⌥⌘T")]),
            ("View", [e("as List", "⌘1", mark: "✓"), e("as Gallery", "⌘2"), line, e("Show Folders", "⌥⌘S"), e("Show Attachments"), line, e("Zoom In", "⇧⌘."), e("Zoom Out", "⇧⌘,"), line, e("Enter Full Screen", "⌃⌘F")]),
            ("Window", [e("Minimise", "⌘M"), e("Zoom"), line, e("Bring All to Front")]), ("Help", [e("Notes Help"), e("What’s New in Notes")]),
        ]
        name = "Notes"; titles = menus.map(\.0); refs = menus.map { MenuRef(nil, sample: $0.1) }
        for (n, m) in menus.enumerated() { known[n] = m.1 }
    }
}

/// The little icons other apps keep in the menu bar, by the app they belong to.
@Observable final class Extras {
    static let shared = Extras()
    struct Item: Identifiable, Equatable { let id: String, name: String, path: String, ref: MenuRef; static func == (a: Item, b: Item) -> Bool { a.id == b.id } }
    private(set) var items: [Item] = []
    @ObservationIgnored private var looking: Task<Void, Never>?
    /// What is in the menu behind each icon. Empty for one that opens a window of its own.
    @ObservationIgnored private(set) var known: [String: [MenuEntry]] = [:]
    @ObservationIgnored private var readAt = Date.distantPast

    func ref(_ id: String) -> MenuRef? { items.first { $0.id == id }?.ref }
    func load(_ id: String) async -> [MenuEntry] {
        guard let r = ref(id) else { return [] }
        let e = await Menus.load(r)
        known[id] = e
        return e
    }
    func readAhead() {
        guard !Demo.isOn, readAt.timeIntervalSinceNow < -20 else { return }
        readAt = .now
        Task { for i in items { _ = await load(i.id) } }
    }

    func start() {
        guard !Demo.isOn else { return }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Extras.shared.look(after: 1.5) } }
        }
        look(after: 0)
    }
    func look(after wait: Double, real: Bool = false) {
        guard !Demo.isOn || real else { return }
        looking?.cancel()
        let apps = NSWorkspace.shared.runningApplications.filter { $0 != .current && // macOS's own are on the strip already.
            !($0.bundleIdentifier ?? "com.apple.").hasPrefix("com.apple.") && $0.activationPolicy != .prohibited }
            .compactMap { a in a.bundleURL.map { (a.processIdentifier, a.localizedName ?? "", $0.path) } }
        looking = Task {
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            let found = await Self.read(apps)
            guard !Task.isCancelled else { return }
            await Icons.warm(found.map(\.path))
            let new = found.map { Item(id: $0.path + "#\($0.n)", name: $0.name, path: $0.path, ref: $0.ref) }.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
            items = new; readAt = .distantPast
            known = known.filter { k in new.contains { $0.id == k.key } }
        }
    }
    private nonisolated struct Found: Sendable { let path: String, name: String, n: Int, ref: MenuRef }
    @concurrent private static func read(_ apps: [(pid_t, String, String)]) async -> [Found] {
        apps.flatMap { a in MenuReader.extras(a.0).prefix(4).enumerated().map { Found(path: a.2, name: a.1, n: $0.offset, ref: $0.element) } }
    }
    func demo() {
        items = ["Music", "Photos", "Podcasts", "Shortcuts"].map { n in
            Item(id: n, name: n, path: "/System/Applications/\(n).app", ref: MenuRef(nil, sample: ["Open \(n)", "", "What’s New", "Settings…", "", "Quit \(n)"].map { $0.isEmpty ? MenuEntry(isLine: true) : MenuEntry(title: $0) }))
        }
        for i in items { known[i.id] = i.ref.sample }
    }
}
