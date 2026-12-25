import Foundation

/// Contests to come and days in a row, read from what LeetCode and Codeforces tell anyone who asks.
public enum Coding {
    public enum Site: String, Codable, Sendable, CaseIterable { case leetcode, codeforces
        public var name: String { self == .leetcode ? "LeetCode" : "Codeforces" }
    }
    public struct Contest: Codable, Equatable, Identifiable, Sendable {
        public let site: Site, title: String, start: Date, length: TimeInterval, link: URL
        public var id: URL { link }
        public var end: Date { start + length }
        public init(site: Site, title: String, start: Date, length: TimeInterval, link: URL) { self.site = site; self.title = title; self.start = start; self.length = length; self.link = link }
        /// For the bar, where there is little room: "Weekly 534", "Round 1144".
        public var short: String {
            var s = title.replacing("Codeforces ", with: "").replacing(" Contest ", with: " ")
            if let p = s.firstIndex(of: "("), p != s.startIndex { s = String(s[..<p]) }
            return s.trimmingCharacters(in: .whitespaces)
        }
    }

    // MARK: Contests

    /// Nil when the answer is not one, which is something else than no contests.
    public static func leetcode(_ data: Data) -> [Contest]? {
        struct Answer: Decodable { struct Body: Decodable { let topTwoContests: [One] }; struct One: Decodable { let title: String, titleSlug: String, startTime: Double, duration: Double }; let data: Body }
        return (try? JSONDecoder().decode(Answer.self, from: data))?.data.topTwoContests.compactMap { c in
            guard isPlain(c.titleSlug), let u = URL(string: "https://leetcode.com/contest/\(c.titleSlug)/") else { return nil }
            return Contest(site: .leetcode, title: c.title, start: Date(timeIntervalSince1970: c.startTime), length: c.duration, link: u)
        }
    }
    /// Codeforces sends every contest there ever was. Only those that are on or to come are kept.
    public static func codeforces(_ data: Data) -> [Contest]? {
        struct Answer: Decodable { struct One: Decodable { let id: Int, name: String, phase: String, durationSeconds: Double, startTimeSeconds: Double? }; let status: String, result: [One] }
        guard let a = try? JSONDecoder().decode(Answer.self, from: data), a.status == "OK" else { return nil }
        return a.result.compactMap { c in
            guard c.phase == "BEFORE" || c.phase == "CODING", let s = c.startTimeSeconds, let u = URL(string: "https://codeforces.com/contests/\(c.id)") else { return nil }
            return Contest(site: .codeforces, title: c.name, start: Date(timeIntervalSince1970: s), length: c.durationSeconds, link: u)
        }
    }
    /// Those that are not over, soonest first.
    public static func coming(_ all: [Contest], now: Date) -> [Contest] { all.filter { $0.end > now }.sorted { ($0.start, $0.title) < ($1.start, $1.title) } }

    /// "now", "12 min", "14 h", "3 days".
    public static func wait(until d: Date, from now: Date) -> String {
        let minutes = Int((d.timeIntervalSince(now) / 60).rounded(.up))
        return switch minutes { case ...0: "now"; case ..<60: "\(minutes) min"; case ..<(48 * 60): "\(minutes / 60) h"; default: "\(minutes / 1440) days" }
    }
    public static func length(_ s: TimeInterval) -> String {
        let m = Int(s / 60)
        if m >= 2880 { return "\(m / 1440) days" }
        return m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min"
    }

    /// Minutes before the start: while there is still time to register, for Codeforces closes that some five minutes before,
    /// and when it is about to begin.
    public static let marks = [5, 15]
    public struct Reminder: Equatable, Sendable { public let contest: Contest, minutes: Int, key: String }
    /// The one to give now, if there is one. `told` are the keys of those already given. One that could not be given in its
    /// minute is still due after it, until the next mark or the start.
    public static func reminder(_ all: [Contest], now: Date, told: Set<String>) -> Reminder? {
        for c in coming(all, now: now) where c.start > now {
            let minutes = Int((c.start.timeIntervalSince(now) / 60).rounded(.up))
            guard let mark = marks.first(where: { minutes <= $0 }) else { continue }
            // A contest that is moved to another time is announced anew.
            let key = "\(c.id)-\(Int(c.start.timeIntervalSince1970))-\(mark)"
            if !told.contains(key) { return Reminder(contest: c, minutes: minutes, key: key) }
        }
        return nil
    }

    // MARK: Days in a row

    /// Days are counted since 1970 in UTC, for that is when a day ends on LeetCode, wherever you are.
    public static func day(_ d: Date) -> Int { Int((d.timeIntervalSince1970 / 86400).rounded(.down)) }
    /// "{\"1768435200\": 18}": when a day began, and how many answers were handed in.
    public static func calendar(_ json: String) -> [Int: Int] {
        guard let all = try? JSONDecoder().decode([String: Int].self, from: Data(json.utf8)) else { return [:] }
        return all.reduce(into: [:]) { if let t = Int($1.key), $1.value > 0 { $0[t / 86400, default: 0] += $1.value } }
    }
    /// Today still has time, so an empty one does not break it.
    public static func streak(_ days: [Int: Int], today: Int) -> Int {
        var d = days[today] == nil ? today - 1 : today, n = 0
        while days[d] != nil { n += 1; d -= 1 }
        return n
    }
    public static func longest(_ days: [Int: Int]) -> Int {
        var top = 0
        for d in days.keys where days[d - 1] == nil { var n = 1; while days[d + n] != nil { n += 1 }; top = max(top, n) }
        return top
    }

    /// What may be put into an address as it is.
    public static func isPlain(_ s: String) -> Bool { !s.isEmpty && s.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 97 && $0 <= 122) || ($0 >= 65 && $0 <= 90) || $0 == 45 || $0 == 95 } }
}
