import Foundation

/// Sums and unit conversions typed into search: `18% of 240`, `(3+4)^2`, `10 km in miles`.
public enum Calculator {
    /// nil when the text is not a sum, including when it is only a number.
    public static func evaluate(_ text: String) -> Double? {
        var parser = Parser(text)
        guard let tokens = parser.tokens, tokens.count > 1 else { return nil }
        guard tokens.contains(where: { if case .number = $0 { false } else { true } }) else { return nil }
        guard let value = parser.expression(), parser.atEnd, value.number.isFinite else { return nil }
        return value.number
    }

    public static func format(_ value: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.usesSignificantDigits = abs(value) < 1
        f.maximumSignificantDigits = 8
        f.maximumFractionDigits = 6
        return f.string(from: value as NSNumber) ?? String(value)
    }

    // MARK: Units

    public struct Conversion: Sendable { public let value: Double, unit: String }

    private static let units: [(names: [String], unit: Dimension, label: String)] = [
        (["km", "kilometer", "kilometers", "kilometre", "kilometres"], UnitLength.kilometers, "km"),
        (["m", "meter", "meters", "metre", "metres"], UnitLength.meters, "m"),
        (["cm"], UnitLength.centimeters, "cm"), (["mm"], UnitLength.millimeters, "mm"),
        (["mi", "mile", "miles"], UnitLength.miles, "miles"), (["ft", "foot", "feet"], UnitLength.feet, "ft"),
        (["inch", "inches"], UnitLength.inches, "in"), (["yd", "yard", "yards"], UnitLength.yards, "yd"),
        (["kg", "kilo", "kilos"], UnitMass.kilograms, "kg"), (["g", "gram", "grams"], UnitMass.grams, "g"),
        (["lb", "lbs", "pound", "pounds"], UnitMass.pounds, "lb"), (["oz", "ounce", "ounces"], UnitMass.ounces, "oz"),
        (["c", "°c", "celsius"], UnitTemperature.celsius, "°C"), (["f", "°f", "fahrenheit"], UnitTemperature.fahrenheit, "°F"),
        (["kelvin"], UnitTemperature.kelvin, "K"),
        (["l", "liter", "liters", "litre", "litres"], UnitVolume.liters, "L"), (["ml"], UnitVolume.milliliters, "ml"),
        (["cup", "cups"], UnitVolume.cups, "cups"), (["gal", "gallon", "gallons"], UnitVolume.gallons, "gal"),
        (["kb"], UnitInformationStorage.kilobytes, "KB"), (["mb"], UnitInformationStorage.megabytes, "MB"),
        (["gb"], UnitInformationStorage.gigabytes, "GB"), (["tb"], UnitInformationStorage.terabytes, "TB"),
        (["kmh", "km/h", "kph"], UnitSpeed.kilometersPerHour, "km/h"), (["mph"], UnitSpeed.milesPerHour, "mph"),
        (["s", "sec", "seconds"], UnitDuration.seconds, "s"), (["min", "minutes"], UnitDuration.minutes, "min"),
        (["h", "hr", "hours"], UnitDuration.hours, "h"),
    ]

    public static func convert(_ text: String) -> Conversion? {
        let words = text.lowercased().replacing(#/^\s*(-?[\d.,]+)\s*/#) { "\($0.output.1) " }.split(separator: " ")
        guard words.count == 4, ["in", "to", "as"].contains(words[2]),
              let amount = Double(words[0].replacing(",", with: "")),
              let from = units.first(where: { $0.names.contains(String(words[1])) }),
              let to = units.first(where: { $0.names.contains(String(words[3])) || $0.label.lowercased() == words[3] }),
              type(of: from.unit) == type(of: to.unit) else { return nil }
        let base = from.unit.converter.baseUnitValue(fromValue: amount)
        return Conversion(value: to.unit.converter.value(fromBaseUnitValue: base), unit: to.label)
    }

    // MARK: Parser

    private enum Token: Equatable { case number(Double), op(Character), word(String) }
    private struct Value { var number: Double; var percent = false }

    private struct Parser {
        let tokens: [Token]?
        var at = 0
        var depth = 0
        var atEnd: Bool { at == (tokens?.count ?? 0) }

        init(_ text: String) {
            var out: [Token] = []
            let s = Array(text.lowercased())
            var i = 0
            while i < s.count {
                let c = s[i]
                if c.isWhitespace { i += 1; continue }
                if c.isASCII, c.isNumber || (c == "." && i + 1 < s.count && s[i + 1].isNumber) {
                    var digits = ""
                    while i < s.count, (s[i].isASCII && s[i].isNumber) || s[i] == "." || s[i] == "," {
                        if s[i] != "," { digits.append(s[i]) }
                        i += 1
                    }
                    guard let n = Double(digits) else { tokens = nil; return }
                    out.append(.number(n)); continue
                }
                if c.isLetter {
                    var word = ""
                    while i < s.count, s[i].isLetter { word.append(s[i]); i += 1 }
                    if word == "x" { out.append(.op("*")) } else { out.append(.word(word)) }
                    continue
                }
                let map: [Character: Character] = ["×": "*", "÷": "/", "−": "-", "–": "-"]
                let op = map[c] ?? c
                if op == "=" && i == s.count - 1 { break }
                guard "+-*/^%()!√".contains(op) else { tokens = nil; return }
                out.append(.op(op)); i += 1
            }
            tokens = out
        }

        private var next: Token? { tokens.flatMap { at < $0.count ? $0[at] : nil } }
        private mutating func take(_ c: Character) -> Bool {
            if next == .op(c) { at += 1; return true }
            return false
        }

        mutating func expression() -> Value? {
            depth += 1; defer { depth -= 1 }
            guard depth < 64, var left = term() else { return nil }
            while true {
                let sign: Double
                if take("+") { sign = 1 } else if take("-") { sign = -1 } else { return left }
                guard let right = term() else { return nil }
                // "240 + 18%" means eighteen percent of the 240.
                let amount = right.percent && !left.percent ? left.number * right.number : right.number
                left = Value(number: left.number + sign * amount, percent: left.percent && right.percent)
            }
        }

        private mutating func term() -> Value? {
            guard var left = power() else { return nil }
            while true {
                if take("*") || takeWord("of") || takeWord("times") {
                    guard let r = power() else { return nil }
                    left = Value(number: left.number * r.number)
                } else if take("/") {
                    guard let r = power() else { return nil }
                    left = Value(number: left.number / r.number)
                } else if takeWord("mod") || take("%") {
                    guard let r = power() else { return nil }
                    left = Value(number: left.number.truncatingRemainder(dividingBy: r.number))
                } else { return left }
            }
        }

        private mutating func takeWord(_ w: String) -> Bool {
            if next == .word(w) { at += 1; return true }
            return false
        }

        private mutating func power() -> Value? {
            guard let base = unary() else { return nil }
            guard take("^") else { return base }
            depth += 1; defer { depth -= 1 }
            guard depth < 64, let exponent = power() else { return nil }
            return Value(number: pow(base.number, exponent.number))
        }

        private mutating func unary() -> Value? {
            depth += 1; defer { depth -= 1 }
            guard depth < 64 else { return nil }
            if take("-") { return power().map { Value(number: -$0.number, percent: $0.percent) } }
            if take("+") { return unary() }
            guard var v = primary() else { return nil }
            while true {
                if next == .op("%") {
                    // A percent sign before another number is a remainder: "10 % 3".
                    if let t = tokens, at + 1 < t.count {
                        switch t[at + 1] { case .number, .op("("): return v; default: break }
                    }
                    at += 1
                    v = Value(number: v.number / 100, percent: true)
                } else if take("!") {
                    guard v.number >= 0, v.number <= 170, v.number == v.number.rounded() else { return nil }
                    v = Value(number: tgamma(v.number + 1).rounded())
                } else { return v }
            }
        }

        private mutating func primary() -> Value? {
            switch next {
            case .number(let n): at += 1; return Value(number: n)
            case .op("("):
                at += 1
                guard let v = expression() else { return nil }
                // The closing bracket may not have been typed yet.
                if !take(")") && !atEnd { return nil }
                return v
            case .op("√"): at += 1; return unary().map { Value(number: $0.number.squareRoot()) }
            case .word(let w):
                at += 1
                switch w {
                case "pi": return Value(number: .pi)
                case "e": return Value(number: M_E)
                default:
                    let functions: [String: (Double) -> Double] = [
                        "sqrt": { $0.squareRoot() }, "sin": sin, "cos": cos, "tan": tan, "ln": log, "log": log10,
                        "abs": abs, "round": { $0.rounded() }, "floor": floor, "ceil": ceil,
                    ]
                    guard let f = functions[w], let v = unary() else { return nil }
                    return Value(number: f(v.number))
                }
            default: return nil
            }
        }
    }
}
