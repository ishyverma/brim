import CoreGraphics
import CryptoKit
import Foundation

/// Small jobs a developer or a designer otherwise opens a web page for. Type them in search; Return copies the answer.
public enum DevTools {
    public struct Answer: Equatable, Sendable {
        public let id: String, value: String, detail: String
        /// Red, green and blue, for answers that are a colour.
        public var colour: [Double]?
        init(_ id: String, _ value: String, _ detail: String, colour: [Double]? = nil) { self.id = id; self.value = value; self.detail = detail; self.colour = colour }
    }

    public static func answers(_ text: String, now: Date = .now, zone: TimeZone = .current) -> [Answer] {
        let t = text.trimmingCharacters(in: .whitespaces), word = t.prefix { $0 != " " }.lowercased(), rest = String(t.dropFirst(word.count)).trimmingCharacters(in: .whitespaces)
        if let c = colour(t) { return colours(c) }
        if rest.isEmpty {
            switch word {
            case "uuid", "guid": return [Answer("uuid", UUID().uuidString.lowercased(), "A new UUID")]
            case "now", "timestamp", "epoch", "unix":
                return [Answer("unix", String(Int(now.timeIntervalSince1970)), "Seconds since 1970"), Answer("iso", iso(now, .gmt), "ISO 8601, UTC")]
            case "password", "passphrase": return [Answer("password", password(20), "A random password")]
            case "lorem": return [Answer("lorem", lorem(24), "Filler text")]
            default: return time(t, zone)
            }
        }
        func one(_ v: String?, _ detail: String) -> [Answer] { v.map { [Answer(word, $0, detail)] } ?? [] }
        switch word {
        case "base64", "b64": return one(Data(rest.utf8).base64EncodedString(), "Base64")
        case "unbase64", "decode64": return one(unbase64(rest), "Decoded from Base64")
        case "urlencode": return one(rest.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))), "URL-encoded")
        case "urldecode": return one(rest.removingPercentEncoding, "URL-decoded")
        case "md5": return one(hex(Insecure.MD5.hash(data: Data(rest.utf8))), "MD5")
        case "sha1": return one(hex(Insecure.SHA1.hash(data: Data(rest.utf8))), "SHA-1")
        case "sha256", "sha": return one(hex(SHA256.hash(data: Data(rest.utf8))), "SHA-256")
        case "password": return one(Int(rest).flatMap { (4...128).contains($0) ? password($0) : nil }, "A random password")
        case "lorem": return one(Int(rest).flatMap { (1...500).contains($0) ? lorem($0) : nil }, "Filler text")
        case "slug", "kebab": return one(words(rest).joined(separator: "-"), "kebab-case")
        case "snake": return one(words(rest).joined(separator: "_"), "snake_case")
        case "camel": let w = words(rest); return one(w.first.map { $0 + w.dropFirst().map(\.capitalized).joined() }, "camelCase")
        case "pascal": return one(words(rest).map(\.capitalized).joined(), "PascalCase")
        case "count": return one("\(rest.count) characters, \(rest.split(whereSeparator: \.isWhitespace).count) words", "Counted")
        case "hex", "bin", "dec":
            guard let n = number(rest) else { return [] }
            return one(word == "hex" ? "0x" + String(n, radix: 16) : word == "bin" ? "0b" + String(n, radix: 2) : String(n), word == "hex" ? "Hexadecimal" : word == "bin" ? "Binary" : "Decimal")
        default: return []
        }
    }

    /// The same text, laid out to be read. Nothing if it is not JSON.
    public static func tidy(json: String) -> String? {
        guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)), JSONSerialization.isValidJSONObject(o),
              let d = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return nil }
        return String(decoding: d, as: UTF8.self)
    }

    // MARK: Time

    private static func iso(_ d: Date, _ z: TimeZone) -> String { var f = Date.ISO8601FormatStyle(); f.timeZone = z; return d.formatted(f) }
    /// Ten digits are seconds and thirteen are milliseconds, for the years around now.
    private static func time(_ t: String, _ zone: TimeZone) -> [Answer] {
        guard t.allSatisfy({ $0.isASCII && $0.isNumber }), t.count == 10 || t.count == 13, let n = Double(t) else { return [] }
        let d = Date(timeIntervalSince1970: t.count == 13 ? n / 1000 : n)
        var f = Date.FormatStyle(date: .abbreviated, time: .standard); f.timeZone = zone
        return [Answer("date", d.formatted(f), "What that timestamp is here"), Answer("iso", iso(d, .gmt), "ISO 8601, UTC")]
    }

    // MARK: Text

    private static func unbase64(_ s: String) -> String? {
        var x = s.replacing("-", with: "+").replacing("_", with: "/")
        while x.count % 4 != 0 { x += "=" }
        return Data(base64Encoded: x).flatMap { String(data: $0, encoding: .utf8) }
    }
    private static func hex(_ d: some Sequence<UInt8>) -> String { d.map { String(format: "%02x", $0) }.joined() }
    /// Splits at spaces and signs, and where small letters turn to capitals.
    static func words(_ s: String) -> [String] {
        var out: [String] = [], now = "", last: Character = " "
        for c in s {
            if !c.isLetter && !c.isNumber { if !now.isEmpty { out.append(now); now = "" } } else {
                if c.isUppercase, last.isLowercase || last.isNumber, !now.isEmpty { out.append(now); now = "" }
                now.append(c)
            }
            last = c
        }
        return (now.isEmpty ? out : out + [now]).map { $0.lowercased() }
    }
    private static func number(_ s: String) -> UInt64? {
        let t = s.lowercased()
        return t.hasPrefix("0x") ? UInt64(t.dropFirst(2), radix: 16) : t.hasPrefix("0b") ? UInt64(t.dropFirst(2), radix: 2) : UInt64(t)
    }
    /// Letters that are not mistaken for each other. The system's own source of chance.
    private static func password(_ n: Int) -> String { let a = Array("abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789-_!?+=@#"); var g = SystemRandomNumberGenerator(); return String((0..<n).map { _ in a.randomElement(using: &g)! }) }
    private static func lorem(_ n: Int) -> String {
        let w = "lorem ipsum dolor sit amet consectetur adipiscing elit sed do eiusmod tempor incididunt ut labore et dolore magna aliqua enim ad minim veniam quis nostrud exercitation ullamco laboris nisi aliquip ex ea commodo consequat".split(separator: " ")
        let s = (0..<n).map { String(w[$0 % w.count]) }.joined(separator: " ")
        return s.prefix(1).uppercased() + s.dropFirst() + "."
    }

    // MARK: Colour

    public static func colour(_ s: String) -> [Double]? {
        if s.hasPrefix("#") {
            var h = String(s.dropFirst())
            if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
            guard h.count == 6, let n = UInt32(h, radix: 16) else { return nil }
            return [16, 8, 0].map { Double((n >> UInt32($0)) & 255) / 255 }
        }
        guard let m = s.lowercased().wholeMatch(of: /rgba?\(\s*(\d{1,3})[\s,]+(\d{1,3})[\s,]+(\d{1,3}).*\)/) else { return nil }
        let v = [m.1, m.2, m.3].compactMap { Double($0) }
        return v.allSatisfy { $0 <= 255 } ? v.map { $0 / 255 } : nil
    }
    private static func colours(_ c: [Double]) -> [Answer] {
        let v = c.map { Int(($0 * 255).rounded()) }, hi = c.max()!, lo = c.min()!, l = (hi + lo) / 2, d = hi - lo
        let h = d == 0 ? 0 : hi == c[0] ? ((c[1] - c[2]) / d + 6).truncatingRemainder(dividingBy: 6) : hi == c[1] ? (c[2] - c[0]) / d + 2 : (c[0] - c[1]) / d + 4
        return [Answer("hex", "#" + v.map { String(format: "%02X", $0) }.joined(), "HEX", colour: c), Answer("rgb", "rgb(\(v[0]) \(v[1]) \(v[2]))", "RGB", colour: c),
                Answer("hsl", "hsl(\(Int((h * 60).rounded())) \(Int((d == 0 ? 0 : d / (1 - abs(2 * l - 1)) * 100).rounded()))% \(Int((l * 100).rounded()))%)", "HSL", colour: c),
                Answer("swift", String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", c[0], c[1], c[2]), "SwiftUI", colour: c)]
    }
}

/// The address of a video call, wherever in an event it was put.
public enum MeetingLink {
    public static func find(in texts: [String?]) -> URL? {
        let known = /https:\/\/[^\s<>"')\]]*(?:zoom\.us\/(?:j|my|w)\/|meet\.google\.com\/|teams\.microsoft\.com\/|teams\.live\.com\/|webex\.com\/|whereby\.com\/|facetime\.apple\.com\/join|app\.slack\.com\/huddle|around\.co\/|meet\.jit\.si\/)[^\s<>"')\]]*/
        for case let t? in texts { if let m = t.firstMatch(of: known) { return URL(string: String(m.0).trimmingCharacters(in: CharacterSet(charactersIn: ",.;"))) } }
        return nil
    }
}

/// Where a window can be sent. Pure sums, so they can be checked.
public enum Place: String, CaseIterable, Sendable {
    case left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight, fill, centre

    /// `turn` counts repeats of the same key: a half, then a third, then two thirds.
    public func frame(in area: CGRect, gap: CGFloat = 8, turn: Int = 0, size: CGSize = .zero) -> CGRect {
        let a = area.insetBy(dx: gap, dy: gap), part = [0.5, 1.0 / 3, 2.0 / 3][turn % 3]
        let w = ((a.width - gap) * part).rounded(), h = ((a.height - gap) / 2).rounded(), half = ((a.width - gap) / 2).rounded()
        switch self {
        case .left: return CGRect(x: a.minX, y: a.minY, width: w, height: a.height)
        case .right: return CGRect(x: a.maxX - w, y: a.minY, width: w, height: a.height)
        case .top: return CGRect(x: a.minX, y: a.minY, width: a.width, height: h)
        case .bottom: return CGRect(x: a.minX, y: a.maxY - h, width: a.width, height: h)
        case .topLeft: return CGRect(x: a.minX, y: a.minY, width: half, height: h)
        case .topRight: return CGRect(x: a.maxX - half, y: a.minY, width: half, height: h)
        case .bottomLeft: return CGRect(x: a.minX, y: a.maxY - h, width: half, height: h)
        case .bottomRight: return CGRect(x: a.maxX - half, y: a.maxY - h, width: half, height: h)
        case .fill: return a
        case .centre:
            let s = CGSize(width: min(size.width, a.width), height: min(size.height, a.height))
            return CGRect(x: (a.midX - s.width / 2).rounded(), y: (a.midY - s.height / 2).rounded(), width: s.width, height: s.height)
        }
    }
}
