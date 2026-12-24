import AppKit
import Observation
import SwiftUI

/// Which apps the day went to. Brim counts for itself, from when it runs: no permission, and nothing leaves this Mac.
@Observable final class ScreenTime {
    static let shared = ScreenTime()
    /// Seconds per app, per day.
    private(set) var days: [String: [String: Double]] = Disk.load([String: [String: Double]].self, "screentime") ?? [:]
    @ObservationIgnored private var app: String?
    @ObservationIgnored private var since = Date.now
    @ObservationIgnored private var saved = Date.now
    @ObservationIgnored private var asleep = false

    static func key(_ d: Date) -> String { d.formatted(.iso8601.year().month().day()) }
    var today: Double { (days[Self.key(.now)] ?? [:]).values.reduce(0, +) }
    var top: [(path: String, seconds: Double)] { (days[Self.key(.now)] ?? [:]).map { ($0, $1) }.sorted { $0.1 > $1.1 } }
    /// The last seven days, today last.
    var week: [Double] { (0..<7).map { n in (days[Self.key(Calendar.current.date(byAdding: .day, value: n - 6, to: .now)!)] ?? [:]).values.reduce(0, +) } }

    func start() {
        app = NSWorkspace.shared.frontmostApplication?.bundleURL?.path
        let c = NSWorkspace.shared.notificationCenter
        c.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
            let p = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleURL?.path
            MainActor.assumeIsolated { ScreenTime.shared.count(); ScreenTime.shared.app = p }
        }
        for (name, off) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.sessionDidResignActiveNotification, true), (NSWorkspace.screensDidWakeNotification, false), (NSWorkspace.sessionDidBecomeActiveNotification, false)] {
            c.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { ScreenTime.shared.count(); ScreenTime.shared.asleep = off } }
        }
        let t = Timer(timeInterval: 20, repeats: true) { _ in MainActor.assumeIsolated { ScreenTime.shared.count() } }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
    }
    private func count() {
        let spent = Date.now.timeIntervalSince(since)
        since = .now
        // Nobody there for three minutes is a break.
        let quiet = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        guard let app, !asleep, spent > 0, spent < 60, quiet < 180 else { return }
        days[Self.key(.now), default: [:]][app, default: 0] += spent
        if saved.timeIntervalSinceNow < -60 {
            saved = .now
            if days.count > 30 { for k in days.keys.sorted().dropLast(30) { days[k] = nil } }
            save()
        }
    }
    func save() { Disk.save(days, "screentime") }
    static func words(_ s: Double) -> String { let m = Int(s / 60); if m >= 2880 { return "\(m / 1440) days" }; return m < 60 ? "\(m)m" : "\(m / 60)h \(m % 60)m" }

    func demo() {
        let apps = [("/Applications/Brave Browser.app", 5340.0), ("/System/Applications/Notes.app", 4740), ("/System/Library/CoreServices/Finder.app", 3660), ("/System/Applications/Calendar.app", 840), ("/System/Applications/Music.app", 480)]
        for n in 0..<7 { days[Self.key(Calendar.current.date(byAdding: .day, value: n - 6, to: .now)!)] = Dictionary(uniqueKeysWithValues: apps.map { ($0.0, $0.1 * (n == 6 ? 1 : 0.8 + 0.13 * Double(n % 4))) }) }
    }
}

/// What is listening on this Mac: dev servers, mostly, and the one still running from last week.
@Observable final class Ports {
    static let shared = Ports()
    struct Server: Identifiable, Equatable, Sendable { let port: Int, pid: Int32, name: String; var folder = ""; var id: Int { port } }
    private(set) var servers: [Server] = []
    @ObservationIgnored private var watching = false

    func start() {
        let t = Timer(timeInterval: 12, repeats: true) { _ in MainActor.assumeIsolated { if Prefs.shared.row.contains(.ports) { Ports.shared.refresh() } } }
        t.tolerance = 4
        RunLoop.main.add(t, forMode: .common)
        refresh()
    }
    func refresh() {
        guard !Demo.isOn else { return }
        Task { let s = await Self.read(); if s != servers { withAnimation(Motion.settle) { servers = s } } }
    }
    func open(_ s: Server) { if let u = URL(string: "http://localhost:\(s.port)") { NSWorkspace.shared.open(u) }; Island.shared.close() }
    /// Asks it to stop, the way Control-C does.
    func stop(_ s: Server) { guard !Demo.isOn else { return }; kill(s.pid, SIGINT); Task { try? await Task.sleep(for: .milliseconds(700)); refresh() } }

    @concurrent private static func read() async -> [Server] {
        let mine = getuid(), text = run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-a", "-u", "\(mine)", "-F", "pcn"])
        var out: [Int: Server] = [:], pid: Int32 = 0, name = ""
        for l in text.split(separator: "\n") {
            let v = l.dropFirst()
            switch l.first {
            case "p": pid = Int32(v) ?? 0
            case "c": name = String(v)
            case "n": if let port = v.split(separator: ":").last.flatMap({ Int($0) }), (1024..<49152).contains(port), !quiet.contains(where: name.hasPrefix) { out[port] = Server(port: port, pid: pid, name: name) }
            default: break
            }
        }
        // Where each was started says more than what runs it.
        let pids = Set(out.values.map(\.pid)).map(String.init).joined(separator: ",")
        guard !pids.isEmpty else { return [] }
        var folders: [Int32: String] = [:]
        for l in run("/usr/sbin/lsof", ["-a", "-p", pids, "-d", "cwd", "-F", "pn"]).split(separator: "\n") {
            if l.first == "p" { pid = Int32(l.dropFirst()) ?? 0 } else if l.first == "n" { folders[pid] = String(l.dropFirst()) }
        }
        return out.values.map { var s = $0; let f = folders[s.pid] ?? ""; s.folder = f == "/" ? "" : (f as NSString).lastPathComponent; return s }.sorted { $0.port < $1.port }
    }
    /// Parts of macOS and of everyday apps, which are no one's project.
    nonisolated private static let quiet = ["rapportd", "ControlCe", "identitys", "sharingd", "Brave", "Google", "Spotify", "WhatsApp", "figma_age", "Cursor", "Code\\x20", "T3\\x20", "Claude", "Discord", "Slack"]
    nonisolated private static func run(_ path: String, _ arguments: [String]) -> String {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: path); p.arguments = arguments; p.standardOutput = out; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let d = (try? out.fileHandleForReading.readToEnd()) ?? nil
        p.waitUntilExit()
        return String(decoding: d ?? Data(), as: UTF8.self)
    }
    func demo() { servers = [Server(port: 3000, pid: 1, name: "node", folder: "storefront"), Server(port: 5173, pid: 2, name: "vite", folder: "design-system"), Server(port: 8080, pid: 3, name: "python3", folder: "api")] }
}

/// Colours picked from the screen, for whoever is designing. The system's own loupe does the picking.
@Observable final class Swatches {
    static let shared = Swatches()
    struct Swatch: Codable, Equatable, Identifiable { let r: Double, g: Double, b: Double; var id: String { hex }
        var hex: String { "#" + [r, g, b].map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined() }
        var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
        private var linear: [Double] { [r, g, b].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) } }
        var luminance: Double { let l = linear; return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2] }
        /// Contrast with white or black text on it, as WCAG counts it.
        func contrast(white: Bool) -> Double { white ? 1.05 / (luminance + 0.05) : (luminance + 0.05) / 0.05 }
        func text(_ f: Format) -> String {
            let v = [r, g, b].map { Int(($0 * 255).rounded()) }
            switch f {
            case .hex: return hex
            case .rgb: return "rgb(\(v[0]) \(v[1]) \(v[2]))"
            case .hsl:
                let c = NSColor(srgbRed: r, green: g, blue: b, alpha: 1), hi = max(r, g, b), lo = min(r, g, b), l = (hi + lo) / 2, s = hi == lo ? 0 : (hi - lo) / (1 - abs(2 * l - 1))
                return "hsl(\(Int((c.hueComponent * 360).rounded())) \(Int((s * 100).rounded()))% \(Int((l * 100).rounded()))%)"
            case .oklch:
                let n = linear
                let a = cbrt(0.4122214708 * n[0] + 0.5363325363 * n[1] + 0.0514459929 * n[2]), b = cbrt(0.2119034982 * n[0] + 0.6806995451 * n[1] + 0.1073969566 * n[2]), c = cbrt(0.0883024619 * n[0] + 0.2817188376 * n[1] + 0.6299787005 * n[2])
                let l = 0.2104542553 * a + 0.793617785 * b - 0.0040720468 * c, x = 1.9779984951 * a - 2.428592205 * b + 0.4505937099 * c, y = 0.0259040371 * a + 0.7827717662 * b - 0.808675766 * c
                let ch = (x * x + y * y).squareRoot(), h = ch < 0.0005 ? 0 : (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
                return String(format: "oklch(%.1f%% %.3f %.0f)", l * 100, ch, h)
            case .swift: return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", r, g, b)
            }
        }
    }
    enum Format: String, CaseIterable, Identifiable { case hex, rgb, hsl, oklch, swift; var id: String { rawValue }; var name: String { self == .swift ? "SwiftUI" : rawValue.uppercased() } }

    private(set) var all: [Swatch] = Disk.load([Swatch].self, "colours") ?? [] { didSet { Disk.save(all, "colours") } }
    var chosen = 0
    @ObservationIgnored private let sampler = NSColorSampler()
    var now: Swatch? { all.indices.contains(chosen) ? all[chosen] : all.first }

    func pick() {
        Island.shared.show(.rest)
        sampler.show { c in
            guard let c = c?.usingColorSpace(.sRGB) else { return }
            let s = Swatch(r: c.redComponent, g: c.greenComponent, b: c.blueComponent)
            MainActor.assumeIsolated {
                let me = Swatches.shared
                me.all = Array(([s] + me.all.filter { $0 != s }).prefix(14)); me.chosen = 0
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s.hex, forType: .string)
                Island.shared.announce(.added("Copied \(s.hex)"))
            }
        }
    }
    func demo() { all = [(0.36, 0.55, 0.95), (0.96, 0.76, 0.27), (0.13, 0.2, 0.42), (0.85, 0.42, 0.31), (0.42, 0.72, 0.52), (0.93, 0.91, 0.85), (0.55, 0.4, 0.78), (0.1, 0.1, 0.12)].map { Swatch(r: $0.0, g: $0.1, b: $0.2) } }
}
