import Foundation
import Testing
@testable import BrimCore

@Suite struct CalculatorTests {
    @Test(arguments: [
        ("18% of 240", 43.2), ("240 + 18%", 283.2), ("240 - 10%", 216), ("(3+4)^2", 49), ("2^3^2", 512), ("-2^2", -4),
        ("10 % 3", 1), ("1,200 x 3", 3600), ("sqrt 16 + 1", 5), ("5!", 120), ("2 * (3 + 4", 14), ("1/4 =", 0.25), ("2^-1", 0.5),
    ])
    func sums(_ text: String, _ expected: Double) throws {
        #expect(abs(try #require(Calculator.evaluate(text)) - expected) < 1e-9)
    }

    @Test(arguments: ["240", "hello", "report 2024", "1/0", "3 +", "e", "", "((((", "2024-report"])
    func notSums(_ text: String) { #expect(Calculator.evaluate(text) == nil) }

    @Test func deepNestingDoesNotCrash() {
        _ = Calculator.evaluate(String(repeating: "(", count: 100_000) + "1")
        _ = Calculator.evaluate(String(repeating: "-", count: 100_000) + "1")
        _ = Calculator.evaluate(String(repeating: "2^", count: 100_000) + "1")
    }

    @Test func units() throws {
        #expect(abs(try #require(Calculator.convert("10 km in miles")).value - 6.2137) < 0.001)
        #expect(abs(try #require(Calculator.convert("72f to c")).value - 22.222) < 0.01)
        #expect(Calculator.convert("10 km in kg") == nil)
    }
}

@Suite struct PhraseTests {
    var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; return c }
    let now = Date(timeIntervalSince1970: 1_798_113_600) // Thu 24 Dec 2026, 12:00 GMT

    @Test(arguments: [
        ("timer 10 min", Phrase.timer(seconds: 600, label: "")), ("timer 10", .timer(seconds: 600, label: "")),
        ("timer 1h30m bread", .timer(seconds: 5400, label: "bread")), ("90s", .timer(seconds: 90, label: "")),
        ("10 min tea", .timer(seconds: 600, label: "tea")), ("focus 25", .focus(minutes: 25)), ("todo buy milk", .todo("buy milk")),
    ])
    func phrases(_ text: String, _ expected: Phrase) { #expect(Phrase.parse(text, now: now, calendar: calendar) == expected) }

    @Test(arguments: ["safari", "timer", "report 2024", "10", "3 minions", "fri", "timer soon"])
    func ordinaryWords(_ text: String) { #expect(Phrase.parse(text, now: now, calendar: calendar) == nil) }

    @Test(arguments: [
        ("Gym Fri 7am", "Gym", 19), ("Dentist tomorrow at 3:30pm", "Dentist", 27.5),
        ("Call Sam 15:00", "Call Sam", 3), ("Lunch 9am", "Lunch", 21), ("Review thu 9am", "Review", 165),
    ])
    func events(_ text: String, _ title: String, _ hours: Double) {
        #expect(Phrase.parse(text, now: now, calendar: calendar) == .event(title: title, start: now.addingTimeInterval(hours * 3600)))
    }
}

@Suite struct MatcherTests {
    func rank(_ query: String, _ names: [String]) -> [String] {
        let q = Matcher.normalise(query)
        return names.compactMap { n in Matcher.score(n, query: q).map { (n, $0) } }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    @Test func initials() { #expect(rank("vsc", ["Visual Studio Code", "Discover", "Vscan"]).first == "Vscan" ); #expect(rank("vsc", ["Visual Studio Code"]).count == 1) }
    @Test func prefixBeatsMiddle() { #expect(rank("term", ["iTerm", "Terminal", "Determine"]) == ["Terminal", "iTerm", "Determine"]) }
    @Test func scatteredLettersAreNotAMatch() { #expect(rank("rpt", ["carpeting", "ropemaster"]).isEmpty) }
    @Test func wordsInAnyOrder() { #expect(rank("code visual", ["Visual Studio Code"]).count == 1) }
}

@Suite struct FileIndexTests {
    let root = NSTemporaryDirectory() + "brim-test-" + UUID().uuidString

    func write(_ path: String) throws {
        let url = URL(fileURLWithPath: root + "/" + path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: url)
    }

    @Test func findsSkipsAndFollowsChanges() throws {
        defer { try? FileManager.default.removeItem(atPath: root) }
        for i in 0..<120 { try write("dir\(i)/sub/note-\(i).txt") }
        try write("Taxes/Annual Report 2026.pdf")
        try write("web/node_modules/report-lib/report.js")
        try write(".hidden/report.txt")
        let index = FileIndex()
        index.rebuild(roots: [root])

        #expect(index.search("report").map(\.path) == [root + "/Taxes/Annual Report 2026.pdf"])
        #expect(index.search("2026 annual").count == 1)
        #expect(index.search("note-77").first?.path == root + "/dir77/sub/note-77.txt")

        try write("Taxes/Deep/Er/zebra.txt")
        index.refresh(directory: root + "/Taxes")
        #expect(index.search("zebra").first?.path == root + "/Taxes/Deep/Er/zebra.txt")

        try FileManager.default.removeItem(atPath: root + "/Taxes/Deep")
        index.refresh(directory: root + "/Taxes")
        #expect(index.search("zebra").isEmpty)
        #expect(index.search("annual").count == 1)
    }
}
