import Foundation

/// Byte-level name matching shared by files, apps and windows.
///
/// Every name carries a 64-bit mask of the characters it contains. A query can only match
/// a name whose mask covers its own, so most candidates are rejected with a single AND.
public enum Matcher {
    @inline(__always)
    static func fold(_ c: UInt8) -> UInt8 { c &- 65 < 26 ? c | 32 : c }

    @inline(__always)
    static func bit(_ folded: UInt8) -> UInt64 {
        switch folded {
        case 97...122: 1 << UInt64(folded - 97)
        case 48...57: 1 << UInt64(folded - 48 + 26)
        case 46: 1 << 36
        case 45: 1 << 37
        case 95: 1 << 38
        case 32: 1 << 39
        default: folded >= 128 ? 1 << 40 : 1 << 41
        }
    }

    static func mask(_ bytes: UnsafeBufferPointer<UInt8>) -> UInt64 {
        var m: UInt64 = 0
        for b in bytes { m |= bit(fold(b)) }
        return m
    }

    public static func normalise(_ query: String) -> [UInt8] {
        query.trimmingCharacters(in: .whitespacesAndNewlines).utf8.map(fold)
    }

    /// A word starts after a separator, or where lower case turns to upper case.
    @inline(__always)
    static func isBoundary(_ name: UnsafeBufferPointer<UInt8>, _ i: Int) -> Bool {
        if i == 0 { return true }
        let p = name[i - 1], c = name[i]
        let pAlnum = (fold(p) &- 97 < 26) || (p &- 48 < 10) || p >= 128
        if !pAlnum { return true }
        return (c &- 65 < 26) && (p &- 97 < 26)
    }

    /// Higher is better; nil means no match. `query` must already be folded.
    static func score(_ name: UnsafeBufferPointer<UInt8>, _ query: UnsafeBufferPointer<UInt8>, fuzzy: Bool) -> Int32? {
        let n = name.count, q = query.count
        guard q > 0, q <= n else { return nil }
        let first = query[0]
        let slack = Int32(min(n - q, 120))

        // 1. The query appears as written.
        var middle = false
        var i = 0
        while i <= n - q {
            if fold(name[i]) == first {
                var k = 1
                while k < q, fold(name[i + k]) == query[k] { k += 1 }
                if k == q {
                    if i == 0 {
                        let stemEnds = n == q || name[q] == 46
                        return (stemEnds ? 1000 : 860) - slack
                    }
                    if isBoundary(name, i) { return 700 - slack }
                    middle = true
                }
            }
            i += 1
        }
        if middle { return 420 - slack }
        guard fuzzy, q >= 2 else { return nil }

        // 2. Its letters appear in order, starting on a word: "vsc" finds Visual Studio Code.
        var qi = 0, boundaries: Int32 = 0, runs: Int32 = 0, previous = -2
        i = 0
        while i < n, qi < q {
            if fold(name[i]) == query[qi] {
                let onBoundary = isBoundary(name, i)
                if qi == 0 && !onBoundary { i += 1; continue }
                if onBoundary { boundaries += 1 }
                if previous == i - 1 { runs += 1 }
                previous = i
                qi += 1
            }
            i += 1
        }
        guard qi == q else { return nil }
        if boundaries == Int32(q) { return 640 - slack }
        // Letters scattered at random are noise, not a match.
        guard (boundaries + runs) * 2 >= Int32(q) else { return nil }
        return 120 + 30 * boundaries + 15 * runs - slack
    }

    /// Convenience for short lists such as apps, windows and commands.
    public static func score(_ name: String, query: [UInt8]) -> Int32? {
        var name = name
        return name.withUTF8 { n in query.withUnsafeBufferPointer { q in
            if let whole = score(n, q, fuzzy: true) { return whole }
            guard q.contains(32) else { return nil }
            var total: Int32 = 0, terms: Int32 = 0
            for term in q.split(separator: 32) {
                guard let s = score(n, UnsafeBufferPointer(rebasing: term), fuzzy: false) else { return nil }
                total += s; terms += 1
            }
            return terms > 0 ? total / terms - 40 : nil
        } }
    }
}
