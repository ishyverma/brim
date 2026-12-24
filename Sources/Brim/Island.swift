import AppKit
import Observation
import SwiftUI

/// The islands, in their order across the screen.
enum Isle: Int, CaseIterable, Identifiable { case stats, status, pill, apps, art; var id: Int { rawValue } }

enum Tab: String, CaseIterable, Identifiable {
    case today, shelf, settings, controls, vitals, paintings
    var id: String { rawValue }
    /// These three share the pill, side by side.
    static let inPill: [Tab] = [.today, .shelf, .settings]
    /// The island each one unfolds from.
    var home: Isle {
        switch self { case .today, .shelf, .settings: .pill; case .controls: .status; case .vitals: .stats; case .paintings: .art }
    }
    var symbol: String {
        switch self { case .today: "sun.horizon.fill"; case .shelf: "tray.full.fill"; case .controls: "slider.horizontal.3"; case .vitals: "cpu"; case .paintings: "photo.artframe"; case .settings: "gearshape.fill" }
    }
    var name: String { self == .vitals ? "This Mac" : rawValue.capitalized }
    var size: CGSize {
        switch self {
        case .today: CGSize(width: 664, height: 382)
        case .shelf: CGSize(width: 664, height: 262)
        case .settings: CGSize(width: 664, height: 410)
        case .controls: CGSize(width: 372, height: 340)
        case .vitals: CGSize(width: 516, height: 222)
        case .paintings: CGSize(width: 664, height: 356)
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

/// What the island is showing and how big it is.
@Observable final class Island {
    static let shared = Island()
    private(set) var surface = Surface.rest
    private(set) var tab = Tab.today
    /// The island under the pointer, which swells to say it noticed.
    private(set) var nudged: Isle?
    /// The screen's width, and how far the bar floats above its bottom edge, or above the Dock if that stays.
    private(set) var width: CGFloat = 1440
    private(set) var margin: CGFloat = 8
    /// Clicked open, so it stays until dismissed.
    private(set) var pinned = false
    var typing = false
    /// Read by the island's view, so that changing it makes the view look again.
    private(set) var turn = 0
    /// How much has been built ahead of time: the panel and search first, then a tab at each step.
    private(set) var warmth = 0

    @ObservationIgnored private var hover: Task<Void, Never>?
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var dismissing: Task<Void, Never>?
    @ObservationIgnored private var announced: Set<String> = []

    static let panelWidth: CGFloat = 664

    // MARK: Size

    static let barHeight: CGFloat = 44, gap: CGFloat = 8

    /// The pill at rest: a song, a timer, or the time.
    enum Resting { case clock, song, timer }
    var resting: Resting { Countdown.shared.run != nil ? .timer : Media.shared.track != nil && Media.shared.isPlaying ? .song : .clock }

    var lyric: String? {
        guard Prefs.shared.lyrics, Media.shared.isPlaying else { return nil }
        return Media.shared.line
    }

    private var pillWidth: CGFloat {
        switch resting {
        case .clock: return 184
        case .timer: return 168
        case .song:
            let t = Media.shared.track
            return max(200, min(lyric.map { Self.width(of: $0, 13) + 92 } ?? Self.width(of: (t?.title ?? "") + "  " + (t?.artist ?? ""), 13) + 100, 320))
        }
    }

    /// How far apart the icons sit. Many apps move closer together before they run out of screen.
    var pitch: CGFloat {
        let n = CGFloat(AppBar.shared.items.count + 2)
        return max(26, min(39, (width / 2 - 92 - 68 - Self.gap * 4 - 12) / n))
    }
    private func restWidth(_ i: Isle) -> CGFloat {
        switch i {
        case .stats: 214
        case .status: 24 + (resting == .clock ? 0 : 112) + (Weather.shared.report == nil ? 0 : 54) + 26 + (System.shared.battery == nil ? 0 : 66)
        case .pill: pillWidth
        case .apps: CGFloat(AppBar.shared.items.count + 2) * pitch + 23
        case .art: 62
        }
    }

    /// The island that is open now, and how big it is.
    private var open: (isle: Isle, size: CGSize)? {
        switch surface {
        case .rest: nil
        case .notice(let n): (.pill, CGSize(width: max(200, min(Self.width(of: NoticeView.text(n).joined(separator: "  "), 13) + 108, 520)), height: Self.barHeight))
        case .panel(let t): (t.home, t.size)
        case .search: (.pill, CGSize(width: Self.panelWidth, height: Search.shared.height))
        case .switcher: (.pill, Switcher.shared.size)
        case .drop: (.pill, CGSize(width: 400, height: 150))
        case .welcome: (.pill, CGSize(width: 480, height: 372))
        }
    }

    /// Where every island is when none is open. The pill has the middle of the screen; the others line up beside it.
    var rest: [Isle: CGRect] { arrange(nil) }
    /// Where every island is now, measured from the bottom left. The open one takes the room it needs and its neighbours move over.
    var frames: [Isle: CGRect] { arrange(open) }

    private func arrange(_ open: (isle: Isle, size: CGSize)?) -> [Isle: CGRect] {
        var out: [Isle: CGRect] = [:]
        func place(from start: Isle, _ width: (Isle) -> CGFloat, limit: Bool) {
            for step in [-1, 1] {
                var last = out[start]!, i = start.rawValue + step
                while let isle = Isle(rawValue: i) {
                    let w = width(isle)
                    var x = step < 0 ? last.minX - Self.gap - w : last.maxX + Self.gap
                    // Only as far as it has to.
                    if limit, let home = out[isle] { x = step < 0 ? min(home.minX, x) : max(home.minX, x) }
                    out[isle] = CGRect(x: x, y: margin, width: w, height: Self.barHeight)
                    last = out[isle]!; i += step
                }
            }
        }
        let pill = restWidth(.pill)
        out[.pill] = CGRect(x: (width - pill) / 2, y: margin, width: pill, height: Self.barHeight)
        place(from: .pill, restWidth, limit: false)
        guard let open, let home = out[open.isle] else { return out }
        let x = min(max(home.midX - open.size.width / 2, 10), width - 10 - open.size.width)
        out[open.isle] = CGRect(origin: CGPoint(x: x, y: margin), size: open.size)
        place(from: open.isle, restWidth, limit: true)
        return out
    }

    var openIsle: Isle? { open?.isle }
    var size: CGSize { frames[open?.isle ?? .pill]!.size }
    var isOpen: Bool { switch surface { case .rest, .notice: false; default: true } }

    private static func width(of s: String, _ size: CGFloat) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).width.rounded(.up)
    }

    func fit(width w: CGFloat, margin m: CGFloat) {
        guard w != width || m != margin else { return }
        withAnimation(Motion.open) { width = w; margin = m }
        lookAgain(Motion.open)
    }

    // MARK: Moving between surfaces

    func show(_ next: Surface, animation: Animation? = nil) {
        guard next != surface else { return }
        dismissing?.cancel(); leaving?.cancel(); hover?.cancel()
        let quick = next == .search || next == .switcher || surface == .search || surface == .switcher
        let motion = animation ?? (quick ? Motion.summon : next == .rest ? Motion.close : Motion.open)
        withAnimation(motion) { surface = next; nudged = nil }
        lookAgain(motion)
        if next == .rest { pinned = false; typing = false }
        Panel.shared.surfaceChanged()
        Room.shared.surfaceChanged()
    }

    func open(_ t: Tab, pin: Bool = false) {
        if pin { pinned = true }
        if case .panel(let now) = surface, now.home == t.home {
            guard t != now else { return }
            withAnimation(Motion.move) { tab = t; surface = .panel(t) }
            lookAgain(Motion.move)
            Panel.shared.surfaceChanged()
        } else {
            if t.home == .pill { tab = t }
            let stay = pinned
            show(.panel(t))
            pinned = stay || pin
        }
        if t == .controls { System.shared.refresh() }
        if t == .settings { Switcher.shared.checkPermissions() }
        Weather.shared.refresh()
    }

    /// Builds everything in the quiet after launch, a piece at a time.
    func warm() {
        Task {
            for step in 1...Tab.allCases.count { warmth = step; try? await Task.sleep(for: .milliseconds(150)) }
        }
    }
    func isWarm(_ t: Tab) -> Bool { surface == .panel(t) || Tab.allCases.firstIndex(of: t)! < warmth }

    /// Observation speaks up before a value changes. When two animated changes land in one turn, SwiftUI can
    /// answer the second by drawing the first, read the old value, and hear nothing more. Looking again a
    /// turn later always sees where things ended up.
    func lookAgain(_ animation: Animation) {
        Task { withAnimation(animation) { turn &+= 1 } }
    }

    func close() { if surface == .switcher { Switcher.shared.cancel() } else { show(.rest) } }

    func toggleSearch() {
        if surface == .search { return close() }
        Search.shared.reset()
        show(.search)
    }

    // MARK: The pointer

    /// Which island a point is on, measured from the bottom left like the frames.
    func isle(at p: CGPoint, margin m: CGFloat = 0) -> Isle? {
        let f = frames
        if let o = open?.isle, f[o]!.insetBy(dx: -m, dy: -m).contains(p) { return o }
        return Isle.allCases.first { f[$0]!.contains(p) }
    }

    func pointer(on isle: Isle?) {
        let over = isle != nil && isle == open?.isle
        if isOpen {
            nudged = nil
            if over { leaving?.cancel(); leaving = nil; return }
            guard case .panel = surface, !pinned, !typing, leaving == nil else { return }
            leaving = Task {
                try? await Task.sleep(for: .milliseconds(260))
                leaving = nil
                guard !Task.isCancelled else { return }
                show(.rest)
            }
            return
        }
        if isle != nudged {
            withAnimation(isle == nil ? Motion.close : Motion.bounce) { nudged = isle }
            hover?.cancel(); hover = nil
            guard isle == .pill, Prefs.shared.opensOnHover else { return }
            hover = Task {
                // Long enough that a pointer on its way somewhere else does not set it off.
                try? await Task.sleep(for: .milliseconds(190))
                guard !Task.isCancelled else { return }
                hover = nil
                open(.today)
            }
        }
    }

    func clicked(_ isle: Isle) {
        if isle == openIsle, isOpen { pinned = true; return }
        switch isle {
        case .stats: open(.vitals, pin: true)
        case .status: open(.controls, pin: true)
        case .pill: open(.today, pin: true)
        case .art: open(.paintings, pin: true)
        case .apps: if isOpen { show(.rest) }
        }
    }
    func clickedOutside() {
        switch surface {
        case .panel, .search, .drop: show(.rest)
        case .switcher: Switcher.shared.cancel()
        case .welcome: Prefs.shared.welcomed = true; show(.rest)
        default: break
        }
    }

    // MARK: Notices

    func announce(_ n: Notice) {
        switch surface { case .rest, .notice: break; default: return }
        show(.notice(n), animation: Motion.bounce)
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
        Weather.shared.refresh()
        guard let e = Agenda.shared.next else { return }
        let minutes = Int((e.start.timeIntervalSinceNow / 60).rounded(.up))
        for mark in [30, 5] where minutes <= mark && minutes > mark - 2 && announced.insert("\(e.id)-\(mark)").inserted {
            announce(.soon(e.title, minutes: minutes))
        }
    }
}
