import SwiftUI
import BrimCore

struct TodayView: View {
    let media = Media.shared
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 12) {
                if media.track != nil {
                    PlayerCard().transition(.scale(scale: 0.95).combined(with: .opacity))
                    WeatherCard(small: true)
                } else {
                    WeatherCard(small: false)
                }
                TimerCard()
            }
            .frame(width: 296)
            DayCard()
        }
    }
}

struct PlayerCard: View {
    let media = Media.shared, theme = Theme.shared
    @Environment(\.live) private var live
    @Local private var scrub: Double?
    var body: some View {
        let tint = media.tint ?? theme.accent
        VStack(spacing: 8) {
            HStack(spacing: 11) {
                Artwork(size: 50, radius: 10)
                    .scaleEffect(media.isPlaying ? 1 : 0.9).animation(Motion.bounce, value: media.isPlaying)
                    .shadow(color: tint.opacity(0.35), radius: 10, y: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(media.track?.title ?? "").font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(media.track?.artist ?? "").font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button {
                    Prefs.shared.lyrics.toggle(); media.fetchLyrics()
                } label: { Image(systemName: "quote.bubble.fill").font(.system(size: 12)).foregroundStyle(Prefs.shared.lyrics ? tint : .white.opacity(0.35)).frame(width: 26, height: 26) }
                    .buttonStyle(Press()).help("Lyrics under the notch. Looks the song up on lrclib.net.").accessibilityLabel("Lyrics")
            }
            HStack(spacing: 6) {
                control("backward.fill", 13, "Previous", media.previous)
                control(media.isPlaying ? "pause.fill" : "play.fill", 18, media.isPlaying ? "Pause" : "Play", media.toggle)
                control("forward.fill", 13, "Next", media.next)
                TimelineView(.periodic(from: .now, by: live && media.isPlaying && scrub == nil ? 0.5 : 3600)) { t in
                    let total = media.track?.duration ?? 0, at = scrub.map { $0 * total } ?? media.position(at: t.date)
                    HStack(spacing: 7) {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.14))
                                Capsule().fill(tint).frame(width: total > 0 ? max(4, g.size.width * min(1, at / total)) : 0)
                            }
                            .frame(height: scrub == nil ? 5 : 9).frame(maxHeight: .infinity)
                            .animation(Motion.bounce, value: scrub == nil)
                            .contentShape(.rect)
                            .gesture(DragGesture(minimumDistance: 0).onChanged { scrub = min(1, max(0, $0.location.x / g.size.width)) }
                                .onEnded { _ in if let s = scrub, total > 0 { media.seek(to: s * total) }; scrub = nil })
                        }
                        Text(Countdown.clock(at.rounded(.down))).font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.5)).frame(width: 34, alignment: .trailing)
                    }
                }
                .padding(.leading, 6)
            }
            .frame(height: 28)
        }
        .padding(12)
        .card()
    }
    private func control(_ s: String, _ size: CGFloat, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: s).contentTransition(.symbolEffect(.replace)).font(.system(size: size, weight: .semibold)).frame(width: 28, height: 28) }
            .buttonStyle(Press(scale: 0.86)).accessibilityLabel(name)
    }
}

struct WeatherCard: View {
    let small: Bool
    let weather = Weather.shared
    var body: some View {
        let r = weather.report
        Group {
            if let r, small {
                VStack(spacing: 0) {
                    HStack(spacing: 9) {
                        Text("\(r.temperature)°").font(.system(size: 26, weight: .semibold, design: .rounded)).tracking(-0.6)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Weather.words(r.code)).font(.system(size: 12, weight: .semibold))
                            Text(r.city).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                        }
                        Spacer()
                        Text("\(r.high)° / \(r.low)°").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer(minLength: 0)
                    HourRow(hours: r.hours)
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
            } else if let r {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(r.temperature)°").font(.system(size: 44, weight: .semibold, design: .rounded)).tracking(-1.5)
                            Text("\(Weather.words(r.code)) in \(r.city)").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                        }
                        Spacer()
                        Text("\(r.high)° / \(r.low)°").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.8)).padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                    HourRow(hours: r.hours)
                }
                .padding(14)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: weather.failed ? "wifi.exclamationmark" : "cloud.sun.fill").font(.system(size: 20))
                    Text(weather.failed ? "No forecast for \(weather.place) just now" : "Looking outside…").font(.system(size: 12))
                }
                .foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { if let r { Sky(report: r, showsSun: !small) } else { Color.white.opacity(0.07) } }
        .clipShape(.rect(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct HourRow: View {
    let hours: [Weather.Hour]
    var body: some View {
        HStack {
            ForEach(hours) { h in
                VStack(spacing: 4) {
                    Text(h.label).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                    Image(systemName: Weather.symbol(h.code, day: h.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 13)).frame(height: 15)
                    Text("\(h.temperature)°").font(.system(size: 12, weight: .semibold, design: .rounded))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// The sky over the forecast's town: right colours for the hour, sun or moon where it stands, rain when it rains.
struct Sky: View {
    let report: Weather.Report
    var showsSun = true
    @Environment(\.live) private var live
    var body: some View {
        let dull = report.code >= 3
        let day: [Color] = dull ? [Color(red: 0.3, green: 0.36, blue: 0.44), Color(red: 0.42, green: 0.47, blue: 0.53)] : [Color(red: 0.1, green: 0.36, blue: 0.68), Color(red: 0.32, green: 0.56, blue: 0.79)]
        let night: [Color] = dull ? [Color(red: 0.09, green: 0.11, blue: 0.16), Color(red: 0.16, green: 0.19, blue: 0.26)] : [Color(red: 0.04, green: 0.06, blue: 0.17), Color(red: 0.13, green: 0.16, blue: 0.35)]
        let length = max(1, report.sunset.timeIntervalSince(report.sunrise))
        let through = Date.now.timeIntervalSince(report.sunrise) / length
        let edge = report.isDay && (through < 0.08 || through > 0.9)
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: report.isDay ? (edge ? [Color(red: 0.26, green: 0.28, blue: 0.52), Color(red: 0.82, green: 0.46, blue: 0.34)] : day) : night, startPoint: .top, endPoint: .bottom)
                if !dull, showsSun {
                    let t = report.isDay ? min(1, max(0, through)) : 0.72
                    let glow = report.isDay ? Color(red: 1, green: 0.86, blue: 0.55) : Color(red: 0.8, green: 0.85, blue: 1)
                    // It crosses the clear band between the words above and the hours below.
                    ZStack {
                        Circle().fill(RadialGradient(colors: [glow.opacity(0.5), glow.opacity(0)], center: .center, startRadius: 0, endRadius: 75)).frame(width: 150)
                        Circle().fill(glow).frame(width: 24)
                    }
                    .position(x: g.size.width * (0.1 + 0.8 * t), y: g.size.height * (0.64 - 0.11 * sin(.pi * t)))
                }
                if live, report.code >= 51 { Falling(snow: (71...77).contains(report.code) || (85...86).contains(report.code)) }
            }
        }
    }
}

struct Falling: NSViewRepresentable {
    let snow: Bool
    func makeNSView(context: Context) -> NSView { Emitter(snow: snow) }
    func updateNSView(_: NSView, context: Context) {}
    final class Emitter: NSView {
        private let e = CAEmitterLayer()
        init(snow: Bool) {
            super.init(frame: .zero)
            wantsLayer = true
            guard !Motion.reduced else { return }
            let size = snow ? CGSize(width: 5, height: 5) : CGSize(width: 1.5, height: 14)
            let dot = NSImage(size: size, flipped: false) { NSColor.white.setFill(); NSBezierPath(roundedRect: $0, xRadius: $0.width / 2, yRadius: $0.width / 2).fill(); return true }
            let c = CAEmitterCell()
            c.contents = dot.cgImage(forProposedRect: nil, context: nil, hints: nil)
            c.birthRate = snow ? 14 : 55; c.lifetime = snow ? 7 : 1.2
            c.velocity = snow ? 26 : 260; c.velocityRange = snow ? 12 : 60
            c.emissionLongitude = -.pi / 2 - 0.08; c.emissionRange = snow ? 0.4 : 0
            c.alphaRange = 0.2; c.scale = 0.7; c.scaleRange = 0.4
            c.color = NSColor.white.withAlphaComponent(snow ? 0.75 : 0.32).cgColor
            e.emitterCells = [c]; e.emitterShape = .line
            layer?.addSublayer(e)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            e.frame = bounds; e.emitterPosition = CGPoint(x: bounds.midX, y: bounds.maxY + 8); e.emitterSize = CGSize(width: bounds.width + 30, height: 1)
        }
    }
}

struct TimerCard: View {
    let countdown = Countdown.shared, theme = Theme.shared
    @Environment(\.live) private var live
    var body: some View {
        ZStack {
            if let r = countdown.run {
                HStack(spacing: 11) {
                    TimelineView(.periodic(from: .now, by: live && r.pausedWith == nil ? 1 : 3600)) { Ring(value: countdown.left(at: $0.date) / max(1, r.total), color: theme.accent, line: 3.5) }.frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 0) {
                        CountdownText(size: 19)
                        Text(r.label).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    }
                    Spacer()
                    round("+1", "Add a minute", countdown.addMinute)
                    round(r.pausedWith == nil ? "pause.fill" : "play.fill", r.pausedWith == nil ? "Pause" : "Resume", countdown.togglePause)
                    round("xmark", "Stop", countdown.stop)
                }
                .transition(.materialise)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "timer").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.5)).padding(.trailing, 3)
                    ForEach([5, 10, 20], id: \.self) { m in chip("\(m)") { countdown.start(seconds: m * 60) }.accessibilityLabel("\(m) minute timer") }
                    Spacer(minLength: 0)
                    if countdown.sessionsToday > 0 {
                        HStack(spacing: 3) { ForEach(0..<min(6, countdown.sessionsToday), id: \.self) { _ in Circle().fill(theme.accent).frame(width: 5) } }.help("Focus sessions since Brim opened")
                    }
                    chip("Focus 25", symbol: "moon.fill") { countdown.start(seconds: 1500, focus: true) }
                }
                .transition(.materialise)
            }
        }
        .padding(.horizontal, 12).frame(height: 54).frame(maxWidth: .infinity)
        .card()
    }
    private func chip(_ s: String, symbol: String? = nil, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 5) { if let symbol { Image(systemName: symbol).font(.system(size: 10)) }; Text(s) }
                .font(.system(size: 12.5, weight: .semibold, design: .rounded)).padding(.horizontal, 11).frame(minWidth: 38).frame(height: 30).background(.white.opacity(0.09), in: .capsule)
        }.buttonStyle(Press())
    }
    private func round(_ s: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Group { if s == "+1" { Text(s).font(.system(size: 11, weight: .bold, design: .rounded)) } else { Image(systemName: s).contentTransition(.symbolEffect(.replace)).font(.system(size: 11, weight: .bold)) } }
                .frame(width: 30, height: 30).background(.white.opacity(0.1), in: .circle)
        }.buttonStyle(Press(scale: 0.88)).accessibilityLabel(name)
    }
}

struct DayCard: View {
    let agenda = Agenda.shared, todos = Todos.shared, theme = Theme.shared, island = Island.shared
    @Local private var day = Calendar.current.startOfDay(for: .now)
    @Local private var entry = ""
    @Local private var trouble: String?
    @Namespace private var ns

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(greeting).font(.system(size: 15, weight: .semibold)).lineLimit(1).padding(.leading, 4)
            HStack(spacing: 0) {
                ForEach(agenda.week, id: \.self) { d in
                    let on = Calendar.current.isDate(d, inSameDayAs: day), today = Calendar.current.isDateInToday(d)
                    Button { withAnimation(Motion.select) { day = d } } label: {
                        VStack(spacing: 3) {
                            Text(d, format: .dateTime.weekday(.narrow)).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                            Text(d, format: .dateTime.day()).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(today ? theme.accent : .white.opacity(0.9))
                            HStack(spacing: 2) { ForEach(agenda.on(d).prefix(3)) { Circle().fill($0.color).frame(width: 3.5) } }.frame(height: 4)
                        }
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background { if on { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.12)).matchedGeometryEffect(id: "day", in: ns) } }
                    }
                    .buttonStyle(Press()).accessibilityLabel(d.formatted(.dateTime.weekday(.wide).day().month()))
                }
            }
            rows.frame(maxHeight: .infinity, alignment: .top)
            HStack(spacing: 8) {
                Image(systemName: trouble == nil ? "plus" : "exclamationmark.circle").font(.system(size: 11, weight: .bold)).foregroundStyle(trouble == nil ? .white.opacity(0.4) : .orange)
                Field(text: $entry, placeholder: trouble ?? "Gym Fri 7am, or a thing to do", editing: { island.typing = $0 }, submit: add)
            }
            .padding(.horizontal, 11).frame(height: 32).card(11)
        }
        .padding(12)
        .card()
    }

    @ViewBuilder private var rows: some View {
        let events = agenda.on(day), today = Calendar.current.isDateInToday(day)
        // Past events have had their turn; what is left of today comes first.
        let live = today ? events.filter { $0.allDay || $0.end > .now } + events.filter { !$0.allDay && $0.end <= .now } : events
        let room = 5, tasks = today ? todos.items : []
        let shown = Array(live.prefix(max(room - min(2, tasks.count), 1)))
        VStack(spacing: 1) {
            if !agenda.canRead {
                Button(action: agenda.ask) {
                    HStack(spacing: 9) {
                        Image(systemName: "calendar").foregroundStyle(theme.accent)
                        Text("Show my calendar here").font(.system(size: 12.5, weight: .semibold))
                        Spacer(); Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.35))
                    }.padding(.horizontal, 10).frame(height: 32)
                }.buttonStyle(Press(scale: 0.98))
            }
            ForEach(shown) { e in
                HStack(spacing: 9) {
                    Capsule().fill(e.color).frame(width: 3, height: 15)
                    Text(e.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(e.allDay ? "All day" : e.start.formatted(date: .omitted, time: .shortened)).font(.system(size: 11.5, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                }
                .padding(.horizontal, 6).frame(height: 24).opacity(today && !e.allDay && e.end <= .now ? 0.45 : 1)
            }
            ForEach(tasks.prefix(room - shown.count - (agenda.canRead ? 0 : 1))) { t in
                Button { todos.finish(t) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: t.done ? "checkmark.circle.fill" : "circle").contentTransition(.symbolEffect(.replace)).font(.system(size: 13)).foregroundStyle(t.done ? theme.accent : .white.opacity(0.4))
                        Text(t.text).font(.system(size: 12.5, weight: .medium)).strikethrough(t.done).lineLimit(1).opacity(t.done ? 0.45 : 1)
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 2).frame(height: 24)
                }
                .buttonStyle(Press(scale: 0.98)).transition(.opacity)
            }
            if agenda.canRead, live.isEmpty, tasks.isEmpty {
                Text(today ? "Nothing planned. Enjoy it." : "Nothing planned").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.4)).frame(maxWidth: .infinity).padding(.top, 26)
            }
        }
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        let hello = h < 5 ? "Still up" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
        let name = Demo.isOn ? "Alex" : NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return name.isEmpty ? hello : "\(hello), \(name.prefix(1).uppercased() + name.dropFirst())"
    }

    private func add() {
        let text = entry.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        trouble = nil
        if case .event(let title, let start) = Phrase.parse(text) {
            guard agenda.canRead else { agenda.ask(); return }
            guard agenda.add(title, at: start) else { entry = ""; trouble = "Calendar would not take that"; return }
            withAnimation(Motion.select) { day = Calendar.current.startOfDay(for: start) }
        } else {
            todos.add(text)
            withAnimation(Motion.select) { day = Calendar.current.startOfDay(for: .now) }
        }
        entry = ""
    }
}
