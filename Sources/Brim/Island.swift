import AppKit
import Observation
import SwiftUI

/// What can sit on the bar.
enum Widget: String, CaseIterable, Identifiable {
    case pill, apps, status, memory, processor, network, github, art, world, next
    var id: String { rawValue }
    var name: String {
        switch self {
        case .pill: "The pill"; case .apps: "Apps"; case .status: "Status"; case .memory: "Memory"; case .processor: "Processor"
        case .network: "Network"; case .github: "GitHub"; case .art: "Wallpaper"; case .world: "World clock"; case .next: "Next event"
        }
    }
    var symbol: String {
        switch self {
        case .pill: "capsule.fill"; case .apps: "square.grid.2x2.fill"; case .status: "wifi"; case .memory: "memorychip.fill"; case .processor: "cpu.fill"
        case .network: "arrow.up.arrow.down"; case .github: "square.grid.4x3.fill"; case .art: "photo.artframe"; case .world: "globe.europe.africa.fill"; case .next: "calendar"
        }
    }
    /// What it unfolds into.
    var tab: Tab? {
        switch self {
        case .pill, .next: .today; case .apps: nil; case .status: .controls; case .memory, .processor, .network: .vitals
        case .github: .github; case .art: .paintings; case .world: .world
        }
    }
    /// Who steps off first when the screen is too narrow for everyone.
    static let shyest: [Widget] = [.world, .network, .next, .processor, .memory, .art, .github, .status]
}

enum Tab: String, CaseIterable, Identifiable {
    case today, tasks, shelf, settings, controls, vitals, paintings, github, world
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .today: "sun.horizon.fill"; case .tasks: "checklist"; case .shelf: "tray.full.fill"; case .controls: "slider.horizontal.3"; case .vitals: "cpu"
        case .paintings: "photo.artframe"; case .settings: "gearshape.fill"; case .github: "square.grid.4x3.fill"; case .world: "globe.europe.africa.fill"
        }
    }
    var name: String {
        switch self { case .vitals: "This Mac"; case .tasks: "To do"; case .github: "GitHub"; case .world: "World clock"; default: rawValue.capitalized }
    }
    var size: CGSize {
        switch self {
        case .today: CGSize(width: 408, height: 678)
        case .tasks: CGSize(width: 408, height: 420)
        case .shelf: CGSize(width: 408, height: 316)
        case .settings: CGSize(width: 440, height: 620)
        case .controls: CGSize(width: 380, height: 372)
        case .vitals: CGSize(width: 548, height: 234)
        case .paintings: CGSize(width: 676, height: 366)
        case .github: CGSize(width: 648, height: 206)
        case .world: CGSize(width: 340, height: 356)
        }
    }
}

/// Something worth a glance: the pill shows it for a moment.
enum Notice: Equatable {
    case song
    case power(charging: Bool, level: Int)
    case output(String)
    case finished(label: String, focus: Bool)
    case soon(String, minutes: Int)
    case added(String)
}

enum Surface: Equatable {
    case rest, notice(Notice), panel(Tab), search, switcher, drop, welcome
}

/// What fills an open island.
enum Face: Hashable { case tab(Tab), notice, search, switcher, drop, welcome }

/// What the bar is showing, and where everything on it goes. `Bar` does the drawing.
@Observable final class Island {
    static let shared = Island()
    private(set) var surface = Surface.rest
    /// The panel's canvas, and how far the bar floats from its edge.
    private(set) var canvas = CGSize(width: 1512, height: 760)
    private(set) var margin: CGFloat = 8
    /// Clicked open, so it stays until dismissed.
    private(set) var pinned = false
    var typing = false
    /// An island in the hand, and where its middle is.
    @ObservationIgnored private(set) var carried: (widget: Widget, x: CGFloat)?

    /// Where every island is at rest, and where it is now. Measured from the bottom left. Worked out once per change.
    @ObservationIgnored private(set) var homes: [Widget: CGRect] = [:]
    @ObservationIgnored private(set) var frames: [Widget: CGRect] = [:]
    @ObservationIgnored private(set) var pitch: CGFloat = 42

    @ObservationIgnored private var hover: Task<Void, Never>?
    @ObservationIgnored private var hovered: Widget?
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var dismissing: Task<Void, Never>?
    @ObservationIgnored private var announced: Set<String> = []

    static let gap: CGFloat = 8
    var barHeight: CGFloat { Prefs.shared.size.bar }

    // MARK: Size

    /// The pill at rest: a song, a timer, or the time.
    enum Resting { case clock, song, timer }
    var resting: Resting { Countdown.shared.run != nil ? .timer : Media.shared.track != nil && Media.shared.isPlaying ? .song : .clock }
    var lyric: String? { Prefs.shared.lyrics && Media.shared.isPlaying ? Media.shared.line : nil }

    private func restWidth(_ w: Widget) -> CGFloat {
        switch w {
        case .pill:
            switch resting {
            case .clock: return 192
            case .timer: return 172
            case .song:
                let t = Media.shared.track
                return max(208, min(lyric.map { Self.width(of: $0, 13) + 100 } ?? Self.width(of: (t?.title ?? "") + "  " + (t?.artist ?? ""), 13) + 108, 320))
            }
        case .apps: return CGFloat(AppBar.shared.items.count + 2) * pitch + 14
        case .status: return 28 + (resting == .clock ? 0 : 116) + (Weather.shared.report == nil ? 0 : 56) + 24 + (System.shared.battery == nil ? 0 : 68)
        case .memory: return 126
        case .processor: return 124
        case .network: return 126
        case .github: return 150
        case .art: return barHeight + 24
        case .world: return 164
        case .next: return Agenda.shared.next.map { min(220, Self.width(of: $0.title, 13) + 104) } ?? 128
        }
    }

    /// Which island opens, what fills it and how big it gets.
    private var open: (widget: Widget, face: Face, size: CGSize)? {
        switch surface {
        case .rest: return nil
        case .notice(let n): return (.pill, .notice, CGSize(width: max(208, min(Self.width(of: NoticeView.text(n).joined(separator: "  "), 13) + 116, 520)), height: barHeight))
        case .panel(let t):
            // From its own island if that is on the bar, and from the pill if not.
            let from = [opener].compactMap { $0 } + [.pill, .status, .github, .art, .world, .processor, .memory, .network]
            let home = from.first { $0.tab == t && homes[$0] != nil } ?? .pill
            return (home, .tab(t), CGSize(width: t.size.width, height: min(t.size.height, canvas.height - margin - 40)))
        case .search: return (.pill, .search, CGSize(width: SearchView.width, height: Search.shared.height))
        case .switcher: return (.pill, .switcher, Switcher.shared.size)
        case .drop: return (.pill, .drop, CGSize(width: 400, height: 150))
        case .welcome: return (.pill, .welcome, CGSize(width: 460, height: 420))
        }
    }
    /// The island that was clicked, when several open the same thing.
    @ObservationIgnored private var opener: Widget?

    /// Everything the layout depends on, for `Bar` to keep an eye on.
    func watch() {
        _ = (surface, canvas, margin, Prefs.shared.row, Prefs.shared.size, Prefs.shared.atTop, Room.shared.tucked, Search.shared.height, Switcher.shared.size, AppBar.shared.items.count)
        for w in Prefs.shared.row { _ = restWidth(w) }
    }

    func arrange() {
        let prefs = Prefs.shared, room = canvas.width - 2 * Self.gap
        var row = prefs.row
        if let c = carried, let from = row.firstIndex(of: c.widget) {
            // The one in the hand takes the place it is over.
            row.remove(at: from)
            let others = row.filter { homes[$0] != nil }
            let to = others.first { homes[$0]!.midX > c.x }.flatMap { row.firstIndex(of: $0) } ?? row.count
            row.insert(c.widget, at: to)
            if row != prefs.row { prefs.row = row }
        }
        pitch = prefs.size.icon + 9
        func total() -> CGFloat { row.reduce(CGFloat(row.count - 1) * Self.gap) { $0 + restWidth($1) } }
        let tightest = prefs.size.icon + 3
        for shy in [nil] + Widget.shyest.map(Optional.init) {
            if let shy { row.removeAll { $0 == shy } }
            pitch = prefs.size.icon + 9
            let over = total() - room
            if over <= 0 { break }
            pitch = max(tightest, pitch - over / CGFloat(AppBar.shared.items.count + 2))
            if total() <= room { break }
        }
        let height = barHeight, tuck = Room.shared.tucked
        func y(_ h: CGFloat) -> CGFloat { prefs.atTop ? canvas.height - margin - h : margin }

        // The pill has the middle of the screen for as long as both sides fit.
        let widths = row.map(restWidth), at = row.firstIndex(of: .pill) ?? 0
        var x = canvas.width / 2 - widths[at] / 2 - widths[..<at].reduce(0) { $0 + $1 + Self.gap }
        x = max(Self.gap, min(x, canvas.width - Self.gap - total()))
        homes = [:]
        for (w, width) in zip(row, widths) { homes[w] = CGRect(x: x.rounded(), y: y(height), width: width, height: height); x += width + Self.gap }
        frames = homes

        if let o = open, let home = homes[o.widget], let i = row.firstIndex(of: o.widget) {
            // The open one takes the room it needs, and its neighbours move over only as far as they have to.
            let left = min(max(home.midX - o.size.width / 2, 10), canvas.width - 10 - o.size.width).rounded()
            frames[o.widget] = CGRect(x: left, y: y(o.size.height), width: o.size.width, height: o.size.height)
            var edge = left - Self.gap
            for w in row[..<i].reversed() { frames[w]!.origin.x = min(homes[w]!.minX, edge - homes[w]!.width); edge = frames[w]!.minX - Self.gap }
            edge = left + o.size.width + Self.gap
            for w in row[(i + 1)...] { frames[w]!.origin.x = max(homes[w]!.minX, edge); edge = frames[w]!.maxX + Self.gap }
        }
        if let c = carried, let f = frames[c.widget] { frames[c.widget]!.origin.x = c.x - f.width / 2 }
        if tuck { for w in row where w != openWidget { frames[w]!.origin.y = prefs.atTop ? canvas.height + 16 : -height - 16 } }
    }

    var openWidget: Widget? { open?.widget }
    var openFace: Face? { open?.face }
    var isOpen: Bool { switch surface { case .rest, .notice: false; default: true } }

    private static var measured: [String: CGFloat] = [:]
    private static func width(of s: String, _ size: CGFloat) -> CGFloat {
        if let w = measured[s] { return w }
        if measured.count > 200 { measured = [:] }
        let w = (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).width.rounded(.up)
        measured[s] = w
        return w
    }

    func fit(_ size: CGSize, margin m: CGFloat) {
        guard size != canvas || m != margin else { return }
        canvas = size; margin = m
        Bar.shared.apply(Motion.making)
    }

    // MARK: Moving between surfaces

    func show(_ next: Surface, by glide: Glide? = nil) {
        guard next != surface else { return }
        dismissing?.cancel(); leaving?.cancel(); hover?.cancel(); hovered = nil
        let quick = next == .search || next == .switcher || surface == .search || surface == .switcher
        surface = next
        if next == .rest { pinned = false; typing = false }
        // The keyboard first, then the picture: letters typed right after the shortcut must not be lost.
        Panel.shared.surfaceChanged()
        Room.shared.surfaceChanged()
        Bar.shared.apply(glide ?? (quick ? Motion.summoning : next == .rest ? Motion.closing : Motion.opening))
    }

    func open(_ t: Tab, from w: Widget? = nil, pin: Bool = false) {
        guard surface != .panel(t) else { if pin { pinned = true }; return }
        let stay = pinned || pin
        opener = w
        show(.panel(t))
        pinned = stay
        switch t {
        case .controls: System.shared.refresh()
        case .settings: Switcher.shared.checkPermissions()
        case .github: GitHub.shared.refresh()
        case .today: Weather.shared.refresh(); GitHub.shared.refresh()
        default: break
        }
    }

    func close() { if surface == .switcher { Switcher.shared.cancel() } else { show(.rest) } }

    func toggleSearch() {
        if surface == .search { return close() }
        Search.shared.reset()
        show(.search)
    }

    // MARK: The pointer

    /// Which island a point is on.
    func widget(at p: CGPoint, margin m: CGFloat = 0) -> Widget? {
        if let o = openWidget, let f = frames[o], f.insetBy(dx: -m, dy: -m).contains(p) { return o }
        return frames.first { $0.value.contains(p) }?.key
    }

    func pointer(on w: Widget?) {
        if isOpen {
            if w == openWidget { leaving?.cancel(); leaving = nil; return }
            guard case .panel = surface, !pinned, !typing, leaving == nil else { return }
            leaving = Task {
                try? await Task.sleep(for: .milliseconds(240))
                guard !Task.isCancelled else { return }
                leaving = nil
                show(.rest)
            }
            return
        }
        guard w != hovered else { return }
        hovered = w
        Bar.shared.light(w)
        hover?.cancel(); hover = nil
        guard w == .pill, Prefs.shared.opensOnHover else { return }
        hover = Task {
            // Long enough that a pointer on its way somewhere else does not set it off.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, !Panel.shared.isPressed else { return }
            open(.today)
        }
    }

    func clicked(_ w: Widget) {
        if w == openWidget, isOpen { pinned = true; return }
        if let t = w.tab { open(t, from: w, pin: true) }
    }
    func clickedOutside() {
        switch surface {
        case .panel, .search, .drop: show(.rest)
        case .switcher: Switcher.shared.cancel()
        case .welcome: Prefs.shared.welcomed = true; show(.rest)
        default: break
        }
    }

    // MARK: Carrying an island somewhere else

    func carry(_ w: Widget, to x: CGFloat) {
        hover?.cancel()
        carried = (w, x)
        Bar.shared.apply(Motion.making)
    }
    func putDown() { carried = nil; Bar.shared.apply(Motion.landing) }

    // MARK: Notices

    func announce(_ n: Notice) {
        switch surface { case .rest, .notice: break; default: return }
        show(.notice(n), by: Motion.opening)
        let stay: Double = switch n { case .finished: 9; case .soon: 7; default: 3.2 }
        dismissing = Task {
            try? await Task.sleep(for: .seconds(stay))
            guard !Task.isCancelled, case .notice = surface else { return }
            show(.rest)
        }
    }

    func connect() {
        Media.shared.onNewSong = { Island.shared.announce(.song) }
        System.shared.onPower = { Island.shared.announce(.power(charging: $0, level: $1)) }
        System.shared.onOutput = { Island.shared.announce(.output($0)) }
        Countdown.shared.onEnd = { Island.shared.announce(.finished(label: $0.label, focus: $0.isFocus)) }
        let t = Timer(timeInterval: 30, repeats: true) { _ in MainActor.assumeIsolated { Island.shared.lookAhead() } }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
    }
    private func lookAhead() {
        System.shared.refresh()
        if Prefs.shared.row.contains(.github) { GitHub.shared.refresh() }
        Weather.shared.refresh()
        guard let e = Agenda.shared.next else { return }
        let minutes = Int((e.start.timeIntervalSinceNow / 60).rounded(.up))
        for mark in [30, 5] where minutes <= mark && minutes > mark - 2 && announced.insert("\(e.id)-\(mark)").inserted {
            announce(.soon(e.title, minutes: minutes))
        }
    }
}
