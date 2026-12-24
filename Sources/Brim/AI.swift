import AppKit
import Observation
import SwiftUI

/// How much of Claude and Codex has been used, read from the logs both keep on this Mac.
///
/// It looks at nothing but token counts and limits, asks for no password, and sends nothing. Codex writes its limits
/// down. Claude writes one down only when it is reached; from that Brim knows what a full window looks like for you,
/// and can say how full this one is.
@Observable final class AIUsage {
    static let shared = AIUsage()
    struct Window: Equatable, Sendable { var used: Double?, resets: Date?, spent = 0.0, tokens = 0 }
    struct Tool: Equatable, Sendable { var short = Window(), week = Window(), days = [Double](repeating: 0, count: 7), model = "", seen: Date? }
    private(set) var claude = Tool()
    private(set) var codex = Tool()
    private(set) var ready = false
    @ObservationIgnored private let reader = Reader()
    @ObservationIgnored private var asked = Date.distantPast

    func refresh(force: Bool = false) {
        guard !Demo.isOn, force || asked.timeIntervalSinceNow < -45 else { return }
        asked = .now
        Task {
            let (a, b) = await reader.read()
            withAnimation(Motion.settle) {
                if a != claude { claude = a }
                if b != codex { codex = b }
                ready = true
            }
        }
    }

    /// When the window runs out if things go on like this. Nothing if it lasts until it resets.
    static func runsOut(_ w: Window, length: Double) -> Double? {
        guard let used = w.used, let resets = w.resets, used > 0.05, used < 1 else { return nil }
        let left = resets.timeIntervalSinceNow, gone = length - left
        guard gone > 600, left > 0 else { return nil }
        let t = (1 - used) / (used / gone)
        return t < left ? t : nil
    }

    func demo() {
        claude = Tool(short: Window(used: 0.34, resets: .now + 8000, spent: 18.2, tokens: 21_400_000), week: Window(used: 0.58, resets: .now + 300_000, spent: 142, tokens: 180_000_000), days: [7, 10, 12, 16, 13, 9, 5], model: "Opus", seen: .now)
        codex = Tool(short: Window(used: 0.46, resets: .now + 9000), week: Window(used: 0.61, resets: .now + 250_000), days: [3, 5, 2, 8, 6, 4, 7], model: "", seen: .now)
        ready = true
    }

    // MARK: Reading

    /// Remembers how far it has read, so a second look costs next to nothing.
    actor Reader {
        private struct Use { let at: Double, cost: Double, tokens: Int }
        private struct Stop { let at: Double, resets: Double, isWeek: Bool }
        private var uses: [String: Use] = [:], stops: [Stop] = [], places: [String: UInt64] = [:], model = "", modelAt = 0.0
        private var limits: (at: Double, short: Window, week: Window)?, codexUses: [Use] = [], codexSeen = 0.0

        private struct Line: Decodable {
            struct Message: Decodable { struct Usage: Decodable { var input_tokens: Int?, output_tokens: Int?, cache_creation_input_tokens: Int?, cache_read_input_tokens: Int? }; var id: String?, model: String?, usage: Usage? }
            struct Failure: Decodable { struct Info: Decodable { var resetsAt: Double?, rateLimitType: String?, status: String? }; var rate_limit_info: Info? }
            var timestamp: String?, requestId: String?, message: Message?, apiErrorParams: Failure?
        }
        private struct CodexLine: Decodable {
            struct Payload: Decodable {
                struct Limits: Decodable { struct One: Decodable { var used_percent: Double?, window_minutes: Double?, resets_at: Double?, resets_in_seconds: Double? }; var primary: One?, secondary: One? }
                struct Info: Decodable { struct Total: Decodable { var total_tokens: Int? }; var last_token_usage: Total? }
                var rate_limits: Limits?, info: Info?
            }
            var timestamp: String?, payload: Payload?
        }

        func read() -> (Tool, Tool) {
            let home = NSHomeDirectory(), since = Date.now.addingTimeInterval(-8 * 86400)
            let markUse = Data("\"usage\"".utf8), markStop = Data("rate_limit_info".utf8), markLimits = Data("rate_limits".utf8), markTokens = Data("token_count".utf8)
            for path in Self.logs(in: home + "/.claude/projects", since: since) {
                eachNewLine(path) { line in
                    let stop = line.range(of: markStop) != nil
                    guard stop || line.range(of: markUse) != nil, let l = try? JSONDecoder().decode(Line.self, from: line), let at = l.timestamp.flatMap(Self.time) else { return }
                    if stop, let i = l.apiErrorParams?.rate_limit_info, i.status == "rejected", let r = i.resetsAt { stops.append(Stop(at: at, resets: r, isWeek: i.rateLimitType != "five_hour")); return }
                    guard let m = l.message, let u = m.usage, let id = m.id, let name = m.model, name.hasPrefix("claude") else { return }
                    let a = u.input_tokens ?? 0, b = u.output_tokens ?? 0, c = u.cache_creation_input_tokens ?? 0, d = u.cache_read_input_tokens ?? 0
                    // What the same tokens cost through the API, which is roughly how the plans weigh them.
                    let rate = name.contains("haiku") ? 1.0 : name.contains("sonnet") ? 3.0 : name.contains("fable") ? 10.0 : 5.0
                    let cost = (Double(a) + 5 * Double(b) + 1.25 * Double(c) + 0.1 * Double(d)) * rate / 1e6
                    // One answer is logged several times while it grows; the last one counts.
                    uses[id] = Use(at: at, cost: cost, tokens: a + b + c + d)
                    if at > modelAt { modelAt = at; model = ["Opus", "Sonnet", "Haiku", "Fable"].first { name.contains($0.lowercased()) } ?? "" }
                }
            }
            for path in Self.logs(in: home + "/.codex/sessions", since: since) {
                eachNewLine(path) { line in
                    guard line.range(of: markLimits) != nil || line.range(of: markTokens) != nil, let l = try? JSONDecoder().decode(CodexLine.self, from: line), let at = l.timestamp.flatMap(Self.time) else { return }
                    codexSeen = max(codexSeen, at)
                    if let t = l.payload?.info?.last_token_usage?.total_tokens { codexUses.append(Use(at: at, cost: Double(t) / 1e6, tokens: t)) }
                    guard let r = l.payload?.rate_limits, at > limits?.at ?? 0 else { return }
                    func window(_ o: CodexLine.Payload.Limits.One?) -> Window {
                        guard let o else { return Window() }
                        let resets = o.resets_at ?? o.resets_in_seconds.map { at + $0 }
                        return Window(used: o.used_percent.map { $0 / 100 }, resets: resets.map { Date(timeIntervalSince1970: $0) })
                    }
                    let both = [r.primary, r.secondary].compactMap { $0 }, short = both.first { ($0.window_minutes ?? 0) < 1500 }, week = both.first { ($0.window_minutes ?? 0) >= 1500 }
                    limits = (at, window(short), window(week))
                }
            }
            return (claude(), codex())
        }

        private func claude() -> Tool {
            let now = Date.now.timeIntervalSince1970, all = uses.values.filter { $0.at > now - 8 * 86400 }.sorted { $0.at < $1.at }
            var t = Tool(); t.model = model; t.seen = modelAt > 0 ? Date(timeIntervalSince1970: modelAt) : nil
            t.days = Self.days(all.map { ($0.at, $0.cost) })
            // A window opens on the hour of the first message and lasts five hours; the next opens with the next message after that.
            var start = 0.0
            for u in all where u.at >= start + 18000 { start = stops.last { !$0.isWeek && $0.resets > u.at && $0.resets - 18000 <= u.at }.map { $0.resets - 18000 } ?? (u.at / 3600).rounded(.down) * 3600 }
            func spent(_ a: Double, _ b: Double) -> (Double, Int) { all.reduce(into: (0.0, 0)) { if $1.at >= a, $1.at < b { $0.0 += $1.cost; $0.1 += $1.tokens } } }
            if start + 18000 > now {
                let s = spent(start, now + 60)
                t.short = Window(used: nil, resets: Date(timeIntervalSince1970: start + 18000), spent: s.0, tokens: s.1)
                // What was used in the windows that filled up. The largest is the closest to the real size.
                let full = stops.filter { !$0.isWeek }.map { spent($0.resets - 18000, $0.at + 1).0 }.filter { $0 > 0.5 }.max()
                if let full { t.short.used = min(0.99, s.0 / full) }
                if let s = stops.last(where: { !$0.isWeek }), s.resets > now, s.at > start { t.short.used = 1; t.short.resets = Date(timeIntervalSince1970: s.resets) }
            }
            let w = spent(now - 7 * 86400, now + 60)
            t.week = Window(used: nil, resets: nil, spent: w.0, tokens: w.1)
            if let s = stops.last(where: \.isWeek), s.resets > now { t.week.used = 1; t.week.resets = Date(timeIntervalSince1970: s.resets) }
            return t
        }
        private func codex() -> Tool {
            var t = Tool()
            t.seen = codexSeen > 0 ? Date(timeIntervalSince1970: codexSeen) : nil
            t.days = Self.days(codexUses.map { ($0.at, $0.cost) })
            if let l = limits {
                t.short = l.short; t.week = l.week
                // A window that has reset since is empty again.
                if let r = t.short.resets, r < .now { t.short = Window(used: 0) }
                if let r = t.week.resets, r < .now { t.week = Window(used: 0) }
            }
            return t
        }

        /// The last seven days, today last.
        private static func days(_ u: [(Double, Double)]) -> [Double] {
            let today = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
            var out = [Double](repeating: 0, count: 7)
            for (at, cost) in u { let n = 6 - Int(((today + 86400 - at) / 86400).rounded(.down)); if (0..<7).contains(n) { out[n] += cost } }
            return out
        }
        private static func time(_ s: String) -> Double? { (try? Date(s, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))?.timeIntervalSince1970 ?? (try? Date(s, strategy: .iso8601))?.timeIntervalSince1970 }
        private static func logs(in folder: String, since: Date) -> [String] {
            guard let e = FileManager.default.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { return [] }
            return e.compactMap { ($0 as? URL).flatMap { $0.pathExtension == "jsonl" && ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) > since ? $0.path : nil } }
        }
        /// Hands over each whole line added since the last look, a few megabytes at a time.
        private func eachNewLine(_ path: String, _ use: (Data) -> Void) {
            guard let f = FileHandle(forReadingAtPath: path) else { return }
            defer { try? f.close() }
            var at = places[path] ?? 0
            guard let end = try? f.seekToEnd(), end != at else { return }
            if end < at { at = 0 }
            try? f.seek(toOffset: at)
            var rest = Data()
            while true {
                let more = autoreleasepool { (try? f.read(upToCount: 4 << 20)) ?? nil }
                guard let more, !more.isEmpty else { break }
                rest.append(more)
                guard let last = rest.lastIndex(of: 10) else { continue }
                autoreleasepool { for l in rest[rest.startIndex...last].split(separator: 10) { use(Data(l)) } }
                at += UInt64(rest.distance(from: rest.startIndex, to: last) + 1)
                rest = Data(rest[rest.index(after: last)...])
            }
            places[path] = at
        }
    }
}
