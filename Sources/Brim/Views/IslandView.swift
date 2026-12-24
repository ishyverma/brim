import SwiftUI

/// An island's outline: a capsule at rest, a rounded card when it is open.
nonisolated struct IslandShape: Shape {
    var radius: CGFloat
    var animatableData: CGFloat { get { radius } set { radius = newValue } }
    func path(in r: CGRect) -> Path {
        let c = max(0, min(radius, r.width / 2, r.height / 2))
        return Path(roundedRect: r, cornerSize: CGSize(width: c, height: c), style: .continuous)
    }
}

/// An island's body with its shadow, or just its lit rim. These are Core Animation shapes: the path
/// changes on every frame of a spring, and SwiftUI would repaint shadow and gradient on the processor each time.
struct Slab: View, Animatable {
    let isle: Isle
    var radius: CGFloat
    var lift: CGFloat
    var color = Color.black
    var rim = false
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(radius, lift) }
        set { radius = newValue.first; lift = newValue.second }
    }
    // Only a plain view is handed the values between; a representable jumps straight to the last one.
    var body: some View { Layer(isle: isle, shape: IslandShape(radius: radius), lift: lift, color: color, rim: rim) }

    private struct Layer: NSViewRepresentable {
        let isle: Isle, shape: IslandShape, lift: CGFloat, color: Color, rim: Bool
        func makeNSView(context: Context) -> SlabView { SlabView(isle, rim: rim) }
        func updateNSView(_ v: SlabView, context: Context) { v.shape = shape; v.lift = lift; v.color = color; v.redraw() }
    }
}

final class SlabView: NSView {
    private let body = CAShapeLayer()
    private let rim: Bool
    /// What is really drawn, for the check.
    static var drawn: [Isle: SlabView] = [:]
    var shape = IslandShape(radius: 0), lift: CGFloat = 0
    var color = Color.black { didSet { if color != oldValue { body.fillColor = NSColor(color).cgColor } } }
    init(_ isle: Isle, rim: Bool) {
        self.rim = rim
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.addSublayer(body)
        body.isGeometryFlipped = true
        if rim { body.fillColor = nil; body.strokeColor = CGColor(gray: 1, alpha: 0.11); body.lineWidth = 1 } else {
            Self.drawn[isle] = self
            body.fillColor = .black
            body.shadowColor = .black; body.shadowRadius = 14; body.shadowOffset = CGSize(width: 0, height: 6)
        }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_: NSPoint) -> NSView? { nil }
    override func layout() { super.layout(); redraw() }
    func redraw() {
        guard bounds.width > 0 else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        body.frame = bounds
        body.path = shape.path(in: CGRect(origin: .zero, size: bounds.size).insetBy(dx: rim ? 0.5 : 0, dy: rim ? 0.5 : 0)).cgPath
        if !rim { body.shadowPath = body.path; body.shadowOpacity = Float(0.28 + 0.27 * lift); body.shadowRadius = 9 + 15 * lift }
        CATransaction.commit()
    }
}

/// The whole bar.
struct IslandView: View {
    let island = Island.shared, theme = Theme.shared, room = Room.shared
    var body: some View {
        let _ = island.turn
        let frames = island.frames, open = island.openIsle
        ZStack(alignment: .bottomLeading) {
            ForEach(Isle.allCases) { i in
                let f = frames[i]!, away = room.tucked && !(i == open)
                IsleView(isle: i, size: f.size, open: i == open && island.isOpen)
                    .offset(x: f.minX, y: away ? Island.barHeight + 14 : -f.minY)
                    // One after another from the middle, so it reads as a row and not as a slab.
                    .animation(Motion.open.delay(0.025 * Double(abs(i.rawValue - Isle.pill.rawValue))), value: room.tucked)
                    .zIndex(i == open ? 2 : i == .apps ? 1 : 0)
            }
        }
        .animation(Motion.settle, value: island.rest)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .tint(theme.accent)
        .environment(\.colorScheme, .dark)
    }
}

private struct IsleView: View {
    let isle: Isle, size: CGSize, open: Bool
    let island = Island.shared, theme = Theme.shared
    var body: some View {
        let radius: CGFloat = open ? 30 : 22, shape = IslandShape(radius: radius)
        ZStack(alignment: .bottom) {
            Slab(isle: isle, radius: radius, lift: open ? 1 : 0, color: theme.body)
            if isle == .apps { AppsView() } else {
                Glow().opacity(open ? 1 : 0).clipShape(shape)
                content.frame(width: size.width, height: size.height, alignment: .bottom).clipShape(shape)
            }
            Slab(isle: isle, radius: radius, lift: 0, rim: true).allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height)
        .scaleEffect(island.nudged == isle && isle != .apps && !Motion.reduced ? 1.045 : 1, anchor: .bottom)
    }

    @ViewBuilder private var content: some View {
        switch isle {
        case .stats: unfolding(.vitals) { StatsRest() }
        case .status: unfolding(.controls) { StatusRest() }
        case .art: unfolding(.paintings) { ArtRest() }
        case .apps: EmptyView()
        case .pill: PillContent(size: size)
        }
    }

    /// Resting content that gives way to its panel. The panel is laid out once at its final size and the shape
    /// opens over it, which keeps text still while everything around it moves.
    private func unfolding(_ t: Tab, @ViewBuilder _ rest: () -> some View) -> some View {
        ZStack(alignment: .bottom) {
            rest().frame(height: Island.barHeight).fixedSize().modifier(Materialise(hidden: open)).allowsHitTesting(false).accessibilityHidden(open)
            if island.isWarm(t) {
                SidePanel(tab: t).modifier(Materialise(hidden: !open, offset: CGSize(width: 0, height: 12))).kept(open)
            }
        }
    }
}

private struct PillContent: View {
    let size: CGSize
    let island = Island.shared
    var body: some View {
        ZStack(alignment: .bottom) {
            switch island.surface {
            case .notice(let n): NoticeView(notice: n).frame(width: size.width, height: Island.barHeight).transition(.materialise)
            case .search, .switcher: Color.clear
            case .drop: DropView().transition(.materialise)
            case .welcome: WelcomeView().transition(.materialise)
            case .panel(let t) where t.home == .pill: Color.clear
            case .rest, .panel: PillRest().frame(width: size.width, height: Island.barHeight).transition(.materialise)
            }
            // The three busy surfaces are built once and kept, so opening one is only a change of opacity.
            if island.warmth > 0 {
                let panel = if case .panel(let t) = island.surface { t.home == .pill } else { false }
                PanelView().modifier(Materialise(hidden: !panel, offset: CGSize(width: 0, height: 12))).kept(panel)
                SearchView().modifier(Summoned(on: island.surface == .search)).kept(island.surface == .search)
                SwitcherView().modifier(Summoned(on: island.surface == .switcher)).kept(island.surface == .switcher)
            }
        }
    }
}

private extension View {
    func kept(_ on: Bool) -> some View { environment(\.live, on).allowsHitTesting(on).accessibilityHidden(!on) }
}

/// Readable from its first frame, gone in a blink.
private struct Summoned: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { content.opacity(on ? 1 : 0).animation(on ? nil : .easeOut(duration: 0.08), value: on) }
}

/// The wallpaper's colours, rising from the bar. Drawn once for each wallpaper and stretched after that: a mesh
/// drawn afresh at every size would cost the first frames of every opening.
struct Glow: View {
    let theme = Theme.shared
    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
            if let g = theme.glow { Image(nsImage: g).resizable().interpolation(.high).id(ObjectIdentifier(g)).transition(.opacity) }
        }
    }
    static func draw(_ palette: Palette) -> NSImage? {
        let c = palette.colors
        let r = ImageRenderer(content: MeshGradient(width: 3, height: 3,
            points: [[0, 0], [0.5, 0], [1, 0], [0, 0.55], [0.42, 0.68], [1, 0.45], [0, 1], [0.6, 1], [1, 1]],
            colors: [.clear, .clear, .clear, c[2].opacity(0.3), c[1].opacity(0.12), palette.accent.opacity(0.12), c[2].opacity(0.66), c[1].opacity(0.7), palette.accent.opacity(0.38)])
            .saturation(1.3).frame(width: 332, height: 190))
        r.scale = 1
        return r.nsImage
    }
}

// MARK: At rest

struct StatsRest: View {
    let vitals = Vitals.shared, theme = Theme.shared
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "memorychip.fill").foregroundStyle(theme.accent).font(.system(size: 13))
            Text("\(Int((vitals.restingMemory * 100).rounded()))%").frame(width: 32, alignment: .leading)
            Capsule().fill(.white.opacity(0.16)).frame(width: 26, height: 5).overlay(alignment: .leading) { Capsule().fill(theme.accent).frame(width: 26 * vitals.restingMemory) }
            Image(systemName: "cpu.fill").foregroundStyle(theme.accent).font(.system(size: 13)).padding(.leading, 9)
            Text("\(Int((vitals.restingCPU * 100).rounded()))%").frame(width: 32, alignment: .leading)
            Sparkline(values: Array(vitals.cpuHistory.suffix(12)), color: theme.accent, top: 1).frame(width: 30, height: 16)
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.92))
        .watchingVitals(close: false)
        .accessibilityElement(children: .combine).accessibilityLabel("Memory and processor")
    }
}

struct StatusRest: View {
    let island = Island.shared, system = System.shared, weather = Weather.shared
    var body: some View {
        HStack(spacing: 11) {
            if island.resting != .clock { Clock(size: 13).transition(.scale(scale: 0.8).combined(with: .opacity)) }
            if let r = weather.report {
                HStack(spacing: 4) {
                    Image(systemName: Weather.symbol(r.code, day: r.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 13))
                    Text("\(r.temperature)°")
                }
            }
            Image(systemName: system.wifi ? "wifi" : "wifi.slash").font(.system(size: 12.5)).opacity(system.wifi ? 1 : 0.5)
            if let b = system.battery {
                HStack(spacing: 5) {
                    Text("\(b)")
                    BatteryShape(level: Double(b) / 100, charging: system.charging)
                }
            }
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.92))
        .animation(Motion.settle, value: island.resting)
        .accessibilityElement(children: .combine).accessibilityLabel("Controls")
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
                Text(t.date, format: .dateTime.hour().minute()).foregroundStyle(.white.opacity(0.95))
            }
            .font(.system(size: size, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).fixedSize()
        }
    }
}

struct ArtRest: View {
    let theme = Theme.shared
    var body: some View {
        Group { if let p = theme.picture { Image(nsImage: p).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } else { theme.accent.opacity(0.4) } }
            .frame(width: 50, height: 32).clipShape(.capsule).overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1) }
            .accessibilityLabel("Paintings")
    }
}

struct PillRest: View {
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
                    Artwork(size: 28, radius: 8)
                    ZStack(alignment: .leading) {
                        if let l = island.lyric {
                            Text(l).id(l).transition(.asymmetric(insertion: .modifier(active: Materialise(hidden: true, offset: CGSize(width: 0, height: 8)), identity: Materialise(hidden: false)), removal: .opacity.animation(.easeOut(duration: 0.1))))
                        } else {
                            (Text(media.track?.title ?? "") + Text("  " + (media.track?.artist ?? "")).foregroundStyle(.white.opacity(0.5)))
                        }
                    }
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Spectrum(color: media.tint ?? theme.accent, playing: true).frame(width: 18, height: 14)
                }
                .padding(.leading, 9).padding(.trailing, 15).transition(.materialise)
            }
        }
        .animation(Motion.settle, value: island.resting)
    }
}

// MARK: The apps

struct AppsView: View {
    let bar = AppBar.shared, island = Island.shared, theme = Theme.shared
    private static let inset: CGFloat = 11.5

    var body: some View {
        let pitch = island.pitch, icon = min(31, pitch - 6)
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                cell(0, pitch) {
                    Button { island.toggleSearch() } label: { Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .bold)).foregroundStyle(theme.accent).frame(width: icon, height: icon).background(theme.accent.opacity(0.17), in: .rect(cornerRadius: icon * 0.27, style: .continuous)) }
                        .buttonStyle(Press(scale: 0.88)).accessibilityLabel("Search")
                }
                ForEach(Array(bar.items.enumerated()), id: \.element.id) { n, i in
                    cell(n + 1, pitch) { AppIcon(item: i, size: icon, active: i.pid != nil && i.pid == bar.active, launching: bar.launching.contains(i.path)) }
                        .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                }
                cell(bar.items.count + 1, pitch) { TrashIcon(size: icon) }
            }
            .padding(.horizontal, Self.inset).frame(height: Island.barHeight)
            if let n = hovered(pitch) {
                Text(name(n)).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.95)).lineLimit(1)
                    .padding(.horizontal, 12).frame(height: 28)
                    .background(theme.body, in: .capsule).overlay { Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1) }
                    .fixedSize()
                    .position(x: Self.inset + pitch * (CGFloat(n) + 0.5) + lean(n, pitch).shift, y: -30)
                    .transition(.scale(scale: 0.8, anchor: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        // Following the pointer it is tight; coming and going it takes its time.
        .animation(Motion.magnify, value: bar.pointer)
    }

    private func hovered(_ pitch: CGFloat) -> Int? {
        guard let x = bar.pointer, !island.isOpen else { return nil }
        return min(bar.items.count + 1, max(0, Int((x - Self.inset) / pitch)))
    }
    private func name(_ n: Int) -> String { n == 0 ? "Search" : n <= bar.items.count ? bar.items[n - 1].name : "Trash" }

    /// The icon nearest the pointer rises most, and its neighbours lean away to give it room.
    private func cell(_ n: Int, _ pitch: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
        let l = lean(n, pitch)
        return content().scaleEffect(l.scale, anchor: .bottom).offset(x: l.shift).frame(width: pitch, height: Island.barHeight)
    }
    private func lean(_ n: Int, _ pitch: CGFloat) -> (scale: CGFloat, shift: CGFloat) {
        guard let x = bar.pointer, !Motion.reduced, !island.isOpen else { return (1, 0) }
        let d = (Self.inset + pitch * (CGFloat(n) + 0.5) - x) / pitch
        return (1 + 0.4 * exp(-d * d / 1.7), 0.34 * pitch * d * exp(-d * d / 4))
    }
}

private struct AppIcon: View {
    let item: AppBar.Item, size: CGFloat, active: Bool, launching: Bool
    let bar = AppBar.shared, theme = Theme.shared
    @Local private var over = false
    @Local private var hop = false
    var body: some View {
        Button { bar.click(item) } label: { FileIcon(path: item.path).frame(width: size, height: size) }
            .buttonStyle(Press(scale: 0.86))
            .offset(y: hop ? -13 : -1)
            .overlay(alignment: .bottom) {
                Capsule().fill(active ? theme.accent : .white.opacity(0.55)).frame(width: active ? 13 : 4, height: 3.5).offset(y: 4.5)
                    .opacity(item.pid == nil ? 0 : 1).scaleEffect(item.pid == nil ? 0.2 : 1)
            }
            .brightness(over ? 0.15 : 0)
            .onDrop(of: [.fileURL], isTargeted: $over) { p in
                Task { let files = await urls(p); if !files.isEmpty { bar.open(files, with: item) } }
                return true
            }
            .contextMenu {
                if item.pid == nil { Button("Open") { bar.click(item) } } else { Button("Hide") { bar.hide(item) } }
                Divider()
                Button(item.kept ? "Remove from Bar" : "Keep in Bar") { bar.toggleKept(item) }
                if item.kept { Button("Move Left") { bar.move(item, by: -1) }; Button("Move Right") { bar.move(item, by: 1) } }
                if item.pid != nil, item.name != "Finder" { Divider(); Button("Quit") { bar.quit(item) } }
            }
            .accessibilityLabel(item.name).accessibilityValue(active ? "In front" : item.pid != nil ? "Running" : "")
            .task(id: launching) {
                // Hops until it has landed, never stopping in the air.
                while launching, !Motion.reduced, !Task.isCancelled {
                    withAnimation(.easeOut(duration: 0.24)) { hop = true }; try? await Task.sleep(for: .milliseconds(240))
                    withAnimation(.easeIn(duration: 0.22)) { hop = false }; try? await Task.sleep(for: .milliseconds(300))
                }
                hop = false
            }
    }
}

private struct TrashIcon: View {
    let size: CGFloat
    @Local private var over = false
    var body: some View {
        Button { AppBar.openTrash() } label: {
            Image(systemName: "trash.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(over ? 1 : 0.7)).frame(width: size, height: size).background(.white.opacity(over ? 0.3 : 0.1), in: .rect(cornerRadius: size * 0.27, style: .continuous))
        }
        .buttonStyle(Press(scale: 0.88)).accessibilityLabel("Trash")
        .onDrop(of: [.fileURL], isTargeted: $over) { p in
            // The way Finder does it, so it can be put back.
            Task { let files = await urls(p); if !files.isEmpty { AppBar.trash(files) } }
            return true
        }
    }
}

/// The files being dropped.
func urls(_ providers: [NSItemProvider]) async -> [URL] {
    var out: [URL] = []
    for p in providers where p.canLoadObject(ofClass: URL.self) {
        let u: URL? = await withCheckedContinuation { c in _ = p.loadObject(ofClass: URL.self) { u, _ in c.resume(returning: u) } }
        if let u { out.append(u) }
    }
    return out
}

// MARK: Notices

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
            Text(words[0]).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Text(words[1]).font(.system(size: 13)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            Spacer(minLength: 0)
            trailing
        }
        .padding(.leading, 9).padding(.trailing, 16)
        .frame(height: Island.barHeight)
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
