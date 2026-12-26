import AppKit
import BrimCore
import SwiftUI

@main enum Main {
    static func main() {
        // A second copy that waits for the first to end, to give the Dock back; and a way to ask for that by hand.
        if let i = CommandLine.arguments.firstIndex(of: "--keep-dock"), i + 1 < CommandLine.arguments.count { return SystemDock.runKeeper(for: CommandLine.arguments[i + 1]) }
        if CommandLine.arguments.contains("--restore-dock") { return SystemDock.restore() }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_: Notification) {
        // Two bars would sit on top of each other.
        if !Demo.isOn, let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != .current }) { isSpare = true; return NSApp.terminate(nil) }

        Theme.shared.start()
        AppBar.shared.start()
        Panel.shared.show()
        System.shared.start()
        Bar.shared.warm()
        if Demo.isOn { return Demo.run() }

        Agenda.shared.start()
        Weather.shared.refresh()
        Switcher.shared.start()
        Search.shared.start()
        Island.shared.connect()
        System.shared.refresh()
        HotKey.install()
        Clips.shared.start()
        MenuBarItem.shared.show()
        if Prefs.shared.replacesDock { Panel.shared.applyDock() } else { SystemDock.restore() }
        Room.shared.start()
        Crown.shared.start()
        Music.shared.start()
        GitHub.shared.refresh()
        if Prefs.shared.row.contains(.leetcode) { LeetCode.shared.refresh() }
        if Prefs.shared.row.contains(.contests) { Contests.shared.refresh() }
        AIUsage.shared.refresh()
        ScreenTime.shared.start()
        Ports.shared.start()
        if !Prefs.shared.welcomed {
            Task { try? await Task.sleep(for: .seconds(0.8)); Island.shared.show(.welcome) }
        }
    }

    /// A second copy, on its way out. What the first has done with the Dock is not its to undo.
    private var isSpare = false
    func applicationWillTerminate(_: Notification) { if !Demo.isOn, !isSpare { Notes.shared.save(); ScreenTime.shared.save(); SystemDock.restore() } }

    /// Opening Brim again, from Finder or search, brings up its settings.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        Island.shared.open(.settings)
        return false
    }
}

/// `Brim --demo today` shows one surface with made-up data, for pictures and for checking the design.
enum Demo {
    static let arguments = CommandLine.arguments
    static func value(_ flag: String) -> String? {
        arguments.firstIndex(of: flag).flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
    }
    static let surface = value("--demo")
    static let isOn = surface != nil
    /// Demos stay off the keyboard, or they would swallow whatever is being typed elsewhere.
    static let takesKeys = !isOn || surface == "keys"
    static let wallpaper = value("--wallpaper").map { URL(fileURLWithPath: $0) }
    /// Stretches every animation, so single frames can be looked at.
    static let slow = Double(value("--slow") ?? "") ?? 1

    /// Jumps between surfaces at random, often before the last move has finished, then compares what is drawn with what should be.
    private static func check() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        let island = Island.shared, search = Search.shared
        Switcher.shared.demo(); Crown.shared.demo()
        let strip = Crown.shared.view
        let words = ["term", "18% of 240", "Gym Fri 7am", "zzzzqqq", "a", "timer 10 min", ""]
        var wrong = 0, trail: [String] = []
        let runs = value("--runs").flatMap(Int.init) ?? 60
        for run in 1...runs {
            trail = []
            for _ in 0..<Int.random(in: 1...4) {
                switch Int.random(in: 0..<17) {
                case 0, 1: trail.append("search"); if island.surface != .search { island.toggleSearch() }; search.query = words.randomElement()!
                case 2, 3: let t = Tab.allCases.randomElement()!; trail.append(t.rawValue); island.open(t)
                case 4: trail.append("switcher"); Switcher.shared.demo(); if Bool.random() { Switcher.shared.demoType(["m", "pa", "zzz", ""].randomElement()!) }; Switcher.shared.move(1)
                case 10: trail.append("clips"); island.toggleClips()
                case 11, 12: let n = Int.random(in: 0..<8); trail.append("menu \(n)"); strip.open(.menu(n))
                case 13: let k = [Crown.Key.down, .right, .left, .up, .down, .away].randomElement()!; trail.append("key \(k)"); strip.key(k)
                case 14: let t = [Tab.wifi, .bluetooth, .sound, .battery, .today].randomElement()!; trail.append("strip " + t.rawValue); strip.open(.tab(t))
                case 15: trail.append("strip closes"); strip.close(); if Bool.random() { Prefs.shared.showsExtras.toggle() }
                case 16: let x = (Extras.shared.items.map(\.id) + ["brim"]).randomElement()!; trail.append("icon " + x); strip.show(extra: x)
                case 5: trail.append("drop"); island.show(.drop)
                case 8: trail.append("hover"); island.show(.rest); Bar.shared.apps.pointer(.random(in: 20...300)); try? await Task.sleep(for: .milliseconds(Int.random(in: 10...300))); Bar.shared.apps.pointer(nil)
                case 6: trail.append("notice"); island.show(.rest); island.announce(.added("Copied 43.2"))
                case 7: trail.append("carry"); island.show(.rest); let w = Widget.allCases.filter { island.homes[$0] != nil }.randomElement()!; island.carry(w, to: .random(in: 100...1400)); try? await Task.sleep(for: .milliseconds(30)); island.putDown()
                default: trail.append("rest"); island.show(.rest)
                }
                if Bool.random() { try? await Task.sleep(for: .milliseconds(Int.random(in: 5...120))) }
            }
            try? await Task.sleep(for: .milliseconds(900))
            let off = Bar.shared.mistakes() + strip.mistakes()
            if !off.isEmpty { wrong += 1; print("run \(run) \(trail.joined(separator: " > ")):", off.joined(separator: "; ")) }
        }
        print("\(runs - wrong) of \(runs) settled right")
        NSApp.terminate(nil)
    }

    /// Walks through everything the way a hand would, and prints how long the main thread took to have each first frame ready.
    private static func tour() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        let island = Island.shared
        func time(_ name: String, _ work: () -> Void) {
            func cpu() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }
            let t = ContinuousClock.now, c = cpu()
            work()
            Panel.shared.contentView?.layoutSubtreeIfNeeded()
            CATransaction.flush()
            let d = t.duration(to: .now)
            print("@\(CACurrentMediaTime())", name.padding(toLength: 18, withPad: " ", startingAt: 0), String(format: "%6.2f ms  (cpu %5.2f)", Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000, cpu() - c))
        }
        func rest(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        Switcher.shared.demo()
        await rest(2)
        for round in 1...2 {
            print("-- round \(round) \(CACurrentMediaTime())")
            time("open") { island.open(.today) }; await rest(0.8)
            for t in [Tab.shelf, .settings, .controls, .ai, .screen, .github, .today] { time("tab " + t.rawValue) { island.open(t) }; await rest(0.5) }
            // Changed its mind halfway: the shape has to turn round without a jump.
            time("close") { island.close() }; await rest(0.12); time("reopen") { island.open(.today) }; await rest(0.12); time("close again") { island.close() }; await rest(0.6)
            time("search") { island.toggleSearch() }; await rest(0.4)
            for q in ["t", "te", "ter", "term"] { time("  type " + q) { Search.shared.query = q }; await rest(0.09) }
            await rest(0.4); time("search closes") { island.close() }; await rest(0.5)
            time("switcher") { island.show(.switcher) }; await rest(0.3)
            for _ in 0..<3 { time("  next") { Switcher.shared.move(1) }; await rest(0.12) }
            time("switcher closes") { island.show(.rest) }; await rest(0.5)
        }
        // The pointer sweeps along the apps.
        let w = island.frames[.apps]!.width
        var spent: [Double] = []
        for i in 0..<240 {
            let t = ContinuousClock.now
            Bar.shared.apps.pointer(w * (0.5 - 0.45 * cos(Double(i) / 24)))
            CATransaction.flush()
            spent.append(Double(t.duration(to: .now).components.attoseconds) / 1e15)
            try? await Task.sleep(for: .milliseconds(8))
        }
        spent.sort()
        print(String(format: "following the pointer: median %.2f ms, 95%% within %.2f ms", spent[120], spent[228]))
        // While Brim itself is stuck for 40 ms out of every 50, the islands still move.
        print("-- blocked \(CACurrentMediaTime())"); fflush(stdout)
        for i in 0..<8 { if i % 2 == 0 { island.open(.today) } else { island.close() }; CATransaction.flush(); for _ in 0..<10 { usleep(40_000); await rest(0.01) } }
        fflush(stdout)
        NSApp.terminate(nil)
    }

    static func run() {
        Weather.shared.demo(); Agenda.shared.demo(); Todos.shared.demo(); Shelf.shared.demo()
        AIUsage.shared.demo(); ScreenTime.shared.demo(); Ports.shared.demo(); Swatches.shared.demo(); Clips.shared.demo()
        WiFi.shared.demo(); Devices.shared.demo(); Outputs.shared.demo(); Music.shared.demo(); Notes.shared.demo(); Focus.shared.demo()
        if !arguments.contains("--no-github") { GitHub.shared.demo(); LeetCode.shared.demo() }
        Contests.shared.demo()
        let island = Island.shared
        if arguments.contains("--timer") || surface == "timer" { Countdown.shared.start(seconds: 754, label: "Tea") }
        let query = value("--query") ?? "18% of 240"
        Task {
            if surface == "search" || surface == "tour" { await Search.shared.prepareForDemo() }
            try? await Task.sleep(for: .seconds(1))
            switch surface {
            case "stage": await Film.run()
            case "search":
                island.toggleSearch()
                for n in 1...query.count { try? await Task.sleep(for: .milliseconds(120)); Search.shared.query = String(query.prefix(n)) }
                if arguments.contains("--measure"), let f = Field.Input.search, let e = f.currentEditor() {
                    print("field", f.frame, "in", f.superview?.frame as Any, "font", f.font as Any, f.font!.ascender, f.font!.descender, f.font!.leading, "cell", type(of: f.cell!), f.cell!.drawingRect(forBounds: f.bounds), "editor", e.frame, e.superview?.frame as Any, "inset", (e as! NSTextView).textContainerInset, (e as! NSTextView).textContainerOrigin); fflush(stdout); NSApp.terminate(nil)
                }
            case "switcher":
                if arguments.contains("--real") { return Switcher.shared.demoReal() }
                Switcher.shared.demo()
                if arguments.contains("--steps") {
                    // Along the cards, then narrowed by typing.
                    for _ in 0..<2 { try? await Task.sleep(for: .seconds(0.45 * slow)); Switcher.shared.move(1) }
                    try? await Task.sleep(for: .seconds(0.45 * slow)); Switcher.shared.demoType("pa")
                }
            case "clips": island.toggleClips()
            case "soon": island.announce(.soon("Design review", minutes: 1, join: URL(string: "https://meet.google.com/abc-defg-hij")))
            case "contest": Contests.shared.demoSoon(); island.remindOfContest()
            case "drop": island.show(.drop)
            case "bar": if let x = value("--pointer").flatMap(Double.init) { Bar.shared.apps.pointer(x) }
            case "welcome": island.show(.welcome)
            case "power": island.announce(.power(charging: true, level: 66))
            case "strip":
                Crown.shared.demo(real: arguments.contains("--real"))
                try? await Task.sleep(for: .seconds(0.6))
                if let n = value("--menu").flatMap(Int.init) { Crown.shared.view.show(menu: n, row: value("--row-at").flatMap(Int.init)) }
                if let t = value("--tab").flatMap(Tab.init) { Crown.shared.open(t) }
                // One after another, to see how a page turns: --then wifi,battery --gap 0.2
                for t in (value("--then") ?? "").split(separator: ",") {
                    try? await Task.sleep(for: .seconds((Double(value("--gap") ?? "") ?? 0.8) * slow))
                    if t == "x" { Crown.shared.close() } else if t == "brim" || Extras.shared.ref(String(t)) != nil { Crown.shared.view.show(extra: String(t)) } else if let n = Int(t) { Crown.shared.view.show(menu: n, row: nil) } else if let t = Tab(rawValue: String(t)) { Crown.shared.open(t) }
                }
            case "push":
                // Presses things on the Brim that is running, by the names VoiceOver has for them, one after another.
                guard let live = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").first(where: { $0 != .current }) else { return NSApp.terminate(nil) }
                func find(_ e: AXUIElement, _ name: String, _ depth: Int = 0) -> AXUIElement? {
                    var v: CFTypeRef?
                    for k in [kAXDescriptionAttribute, kAXTitleAttribute] { if AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success, v as? String == name { return e } }
                    guard depth < 9, AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v) == .success else { return nil }
                    for c in v as? [AXUIElement] ?? [] { if let f = find(c, name, depth + 1) { return f } }
                    return nil
                }
                let app = AXUIElementCreateApplication(live.processIdentifier)
                if arguments.contains("--tree") {
                    func walk(_ e: AXUIElement, _ d: Int) {
                        func text(_ k: String) -> String { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? (v as? String ?? "") : "" }
                        print(String(repeating: "  ", count: d) + text(kAXRoleAttribute), text(kAXDescriptionAttribute), text(kAXTitleAttribute))
                        var v: CFTypeRef?
                        if d < 5, AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v) == .success { for c in (v as? [AXUIElement] ?? []).prefix(26) { walk(c, d + 1) } }
                    }
                    walk(app, 0); fflush(stdout)
                }
                for name in (value("--names") ?? "").split(separator: ",").map(String.init) {
                    if let e = find(app, name) { print(name, "pressed", AXUIElementPerformAction(e, kAXPressAction as CFString).rawValue) } else { print(name, "not found") }
                    fflush(stdout); try? await Task.sleep(for: .seconds(Double(value("--gap") ?? "") ?? 1.6))
                }
                NSApp.terminate(nil)
            case "sweep", "tap":
                // With a real pointer, over a Brim that is running. `sweep`: does the Dock below ever draw more than itself?
                // `tap --at 1170,1200`: clicks along the strip, and what opens.
                // With `--out folder`, Brim's own strip is photographed after each click, and nothing of what is behind it.
                await Hands.run(surface == "sweep" ? nil : (value("--at") ?? "").split(separator: ",").compactMap { Double($0) }, out: value("--out"))
                fflush(stdout); NSApp.terminate(nil)
            case "leetcode-of":
                // `--name someone`: what a public page says, and what is made of it.
                let (p, d, went) = await LeetCode.fetch(value("--name") ?? ""), t = Coding.day(.now)
                print(went, "| days", p?.days.count ?? 0, "| streak", Coding.streak(p?.days ?? [:], today: t), "| longest", Coding.longest(p?.days ?? [:]), "| solved", p?.solved ?? 0, "| today", p?.days[t] ?? 0, "|", d.map { "\($0.date) \($0.number). \($0.title), \($0.difficulty)" } ?? "no daily")
                fflush(stdout); NSApp.terminate(nil)
            case "extras":
                // What can be read of the menus behind other apps' icons, without opening them.
                for a in NSWorkspace.shared.runningApplications where !(a.bundleIdentifier ?? "com.apple.").hasPrefix("com.apple.") {
                    for r in MenuReader.extras(a.processIdentifier) {
                        let t = ContinuousClock.now, e = MenuReader.entries(r)
                        print(a.localizedName ?? "", "lines", e.count, t.duration(to: .now), e.prefix(6).map(\.title))
                        // `--choose About`: the first line that has the word in it is pressed, as a click on it in the strip would.
                        if let word = value("--choose"), a.localizedName == value("--app"), let l = e.first(where: { $0.title.contains(word) }) {
                            func count() -> Int { (CGWindowListCopyWindowInfo([.optionOnScreenOnly], 0) as? [[String: Any]] ?? []).count { $0["kCGWindowOwnerPID"] as? pid_t == a.processIdentifier } }
                            let before = count(); MenuReader.press(l.ref); try? await Task.sleep(for: .seconds(1.2)); print("  pressed", l.title, "| its windows", before, "→", count())
                            // And what it opened is closed again.
                            var w: CFTypeRef?, b: CFTypeRef?
                            AXUIElementCopyAttributeValue(AXUIElementCreateApplication(a.processIdentifier), kAXWindowsAttribute as CFString, &w)
                            for one in w as? [AXUIElement] ?? [] where AXUIElementCopyAttributeValue(one, kAXCloseButtonAttribute as CFString, &b) == .success { AXUIElementPerformAction(b as! AXUIElement, kAXPressAction as CFString) }
                            try? await Task.sleep(for: .seconds(0.6)); print("  closed again:", count())
                        }
                    }
                }
                fflush(stdout); NSApp.terminate(nil)
            case "press":
                // What an icon in the menu bar answers when it is pressed: windows that appear, and what the press returned.
                for a in NSWorkspace.shared.runningApplications where a.localizedName?.localizedCaseInsensitiveContains(value("--app") ?? "?") == true {
                    for r in MenuReader.extras(a.processIdentifier) {
                        guard let e = r.element else { continue }
                        var names: CFArray?, v: CFTypeRef?, at = CGPoint.zero, size = CGSize.zero
                        AXUIElementCopyActionNames(e, &names)
                        if AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &v) == .success { AXValueGetValue(v as! AXValue, .cgPoint, &at) }
                        if AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &v) == .success { AXValueGetValue(v as! AXValue, .cgSize, &size) }
                        func windows() -> [String] { (CGWindowListCopyWindowInfo([.optionOnScreenOnly], 0) as? [[String: Any]] ?? []).filter { $0["kCGWindowOwnerPID"] as? pid_t == a.processIdentifier }.map { "L\($0["kCGWindowLayer"]!) \(($0["kCGWindowBounds"] as! [String: Any]).values.map { "\($0)" }.joined(separator: ","))" } }
                        print(a.localizedName ?? "", a.processIdentifier, "actions", names as? [String] ?? [], "at", at, size, "windows before", windows())
                        if !arguments.contains("--look") { print("press", AXUIElementPerformAction(e, kAXPressAction as CFString).rawValue) }
                        try? await Task.sleep(for: .seconds(1)); print("after", windows())
                    }
                }
                fflush(stdout); NSApp.terminate(nil)
            case "speed":
                // From the click to the first frame being ready, for every menu, twice.
                Crown.shared.demo(); try? await Task.sleep(for: .seconds(1.5))
                let v = Crown.shared.view
                @MainActor func time(_ name: String, _ work: @MainActor () -> Void) {
                    let t = ContinuousClock.now; work(); Crown.shared.panel.contentView?.layoutSubtreeIfNeeded(); CATransaction.flush()
                    let d = t.duration(to: .now); print(name, String(format: "%.2f ms", Double(d.components.attoseconds) / 1e15))
                }
                for _ in 0..<2 {
                    for n in 0..<8 { time("menu \(n)") { v.open(.menu(n)) }; try? await Task.sleep(for: .milliseconds(220)) }
                    for t in [Tab.wifi, .bluetooth, .sound, .battery] { time(t.rawValue) { v.open(.tab(t)) }; try? await Task.sleep(for: .milliseconds(450)) }
                    time("close") { v.close() }; try? await Task.sleep(for: .milliseconds(400))
                }
                fflush(stdout); NSApp.terminate(nil)
            case "menus":
                // What Brim can read of the app in front, and how fast.
                print("accessibility", AXIsProcessTrusted())
                if !AXIsProcessTrusted() { AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
                for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular {
                    var t = ContinuousClock.now
                    let titles = MenuReader.titles(a.processIdentifier); let first = t.duration(to: .now); t = .now
                    let all = titles.dropFirst().map { MenuReader.entries($0.ref).count }
                    print(titles.count, "menus in", first, "|", all, "lines in", t.duration(to: .now))
                }
                for a in NSWorkspace.shared.runningApplications where a.activationPolicy != .prohibited { let n = MenuReader.extras(a.processIdentifier).count; if n > 0 { print("icons", a.bundleIdentifier ?? "?", n); if arguments.contains("--explain") { MenuReader.explain(a.processIdentifier, extras: true) } } }
                if arguments.contains("--explain"), let f = NSWorkspace.shared.frontmostApplication { MenuReader.explain(f.processIdentifier, extras: false) }
                fflush(stdout); NSApp.terminate(nil)
            case "allowed": print("accessibility", AXIsProcessTrusted(), "screen recording", CGPreflightScreenCaptureAccess()); fflush(stdout); NSApp.terminate(nil)
            case "usage":
                // The real figures, to compare with what the tools say themselves.
                let r = AIUsage.Reader(); var t = ContinuousClock.now
                let (c, x) = await r.read(); print("first read", t.duration(to: .now)); t = .now
                _ = await r.read(); print("second read", t.duration(to: .now))
                print("claude 5h", c.short.used as Any, "resets", c.short.resets as Any, "tokens", c.short.tokens, "\nweek tokens", c.week.tokens, "days", c.days.map { Int($0) }, c.model)
                print("codex", x.short, x.week, x.seen as Any); fflush(stdout); NSApp.terminate(nil)
            case "film":
                // Two short scenes, for footage: cards going from island to island, and a pointer along the apps.
                func wait(_ t: Double) async { try? await Task.sleep(for: .seconds(t * slow)) }
                let w = island.frames[.apps]!.width
                await wait(1.2); print("scene \(CACurrentMediaTime())"); fflush(stdout)
                if arguments.contains("apps") {
                    for i in 0..<430 { Bar.shared.apps.pointer(w * (0.5 - 0.42 * cos(Double(i) / 430 * 2 * .pi))); try? await Task.sleep(for: .milliseconds(12)) }
                    Bar.shared.apps.pointer(nil); await wait(0.9)
                } else {
                    for t in [Tab.ai, .controls, .colours, .screen] { island.open(t); await wait(1.45) }
                    island.close(); await wait(1)
                }
                print("end \(CACurrentMediaTime())"); NSApp.terminate(nil)
            case "card":
                // Where a card is, to cut it out of a picture.
                if let t = Tab(rawValue: value("--tab") ?? "") { island.open(t); if let f = island.card?.frame { print("card \(Int(f.minX)) \(Int(island.canvas.height - f.maxY)) \(Int(f.width)) \(Int(f.height))"); fflush(stdout) } }
            case "peeks":
                // Resting on one app after another.
                for n in [2, 4, 6] { let a = Bar.shared.apps; a.peekDemo(n); try? await Task.sleep(for: .seconds((Double(value("--gap") ?? "") ?? 0.5) * slow)) }
            case "hover":
                // Onto an icon, along to the next, and away: what the label leaves behind.
                let w = island.frames[.apps]!.width
                for i in 0...10 { Bar.shared.apps.pointer(w * (0.42 + 0.012 * Double(i))); try? await Task.sleep(for: .milliseconds(16)) }
                try? await Task.sleep(for: .seconds(0.5 * slow)); print("away"); fflush(stdout); Bar.shared.apps.pointer(nil)
            case "tour": await tour()
            case "check": await check()
            case "front":
                // Raises one window of another app, to test the switcher.
                Switcher.bringForward(Win(window: UInt32(value("--window") ?? "") ?? 0, pid: pid_t(value("--pid") ?? "") ?? 0, title: "", app: "", path: ""))
                try? await Task.sleep(for: .seconds(0.4)); NSApp.terminate(nil)
            case "keys":
                island.toggleSearch(); try? await Task.sleep(for: .seconds(0.5)); print("search has keyboard:", Panel.shared.isKeyWindow, Panel.shared.firstResponder is NSText)
                island.close(); try? await Task.sleep(for: .seconds(0.6)); print("after closing:", Panel.shared.isKeyWindow); NSApp.terminate(nil)
            case let s?:
                if let tab = Tab(rawValue: s) { island.open(tab) }
                // One after another: --then notes,music --gap 0.2
                for t in (value("--then") ?? "").split(separator: ",").map(String.init) {
                    try? await Task.sleep(for: .seconds((Double(value("--gap") ?? "") ?? 0.8) * slow)); if let t = Tab(rawValue: t) { island.open(t) } else { island.close() }
                }
            case nil: break
            }
        }
    }
}

/// Moves the real pointer, for checks that nothing else can make. Waits until nobody is using it, and puts it back.
enum Hands {
    private static func idle() -> Double { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }
    private static func post(_ k: CGEventType, _ p: CGPoint) { CGEvent(mouseEventSource: nil, mouseType: k, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap) }
    private static func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    private static func windows() -> [(owner: String, layer: Int, id: CGWindowID, frame: CGRect)] {
        (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).map {
            (($0[kCGWindowOwnerName as String] as? String) ?? "", ($0[kCGWindowLayer as String] as? Int) ?? 0, ($0[kCGWindowNumber as String] as? CGWindowID) ?? 0, ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero)
        }
    }
    private static let picture = dlsym(dlopen(nil, RTLD_LAZY), "CGWindowListCreateImage").map { unsafeBitCast($0, to: (@convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?).self) }
    private static func photograph(_ name: String, in folder: String) {
        guard let w = windows().first(where: { $0.owner == "Brim" && $0.frame.minY < 1 && $0.frame.width > 1000 && $0.frame.height > 300 }), let i = picture?(CGRect(x: w.frame.midX, y: 0, width: w.frame.width / 2, height: 640), 8, w.id, 1)?.takeRetainedValue() else { return print("no strip to photograph") }
        try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: name + ".png"))
    }
    static func run(_ taps: [Double]?, out: String? = nil) async {
        let end = Date.now + 1500
        while idle() < 4 { if .now > end { print("busy"); return }; await wait(250) }
        let home = CGEvent(source: nil)?.location ?? .zero
        defer { post(.mouseMoved, home) }
        if let taps {
            for (n, x) in taps.enumerated() {
                let before = Set(windows().map(\.id)), p = CGPoint(x: x, y: 16)
                post(.mouseMoved, p); await wait(120); post(.leftMouseDown, p); await wait(60); post(.leftMouseUp, p); await wait(1100)
                let new = windows().filter { !before.contains($0.id) && $0.frame.height > 30 }
                print("at \(Int(x)):", new.isEmpty ? "nothing" : new.map { "\($0.owner) layer \($0.layer) \($0.frame)" }.joined(separator: "; "), "| pointer", CGEvent(source: nil)?.location ?? .zero)
                if let out { photograph("tap-\(n)", in: out) }
                for down in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)?.post(tap: .cghidEventTap) }
                await wait(500)
                if let out { photograph("tap-\(n)-after", in: out) }
            }
            return
        }
        guard let dock = windows().first(where: { $0.owner == "Dock" && $0.layer == 20 }), let rect = WindowServer.dock else { print("no Dock"); return }
        // Anything drawn above its own place is a name.
        func speaks() -> Bool {
            guard let i = picture?(CGRect(x: rect.minX - 100, y: rect.minY - 64, width: rect.width + 200, height: 62), 8, dock.id, 1)?.takeRetainedValue() else { return false }
            let b = NSBitmapImageRep(cgImage: i)
            for y in stride(from: 0, to: b.pixelsHigh, by: 4) { for x in stride(from: 0, to: b.pixelsWide, by: 6) where (b.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 { return true } }
            return false
        }
        var stops = 0, named = 0
        func stop(_ what: String) async { await wait(220); stops += 1; if speaks() { named += 1; print("  a name:", what); post(.mouseMoved, CGPoint(x: rect.midX, y: 500)); await wait(350); if speaks() { print("    and it stays") } } }
        // Straight down onto each height, then along it.
        for y in [rect.minY - 8, rect.minY - 4, rect.minY - 2, rect.minY - 1, rect.minY, rect.minY + 1, rect.minY + 4, rect.midY, rect.maxY - 6, rect.maxY - 1] {
            for x in [rect.minX + 24, rect.midX, rect.maxX - 24] {
                post(.mouseMoved, CGPoint(x: x, y: rect.minY - 60)); await wait(30)
                post(.mouseMoved, CGPoint(x: x, y: y)); await wait(20); post(.mouseMoved, CGPoint(x: x + 2, y: y)); await stop("dropped at \(Int(x)), \(y - rect.minY) from its top")
            }
        }
        // In from the side, through the islands and the gaps.
        for y in [rect.minY + 2, rect.midY, rect.maxY - 3] {
            for x in stride(from: rect.minX - 200, to: rect.maxX + 60, by: 6) { post(.mouseMoved, CGPoint(x: x, y: y)); await wait(8) }
            await stop("along \(y - rect.minY) from its top")
        }
        for w in windows() where w.frame.maxY > 900 && w.layer > 0 { print("  window", w.owner, w.layer, w.frame) }
        print("pointer really moved:", abs((CGEvent(source: nil)?.location.y ?? 0) - home.y) > 0, "| the Dock named an app at \(named) of \(stops) stops")
    }
}
