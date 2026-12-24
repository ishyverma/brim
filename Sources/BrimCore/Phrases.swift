import Foundation

/// Things typed in plain words that Brim can do something about.
public enum Phrase: Equatable, Sendable {
    case timer(seconds: Int, label: String)
    case focus(minutes: Int)
    case todo(String)
    case event(title: String, start: Date)

    public static func parse(_ text: String, now: Date = .now, calendar: Calendar = .current) -> Phrase? {
        let text = text.trimmingCharacters(in: .whitespaces)
        let lower = text.lowercased()

        for word in ["set a timer for ", "set timer for ", "set timer ", "timer for ", "timer ", "countdown "] where lower.hasPrefix(word) {
            guard let (seconds, rest) = duration(String(text.dropFirst(word.count)), bareNumberIsMinutes: true) else { return nil }
            return .timer(seconds: seconds, label: rest)
        }
        if lower == "focus" { return .focus(minutes: 25) }
        if lower.hasPrefix("focus ") {
            guard let (seconds, rest) = duration(String(text.dropFirst(6)), bareNumberIsMinutes: true), rest.isEmpty, seconds >= 60 else { return nil }
            return .focus(minutes: seconds / 60)
        }
        for word in ["todo ", "to do ", "add "] where lower.hasPrefix(word) {
            let rest = text.dropFirst(word.count).trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? nil : .todo(rest)
        }
        // "10 min tea" on its own is a timer too.
        if let (seconds, rest) = duration(text, bareNumberIsMinutes: false) { return .timer(seconds: seconds, label: rest) }
        return event(text, now: now, calendar: calendar)
    }

    /// Reads `1h30m`, `90 s`, `10 min tea`. Returns what is left as a label.
    static func duration(_ text: String, bareNumberIsMinutes: Bool) -> (Int, String)? {
        var rest = Substring(text.trimmingCharacters(in: .whitespaces)), total = 0.0, found = false
        let part = #/^(\d+(?:\.\d+)?)\s*(hours|hour|hrs|hr|h|minutes|minute|mins|min|m|seconds|second|secs|sec|s)(?![A-Za-z])\s*/#.ignoresCase()
        let tight = #/^(\d+(?:\.\d+)?)(h|m|s)(?=\d)/#.ignoresCase()
        while true {
            guard let m = (try? tight.firstMatch(in: rest)) ?? (try? part.firstMatch(in: rest)), let n = Double(m.output.1) else { break }
            switch m.output.2.lowercased().first {
            case "h": total += n * 3600
            case "m": total += n * 60
            default: total += n
            }
            found = true
            rest = rest[m.range.upperBound...]
        }
        if !found, bareNumberIsMinutes, let m = try? #/^(\d+(?:\.\d+)?)(?:\s+|$)/#.firstMatch(in: rest), let n = Double(m.output.1) {
            total = n * 60; found = true
            rest = rest[m.range.upperBound...]
        }
        guard found, total >= 1, total <= 86_400 else { return nil }
        return (Int(total), rest.trimmingCharacters(in: .whitespaces))
    }

    /// Reads `Gym Fri 7am`, `Dentist tomorrow 3:30pm`, `Call Sam 15:00`.
    static func event(_ text: String, now: Date, calendar: Calendar) -> Phrase? {
        var words = text.split(separator: " ").map(String.init)
        var day: Date?, hour: Int?, minute = 0
        let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        let full = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        let today = calendar.startOfDay(for: now)
        var weekday: Int?

        words.removeAll { word in
            let w = word.lowercased().trimmingCharacters(in: .punctuationCharacters)
            if day == nil {
                if w == "today" || w == "tonight" { day = today; return true }
                if w == "tomorrow" || w == "tmrw" { day = calendar.date(byAdding: .day, value: 1, to: today); return true }
                if let i = names.firstIndex(of: w) ?? full.firstIndex(of: w) {
                    weekday = i + 1
                    let ahead = (i + 1 - calendar.component(.weekday, from: now) + 7) % 7
                    day = calendar.date(byAdding: .day, value: ahead, to: today)
                    return true
                }
            }
            if hour == nil {
                if let m = w.wholeMatch(of: #/(\d{1,2})(?:[:.](\d{2}))?(am|pm)/#), let h = Int(m.output.1), (1...12).contains(h) {
                    hour = h % 12 + (m.output.3 == "pm" ? 12 : 0)
                    minute = m.output.2.flatMap { Int($0) } ?? 0
                    return true
                }
                if let m = w.wholeMatch(of: #/(\d{1,2}):(\d{2})/#), let h = Int(m.output.1), h < 24 {
                    hour = h; minute = Int(m.output.2) ?? 0
                    return true
                }
                if w == "noon" { hour = 12; return true }
            }
            return false
        }
        // A time is what separates an event from any other sentence.
        guard let hour, minute < 60 else { return nil }
        words.removeAll { ["at", "on"].contains($0.lowercased()) }
        let title = words.joined(separator: " ")
        guard !title.isEmpty, var start = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day ?? today) else { return nil }
        if start <= now {
            if weekday != nil { start = calendar.date(byAdding: .day, value: 7, to: start) ?? start }
            else if day == nil { start = calendar.date(byAdding: .day, value: 1, to: start) ?? start }
        }
        return .event(title: title, start: start)
    }
}
