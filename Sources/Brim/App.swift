import AppKit
import SwiftUI

@main enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_: Notification) {
        // Two islands would fight over one notch.
        if !Demo.isOn, let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != .current }) { return NSApp.terminate(nil) }

        Theme.shared.start()
        Panel.shared.show()
        System.shared.start()
        Island.shared.warm()
        if Demo.isOn { return Demo.run() }

        Agenda.shared.start()
        Weather.shared.refresh()
        Media.shared.start()
        Switcher.shared.start()
        Search.shared.start()
        Island.shared.connect()
        HotKey.install()
        if !Prefs.shared.welcomed {
            Task { try? await Task.sleep(for: .seconds(0.8)); Island.shared.show(.welcome) }
        }
    }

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
        Switcher.shared.demo()
        let words = ["term", "18% of 240", "Gym Fri 7am", "zzzzqqq", "a", "timer 10 min", ""]
        var wrong = 0, name = ""
        let runs = 60
        for run in 1...runs {
            for _ in 0..<Int.random(in: 1...3) {
                switch Int.random(in: 0..<7) {
                case 0, 1: name = "search"; if island.surface != .search { island.toggleSearch() }; search.query = words.randomElement()!
                case 2: name = "tab"; island.open(Tab.allCases.randomElement()!)
                case 3: name = "switcher"; island.show(.switcher)
                case 4: name = "drop"; island.show(.drop)
                case 5: name = "notice"; island.show(.rest); island.announce(.added("Copied 43.2"))
                default: name = "rest"; island.show(.rest)
                }
                if Bool.random() { try? await Task.sleep(for: .milliseconds(Int.random(in: 5...120))) }
            }
            try? await Task.sleep(for: .milliseconds(650))
            let want = island.size, have = SlabView.latest?.bounds.size ?? .zero
            if abs(want.width - have.width) > 1 || abs(want.height - have.height) > 1 { wrong += 1; print("run \(run) \(name): drawn \(have), should be \(want)") }
        }
        print("\(runs - wrong) of \(runs) settled at the right size")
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
            print(name.padding(toLength: 18, withPad: " ", startingAt: 0), String(format: "%6.2f ms  (cpu %5.2f)", Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000, cpu() - c))
        }
        func rest(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        Switcher.shared.demo()
        for round in 1...2 {
            print("-- round \(round)")
            time("open") { island.open(.today) }; await rest(0.9)
            for t in [Tab.shelf, .controls, .paintings, .settings, .today] { time("tab " + t.rawValue) { island.open(t) }; await rest(0.6) }
            // Changed its mind halfway: the shape has to turn round without a jump.
            time("close") { island.close() }; await rest(0.12); time("reopen") { island.open(.today) }; await rest(0.12); time("close again") { island.close() }; await rest(0.7)
            time("search") { island.toggleSearch() }; await rest(0.4)
            for q in ["t", "te", "ter", "term"] { time("  type " + q) { Search.shared.query = q }; await rest(0.09) }
            await rest(0.4); time("search closes") { island.close() }; await rest(0.5)
            time("switcher") { island.show(.switcher) }; await rest(0.3)
            for _ in 0..<3 { time("  next") { Switcher.shared.move(1) }; await rest(0.12) }
            time("switcher closes") { island.show(.rest) }; await rest(0.6)
        }
        fflush(stdout)
        NSApp.terminate(nil)
    }

    static func run() {
        Weather.shared.demo(); Agenda.shared.demo(); Todos.shared.demo(); Shelf.shared.demo()
        let island = Island.shared
        if arguments.contains("--music") || surface == "music" { Media.shared.demo() }
        if arguments.contains("--timer") || surface == "timer" { Countdown.shared.start(seconds: 754, label: "Tea") }
        let query = value("--query") ?? "18% of 240"
        Task {
            if surface == "search" || surface == "tour" { await Search.shared.prepareForDemo() }
            try? await Task.sleep(for: .seconds(1))
            switch surface {
            case "search": island.show(.search); Search.shared.query = query
            case "switcher": Switcher.shared.demo(); island.show(.switcher)
            case "drop": island.show(.drop)
            case "welcome": island.show(.welcome)
            case "song": Media.shared.demo(); island.announce(.song)
            case "power": island.announce(.power(charging: true, level: 66))
            case "tour": await tour()
            case "check": await check()
            case "front":
                // Raises one window of another app, to test the switcher.
                Switcher.bringForward(Win(window: UInt32(value("--window") ?? "") ?? 0, pid: pid_t(value("--pid") ?? "") ?? 0, title: "", app: "", path: ""))
                try? await Task.sleep(for: .seconds(0.4)); NSApp.terminate(nil)
            case "keys":
                island.toggleSearch(); try? await Task.sleep(for: .seconds(0.5)); print("search has keyboard:", Panel.shared.isKeyWindow, Panel.shared.firstResponder is NSText)
                island.close(); try? await Task.sleep(for: .seconds(0.6)); print("after closing:", Panel.shared.isKeyWindow); NSApp.terminate(nil)
            case let s?: if let tab = Tab(rawValue: s) { island.open(tab) }
            case nil: break
            }
        }
    }
}
