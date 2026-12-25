import Foundation
import Testing
@testable import BrimCore

@Suite struct CodingTests {
    private let now = Date(timeIntervalSince1970: 1_798_219_000)

    @Test func leetcodeContests() throws {
        let c = try #require(Coding.leetcode(Data(#"{"data":{"topTwoContests":[{"title":"Weekly Contest 534","titleSlug":"weekly-contest-534","startTime":1798338600,"duration":5400},{"title":"Odd","titleSlug":"../x","startTime":1,"duration":1}]}}"#.utf8)))
        #expect(c.count == 1 && c[0].short == "Weekly 534" && c[0].length == 5400)
        #expect(c[0].link.absoluteString == "https://leetcode.com/contest/weekly-contest-534/")
        #expect(Coding.leetcode(Data("<html>".utf8)) == nil)
    }
    @Test func codeforcesKeepsOnlyWhatIsOnOrToCome() throws {
        let c = try #require(Coding.codeforces(Data(#"{"status":"OK","result":[{"id":3,"name":"Good Bye 2026","phase":"BEFORE","durationSeconds":10800,"startTimeSeconds":1798554900},{"id":2,"name":"Codeforces Round 1144 (Div. 2)","phase":"CODING","durationSeconds":7200,"startTimeSeconds":1798218000},{"id":1,"name":"Old","phase":"FINISHED","durationSeconds":7200,"startTimeSeconds":1},{"id":4,"name":"No time yet","phase":"BEFORE","durationSeconds":7200}]}"#.utf8)))
        #expect(c.map(\.short) == ["Good Bye 2026", "Round 1144"])
        #expect(Coding.coming(c, now: now).map(\.title) == ["Codeforces Round 1144 (Div. 2)", "Good Bye 2026"])
        #expect(Coding.coming(c, now: now + 7200).count == 1)
        #expect(Coding.codeforces(Data(#"{"status":"FAILED","comment":"busy"}"#.utf8)) == nil)
    }
    @Test(arguments: [(-5, "now"), (0, "now"), (30, "1 min"), (3540, "59 min"), (3600, "1 h"), (169_200, "47 h"), (172_800, "2 days"), (1_123_200, "13 days")])
    func waits(_ s: Int, _ want: String) { #expect(Coding.wait(until: now + Double(s), from: now) == want) }
    @Test func lengths() { #expect([5400, 7200, 1800, 864000].map(Coding.length) == ["1 h 30 min", "2 h", "30 min", "10 days"]) }

    private func contest(_ name: String, in minutes: Double) -> Coding.Contest { Coding.Contest(site: .codeforces, title: name, start: now + minutes * 60, length: 7200, link: URL(string: "https://codeforces.com/contests/\(name)")!) }
    @Test func remindsTwiceAndNoMore() throws {
        let c = contest("1", in: 40)
        var told = Set<String>(), given: [Int] = []
        // Asked twice a minute from forty minutes before until after the start, as the app does.
        for half in 0..<90 { if let r = Coding.reminder([c], now: now + Double(half) * 30, told: told) { told.insert(r.key); given.append(r.minutes) } }
        #expect(given == [15, 5])
    }
    @Test func aReminderThatHadToWait() throws {
        #expect(Coding.reminder([contest("1", in: 16)], now: now, told: []) == nil)
        #expect(Coding.reminder([contest("1", in: 9)], now: now, told: [])?.minutes == 9)
        // Too late for the first one: only the second is given.
        let r = try #require(Coding.reminder([contest("1", in: 3)], now: now, told: []))
        #expect(r.minutes == 3 && Coding.reminder([contest("1", in: 3)], now: now, told: [r.key]) == nil)
        #expect(Coding.reminder([contest("1", in: 0), contest("2", in: -10)], now: now, told: []) == nil)
    }
    @Test func twoAtOnceAndOneThatMoves() throws {
        let both = [contest("1", in: 15), contest("2", in: 15)]
        let a = try #require(Coding.reminder(both, now: now, told: [])), b = try #require(Coding.reminder(both, now: now, told: [a.key]))
        #expect(a.contest != b.contest && Coding.reminder(both, now: now, told: [a.key, b.key]) == nil)
        #expect(Coding.reminder([contest("1", in: 15)], now: now - 600, told: [a.key]) == nil)
        #expect(Coding.reminder([contest("1", in: 14)], now: now, told: [a.key]) != nil)
    }

    @Test func daysInARow() {
        let t = Coding.day(now)
        #expect(Coding.streak([:], today: t) == 0 && Coding.longest([:]) == 0)
        #expect(Coding.streak([t: 1, t - 1: 2, t - 2: 1, t - 4: 9], today: t) == 3)
        // Nothing yet today, and nothing lost yet.
        #expect(Coding.streak([t - 1: 2, t - 2: 1], today: t) == 2)
        #expect(Coding.streak([t - 2: 1], today: t) == 0)
        #expect(Coding.longest([1: 1, 2: 1, 3: 1, 9: 1, 10: 1]) == 3)
    }
    /// The two years come apart, and a run goes on from one into the other.
    @Test func overNewYear() {
        let eve = 1_798_675_200, all = Coding.calendar("{\"\(eve - 86400)\": 1, \"\(eve)\": 3}").merging(Coding.calendar("{\"\(eve + 86400)\": 2}")) { max($0, $1) }
        #expect(Coding.day(Date(timeIntervalSince1970: Double(eve))) == eve / 86400)
        #expect(Coding.streak(all, today: eve / 86400 + 1) == 3)
    }
    @Test func calendars() { #expect(Coding.calendar("{}").isEmpty && Coding.calendar("no").isEmpty && Coding.calendar(#"{"86400": 4, "172800": 0}"#) == [1: 4]) }
}
