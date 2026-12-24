import SwiftUI

/// The wallpaper's colours, drifting through an open island. Drawn once for each wallpaper and stretched after that.
enum Glow {
    static func draw(_ palette: Palette) -> NSImage? {
        let c = palette.colors
        let r = ImageRenderer(content: ZStack {
            Color.black.opacity(0.42)
            MeshGradient(width: 4, height: 4,
                points: [[0, 0], [0.33, 0], [0.66, 0], [1, 0], [0, 0.3], [0.3, 0.36], [0.72, 0.28], [1, 0.34], [0, 0.66], [0.36, 0.7], [0.74, 0.62], [1, 0.7], [0, 1], [0.33, 1], [0.66, 1], [1, 1]],
                colors: [.clear, .clear, .clear, .clear,
                         .clear, c[2].opacity(0.2), c[2].opacity(0.42), palette.accent.opacity(0.1),
                         c[1].opacity(0.28), palette.accent.opacity(0.13), c[2].opacity(0.5), c[1].opacity(0.35),
                         .clear, c[1].opacity(0.3), c[2].opacity(0.22), .clear])
                .saturation(1.25)
        }.frame(width: 360, height: 300))
        r.scale = 1
        return r.nsImage
    }
}

// MARK: At rest

struct RestView: View {
    let widget: Widget
    var body: some View {
        Group {
            switch widget {
            case .pill: PillRest()
            case .status: StatusRest()
            case .ai: AIRest()
            case .github: GitHubRest()
            case .screen: ScreenRest()
            case .ports: PortsRest()
            case .picker: PickerRest()
            case .memory: MemoryRest()
            case .processor: ProcessorRest()
            case .network: NetworkRest()
            case .world: WorldRest()
            case .next: NextRest()
            case .apps: EmptyView()
            }
        }
        .font(.fig(13)).monospacedDigit().foregroundStyle(.white.opacity(0.95)).lineLimit(1)
        .fixedSize()
        // The island is as wide as this, and the same room at both ends.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { Island.shared.measured(widget, $0) }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Sign: View {
    let name: String
    var body: some View { Image(systemName: name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.shared.accent) }
}

private struct AIRest: View {
    let ai = AIUsage.shared, theme = Theme.shared
    var body: some View {
        HStack(spacing: 7) {
            if let u = ai.claude.short.used {
                Rings(outer: ai.claude.week.used, inner: u, line: 2.6).frame(width: 19, height: 19)
                Text("\(Int((u * 100).rounded()))%")
            } else {
                Sign(name: "sparkle")
                Text(ai.claude.short.tokens > 0 ? AIView.short(ai.claude.short.tokens) : "Claude")
            }
            if let c = ai.codex.short.used ?? ai.codex.week.used {
                Rings(outer: ai.codex.week.used, inner: c, line: 2.6).frame(width: 19, height: 19).padding(.leading, 5)
                Text("\(Int((c * 100).rounded()))%")
            }
        }
    }
}

private struct ScreenRest: View {
    let time = ScreenTime.shared
    var body: some View {
        HStack(spacing: 8) {
            if time.top.isEmpty { Sign(name: "hourglass") } else { HStack(spacing: -6) { ForEach(time.top.prefix(3), id: \.path) { FileIcon(path: $0.path).frame(width: 20, height: 20) } } }
            Text(ScreenTime.words(time.today))
        }
    }
}

private struct PortsRest: View {
    let ports = Ports.shared
    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(ports.servers.isEmpty ? .white.opacity(0.3) : .green).frame(width: 7, height: 7)
            if let s = ports.servers.first {
                Text(":\(String(s.port))")
                if ports.servers.count > 1 { Text("+\(ports.servers.count - 1)").foregroundStyle(.white.opacity(0.5)) }
            } else { Text("No servers").foregroundStyle(.white.opacity(0.55)) }
        }
    }
}

private struct PickerRest: View {
    let swatches = Swatches.shared
    var body: some View {
        HStack(spacing: 8) {
            if let s = swatches.now {
                Circle().fill(s.color).frame(width: 15, height: 15).overlay { Circle().strokeBorder(.white.opacity(0.3), lineWidth: 1) }
                Text(s.hex)
            } else { Sign(name: "eyedropper.halffull"); Text("Pick a colour") }
        }
    }
}

private struct MemoryRest: View {
    let vitals = Vitals.shared
    var body: some View {
        HStack(spacing: 7) {
            Sign(name: "memorychip.fill")
            Text("\(Int((vitals.restingMemory * 100).rounded()))%")
            Capsule().fill(.white.opacity(0.16)).frame(width: 30, height: 5).overlay(alignment: .leading) { Capsule().fill(vitals.restingMemory > 0.9 ? .orange : Theme.shared.accent).frame(width: 30 * vitals.restingMemory) }
        }
        .watchingVitals(close: false)
    }
}
private struct ProcessorRest: View {
    let vitals = Vitals.shared
    var body: some View {
        HStack(spacing: 7) {
            Sign(name: "cpu.fill")
            Text("\(Int((vitals.restingCPU * 100).rounded()))%").frame(width: 32, alignment: .leading)
            Sparkline(values: Array(vitals.cpuHistory.suffix(12)), color: Theme.shared.accent, top: 1).frame(width: 30, height: 16)
        }
        .watchingVitals(close: false)
    }
}
private struct NetworkRest: View {
    let vitals = Vitals.shared
    var body: some View {
        HStack(spacing: 6) { Sign(name: "arrow.down"); Text(Vitals.rate(vitals.down)).frame(width: 68, alignment: .leading) }.watchingVitals(close: false)
    }
}

private struct GitHubRest: View {
    let hub = GitHub.shared, theme = Theme.shared
    var body: some View {
        if hub.year == nil {
            HStack(spacing: 7) { Sign(name: "square.grid.4x3.fill"); Text(Prefs.shared.github.isEmpty ? "Add GitHub" : hub.trouble == .none ? "GitHub" : "GitHub offline") }
        } else {
            HStack(spacing: 9) {
                Text("\(hub.today) today")
                HStack(spacing: 2.5) {
                    ForEach(Array((hub.year?.days ?? []).suffix(7).enumerated()), id: \.offset) { _, d in
                        RoundedRectangle(cornerRadius: 2.2, style: .continuous).fill(GitHubView.shade(d.level, theme.accent)).frame(width: 7.5, height: 7.5)
                    }
                }
            }
        }
    }
}

private struct WorldRest: View {
    var body: some View {
        let id = Prefs.shared.zones.first ?? "Europe/London"
        HStack(spacing: 7) {
            Sign(name: "globe.europe.africa.fill")
            Text(WorldView.city(id)).foregroundStyle(.white.opacity(0.55))
            TimelineView(.everyMinute) { Text(WorldView.time($0.date, id)) }
        }
    }
}

private struct NextRest: View {
    let agenda = Agenda.shared
    var body: some View {
        HStack(spacing: 7) {
            Sign(name: "calendar")
            if let e = agenda.next { Glide1(strong: e.title, limit: 130); Text(e.start, format: .dateTime.hour().minute()).foregroundStyle(.white.opacity(0.5)) } else { Text("All clear").foregroundStyle(.white.opacity(0.6)) }
        }
    }
}

private struct StatusRest: View {
    let island = Island.shared, system = System.shared, weather = Weather.shared
    var body: some View {
        HStack(spacing: 11) {
            if island.resting != .clock { Clock(size: 13).transition(.materialise) }
            if let r = weather.report {
                HStack(spacing: 5) {
                    Image(systemName: Weather.symbol(r.code, day: r.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 13))
                    Text("\(r.temperature)°").fixedSize()
                }
            }
            Image(systemName: system.wifi ? "wifi" : "wifi.slash").font(.system(size: 12.5, weight: .semibold)).opacity(system.wifi ? 1 : 0.5)
            if let b = system.battery {
                HStack(spacing: 5) {
                    Text("\(b)").fixedSize()
                    BatteryShape(level: Double(b) / 100, charging: system.charging)
                }
            }
        }
    }
}

private struct BatteryShape: View {
    let level: Double, charging: Bool
    var body: some View {
        HStack(spacing: 1.5) {
            RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.white.opacity(0.45), lineWidth: 1.2).frame(width: 25, height: 13)
                .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2.2, style: .continuous).fill(charging ? .green : level <= 0.15 ? .red : .white).frame(width: max(2, 20.2 * level), height: 8.2).padding(.leading, 2.4) }
                .overlay { if charging { Image(systemName: "bolt.fill").font(.system(size: 8)).foregroundStyle(.black.opacity(0.8)) } }
            Capsule().fill(.white.opacity(0.45)).frame(width: 1.8, height: 5)
        }
    }
}

struct Clock: View {
    let size: CGFloat
    var body: some View {
        TimelineView(.everyMinute) { t in
            HStack(spacing: 7) {
                Text(t.date, format: .dateTime.weekday(.abbreviated).day()).foregroundStyle(.white.opacity(0.5))
                Text(t.date, format: .dateTime.hour().minute()).foregroundStyle(.white.opacity(0.96))
            }
            .font(.fig(size)).monospacedDigit().fixedSize()
        }
    }
}

private struct PillRest: View {
    let island = Island.shared, media = Media.shared, countdown = Countdown.shared, theme = Theme.shared
    var body: some View {
        ZStack {
            switch island.resting {
            case .clock: Clock(size: 15).transition(.materialise)
            case .timer:
                HStack(spacing: 9) {
                    Image(systemName: countdown.run?.isFocus == true ? "moon.fill" : "timer").foregroundStyle(theme.accent).font(.system(size: 14, weight: .semibold))
                    CountdownText(size: 15, rolls: false)
                    if media.isPlaying { Spectrum(color: media.tint ?? theme.accent, playing: true).frame(width: 16, height: 12) }
                }
                .transition(.materialise)
            case .song:
                HStack(spacing: 10) {
                    Artwork(size: island.barHeight - 14, radius: 9)
                    ZStack(alignment: .leading) {
                        if let l = island.lyric { Glide1(strong: l, size: 13.5, limit: 230, moves: false).id(l).transition(.materialise) } else {
                            Glide1(strong: media.track?.title ?? "", soft: media.track?.artist ?? "", size: 13.5, limit: 190)
                        }
                    }
                    Spectrum(color: media.tint ?? theme.accent, playing: true).frame(width: 18, height: 14)
                }
                .padding(.leading, -8).transition(.materialise)
            }
        }
        .animation(Motion.settle, value: island.resting)
    }
}

// MARK: Notices

/// Shows whichever notice is up, and keeps it while it leaves.
struct NoticeHost: View {
    let island = Island.shared
    @Local private var last: Notice?
    var body: some View {
        let now: Notice? = if case .notice(let n) = island.surface { n } else { nil }
        Group { if let n = now ?? last { NoticeView(notice: n) } }.onChange(of: now, initial: true) { if let now { last = now } }
    }
}

struct NoticeView: View {
    let notice: Notice
    let media = Media.shared, theme = Theme.shared

    static func text(_ n: Notice) -> [String] {
        switch n {
        case .song: [Media.shared.track?.title ?? "", Media.shared.track?.artist ?? ""]
        case .power(let charging, let level): [charging ? "Charging" : level <= 10 ? "Battery low" : "On battery", "\(level)%"]
        case .output(let name): [name, "Sound"]
        case .finished(let label, let focus): [focus ? "Focus done" : label == "Timer" ? "Time’s up" : "\(label) is ready", focus ? "Take a break" : ""]
        case .soon(let t, let m): [t, "in \(m) min"]
        case .added(let t): [t, ""]
        }
    }

    var body: some View {
        let words = Self.text(notice)
        HStack(spacing: 10) {
            icon.frame(width: 28, height: 28)
            Glide1(strong: words[0], soft: words[1])
            Spacer(minLength: 0)
            trailing
        }
        .padding(.leading, 9).padding(.trailing, 16)
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder private var icon: some View {
        switch notice {
        case .song: Artwork(size: 28, radius: 8)
        case .power(let charging, let level): Pop(symbol: charging ? "bolt.fill" : "battery.25percent", color: charging ? .green : level <= 10 ? .red : .white.opacity(0.8))
        case .output(let n): Pop(symbol: n.localizedCaseInsensitiveContains("airpods") ? "airpods.pro" : n.localizedCaseInsensitiveContains("speaker") ? "hifispeaker.fill" : "headphones", color: theme.accent)
        case .finished(_, let focus): Pop(symbol: focus ? "moon.stars.fill" : "bell.fill", color: theme.accent, repeats: true)
        case .soon: Pop(symbol: "calendar", color: theme.accent)
        case .added: Pop(symbol: "checkmark.circle.fill", color: theme.accent)
        }
    }
    @ViewBuilder private var trailing: some View {
        switch notice {
        case .song: Spectrum(color: media.tint ?? theme.accent, playing: media.isPlaying).frame(width: 18, height: 14)
        case .power(_, let level): Ring(value: Double(level) / 100, color: level <= 10 ? .red : .green).frame(width: 16, height: 16)
        default: EmptyView()
        }
    }
}

private struct Pop: View {
    let symbol: String, color: Color
    var repeats = false
    @Local private var on = false
    var body: some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
            .symbolEffect(.bounce, options: repeats ? .repeat(4).speed(0.9) : .nonRepeating, value: on)
            .onAppear { if !Motion.reduced { on = true } }
    }
}
