import CoreGraphics
import Foundation
import Testing
@testable import BrimCore

@Suite struct DevToolsTests {
    private func first(_ s: String) -> String? { DevTools.answers(s, now: Date(timeIntervalSince1970: 1_798_123_456), zone: .gmt).first?.value }

    @Test(arguments: [
        ("base64 hello", "aGVsbG8="), ("unbase64 aGVsbG8", "hello"), ("urlencode a b&c", "a%20b%26c"), ("urldecode a%20b", "a b"),
        ("md5 hello", "5d41402abc4b2a76b9719d911017c592"), ("sha256 hello", "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"),
        ("slug Hello World Again", "hello-world-again"), ("snake helloWorld v2", "hello_world_v2"), ("camel hello big world", "helloBigWorld"), ("pascal hello world", "HelloWorld"),
        ("hex 255", "0xff"), ("bin 10", "0b1010"), ("dec 0xff", "255"), ("now", "1798123456"), ("#5C8CF2", "#5C8CF2"), ("rgb(92, 140, 242)", "#5C8CF2"), ("#fff", "#FFFFFF"),
        ("count two words", "9 characters, 2 words"),
    ]) func answers(_ q: String, _ want: String) { #expect(first(q) == want) }

    @Test(arguments: ["term", "hello world", "18% of 240", "12345", "#12", "rgb(300 0 0)", "hex cat", "unbase64 !!!", "now playing list", "password 2"]) func leavesOrdinaryWordsAlone(_ q: String) { #expect(DevTools.answers(q).isEmpty) }

    @Test func timestampsBothWays() {
        let a = DevTools.answers("1700000000", zone: .gmt)
        #expect(a.last?.value == "2023-11-14T22:13:20Z")
        #expect(DevTools.answers("1700000000000", zone: .gmt).last?.value == a.last?.value)
    }
    @Test func randomThings() {
        #expect(UUID(uuidString: first("uuid") ?? "") != nil && first("uuid") != first("uuid"))
        #expect(first("password 32")?.count == 32)
    }
    @Test func json() { #expect(DevTools.tidy(json: #"{"b":1,"a":[1,2]}"#)?.contains("\n  \"a\"") == true); #expect(DevTools.tidy(json: "hello") == nil) }

    @Test func meetingLinks() {
        #expect(MeetingLink.find(in: [nil, "Join: https://us02web.zoom.us/j/123?pwd=x, bye"])?.absoluteString == "https://us02web.zoom.us/j/123?pwd=x")
        #expect(MeetingLink.find(in: ["<a href=\"https://meet.google.com/abc-defg-hij\">"])?.absoluteString == "https://meet.google.com/abc-defg-hij")
        #expect(MeetingLink.find(in: ["https://example.com/zoom", "Room 4"]) == nil)
    }

    @Test func placesFillTheScreenAndNeverOverlap() {
        let area = CGRect(x: 0, y: 33, width: 1512, height: 880), all = area.insetBy(dx: 7.5, dy: 7.5)
        for p in Place.allCases { for t in 0..<3 { #expect(all.contains(p.frame(in: area, turn: t, size: CGSize(width: 900, height: 600)))) } }
        #expect(!Place.left.frame(in: area).intersects(Place.right.frame(in: area)))
        #expect(!Place.left.frame(in: area, turn: 1).intersects(Place.right.frame(in: area, turn: 2)))
        #expect(!Place.topLeft.frame(in: area).intersects(Place.bottomRight.frame(in: area)))
        #expect(Place.right.frame(in: area).minX - Place.left.frame(in: area).maxX >= 7)
    }
}
