import AppKit
import Observation
import SwiftUI

/// A year of contributions, from the page anyone can see. It takes a name and no password.
@Observable final class GitHub {
    static let shared = GitHub()
    struct Day: Codable, Equatable { let date: String, level: Int, count: Int }
    struct Year: Codable, Equatable { var user: String, days: [Day], read: Date }
    enum Trouble { case none, offline, noSuchUser }

    private(set) var year: Year? = Disk.load(Year.self, "github")
    private(set) var trouble = Trouble.none
    private(set) var reading = false
    @ObservationIgnored private var asked = Date.distantPast

    /// Oldest first, seven to a week.
    var weeks: [[Day]] { let d = year?.days ?? []; return stride(from: 0, to: d.count, by: 7).map { Array(d[$0..<min($0 + 7, d.count)]) } }
    var today: Int { year?.days.last?.count ?? 0 }
    var total: Int { year?.days.reduce(0) { $0 + $1.count } ?? 0 }
    /// Today still has time, so an empty one does not break it.
    var streak: Int {
        var d = (year?.days ?? [])[...]
        if d.last?.count == 0 { d = d.dropLast() }
        return d.reversed().prefix { $0.count > 0 }.count
    }
    var best: Int { var run = 0, top = 0; for d in year?.days ?? [] { run = d.count > 0 ? run + 1 : 0; top = max(top, run) }; return top }

    /// The name the gh tool is signed in with, to offer rather than to use.
    static let suggestion: String = {
        guard !Demo.isOn, let s = try? String(contentsOfFile: NSHomeDirectory() + "/.config/gh/hosts.yml", encoding: .utf8) else { return "" }
        return s.split(separator: "\n").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix("user:") }.map { $0.replacing("user:", with: "").trimmingCharacters(in: .whitespaces) } ?? ""
    }()

    func refresh(force: Bool = false) {
        let user = Prefs.shared.github
        guard !Demo.isOn, !user.isEmpty else { if !Demo.isOn, year != nil { year = nil }; return }
        guard force || year?.user != user || asked.timeIntervalSinceNow < -900 else { return }
        asked = .now; reading = true
        Task {
            let (found, went) = await Self.fetch(user)
            reading = false; trouble = went
            guard let found, user == Prefs.shared.github else { if went == .noSuchUser { year = nil }; return }
            withAnimation(Motion.settle) { year = found }
            Disk.save(found, "github")
        }
    }

    @concurrent private static func fetch(_ user: String) async -> (Year?, Trouble) {
        guard let name = user.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-"))),
              let url = URL(string: "https://github.com/users/\(name)/contributions") else { return (nil, .noSuchUser) }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        guard let (data, reply) = try? await URLSession.shared.data(for: r) else { return (nil, .offline) }
        guard (reply as? HTTPURLResponse)?.statusCode == 200 else { return (nil, (reply as? HTTPURLResponse)?.statusCode == 404 ? .noSuchUser : .offline) }
        let days = parse(String(decoding: data, as: UTF8.self))
        return days.isEmpty ? (nil, .offline) : (Year(user: user, days: days, read: .now), .none)
    }

    nonisolated static func parse(_ html: String) -> [Day] {
        var levels: [String: (date: String, level: Int)] = [:], counts: [String: Int] = [:]
        for cell in html.matches(of: /<td[^>]*data-date="([^"]+)"[^>]*id="([^"]+)"[^>]*data-level="(\d)"/) { levels[String(cell.2)] = (String(cell.1), Int(cell.3) ?? 0) }
        for tip in html.matches(of: /<tool-tip[^>]*for="([^"]+)"[^>]*>([\d,]+|No) contribution/) { counts[String(tip.1)] = Int(tip.2.replacing(",", with: "")) ?? 0 }
        return levels.map { Day(date: $1.date, level: $1.level, count: counts[$0] ?? ($1.level > 0 ? 1 : 0)) }.sorted { $0.date < $1.date }
    }

    func demo() {
        var seed: UInt64 = 7
        func roll() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
        let first = Calendar.current.date(byAdding: .day, value: -(52 * 7 + 4), to: .now)!
        year = Year(user: "alex", days: (0..<(52 * 7 + 5)).map { i in
            let d = Calendar.current.date(byAdding: .day, value: i, to: first)!, busy = 0.45 + 0.4 * sin(Double(i) / 34)
            let n = i > 350 ? Int(4 + roll() * 10) : roll() < busy ? Int(1 + roll() * 13 * busy) : 0
            return Day(date: d.formatted(.iso8601.year().month().day()), level: n == 0 ? 0 : min(4, 1 + n / 4), count: i == 52 * 7 + 4 ? 13 : n)
        }, read: .now)
    }
}

/// Unread counts, straight from the system's list of running apps. It takes no permission.
enum Badges {
    private static let services = dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_LAZY)
    private static let number = dlsym(services, "_LSASNCreateWithPid").map { unsafeBitCast($0, to: (@convention(c) (CFAllocator?, pid_t) -> Unmanaged<CFTypeRef>?).self) }
    private static let info = dlsym(services, "_LSCopyApplicationInformationItem").map { unsafeBitCast($0, to: (@convention(c) (Int32, CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?).self) }
    static func read(_ pid: pid_t) -> String {
        guard let app = number?(nil, pid)?.takeRetainedValue(), let v = info?(-2, app, "StatusLabel" as CFString)?.takeRetainedValue() as? [String: Any] else { return "" }
        return v["label"] as? String ?? ""
    }
}
