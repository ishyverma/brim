import SwiftUI

/// A year at a glance, in the colours of the wallpaper.
struct GitHubView: View {
    let hub = GitHub.shared, theme = Theme.shared
    @Local private var name = GitHub.suggestion
    @Local private var over: GitHub.Day?
    private static let cell: CGFloat = 9, gap: CGFloat = 2.45

    static func shade(_ level: Int, _ accent: Color) -> Color { level == 0 ? .white.opacity(0.09) : accent.opacity([0, 0.34, 0.55, 0.78, 1][min(4, level)]) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if hub.year == nil { ask } else {
                HStack(alignment: .firstTextBaseline, spacing: 22) {
                    figure("\(hub.today)", "today"); figure("\(hub.streak)", hub.streak == 1 ? "day in a row" : "days in a row"); figure("\(hub.best)", "longest"); figure(hub.total.formatted(), "this year")
                    Spacer()
                    if let d = over, let date = try? Date(d.date, strategy: .iso8601.year().month().day()) {
                        Text("\(d.count == 0 ? "None" : "\(d.count)") on \(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))").foregroundStyle(.white.opacity(0.8))
                    } else {
                        Button { if let u = URL(string: "https://github.com/" + (hub.year?.user ?? "")) { NSWorkspace.shared.open(u); Island.shared.close() } } label: {
                            HStack(spacing: 5) { Text("@" + (hub.year?.user ?? "")); Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)) }.foregroundStyle(.white.opacity(0.55))
                        }.buttonStyle(Press())
                    }
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded)).frame(height: 38)
                graph
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func figure(_ n: String, _ what: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(n).font(.system(size: 25, weight: .semibold, design: .rounded)).monospacedDigit().tracking(-0.4)
            Text(what).font(.system(size: 12.5, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.5))
        }
        .fixedSize()
    }

    private var graph: some View {
        let weeks = hub.weeks, step = Self.cell + Self.gap
        return VStack(alignment: .leading, spacing: 7) {
            Canvas { c, _ in
                for (x, w) in weeks.enumerated() {
                    for (y, d) in w.enumerated() {
                        let r = CGRect(x: CGFloat(x) * step, y: CGFloat(y) * step, width: Self.cell, height: Self.cell)
                        c.fill(Path(roundedRect: r, cornerRadius: 2.6, style: .continuous), with: .color(Self.shade(d.level, theme.accent)))
                        if d == over { c.stroke(Path(roundedRect: r.insetBy(dx: -0.6, dy: -0.6), cornerRadius: 3, style: .continuous), with: .color(.white), lineWidth: 1.4) }
                    }
                }
            }
            .frame(width: CGFloat(weeks.count) * step, height: 7 * step)
            .onContinuousHover { p in
                guard case .active(let at) = p, at.x >= 0, at.y >= 0 else { over = nil; return }
                let x = Int(at.x / step), y = Int(at.y / step)
                over = weeks.indices.contains(x) && weeks[x].indices.contains(y) ? weeks[x][y] : nil
            }
            .accessibilityLabel("\(hub.total) contributions in the last year")
            ZStack(alignment: .topLeading) {
                ForEach(months, id: \.week) { m in Text(m.name).fixedSize().offset(x: CGFloat(m.week) * step) }
            }
            .font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.45)).frame(height: 14, alignment: .topLeading)
        }
    }
    private var months: [(week: Int, name: String)] {
        var out: [(week: Int, name: String)] = [], last = ""
        for (i, w) in hub.weeks.enumerated() {
            let m = String(w[0].date.dropFirst(5).prefix(2))
            if m != last { last = m; if i < 50, out.last.map({ i - $0.week > 2 }) ?? true { out.append((i, Calendar.current.shortMonthSymbols[(Int(m) ?? 1) - 1])) } }
        }
        return out
    }

    private var ask: some View {
        VStack(spacing: 12) {
            Text("Your contribution graph, on the bar").font(.system(size: 18, weight: .semibold, design: .rounded))
            HStack(spacing: 8) {
                Field(text: $name, placeholder: "Your GitHub name", size: 14, editing: { Island.shared.typing = $0 }, submit: connect).padding(.horizontal, 14).frame(width: 230, height: 38).card(13)
                Button(action: connect) { Text(hub.reading ? "Looking…" : "Show it").font(.system(size: 13.5, weight: .semibold, design: .rounded)).foregroundStyle(.black.opacity(0.85)).frame(width: 92, height: 38).background(theme.accent, in: .rect(cornerRadius: 13, style: .continuous)) }
                    .buttonStyle(Press()).disabled(hub.reading)
            }
            Text(hub.trouble == .noSuchUser ? "GitHub knows no one by that name." : hub.trouble == .offline ? "GitHub did not answer. Try again in a moment." : "Only your public page is read. No password, no token.")
                .font(.system(size: 12.5, weight: .medium, design: .rounded)).foregroundStyle(hub.trouble == .none ? .white.opacity(0.5) : .orange)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func connect() {
        Prefs.shared.github = name.trimmingCharacters(in: .whitespaces).replacing("@", with: "")
        hub.refresh(force: true)
    }
}

// MARK: World clock

/// What time it is for everyone, and what it will be: drag to look ahead.
struct WorldView: View {
    let prefs = Prefs.shared, theme = Theme.shared
    @Local private var ahead = 0.0
    @Local private var entry = ""
    @Environment(\.live) private var live

    static func city(_ id: String) -> String { (id.split(separator: "/").last.map(String.init) ?? id).replacing("_", with: " ") }
    static func time(_ d: Date, _ id: String) -> String {
        var f = Date.FormatStyle(date: .omitted, time: .shortened); f.timeZone = TimeZone(identifier: id) ?? .current
        return d.formatted(f)
    }
    private static func offset(_ id: String, at d: Date) -> String {
        guard let z = TimeZone(identifier: id) else { return "" }
        let h = Double(z.secondsFromGMT(for: d) - TimeZone.current.secondsFromGMT(for: d)) / 3600
        var c = Calendar.current; c.timeZone = z
        let there = c.dateComponents([.day], from: d).day, here = Calendar.current.dateComponents([.day], from: d).day
        let n = abs(h) == abs(h).rounded() ? "\(Int(abs(h)))" : String(format: "%.1f", abs(h))
        return (h == 0 ? "Same time" : "\(n) h \(h > 0 ? "ahead" : "behind")") + (there != here ? h > 0 ? ", tomorrow" : ", yesterday" : "")
    }
    private var found: String? {
        let q = entry.lowercased().trimmingCharacters(in: .whitespaces).replacing(" ", with: "_")
        return q.count < 2 ? nil : TimeZone.knownTimeZoneIdentifiers.first { $0.lowercased().split(separator: "/").last?.hasPrefix(q) == true }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(ahead == 0 ? "World clock" : "In \(ahead.formatted(.number.precision(.fractionLength(0...1)))) hours").font(.system(size: 18, weight: .semibold, design: .rounded)).monospacedDigit()
                Spacer()
                if ahead != 0 { Button { withAnimation(Motion.settle) { ahead = 0 } } label: { Text("Now").font(.system(size: 12.5, weight: .semibold, design: .rounded)).padding(.horizontal, 12).frame(height: 27).background(.white.opacity(0.1), in: .capsule) }.buttonStyle(Press()).transition(.opacity) }
            }
            .frame(height: 28)
            TimelineView(.everyMinute) { t in
                let d = t.date.addingTimeInterval(ahead * 3600)
                VStack(spacing: 5) {
                    ForEach(prefs.zones.prefix(4), id: \.self) { z in Zone(id: z, detail: Self.offset(z, at: d), time: Self.time(d, z), dark: Self.isNight(d, z)) }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            FatSlider(symbol: "clock.arrow.circlepath", label: "Hours ahead", value: ahead / 24, color: theme.accent, change: { ahead = ($0 * 48).rounded() / 2 }, showsValue: false).frame(height: 38)
            HStack {
                Field(text: $entry, placeholder: "Add a city", editing: { Island.shared.typing = $0 }, submit: { if let f = found, !prefs.zones.contains(f) { withAnimation(Motion.settle) { prefs.zones = Array(([f] + prefs.zones).prefix(4)) }; entry = "" } })
                if let f = found { Text(Self.city(f) + " ↩").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(theme.accent) }
            }
            .padding(.horizontal, 13).frame(height: 36).card(12)
        }
        .padding(18)
        .onChange(of: live) { if !live { ahead = 0 } }
    }
    private static func isNight(_ d: Date, _ id: String) -> Bool {
        var c = Calendar.current; c.timeZone = TimeZone(identifier: id) ?? .current
        let h = c.component(.hour, from: d); return h < 7 || h >= 20
    }

    private struct Zone: View {
        let id: String, detail: String, time: String, dark: Bool
        @Local private var over = false
        var body: some View {
            HStack(spacing: 11) {
                Image(systemName: dark ? "moon.fill" : "sun.max.fill").font(.system(size: 13)).foregroundStyle(dark ? .white.opacity(0.45) : .yellow).frame(width: 18)
                VStack(alignment: .leading, spacing: 0) {
                    Text(WorldView.city(id)).font(.system(size: 14, weight: .semibold, design: .rounded))
                    Text(detail).font(.system(size: 11.5, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.48))
                }
                Spacer()
                if over, Prefs.shared.zones.count > 1 { Button { withAnimation(Motion.settle) { Prefs.shared.zones.removeAll { $0 == id } } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.white.opacity(0.5)) }.buttonStyle(Press()).accessibilityLabel("Remove \(WorldView.city(id))") }
                Text(time).font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            .lineLimit(1).padding(.horizontal, 12).frame(height: 42).card(13, fill: 0.06)
            .onHover { over = $0 }.transition(.materialise)
        }
    }
}
