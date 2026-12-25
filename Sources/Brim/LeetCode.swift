import AppKit
import BrimCore
import Observation
import SwiftUI

/// What anyone can see on a LeetCode page. It takes a name and no password.
@Observable final class LeetCode {
    static let shared = LeetCode()
    /// `days`: how many answers were handed in, by day since 1970 in UTC.
    struct Page: Codable, Equatable { let user: String, days: [Int: Int], solved: Int, read: Date }
    /// The problem everyone gets that day.
    struct Daily: Codable, Equatable { let date: String, number: String, title: String, difficulty: String, link: String }
    enum Trouble { case none, offline, noSuchUser }

    private(set) var page: Page? = Disk.load(Page.self, "leetcode")
    private(set) var daily: Daily?
    private(set) var trouble = Trouble.none
    private(set) var reading = false
    @ObservationIgnored private var asked = Date.distantPast

    var streak: Int { Coding.streak(page?.days ?? [:], today: Coding.day(.now)) }
    var longest: Int { Coding.longest(page?.days ?? [:]) }
    var today: Int { page?.days[Coding.day(.now)] ?? 0 }
    /// When LeetCode's day is over, in the time here.
    static var dayEnds: Date { Date(timeIntervalSince1970: Double(Coding.day(.now) + 1) * 86400) }

    /// A year, oldest first, beginning on a Sunday, as the GitHub one does.
    var year: [GitHub.Day] {
        let now = Coding.day(.now), weekday = (now + 4) % 7, days = page?.days ?? [:]
        return ((now - weekday - 52 * 7)...now).map { d in
            let n = days[d] ?? 0
            return GitHub.Day(date: Self.name(d), level: n == 0 ? 0 : n < 3 ? 1 : n < 6 ? 2 : n < 10 ? 3 : 4, count: n)
        }
    }
    private static func name(_ day: Int) -> String { Date(timeIntervalSince1970: Double(day) * 86400).formatted(.iso8601.year().month().day()) }

    func refresh(force: Bool = false) {
        guard !Demo.isOn else { return }
        let user = Prefs.shared.leetcode
        guard !user.isEmpty else { page = nil; trouble = .none; return }
        guard force || page?.user != user && asked.timeIntervalSinceNow < -60 || asked.timeIntervalSinceNow < -900 else { return }
        asked = .now; reading = true
        Task {
            let (found, problem, went) = await Self.fetch(user)
            reading = false
            guard user == Prefs.shared.leetcode else { return }
            trouble = went
            if let problem { daily = problem }
            guard let found else { if went == .noSuchUser { page = nil }; return }
            withAnimation(Motion.settle) { page = found }
            Disk.save(found, "leetcode")
        }
    }

    @concurrent static func fetch(_ user: String) async -> (Page?, Daily?, Trouble) {
        guard Coding.isPlain(user) else { return (nil, nil, .noSuchUser) }
        // It gives one calendar year at a time, and a run may have begun in the last one.
        let year = Calendar(identifier: .iso8601).dateComponents(in: .gmt, from: .now).year ?? 2026
        let query = "query($u: String!) { matchedUser(username: $u) { username now: userCalendar(year: \(year)) { submissionCalendar } before: userCalendar(year: \(year - 1)) { submissionCalendar } submitStatsGlobal { acSubmissionNum { difficulty count } } } activeDailyCodingChallengeQuestion { date link question { title difficulty questionFrontendId } } }"
        guard let data = await Polite.leetcode(query, ["u": user]) else { return (nil, nil, .offline) }
        struct Answer: Decodable {
            struct Calendar: Decodable { let submissionCalendar: String }
            struct Count: Decodable { let difficulty: String, count: Int }
            struct Stats: Decodable { let acSubmissionNum: [Count] }
            struct User: Decodable { let username: String, now: Calendar?, before: Calendar?, submitStatsGlobal: Stats? }
            struct Question: Decodable { let title: String, difficulty: String, questionFrontendId: String }
            struct Challenge: Decodable { let date: String, link: String, question: Question }
            struct Body: Decodable { let matchedUser: User?, activeDailyCodingChallengeQuestion: Challenge? }
            let data: Body
        }
        guard let a = try? JSONDecoder().decode(Answer.self, from: data).data else { return (nil, nil, .offline) }
        let problem = a.activeDailyCodingChallengeQuestion.map { Daily(date: $0.date, number: $0.question.questionFrontendId, title: $0.question.title, difficulty: $0.question.difficulty, link: $0.link) }
        guard let u = a.matchedUser else { return (nil, problem, .noSuchUser) }
        let days = [u.before, u.now].compactMap(\.self).map { Coding.calendar($0.submissionCalendar) }.reduce([:]) { $0.merging($1) { max($0, $1) } }
        return (Page(user: user, days: days, solved: u.submitStatsGlobal?.acSubmissionNum.first { $0.difficulty == "All" }?.count ?? 0, read: .now), problem, .none)
    }

    func demo() {
        let t = Coding.day(.now)
        var days: [Int: Int] = [:]
        for i in 0..<371 where i < 24 || (i * 7919) % 11 < 5 + (i / 40) % 4 { days[t - i] = 1 + (i * 31) % 9 }
        days[t - 24] = nil
        page = Page(user: "alex", days: days, solved: 412, read: .now)
        daily = Daily(date: Self.name(t), number: "672", title: "Bulb Switcher II", difficulty: "Medium", link: "/problems/bulb-switcher-ii/")
    }
}

/// The contests that are coming, on LeetCode and on Codeforces.
@Observable final class Contests {
    static let shared = Contests()
    private(set) var all: [Coding.Contest] = Disk.load([Coding.Contest].self, "contests") ?? []
    /// Those that did not answer the last time.
    private(set) var silent: Set<Coding.Site> = []
    private(set) var hasLooked = false
    @ObservationIgnored private var asked = Date.distantPast

    func coming(_ now: Date = .now) -> [Coding.Contest] { Coding.coming(all, now: now) }

    /// They are announced days ahead, so a look every two hours is plenty; sooner when someone did not answer.
    func refresh(opened: Bool = false) {
        guard !Demo.isOn, asked.timeIntervalSinceNow < (opened || !silent.isEmpty ? -300 : -7200) else { return }
        asked = .now
        Task {
            async let l = Self.leetcode()
            async let c = Self.codeforces()
            let found: [(Coding.Site, [Coding.Contest]?)] = [(.leetcode, await l), (.codeforces, await c)]
            silent = Set(found.filter { $0.1 == nil }.map(\.0)); hasLooked = true
            // What was known of one that is silent still holds.
            let new = found.flatMap { site, list in list ?? all.filter { $0.site == site } }
            if new != all { withAnimation(Motion.settle) { all = new }; Disk.save(new, "contests") }
        }
    }
    @concurrent private static func leetcode() async -> [Coding.Contest]? { await Polite.leetcode("{ topTwoContests { title titleSlug startTime duration } }").flatMap(Coding.leetcode) }
    @concurrent private static func codeforces() async -> [Coding.Contest]? { await Polite.get(URLRequest(url: URL(string: "https://codeforces.com/api/contest.list?gym=false")!, timeoutInterval: 25)).flatMap(Coding.codeforces) }

    func demo() {
        func one(_ s: Coding.Site, _ t: String, _ hours: Double, _ length: Double, _ p: String) -> Coding.Contest { Coding.Contest(site: s, title: t, start: .now + hours * 3600, length: length * 3600, link: URL(string: "https://example.com/" + p)!) }
        all = [one(.codeforces, "Codeforces Round 1144 (Div. 2)", 21.2, 2, "a"), one(.leetcode, "Weekly Contest 534", 33.1, 1.5, "b"), one(.codeforces, "Good Bye 2026", 93, 3, "c"), one(.leetcode, "Biweekly Contest 199", 189, 1.5, "d"), one(.codeforces, "Hello 2027", 261, 3, "e")]
        hasLooked = true
    }
    /// For looking at a reminder: one that is about to begin.
    func demoSoon() { all.append(Coding.Contest(site: .codeforces, title: "Codeforces Round 1144 (Div. 2)", start: .now + 14.5 * 60, length: 7200, link: URL(string: "https://example.com/soon")!)) }
}

/// Asks without leaving or keeping anything: no cookies, nothing stored.
nonisolated enum Polite {
    private static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.httpShouldSetCookies = false; c.httpCookieAcceptPolicy = .never; c.urlCache = nil; return URLSession(configuration: c) }()
    static func get(_ r: URLRequest) async -> Data? {
        guard let (d, reply) = try? await session.data(for: r), (reply as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return d
    }
    static func leetcode(_ query: String, _ values: [String: String] = [:]) async -> Data? {
        struct Ask: Encodable { let query: String, variables: [String: String] }
        var r = URLRequest(url: URL(string: "https://leetcode.com/graphql")!, timeoutInterval: 20)
        r.httpMethod = "POST"; r.httpBody = try? JSONEncoder().encode(Ask(query: query, variables: values))
        r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.setValue("https://leetcode.com/", forHTTPHeaderField: "Referer")
        return await get(r)
    }
}
