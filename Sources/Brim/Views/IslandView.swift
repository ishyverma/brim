import SwiftUI

/// The island's outline: it flares into the top of the screen as if poured from it, and rounds off below.
nonisolated struct IslandShape: Shape {
    var radius: CGFloat
    var flare: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(radius, flare) }
        set { radius = newValue.first; flare = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        let f = max(0, flare), b = max(0, min(radius, r.height - f, r.width / 2))
        // How far a corner's handles reach. Longer than a circle's, for the softer curve Apple uses.
        let k: CGFloat = 0.36
        var p = Path()
        p.move(to: CGPoint(x: r.minX - f, y: r.minY))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY + f), control1: CGPoint(x: r.minX - f * k, y: r.minY), control2: CGPoint(x: r.minX, y: r.minY + f * k))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - b))
        p.addCurve(to: CGPoint(x: r.minX + b, y: r.maxY), control1: CGPoint(x: r.minX, y: r.maxY - b * k), control2: CGPoint(x: r.minX + b * k, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - b, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.maxY - b), control1: CGPoint(x: r.maxX - b * k, y: r.maxY), control2: CGPoint(x: r.maxX, y: r.maxY - b * k))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + f))
        p.addCurve(to: CGPoint(x: r.maxX + f, y: r.minY), control1: CGPoint(x: r.maxX, y: r.minY + f * k), control2: CGPoint(x: r.maxX + f * k, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// The black body with its shadow, or just its lit lower rim. These are Core Animation shapes: the path
/// changes on every frame of a spring, and SwiftUI would repaint shadow and gradient on the processor each time.
struct Slab: View, Animatable {
    var radius: CGFloat
    var flare: CGFloat
    var lift: CGFloat
    var rim = false
    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(radius, AnimatablePair(flare, lift)) }
        set { radius = newValue.first; flare = newValue.second.first; lift = newValue.second.second }
    }
    // Only a plain view is handed the values between; a representable jumps straight to the last one.
    var body: some View { Layer(shape: IslandShape(radius: radius, flare: flare), lift: lift, rim: rim) }

    private struct Layer: NSViewRepresentable {
        let shape: IslandShape, lift: CGFloat, rim: Bool
        func makeNSView(context: Context) -> SlabView { SlabView(rim: rim) }
        func updateNSView(_ v: SlabView, context: Context) { v.shape = shape; v.lift = lift; v.redraw() }
    }
}

final class SlabView: NSView {
    private let body = CAShapeLayer(), fade = CAGradientLayer()
    private let rim: Bool
    static weak var latest: SlabView?
    var shape = IslandShape(radius: 0, flare: 0), lift: CGFloat = 0
    init(rim: Bool) {
        self.rim = rim
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.addSublayer(body)
        body.isGeometryFlipped = true
        if !rim { Self.latest = self }
        if rim {
            body.fillColor = nil; body.strokeColor = CGColor(gray: 1, alpha: 0.14); body.lineWidth = 1
            fade.colors = [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1)]
            fade.locations = [0, 0.4, 1]
            body.mask = fade
        } else {
            body.fillColor = .black
            body.shadowColor = .black; body.shadowRadius = 22; body.shadowOffset = CGSize(width: 0, height: 12)
        }
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_: NSPoint) -> NSView? { nil }
    override func layout() { super.layout(); redraw() }
    func redraw() {
        guard bounds.width > 0 else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let path = shape.path(in: CGRect(origin: .zero, size: bounds.size)).cgPath
        body.frame = bounds
        body.path = path
        if rim { fade.frame = bounds; body.opacity = Float(lift) } else { body.shadowPath = path; body.shadowOpacity = Float(0.5 * lift) }
        CATransaction.commit()
    }
}

struct IslandView: View {
    let island = Island.shared
    let theme = Theme.shared

    var body: some View {
        let _ = island.turn
        let size = island.size
        let shape = IslandShape(radius: island.radius, flare: island.isOpen ? 12 : 6)
        ZStack(alignment: .top) {
            Slab(radius: island.radius, flare: island.isOpen ? 12 : 6, lift: island.isOpen ? 1 : 0)
            Glow(palette: theme.palette).opacity(island.isOpen ? 1 : 0).clipShape(shape)
            content.clipShape(shape)
            Slab(radius: island.radius, flare: island.isOpen ? 12 : 6, lift: island.isOpen ? 1 : 0, rim: true).allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height)
        .animation(Motion.settle, value: island.lyric)
        .animation(Motion.settle, value: island.wing)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tint(theme.accent)
        .environment(\.colorScheme, .dark)
    }

    /// Each surface is laid out once at its final size; the shape opens over it. That keeps
    /// text still while everything around it moves, and leaves each frame little to do.
    @ViewBuilder private var content: some View {
        let size = island.size
        ZStack(alignment: .top) {
            switch island.surface {
            case .rest: RestView().transition(.materialise)
            case .notice(let n): NoticeView(notice: n).frame(width: size.width, height: size.height).transition(.materialise)
            case .panel, .search, .switcher: Color.clear
            case .drop: DropView().transition(.materialise)
            case .welcome: WelcomeView().transition(.materialise)
            }
            // The three busy surfaces are built once and kept, so opening one is only a change of opacity.
            if island.warmth > 0 {
                let panel = if case .panel = island.surface { true } else { false }
                PanelView().modifier(Materialise(hidden: !panel, offset: CGSize(width: 0, height: -10))).kept(panel)
                SearchView().modifier(Summoned(on: island.surface == .search)).kept(island.surface == .search)
                SwitcherView().modifier(Summoned(on: island.surface == .switcher)).kept(island.surface == .switcher)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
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

/// The wallpaper's colours, rising from the bottom edge. Black at the top, so the notch disappears into it.
struct Glow: View {
    let palette: Palette
    var body: some View {
        let c = palette.colors
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.5, 0], [1, 0], [0, 0.55], [0.42, 0.68], [1, 0.45], [0, 1], [0.6, 1], [1, 1]],
                     colors: [.black, .black, .black, c[2].opacity(0.3), c[1].opacity(0.12), palette.accent.opacity(0.12), c[2].opacity(0.72), c[1].opacity(0.75), palette.accent.opacity(0.42)])
            .saturation(1.35)
    }
}

// MARK: At rest

struct RestView: View {
    let island = Island.shared, media = Media.shared, countdown = Countdown.shared, theme = Theme.shared
    var body: some View {
        let playing = media.track != nil && media.isPlaying
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Group {
                    if playing { Artwork(size: 20, radius: 5).transition(.scale.combined(with: .opacity)) }
                    else if let r = countdown.run { Image(systemName: r.isFocus ? "moon.fill" : "timer").foregroundStyle(theme.accent).transition(.scale.combined(with: .opacity)) }
                    else { GlanceView(glance: Prefs.shared.left) }
                }
                .frame(width: island.wing)
                Spacer(minLength: 0)
                Group {
                    if countdown.run != nil { CountdownText(size: 12, rolls: false).foregroundStyle(theme.accent) }
                    else if playing { Spectrum(color: media.tint ?? theme.accent, playing: true).frame(width: 17, height: 13) }
                    else { GlanceView(glance: Prefs.shared.right) }
                }
                .frame(width: island.wing)
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .frame(height: island.notch.height)
            if let l = island.lyric {
                Text(l).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).padding(.horizontal, 18)
                    .frame(height: 24)
                    .id(l)
                    .transition(.asymmetric(insertion: .modifier(active: Materialise(hidden: true, offset: CGSize(width: 0, height: 8)), identity: Materialise(hidden: false)), removal: .opacity.animation(.easeOut(duration: 0.1))))
            }
        }
        .frame(width: island.size.width)
    }
}

struct GlanceView: View {
    let glance: Glance
    let vitals = Vitals.shared, theme = Theme.shared
    var body: some View {
        switch glance {
        case .none: Color.clear
        case .weather:
            if let r = Weather.shared.report {
                HStack(spacing: 3) {
                    Image(systemName: Weather.symbol(r.code, day: r.isDay)).symbolRenderingMode(.multicolor).font(.system(size: 11))
                    Text("\(r.temperature)°").foregroundStyle(.white.opacity(0.9))
                }
            }
        case .cpu: Ring(value: vitals.restingCPU, color: vitals.restingCPU > 0.85 ? .orange : theme.accent, animated: false).frame(width: 14, height: 14).watchingVitals(close: false)
        case .memory: Ring(value: vitals.restingMemory, color: vitals.restingMemory > 0.9 ? .orange : theme.accent, animated: false).frame(width: 14, height: 14).watchingVitals(close: false)
        case .battery:
            if let b = System.shared.battery { Text("\(b)%").foregroundStyle(b <= 15 ? .red : .white.opacity(0.9)).monospacedDigit() }
        case .next:
            if let e = Agenda.shared.next {
                TimelineView(.everyMinute) { t in
                    let m = max(0, Int(e.start.timeIntervalSince(t.date) / 60))
                    Text(m < 60 ? "\(m)m" : "\(m / 60)h").foregroundStyle(theme.accent)
                }
            } else { Image(systemName: "calendar").foregroundStyle(.white.opacity(0.4)) }
        }
    }
}

// MARK: Notices

struct NoticeView: View {
    let notice: Notice
    let media = Media.shared, theme = Theme.shared, island = Island.shared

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
        VStack(spacing: 0) {
            Color.clear.frame(height: island.notch.height)
            HStack(spacing: 10) {
                icon.frame(width: 24, height: 24)
                Text(words[0]).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(words[1]).font(.system(size: 13)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                Spacer(minLength: 0)
                trailing
            }
            .padding(.leading, 14).padding(.trailing, 16)
            .frame(height: 38)
        }
    }

    @ViewBuilder private var icon: some View {
        switch notice {
        case .song: Artwork(size: 24, radius: 6)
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
