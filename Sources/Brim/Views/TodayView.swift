import SwiftUI
import BrimCore

/// The day in one card: what is playing, what is running, what is waiting, and what comes next.
struct TodayView: View {
    let media = Media.shared
    var body: some View {
        VStack(spacing: 10) {
            TodayHeader().padding(.bottom, 2)
            ZStack {
                if media.track != nil { PlayerRow().transition(.materialise) } else { WeatherStrip().transition(.materialise) }
            }
            .frame(height: 76)
            HStack(spacing: 10) { TimerCell(); FocusCell() }.frame(height: 64)
            StashCell().frame(height: 64)
            HStack(spacing: 10) { TasksCell(); GitHubCell() }.frame(height: 64)
            DayCard()
        }
        .padding(18)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct TodayHeader: View {
    let agenda = Agenda.shared
    var body: some View {
        TimelineView(.everyMinute) { t in
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(greeting).font(.system(size: 19, weight: .semibold, design: .rounded))
                    Text(t.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) + (agenda.next.map { " · \($0.title) at \($0.start.formatted(date: .omitted, time: .shortened))" } ?? ""))
                        .font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                }
                .lineLimit(1)
                Spacer(minLength: 10)
                Text(t.date, format: .dateTime.hour().minute()).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit().tracking(-0.4).fixedSize()
            }
        }
        .padding(.horizontal, 4).frame(height: 46, alignment: .top)
    }
    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        let hello = h < 5 ? "Still up" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
        let name = Demo.isOn ? "Alex" : NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return name.isEmpty ? hello : "\(hello), \(name.prefix(1).uppercased() + name.dropFirst())"
    }

}

/// The song, with its cover and its controls.
struct PlayerRow: View {
    let media = Media.shared, theme = Theme.shared
    @Environment(\.live) private var live
    @Local private var scrub: Double?
    var body: some View {
        let tint = media.tint ?? theme.accent
        HStack(spacing: 13) {
            Artwork(size: 64, radius: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(media.track?.title ?? "").font(.system(size: 14.5, weight: .semibold, design: .rounded))
                Text(media.track?.artist ?? "").font(.system(size: 12.5, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                TimelineView(.periodic(from: .now, by: live && media.isPlaying && scrub == nil ? 1 : 3600)) { t in
                    let total = media.track?.duration ?? 0, at = scrub.map { $0 * total } ?? media.position(at: t.date)
                    HStack(spacing: 7) {
                        Text(Countdown.clock(at.rounded(.down)))
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.16))
                                Capsule().fill(tint).frame(width: total > 0 ? max(5, g.size.width * min(1, at / total)) : 0)
                            }
                            .frame(height: scrub == nil ? 5 : 9).frame(maxHeight: .infinity).animation(Motion.select, value: scrub == nil)
                            .contentShape(.rect)
                            .gesture(DragGesture(minimumDistance: 0).onChanged { scrub = min(1, max(0, $0.location.x / g.size.width)) }
                                .onEnded { _ in if let s = scrub, total > 0 { media.seek(to: s * total) }; scrub = nil })
                        }
                        Text(Countdown.clock(total))
                    }
                    .font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                }
                .frame(height: 18)
            }
            .lineLimit(1)
            HStack(spacing: 2) {
                control("backward.fill", 14, "Previous", media.previous)
                control(media.isPlaying ? "pause.fill" : "play.fill", 20, media.isPlaying ? "Pause" : "Play", media.toggle)
                control("forward.fill", 14, "Next", media.next)
            }
        }
        .padding(.horizontal, 4)
    }
    private func control(_ s: String, _ size: CGFloat, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: s).contentTransition(.symbolEffect(.replace)).font(.system(size: size, weight: .semibold)).frame(width: 32, height: 36) }
            .buttonStyle(Press(scale: 0.84)).accessibilityLabel(name)
    }
}

/// The weather where you are, and the next hours of it.
struct WeatherStrip: View {
    let weather = Weather.shared
    var body: some View {
        Group {
            if let r = weather.report {
                HStack(spacing: 11) {
                    Image(systemName: Weather.symbol(r.code, day: r.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 25))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(r.temperature)°").font(.system(size: 23, weight: .semibold, design: .rounded)).tracking(-0.5)
                        Text(Weather.words(r.code)).font(.system(size: 12, weight: .semibold, design: .rounded))
                        Text(r.city).font(.system(size: 11.5, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                    }
                    Spacer(minLength: 6)
                    ForEach(r.hours.prefix(4)) { h in
                        VStack(spacing: 4) {
                            Text(h.label.replacing(" ", with: "").lowercased()).foregroundStyle(.white.opacity(0.7))
                            Image(systemName: Weather.symbol(h.code, day: h.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 12)).frame(height: 14)
                            Text("\(h.temperature)°").fontWeight(.semibold)
                        }
                        .font(.system(size: 11.5, weight: .medium, design: .rounded)).frame(width: 34)
                    }
                }
                .lineLimit(1).padding(.leading, 15).padding(.trailing, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { Sky(report: r, showsSun: false) }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: weather.failed ? "wifi.exclamationmark" : "cloud.sun.fill")
                    Text(weather.failed ? "No forecast for \(weather.place) just now" : "Looking outside…")
                }
                .font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.07))
            }
        }
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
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

// MARK: The small cards

private struct Cell<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 5) { content() }
            .padding(.horizontal, 14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
private struct Line: View {
    let text: String
    var dim = false
    var body: some View { Text(text).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(dim ? 0.42 : 0.96)).lineLimit(1) }
}

private struct TimerCell: View {
    let countdown = Countdown.shared
    @Local private var choosing = false
    var body: some View {
        let mine = countdown.run.map { !$0.isFocus } ?? false
        ZStack {
            if mine { RunningCell(symbol: "timer").transition(.materialise) } else if choosing {
                HStack(spacing: 5) {
                    ForEach([5, 10, 20, 45], id: \.self) { m in
                        Button { choosing = false; countdown.start(seconds: m * 60) } label: { Text("\(m)").font(.system(size: 13.5, weight: .semibold, design: .rounded)).frame(maxWidth: .infinity).frame(height: 36) }
                            .buttonStyle(Lit(radius: 11, base: 0.09)).accessibilityLabel("\(m) minutes")
                    }
                }
                .padding(.horizontal, 10).transition(.materialise)
            } else {
                Button { withAnimation(Motion.settle) { choosing = true } } label: { Cell { Label2(symbol: "timer", name: "Timer"); Line(text: "Start one", dim: true) } }.buttonStyle(Lit(radius: 18)).transition(.materialise)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).card()
    }
}

private struct FocusCell: View {
    let countdown = Countdown.shared
    var body: some View {
        ZStack {
            if countdown.run?.isFocus == true { RunningCell(symbol: "moon.fill").transition(.materialise) } else {
                Button { countdown.start(seconds: 1500, focus: true) } label: {
                    Cell { Label2(symbol: "moon.fill", name: "Focus", detail: countdown.sessionsToday > 0 ? "\(countdown.sessionsToday) today" : ""); Line(text: "Start 25 minutes", dim: true) }
                }.buttonStyle(Lit(radius: 18)).transition(.materialise)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).card()
    }
}

private struct RunningCell: View {
    let symbol: String
    let countdown = Countdown.shared, theme = Theme.shared
    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Label2(symbol: symbol, name: countdown.run?.label ?? "")
                CountdownText(size: 20).foregroundStyle(theme.accent)
            }
            button(countdown.run?.pausedWith == nil ? "pause.fill" : "play.fill", countdown.run?.pausedWith == nil ? "Pause" : "Resume", countdown.togglePause)
            button("xmark", "Stop", countdown.stop)
        }
        .padding(.leading, 14).padding(.trailing, 9)
    }
    private func button(_ s: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: s).font(.system(size: 11, weight: .bold)).frame(width: 28, height: 28).background(.white.opacity(0.1), in: .circle) }.buttonStyle(Press(scale: 0.88)).accessibilityLabel(name)
    }
}

private struct StashCell: View {
    let shelf = Shelf.shared
    @Local private var over = false
    var body: some View {
        Button { Island.shared.open(.shelf, pin: true) } label: {
            HStack(spacing: 0) {
                Cell {
                    Label2(symbol: "square.stack.3d.up.fill", name: "Shelf", detail: shelf.files.count > 3 ? "\(shelf.files.count) items" : "")
                    Line(text: shelf.files.first?.lastPathComponent ?? "Drop files here to keep them at hand", dim: shelf.files.isEmpty)
                }
                HStack(spacing: -9) { ForEach(shelf.files.prefix(3), id: \.self) { FileIcon(path: $0.path).frame(width: 34, height: 34) } }.padding(.trailing, shelf.files.isEmpty ? 0 : 14)
            }
        }
        .buttonStyle(Lit(radius: 18, base: over ? 0.1 : 0)).card()
        .onDrop(of: [.fileURL], isTargeted: $over) { take($0) }
    }
}

private struct TasksCell: View {
    let todos = Todos.shared
    var body: some View {
        Button { Island.shared.open(.tasks, pin: true) } label: {
            Cell { Label2(symbol: "checkmark", name: "To do", detail: todos.open.isEmpty ? "" : "\(todos.open.count) left"); Line(text: todos.open.first?.text ?? "All done", dim: todos.open.isEmpty) }
        }.buttonStyle(Lit(radius: 18)).card()
    }
}

private struct GitHubCell: View {
    let hub = GitHub.shared, theme = Theme.shared
    var body: some View {
        Button { Island.shared.open(.github, pin: true) } label: {
            Cell {
                Label2(symbol: "square.grid.4x3.fill", name: "GitHub", detail: hub.streak > 1 ? "\(hub.streak) days" : "")
                if hub.year == nil { Line(text: "Add your graph", dim: true) } else {
                    HStack(spacing: 3) {
                        ForEach(Array((hub.year?.days ?? []).suffix(12).enumerated()), id: \.offset) { _, d in RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(GitHubView.shade(d.level, theme.accent)).frame(width: 9, height: 9) }
                    }
                    .frame(height: 17)
                }
            }
        }.buttonStyle(Lit(radius: 18)).card()
    }
}

// MARK: The week

struct DayCard: View {
    let agenda = Agenda.shared, todos = Todos.shared, theme = Theme.shared, island = Island.shared
    @Local private var day = Calendar.current.startOfDay(for: .now)
    @Local private var entry = ""
    @Local private var trouble: String?
    @Namespace private var ns

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label2(symbol: "calendar", name: Calendar.current.isDateInToday(day) ? "Today" : day.formatted(.dateTime.weekday(.wide)))
                Button { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app")); island.close() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white.opacity(0.5)).frame(width: 24, height: 24) }
                    .buttonStyle(Press()).accessibilityLabel("Open Calendar")
            }
            .padding(.leading, 4).frame(height: 18)
            HStack(spacing: 0) {
                ForEach(agenda.week, id: \.self) { d in
                    let on = Calendar.current.isDate(d, inSameDayAs: day), today = Calendar.current.isDateInToday(d)
                    Button { withAnimation(Motion.select) { day = d } } label: {
                        VStack(spacing: 3) {
                            Text(d, format: .dateTime.weekday(.abbreviated)).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                            Text(d, format: .dateTime.day()).font(.system(size: 13.5, weight: .semibold, design: .rounded)).foregroundStyle(today ? .black.opacity(0.85) : .white.opacity(0.94))
                                .frame(width: 25, height: 25).background { if today { Circle().fill(theme.accent) } }
                            HStack(spacing: 2.5) { ForEach(agenda.on(d).prefix(3)) { _ in Circle().fill(theme.accent).frame(width: 3.5) } }.frame(height: 4)
                        }
                        .frame(maxWidth: .infinity).frame(height: 57)
                        .background { if on { RoundedRectangle(cornerRadius: 13, style: .continuous).fill(.white.opacity(0.11)).matchedGeometryEffect(id: "day", in: ns) } }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityLabel(d.formatted(.dateTime.weekday(.wide).day().month())).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            rows.frame(maxHeight: .infinity, alignment: .top)
            HStack(spacing: 8) {
                if trouble != nil { Image(systemName: "exclamationmark.circle").foregroundStyle(.orange) }
                Field(text: $entry, placeholder: trouble ?? "Add: Dentist 3pm, or a thing to do", editing: { island.typing = $0 }, submit: add)
            }
            .padding(.horizontal, 13).frame(height: 35).card(12)
        }
        .padding(12)
        .card()
    }

    @ViewBuilder private var rows: some View {
        let events = agenda.on(day), today = Calendar.current.isDateInToday(day)
        // Past events have had their turn; what is left of today comes first.
        let sorted = today ? events.filter { $0.allDay || $0.end > .now } + events.filter { !$0.allDay && $0.end <= .now } : events
        let room = 3
        VStack(alignment: .leading, spacing: 5) {
            if !agenda.canRead {
                Button(action: agenda.ask) {
                    HStack {
                        Text("Show my calendar here").font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        Spacer(); Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.4))
                    }.padding(.horizontal, 13).frame(height: 35)
                }.buttonStyle(Lit(radius: 12, base: 0.07))
            } else if events.isEmpty {
                Text(today ? "Nothing planned. Enjoy it." : "Nothing planned").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.42)).frame(maxWidth: .infinity, minHeight: 90)
            }
            ForEach(sorted.prefix(room)) { e in
                HStack(spacing: 0) {
                    Text(e.allDay ? "All day" : e.start.formatted(date: .omitted, time: .shortened)).foregroundStyle(.white.opacity(0.55)).frame(width: 82, alignment: .leading).monospacedDigit()
                    Text(e.title)
                    Spacer(minLength: 6)
                    Circle().fill(e.color).frame(width: 6)
                }
                .font(.system(size: 13.5, weight: .semibold, design: .rounded)).lineLimit(1)
                .padding(.horizontal, 13).frame(height: 35).card(12, fill: 0.06)
                .opacity(today && !e.allDay && e.end <= .now ? 0.5 : 1)
            }
            if sorted.count > room { Text("\(sorted.count - room) more").font(.system(size: 12.5, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.5)).padding(.leading, 13) }
        }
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

// MARK: Things to do

struct TasksView: View {
    let todos = Todos.shared, theme = Theme.shared, island = Island.shared
    @Local private var entry = ""
    var body: some View {
        VStack(spacing: 12) {
            PageHeader(title: "To do") { Text(todos.open.isEmpty ? "" : "\(todos.open.count) left").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.5)) }
            ScrollView {
                VStack(spacing: 5) {
                    ForEach(todos.items) { t in
                        Button { todos.finish(t) } label: {
                            HStack(spacing: 11) {
                                Image(systemName: t.done ? "checkmark.circle.fill" : "circle").contentTransition(.symbolEffect(.replace)).font(.system(size: 17)).foregroundStyle(t.done ? theme.accent : .white.opacity(0.4))
                                Text(t.text).strikethrough(t.done).opacity(t.done ? 0.45 : 1).lineLimit(2).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 14, weight: .semibold, design: .rounded)).padding(.horizontal, 13).frame(minHeight: 42)
                        }
                        .buttonStyle(Lit(radius: 13, base: 0.06)).transition(.materialise).accessibilityValue(t.done ? "Done" : "To do")
                    }
                    if todos.items.isEmpty { Text("All done").font(.system(size: 13.5, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.42)).frame(maxWidth: .infinity, minHeight: 200) }
                }
            }
            .scrollIndicators(.never)
            Field(text: $entry, placeholder: "Add a thing to do", editing: { island.typing = $0 }, submit: { let s = entry.trimmingCharacters(in: .whitespaces); if !s.isEmpty { todos.add(s); entry = "" } })
                .padding(.horizontal, 13).frame(height: 38).card(13)
        }
        .padding(18)
    }
}
