import BrimCore
import Foundation

// Times Brim's file search against Spotlight's own index, on this Mac, for the same words.
let home = NSHomeDirectory()
let gated = Set(["Desktop", "Documents", "Downloads", "Music", "Movies", "Pictures"].map { home + "/" + $0 })
let clock = ContinuousClock()
func ms(_ d: Duration) -> Double { Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000 }
func line(_ name: String, _ xs: [Double]) {
    let s = xs.sorted()
    print(name.padding(toLength: 28, withPad: " ", startingAt: 0), String(format: "p50 %8.2f ms   p95 %8.2f ms   worst %8.2f ms", s[s.count / 2], s[min(s.count - 1, s.count * 95 / 100)], s.last!))
}

let index = FileIndex()
let built = clock.measure { index.rebuild(roots: [home], excluding: CommandLine.arguments.contains("--all") ? [] : gated) }
print("Indexed \(index.count) names in \(Int(ms(built))) ms")

let words = ["report", "package", "index", "readme", "config", "main", "test", "image", "server", "app", "notes", "data", "zzqx", "component", "user"]
var brim: [Double] = []
for _ in 0..<20 { for w in words { brim.append(ms(clock.measure { _ = index.search(w) })) } }
line("Brim, whole word", brim)

var typed: [Double] = []
for w in words where w.count > 2 { for n in 2...w.count { typed.append(ms(clock.measure { _ = index.search(String(w.prefix(n))) })) } }
line("Brim, each keystroke", typed)

var spotlight: [Double] = []
for w in words {
    let q = MDQueryCreate(nil, "kMDItemFSName == \"*\(w)*\"cd" as CFString, nil, nil)!
    MDQuerySetSearchScope(q, [home] as CFArray, 0)
    MDQuerySetMaxCount(q, 8)
    spotlight.append(ms(clock.measure { _ = MDQueryExecute(q, CFOptionFlags(kMDQuerySynchronous.rawValue)) }))
}
line("Spotlight index, same words", spotlight)
