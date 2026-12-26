import AppKit
import Observation
import SwiftUI

// MARK: Now playing

/// Whatever is playing, in any app or browser tab. macOS tells only its own programs, so the system's perl asks for Brim
/// (see Support/nowplaying.m), and writes a line whenever something changes. Nothing is polled.
@Observable final class Music {
    static let shared = Music()
    struct Song: Equatable { var title: String, artist: String, app: String, duration: Double }
    private(set) var song: Song?
    private(set) var art: NSImage?
    /// Changes with the picture, to cross from one to the next.
    private(set) var artID = 0
    private(set) var isPlaying = false
    @ObservationIgnored private var elapsed = 0.0
    @ObservationIgnored private var at = Date.now
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var input: FileHandle?
    @ObservationIgnored private var failures = 0

    func position(_ d: Date = .now) -> Double { min(song?.duration ?? 0, max(0, elapsed + (isPlaying ? d.timeIntervalSince(at) / Demo.slow : 0))) }

    func start() {
        guard !Demo.isOn, process == nil, let lib = Bundle.main.url(forResource: "nowplaying", withExtension: "dylib") else { return }
        let p = Process(), out = Pipe(), in_ = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", "use DynaLoader; my $l = DynaLoader::dl_load_file($ARGV[0], 0) or exit 1; my $s = DynaLoader::dl_find_symbol($l, 'brim_now_playing') or exit 1; DynaLoader::dl_install_xsub('main::go', $s); go();", lib.path]
        p.standardOutput = out; p.standardInput = in_; p.standardError = FileHandle.nullDevice
        let lines = Lines()
        out.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            for l in lines.take(d) { if let n = try? JSONDecoder().decode(News.self, from: l) { Task { @MainActor in Music.shared.hear(n) } } }
        }
        p.terminationHandler = { _ in Task { @MainActor in Music.shared.ended() } }
        guard (try? p.run()) != nil else { return }
        process = p; input = in_.fileHandleForWriting
    }
    /// It may stop when macOS changes something. Try a few times, then let it be.
    private func ended() {
        process = nil; input = nil
        song = nil; art = nil; isPlaying = false; failures += 1
        guard failures < 4 else { return }
        Task { try? await Task.sleep(for: .seconds(10 * failures)); start() }
    }
    /// Collects bytes until there is a whole line. Called by one queue only.
    private nonisolated final class Lines: @unchecked Sendable {
        private var rest = Data()
        func take(_ d: Data) -> [Data] {
            rest.append(d)
            var out: [Data] = []
            while let i = rest.firstIndex(of: 10) { out.append(rest[rest.startIndex..<i]); rest = Data(rest[(i + 1)...]) }
            return out
        }
    }
    private nonisolated struct News: Decodable, Sendable { let title: String?, artist: String?, app: String?, duration: Double?, elapsed: Double?, at: Double?, playing: Bool?, art: Data? }

    private func hear(_ n: News) {
        guard let title = n.title else { if song != nil { withAnimation(Motion.settle) { song = nil; art = nil; isPlaying = false } }; return }
        let new = Song(title: title, artist: n.artist ?? "", app: n.app ?? "", duration: n.duration ?? 0), other = new.title != song?.title || new.artist != song?.artist
        elapsed = n.elapsed ?? 0; at = n.at.map { Date(timeIntervalSince1970: $0) } ?? .now
        withAnimation(Motion.settle) {
            if new != song { song = new }
            if (n.playing ?? false) != isPlaying { isPlaying = n.playing ?? false }
            if let d = n.art, let i = NSImage(data: d) { art = Self.small(i); artID += 1 } else if other, art != nil { art = nil; artID += 1 }
        }
    }
    /// Covers come large. This is as big as Brim ever shows one.
    private static func small(_ i: NSImage) -> NSImage {
        let s = i.size, k = 200 / max(1, min(s.width, s.height))
        guard k < 1, let c = i.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return i }
        let z = CGSize(width: s.width * k, height: s.height * k)
        return NSImage(size: z, flipped: false) { NSGraphicsContext.current?.cgContext.interpolationQuality = .high; NSGraphicsContext.current?.cgContext.draw(c, in: $0); return true }
    }

    // MARK: Doing something about it
    private func say(_ s: String) { guard !Demo.isOn else { return }; try? input?.write(contentsOf: Data((s + "\n").utf8)) }
    func toggle() { elapsed = position(); at = .now; withAnimation(Motion.settle) { isPlaying.toggle() }; say("2") }
    func next() { say("4") }
    func previous() { say("5") }
    func seek(_ t: Double) { elapsed = t; at = .now; say("s\(t)") }
    func openApp() {
        guard let id = song?.app, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: u, configuration: .init()); Island.shared.close()
    }
    func demo() {
        song = Song(title: "La mer", artist: "Claude Debussy", app: "com.apple.Music", duration: 541); isPlaying = true; elapsed = 205; at = .now
        art = (Demo.value("--cover").map { URL(fileURLWithPath: $0) } ?? Demo.wallpaper).flatMap { NSImage(contentsOf: $0) }.map(Self.small)
    }
}

// MARK: Focus

/// Rounds of work with a break between them. The clock itself is the pill's countdown.
@Observable final class Focus {
    static let shared = Focus()
    /// Minutes of work, by day.
    private(set) var days: [String: Double] = Disk.load([String: Double].self, "focus") ?? [:]
    var length: Int = Disk.load(Int.self, "focus-length") ?? 25 { didSet { Disk.save(length, "focus-length") } }
    var rest: Int { length >= 45 ? 10 : 5 }
    /// Rounds finished since the last long pause.
    private(set) var rounds = 0
    @ObservationIgnored private var lastAt = Date.distantPast

    var today: Double { days[ScreenTime.key(.now)] ?? 0 }
    var week: [Double] { (0..<7).map { n in days[ScreenTime.key(Calendar.current.date(byAdding: .day, value: n - 6, to: .now)!)] ?? 0 } }
    var isWorking: Bool { Countdown.shared.run?.isFocus == true }
    var isResting: Bool { Countdown.shared.run?.label == Self.pause }
    static let pause = "Break"

    func begin() { if lastAt.timeIntervalSinceNow < -5400 { rounds = 0 }; Countdown.shared.start(seconds: length * 60, focus: true) }
    func takeBreak() { Countdown.shared.start(seconds: (rounds > 0 && rounds % 4 == 0 ? 15 : rest) * 60, label: Self.pause) }
    /// Work done counts, whether or not the round was finished.
    func count(_ r: Countdown.Run, left: Double) {
        guard r.isFocus else { return }
        let done = (r.total - left) / 60
        guard done >= 1 else { return }
        lastAt = .now
        if left < 1 { rounds += 1 }
        withAnimation(Motion.settle) { days[ScreenTime.key(.now), default: 0] += done }
        if days.count > 60 { for k in days.keys.sorted().dropLast(60) { days[k] = nil } }
        Disk.save(days, "focus")
    }
    func demo() { for (n, v) in [50.0, 75, 25, 100, 0, 125, 75].enumerated() { days[ScreenTime.key(Calendar.current.date(byAdding: .day, value: n - 6, to: .now)!)] = v }; rounds = 3 }
}

// MARK: Notes

/// One page that is always there. Saved as you type.
@Observable final class Notes {
    static let shared = Notes()
    var text: String = Disk.load(String.self, "note") ?? "" { didSet { if text != oldValue { later() } } }
    @ObservationIgnored private var saving: Task<Void, Never>?
    /// The first line with something on it.
    var first: String { text.split(separator: "\n").lazy.map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? "" }
    private func later() { saving?.cancel(); saving = Task { try? await Task.sleep(for: .milliseconds(500)); if !Task.isCancelled { save() } } }
    func save() { Disk.save(text, "note") }
    func demo() { text = "Ideas for the spring window\n\nPaper birds, hung low\nWarm light from the left\nAsk Maya about the blue glass" }
}
