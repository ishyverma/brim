import AppKit
import Observation
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case today, shelf, controls, paintings, settings
    var id: String { rawValue }
    var symbol: String {
        switch self { case .today: "sun.horizon.fill"; case .shelf: "tray.full.fill"; case .controls: "slider.horizontal.3"; case .paintings: "photo.artframe"; case .settings: "gearshape.fill" }
    }
    var name: String { rawValue.capitalized }
    var height: CGFloat {
        switch self { case .today: 336; case .shelf: 216; case .controls: 310; case .paintings: 356; case .settings: 364 }
    }
}

/// Something worth a glance: it drops just below the notch, then goes.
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
    /// The pointer is on the resting island, which swells to say it noticed.
    private(set) var nudged = false
    private(set) var notch = CGSize(width: 190, height: 32)
    private(set) var hasNotch = true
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

    var wing: CGFloat {
        if Countdown.shared.run != nil { return 60 }
        if Media.shared.track != nil && Media.shared.isPlaying { return 40 }
        let p = Prefs.shared
        return p.left == .none && p.right == .none ? 0 : 56
    }

    var lyric: String? {
        guard surface == .rest, Prefs.shared.lyrics, Media.shared.isPlaying else { return nil }
        return Media.shared.line
    }

    var size: CGSize {
        switch surface {
        case .rest:
            let base = CGSize(width: notch.width + wing * 2, height: notch.height)
            let grow: CGFloat = nudged ? 6 : 0
            if let lyric { return CGSize(width: max(base.width, min(Self.width(of: lyric, 13) + 44, 560)) + grow, height: base.height + 27 + grow / 2) }
            return CGSize(width: base.width + grow, height: base.height + grow / 2)
        case .notice(let n):
            return CGSize(width: max(notch.width + 130, min(Self.width(of: NoticeView.text(n).joined(separator: "  "), 13) + 116, 520)), height: notch.height + 42)
        case .panel(let t): return CGSize(width: Self.panelWidth, height: notch.height + t.height)
        case .search: return CGSize(width: Self.panelWidth, height: notch.height + Search.shared.height)
        case .switcher: return CGSize(width: Switcher.shared.size.width, height: notch.height + Switcher.shared.size.height)
        case .drop: return CGSize(width: 400, height: notch.height + 132)
        case .welcome: return CGSize(width: 480, height: notch.height + 330)
        }
    }
    var radius: CGFloat {
        switch surface { case .rest: lyric == nil ? 11 : 16; case .notice: 20; default: 30 }
    }
    var isOpen: Bool { switch surface { case .rest, .notice: false; default: true } }

    private static func width(of s: String, _ size: CGFloat) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).width.rounded(.up)
    }

    func fit(notch size: CGSize, real: Bool) { notch = size; hasNotch = real }

    // MARK: Moving between surfaces

    func show(_ next: Surface, animation: Animation? = nil) {
        guard next != surface else { return }
        dismissing?.cancel(); leaving?.cancel(); hover?.cancel()
        let quick = next == .search || next == .switcher || surface == .search || surface == .switcher
        let motion = animation ?? (quick ? Motion.summon : next == .rest ? Motion.close : Motion.open)
        withAnimation(motion) { surface = next; nudged = false }
        lookAgain(motion)
        if next == .rest { pinned = false; typing = false }
        Panel.shared.surfaceChanged()
    }

    func open(_ t: Tab, pin: Bool = false) {
        if pin { pinned = true }
        if case .panel = surface {
            guard t != tab else { return }
            withAnimation(Motion.move) { tab = t; surface = .panel(t) }
            lookAgain(Motion.move)
            Panel.shared.surfaceChanged()
        } else {
            tab = t
            show(.panel(t))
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
    func isWarm(_ t: Tab) -> Bool { t == tab || Tab.allCases.firstIndex(of: t)! < warmth }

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

    func pointer(inside: Bool) {
        if inside {
            leaving?.cancel(); leaving = nil
            switch surface {
            case .rest, .notice:
                guard Prefs.shared.opensOnHover || surface != .rest, hover == nil || hover!.isCancelled else { return }
                if surface == .rest {
                    withAnimation(Motion.bounce) { nudged = true }
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                hover = Task {
                    // Long enough that a pointer on its way to the menus does not set it off.
                    try? await Task.sleep(for: .milliseconds(140))
                    guard !Task.isCancelled else { return }
                    hover = nil
                    open(.today)
                }
            default: break
            }
        } else {
            hover?.cancel(); hover = nil
            if nudged { withAnimation(Motion.close) { nudged = false } }
            guard case .panel = surface, !pinned, !typing, leaving == nil else { return }
            leaving = Task {
                try? await Task.sleep(for: .milliseconds(260))
                leaving = nil
                guard !Task.isCancelled else { return }
                show(.rest)
            }
        }
    }

    func clickedInside() {
        switch surface {
        case .rest, .notice: open(.today, pin: true)
        case .panel: pinned = true
        default: break
        }
    }
    func clickedOutside() {
        switch surface {
        case .panel, .search, .drop: show(.rest)
        case .switcher: Switcher.shared.cancel()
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
        Weather.shared.refresh()
        guard let e = Agenda.shared.next else { return }
        let minutes = Int((e.start.timeIntervalSinceNow / 60).rounded(.up))
        for mark in [30, 5] where minutes <= mark && minutes > mark - 2 && announced.insert("\(e.id)-\(mark)").inserted {
            announce(.soon(e.title, minutes: minutes))
        }
    }
}
