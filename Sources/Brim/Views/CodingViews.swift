import BrimCore
import SwiftUI

// MARK: LeetCode

struct LeetCodeRest: View {
    let code = LeetCode.shared, theme = Theme.shared
    var body: some View {
        // The day ends at midnight in UTC, and the count with it.
        TimelineView(.everyMinute) { _ in
            HStack(spacing: 6) {
                // Lit once something has been handed in today.
                Image(systemName: code.today > 0 ? "flame.fill" : "flame").font(.system(size: 13, weight: .semibold)).foregroundStyle(code.today > 0 ? theme.accent : .white.opacity(0.6))
                if code.page == nil { Text(Prefs.shared.leetcode.isEmpty ? "Add LeetCode" : code.trouble == .none ? "LeetCode" : code.trouble == .offline ? "LeetCode offline" : "LeetCode name?") }
                else { Text("\(code.streak)"); Text(code.streak == 1 ? "day" : "days").foregroundStyle(.white.opacity(0.55)) }
            }
        }
    }
}

/// How many days in a row, the year they are part of, and the problem of the day.
struct LeetCodeView: View {
    let code = LeetCode.shared, theme = Theme.shared
    @Local private var name = ""
    @Local private var over: GitHub.Day?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let page = code.page {
                TimelineView(.everyMinute) { _ in
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .firstTextBaseline, spacing: 22) {
                            Figure("\(code.streak)", code.streak == 1 ? "day in a row" : "days in a row"); Figure("\(code.longest)", "longest"); Figure(page.solved.formatted(), "solved")
                            Spacer()
                            if let d = over, let date = try? Date(d.date, strategy: .iso8601.year().month().day()) {
                                Text("\(d.count == 0 ? "None" : "\(d.count)") on \(date.formatted(Self.day))").foregroundStyle(.white.opacity(0.8))
                            } else {
                                Button { go("/u/\(page.user)/") } label: {
                                    HStack(spacing: 5) { Text("@" + page.user); Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)) }.foregroundStyle(.white.opacity(0.55))
                                }.buttonStyle(Press())
                            }
                        }
                        .font(.fig(13, .semibold)).frame(height: 38)
                        YearGraph(days: code.year, over: $over).accessibilityLabel("\(page.days.count) days with answers in two years")
                    }
                }
                daily
            } else { ask }
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    /// The squares are days in UTC, and are named as such.
    private static let day: Date.FormatStyle = { var f = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated); f.timeZone = .gmt; return f }()

    private var daily: some View {
        Button { go(code.daily?.link ?? "/problemset/") } label: {
            HStack(spacing: 9) {
                Image(systemName: code.today > 0 ? "checkmark.circle.fill" : "circle.dashed").font(.system(size: 13, weight: .semibold)).foregroundStyle(code.today > 0 ? theme.accent : .white.opacity(0.5))
                if let d = code.daily {
                    Text("\(d.number). \(d.title)").lineLimit(1)
                    Text(d.difficulty).font(.fig(12, .medium)).foregroundStyle(d.difficulty == "Easy" ? .green : d.difficulty == "Hard" ? .red : .orange)
                } else { Text("Today’s problem") }
                Spacer(minLength: 8)
                Text(code.today > 0 ? "\(code.today) handed in today" : "Nothing yet. The day ends at \(LeetCode.dayEnds.formatted(date: .omitted, time: .shortened))").font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.5))
                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
            }
            .font(.fig(13, .semibold)).padding(.horizontal, 13).frame(height: 36)
        }
        .buttonStyle(Lit(radius: 12, base: 0.06))
    }
    private func go(_ path: String) {
        guard let u = URL(string: path, relativeTo: URL(string: "https://leetcode.com")), u.host() == "leetcode.com" else { return }
        NSWorkspace.shared.open(u.absoluteURL); Island.shared.close()
    }

    private var ask: some View {
        VStack(spacing: 12) {
            Text("Your LeetCode streak, on the bar").font(.fig(18, .semibold))
            HStack(spacing: 8) {
                Field(text: $name, placeholder: "Your LeetCode name", size: 14, editing: { Island.shared.typing = $0 }, submit: connect).padding(.horizontal, 14).frame(width: 230, height: 38).card(13)
                Button(action: connect) { Text(code.reading ? "Looking…" : "Show it").font(.fig(13.5, .semibold)).foregroundStyle(.black.opacity(0.85)).frame(width: 92, height: 38).background(theme.accent, in: .rect(cornerRadius: 13, style: .continuous)) }
                    .buttonStyle(Press()).disabled(code.reading)
            }
            Text(code.trouble == .noSuchUser ? "LeetCode knows no one by that name." : code.trouble == .offline ? "LeetCode did not answer. Try again in a moment." : "The one in your profile’s address. Only the public page is read.")
                .font(.fig(12.5, .medium)).foregroundStyle(code.trouble == .none ? .white.opacity(0.5) : .orange)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func connect() {
        // The whole address will do as well.
        let typed = name.trimmingCharacters(in: .whitespaces).replacing("@", with: ""), last = typed.split(separator: "/").last.map(String.init) ?? ""
        guard !last.isEmpty else { return }
        Prefs.shared.leetcode = last
        code.refresh(force: true)
    }
}

// MARK: Contests

extension Coding.Site {
    var color: Color { self == .leetcode ? Color(red: 1, green: 0.63, blue: 0.09) : Color(red: 0.36, green: 0.62, blue: 1) }
    var letters: String { self == .leetcode ? "LC" : "CF" }
}

struct ContestsRest: View {
    let contests = Contests.shared
    var body: some View {
        TimelineView(.everyMinute) { _ in
            // The time itself: the timeline's own is that of the last full minute.
            let now = Date.now
            HStack(spacing: 7) {
                Image(systemName: "trophy.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.shared.accent)
                if let c = contests.coming(now).first {
                    Glide1(strong: c.short, limit: 120)
                    Text(Coding.wait(until: c.start, from: now)).foregroundStyle(c.start <= now ? .green : .white.opacity(0.55))
                } else { Text(contests.hasLooked && contests.silent.isEmpty ? "No contests" : "Contests").foregroundStyle(.white.opacity(0.6)) }
            }
        }
    }
}

/// What is coming on both sites, soonest first. A click opens its page.
struct ContestsView: View {
    let contests = Contests.shared, theme = Theme.shared, prefs = Prefs.shared
    @Local private var only: Coding.Site?

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = Date.now, all = contests.coming(now), list = all.filter { only == nil || $0.site == only }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Text("Contests").font(.fig(18, .semibold))
                    Spacer()
                    let on = prefs.contestReminders
                    Button { prefs.contestReminders.toggle() } label: {
                        Image(systemName: on ? "bell.fill" : "bell.slash").font(.system(size: 11.5, weight: .semibold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(on ? theme.accent : .white.opacity(0.4)).frame(width: 27, height: 27).background(.white.opacity(0.07), in: .circle)
                    }
                    .buttonStyle(Press(scale: 0.9)).help(on ? "Reminds you 15 and 5 minutes before" : "No reminders").accessibilityLabel("Remind me before a contest").accessibilityAddTraits(on ? .isSelected : [])
                    ForEach(Coding.Site.allCases, id: \.self) { s in
                        Button { withAnimation(Motion.settle) { only = only == s ? nil : s } } label: {
                            HStack(spacing: 6) { Circle().fill(s.color).frame(width: 7, height: 7); Text(s.name) }.fixedSize()
                                .font(.fig(12, .semibold)).foregroundStyle(.white.opacity(only == nil || only == s ? 0.9 : 0.4)).padding(.horizontal, 10).frame(height: 27).background(.white.opacity(only == s ? 0.16 : 0.07), in: .capsule)
                        }
                        .buttonStyle(Press()).accessibilityAddTraits(only == s ? .isSelected : [])
                    }
                }
                .frame(height: 28)
                if list.isEmpty {
                    Text(!contests.hasLooked ? "Looking…" : contests.silent.isEmpty ? "Nothing has been announced." : "No answer. It will be tried again.").font(.fig(13, .medium)).foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView { VStack(spacing: 5) { ForEach(list) { c in line(c, now).transition(.materialise) } } }.scrollIndicators(.never).clipShape(.rect(cornerRadius: 14, style: .continuous))
                    if let s = contests.silent.first { Text("\(s.name) did not answer the last time.").font(.fig(12, .medium)).foregroundStyle(.orange) }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
    private func line(_ c: Coding.Contest, _ now: Date) -> some View {
        let on = c.start <= now
        return Button { NSWorkspace.shared.open(c.link); Island.shared.close() } label: {
            HStack(spacing: 11) {
                Text(c.site.letters).font(.fig(11, .bold)).foregroundStyle(c.site.color).frame(width: 30, height: 30).background(c.site.color.opacity(0.16), in: .rect(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.title.replacing("Codeforces Round", with: "Round")).font(.fig(13.5, .semibold))
                    Text("\(c.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())), \(Coding.length(c.length))").font(.fig(11.5, .medium)).foregroundStyle(.white.opacity(0.48))
                }
                Spacer(minLength: 6)
                Text(on ? "on now" : Coding.wait(until: c.start, from: now)).font(.fig(13, .semibold)).monospacedDigit().foregroundStyle(on ? .green : c.start.timeIntervalSince(now) < 86400 ? theme.accent : .white.opacity(0.6))
            }
            .lineLimit(1).padding(.horizontal, 10).frame(height: 48)
        }
        .buttonStyle(Lit(radius: 14, base: 0.06)).accessibilityLabel("\(c.site.name), \(c.title), \(c.start.formatted())")
    }
}
