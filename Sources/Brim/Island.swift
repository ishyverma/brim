import AppKit
import BrimCore
import Observation
import SwiftUI

/// What can sit on the bar.
enum Widget: String, CaseIterable, Identifiable {
    case pill, apps, status, ai, github, screen, ports, picker, memory, processor, network, world, next, music, focus, notes, devices, leetcode, contests
    var id: String { rawValue }
    var name: String {
        switch self {
        case .pill: "The pill"; case .apps: "Apps"; case .status: "Status"; case .memory: "Memory"; case .processor: "Processor"
        case .network: "Network"; case .github: "GitHub"; case .world: "World clock"; case .next: "Next event"
        case .ai: "AI limits"; case .screen: "Screen time"; case .ports: "Localhost"; case .picker: "Colour picker"
        case .music: "Now playing"; case .focus: "Focus"; case .notes: "Notes"; case .devices: "Devices"
        case .leetcode: "LeetCode"; case .contests: "Contests"
        }
    }
    var symbol: String {
        switch self {
        case .pill: "capsule.fill"; case .apps: "square.grid.2x2.fill"; case .status: "cloud.sun.fill"; case .memory: "memorychip.fill"; case .processor: "cpu.fill"
        case .network: "arrow.up.arrow.down"; case .github: "square.grid.4x3.fill"; case .world: "globe.europe.africa.fill"; case .next: "calendar"
        case .ai: "sparkle"; case .screen: "hourglass"; case .ports: "network"; case .picker: "eyedropper.halffull"
        case .music: "music.note"; case .focus: "moon.fill"; case .notes: "note.text"; case .devices: "headphones"
        case .leetcode: "flame.fill"; case .contests: "trophy.fill"
        }
    }
    /// What it unfolds into.
    var tab: Tab? {
        switch self {
        case .pill, .next: .today; case .apps: nil; case .status: .controls; case .memory, .processor, .network: .vitals
        case .github: .github; case .world: .world; case .ai: .ai; case .screen: .screen; case .ports: .ports; case .picker: .colours
        case .music: .music; case .focus: .focus; case .notes: .notes; case .devices: .bluetooth
        case .leetcode: .leetcode; case .contests: .contests
        }
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case today, tasks, shelf, settings, controls, vitals, github, world, ai, screen, ports, colours, music, focus, notes, leetcode, contests, wifi, bluetooth, sound, battery
    var id: String { rawValue }
    /// The day and the pages behind it. They open in the right-hand corner; the others hang from the island they belong to.
    /// Reached from the controls.
    var isLink: Bool { switch self { case .wifi, .bluetooth, .sound, .battery: true; default: false } }
    var isPage: Bool { switch self { case .today, .tasks, .shelf, .settings: true; default: false } }
    var symbol: String {
        switch self {
        case .today: "sun.horizon.fill"; case .tasks: "checklist"; case .shelf: "tray.full.fill"; case .controls: "slider.horizontal.3"; case .vitals: "cpu"
        case .settings: "gearshape.fill"; case .github: "square.grid.4x3.fill"; case .world: "globe.europe.africa.fill"
        case .ai: "sparkle"; case .screen: "hourglass"; case .ports: "network"; case .colours: "eyedropper.halffull"
        case .music: "music.note"; case .focus: "moon.fill"; case .notes: "note.text"; case .wifi: "wifi"; case .bluetooth: "headphones"; case .sound: "speaker.wave.2.fill"; case .battery: "battery.75percent"
        case .leetcode: "flame.fill"; case .contests: "trophy.fill"
        }
    }
    var name: String {
        switch self {
        case .vitals: "This Mac"; case .tasks: "To do"; case .github: "GitHub"; case .world: "World clock"; case .ai: "AI limits"; case .screen: "Screen time"
        case .ports: "Localhost"; case .colours: "Colours"; case .music: "Now playing"; case .wifi: "Wi-Fi networks"; case .bluetooth: "Bluetooth devices"; case .sound: "Sound output"; case .leetcode: "LeetCode"; default: rawValue.capitalized
        }
    }
    var size: CGSize {
        switch self {
        case .today: CGSize(width: 400, height: 672)
        case .tasks: CGSize(width: 400, height: 420)
        case .shelf: CGSize(width: 400, height: 316)
        case .settings: CGSize(width: 440, height: 620)
        case .controls: CGSize(width: 364, height: 440)
        case .music: CGSize(width: 364, height: 208)
        case .focus: CGSize(width: 340, height: 404)
        case .notes: CGSize(width: 380, height: 340)
        case .wifi: CGSize(width: 340, height: 420)
        case .bluetooth: CGSize(width: 340, height: 344)
        case .sound: CGSize(width: 340, height: 396)
        case .battery: CGSize(width: 340, height: 324)
        case .vitals: CGSize(width: 520, height: 234)
        case .github: CGSize(width: 648, height: 204)
        case .leetcode: CGSize(width: 648, height: 254)
        case .contests: CGSize(width: 372, height: 372)
        case .world: CGSize(width: 332, height: 352)
        case .ai: CGSize(width: 416, height: 424)
        case .screen: CGSize(width: 364, height: 412)
        case .ports: CGSize(width: 372, height: 292)
        case .colours: CGSize(width: 348, height: 352)
        }
    }
}

/// Something worth a glance: the pill shows it for a moment.
enum Notice: Equatable {
    case power(charging: Bool, level: Int)
    case output(String)
    case finished(label: String, focus: Bool)
    case soon(String, minutes: Int, join: URL? = nil)
    case contest(Coding.Contest, minutes: Int)
    case added(String), trouble(String)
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
    /// How wide each island's content really is. The island is that and the same padding at both ends.
    private(set) var natural: [Widget: CGFloat] = [:]
    var typing = false
    /// An island in the hand, and where its middle is.
    @ObservationIgnored private(set) var carried: (widget: Widget, x: CGFloat)?

    /// Where every island is at rest, and where it is now. Measured from the bottom left. Worked out once per change.
    @ObservationIgnored private(set) var homes: [Widget: CGRect] = [:]
    @ObservationIgnored private(set) var frames: [Widget: CGRect] = [:]
    /// The card that is open: the island that opened it, and the one it belongs to. `grows` when it takes that island's place.
    @ObservationIgnored private(set) var card: (from: Widget, root: Widget, face: Face, frame: CGRect, grows: Bool)?
    @ObservationIgnored private(set) var pitch: CGFloat = 40
    /// Islands run past the screen's edge, and fade there. Not where an open card stands: that is whole, and hides them.
    @ObservationIgnored private(set) var overflows = (left: false, right: false)
    /// How far a row that is too long has been scrolled.
    @ObservationIgnored private var scroll: CGFloat?
    @ObservationIgnored private var scrollRoom: CGFloat = 0

    @ObservationIgnored private var hovered: Widget?
    @ObservationIgnored private var dismissing: Task<Void, Never>?
    @ObservationIgnored private var announced: Set<String> = []
    /// The island that was clicked, when several open the same thing.
    @ObservationIgnored private var opener: Widget?

    static let gap: CGFloat = 10, padding: CGFloat = 15
    /// The apps and the pill stand a little taller than the rest.
    static let taller: CGFloat = 4
    var barHeight: CGFloat { Prefs.shared.size.bar }

    // MARK: Size

    /// The pill at rest: a timer, or the time.
    enum Resting { case clock, timer }
    var resting: Resting { Countdown.shared.run != nil ? .timer : .clock }

    func measured(_ w: Widget, _ width: CGFloat) {
        let x = width.rounded(.up)
        if x > 4, natural[w] != x { natural[w] = x }
    }
    private func restWidth(_ w: Widget) -> CGFloat {
        switch w {
        case .apps: CGFloat(AppBar.shared.items.count + 2) * pitch + 12
        case .pill: max(150, (natural[w] ?? 130) + 2 * Self.padding + 6)
        default: (natural[w] ?? 90) + 2 * Self.padding
        }
    }

    /// What the pill itself opens into, if anything.
    private var pillOpen: (face: Face, size: CGSize)? {
        switch surface {
        case .rest: nil
        case .notice(let n): (.notice, CGSize(width: max(200, min(Self.width(of: NoticeView.text(n).joined(separator: "  "), 13) + 108 + (NoticeView.hasButton(n) ? 62 : 0), 440)), height: barHeight + 4))
        case .panel: nil
        case .search, .switcher: nil
        case .drop: (.drop, CGSize(width: 340, height: 104))
        case .welcome: (.welcome, CGSize(width: 440, height: 412))
        }
    }
    func fitted(_ t: Tab) -> CGSize { CGSize(width: t.size.width, height: min(t.size.height, canvas.height - margin - barHeight - Self.gap - 24)) }

    /// Everything the layout depends on, for `Bar` to keep an eye on.
    func watch() {
        _ = (surface, canvas, margin, natural, Prefs.shared.row, Prefs.shared.size, Prefs.shared.atTop, Room.shared.tucked, Search.shared.height, Switcher.shared.size, AppBar.shared.items.count)
    }

    func arrange() {
        let prefs = Prefs.shared, room = canvas.width - 2 * Self.gap
        var row = prefs.row
        if let c = carried, let from = row.firstIndex(of: c.widget) {
            // The one in the hand takes the place it is over.
            row.remove(at: from)
            let to = row.first { (homes[$0]?.midX ?? -.infinity) > c.x }.flatMap { row.firstIndex(of: $0) } ?? row.count
            row.insert(c.widget, at: to)
            if row != prefs.row { prefs.row = row; NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        }
        // Many apps move closer together before the row runs out of screen.
        func total() -> CGFloat { row.reduce(CGFloat(row.count - 1) * Self.gap) { $0 + restWidth($1) } }
        pitch = prefs.size.icon + 9
        let over = total() - room
        if over > 0 { pitch = max(prefs.size.icon + 5, pitch - over / CGFloat(AppBar.shared.items.count + 2)) }

        let h = barHeight, tuck = Room.shared.tucked
        func rect(_ w: Widget, _ x: CGFloat, _ width: CGFloat) -> CGRect {
            let g: CGFloat = w == .pill || w == .apps ? Self.taller : 0
            return CGRect(x: x.rounded(), y: (prefs.atTop ? canvas.height - margin - h : margin) - g / 2, width: width.rounded(), height: h + g)
        }
        // With islands on both sides the pill has the middle of the screen, for as long as they fit. Moved to an end, it
        // is one of the row, and the row has the middle. A row that is too long scrolls.
        let widths = row.map(restWidth), at = row.firstIndex(of: .pill) ?? 0, long = total()
        let before = widths[..<at].reduce(0) { $0 + $1 + Self.gap }
        var x = at == 0 || at == row.count - 1 ? (canvas.width - long) / 2 : canvas.width / 2 - widths[at] / 2 - before
        scrollRoom = max(0, long - room)
        if scrollRoom > 0 {
            let s = min(scrollRoom + 40, max(-40, scroll ?? min(scrollRoom, max(0, Self.gap - x))))
            scroll = s
            x = Self.gap - s
        } else {
            // The Dock is behind the apps, so that is where they have to be: as near to the middle as hides all of it.
            if let d = Lining.shared.span, let i = row.firstIndex(of: .apps), widths[i] >= d.upperBound - d.lowerBound + 2 * Lining.ends {
                let a = x + widths[..<i].reduce(0) { $0 + $1 + Self.gap }, b = a + widths[i]
                x += max(0, d.upperBound + Lining.ends - b) + min(0, d.lowerBound - Lining.ends - a)
            }
            scroll = nil; x = max(Self.gap, min(x, canvas.width - Self.gap - long)) }
        homes = [:]
        for (w, width) in zip(row, widths) { homes[w] = rect(w, x, width); x += width + Self.gap }
        frames = homes

        card = nil
        if let o = pillOpen, let home = homes[.pill] {
            // The pill takes the room it needs, and its neighbours move over only as far as they have to.
            let left = min(max(home.midX - o.size.width / 2, Self.gap), canvas.width - Self.gap - o.size.width).rounded()
            frames[.pill] = CGRect(x: left, y: prefs.atTop ? home.maxY - o.size.height : home.minY, width: o.size.width, height: o.size.height)
            var edge = left - Self.gap
            for w in row[..<at].reversed() { frames[w]!.origin.x = min(homes[w]!.minX, edge - homes[w]!.width); edge = frames[w]!.minX - Self.gap }
            edge = left + o.size.width + Self.gap
            for w in row[(at + 1)...] { frames[w]!.origin.x = max(homes[w]!.minX, edge); edge = frames[w]!.maxX + Self.gap }
        } else if case .panel(let t) = surface {
            let from = opener.flatMap { homes[$0] == nil ? nil : $0 } ?? Widget.allCases.first { $0.tab == t && homes[$0] != nil } ?? (t.isLink && homes[.status] != nil ? .status : .pill), home = homes[from]!, size = fitted(t)
            // The island itself opens: the card stands where it stood, and the others move over only as far as they have to.
            // The day keeps to the right-hand corner.
            let left = (t.isPage ? canvas.width - Self.gap - size.width : min(max(home.midX - size.width / 2, Self.gap), canvas.width - Self.gap - size.width)).rounded()
            let grows = home.maxX > left + 20 && home.minX < left + size.width - 20 && home.width <= size.width
            let f = CGRect(x: left, y: prefs.atTop ? (grows ? home.maxY : home.minY - Self.gap) - size.height : grows ? home.minY : home.maxY + Self.gap, width: size.width, height: size.height)
            card = (from, from, .tab(t), f, grows)
            if grows, let at = row.firstIndex(of: from) {
                frames[from]!.origin.x = min(max(home.minX, f.minX), f.maxX - home.width)
                var edge = f.minX - Self.gap
                for w in row[..<at].reversed() { frames[w]!.origin.x = min(homes[w]!.minX, edge - homes[w]!.width); edge = frames[w]!.minX - Self.gap }
                edge = f.maxX + Self.gap
                for w in row[(at + 1)...] { frames[w]!.origin.x = max(homes[w]!.minX, edge); edge = frames[w]!.maxX + Self.gap }
            }
        }
        // Search and the switcher come up in the middle of the screen, over the bar.
        let middle: (Face, CGSize)? = switch surface { case .search: (.search, CGSize(width: SearchView.width, height: Search.shared.height)); case .switcher: (.switcher, Switcher.shared.size); default: nil }
        if let (face, size) = middle {
            let root = homes.min { abs($0.value.midX - canvas.width / 2) < abs($1.value.midX - canvas.width / 2) }!.key, home = homes[root]!
            card = (root, root, face, CGRect(x: ((canvas.width - size.width) / 2).rounded(), y: prefs.atTop ? home.minY - Self.gap - size.height : home.maxY + Self.gap, width: size.width, height: size.height), false)
        }
        let whole = pillOpen != nil ? frames[.pill] : card?.grows == true ? card?.frame : nil, fades: CGFloat = 72
        overflows = (frames.values.contains { $0.minX < 2 } && (whole?.minX ?? .infinity) > fades, frames.values.contains { $0.maxX > canvas.width - 2 } && (whole?.maxX ?? 0) < canvas.width - fades)
        if let c = carried, let f = frames[c.widget] { frames[c.widget]!.origin.x = c.x - f.width / 2 }
        if tuck { for w in row where !(w == .pill && pillOpen != nil && !Room.shared.isFull) && !(w == card?.root && card?.grows == true) { frames[w]!.origin.y = prefs.atTop ? canvas.height + 20 : -h - 24 } }
    }

    /// Two fingers along a row that is too long. Past its end it gives a little, and comes back.
    func scrolled(by d: CGFloat, ended: Bool) {
        guard scrollRoom > 0, var s = scroll else { return }
        if ended { s = min(scrollRoom, max(0, s)) } else { s -= s < 0 || s > scrollRoom ? d * 0.35 : d }
        scroll = s
        Bar.shared.apply(ended ? Motion.making : nil)
    }

    var openFace: Face? { pillOpen?.face }
    var isOpen: Bool { switch surface { case .rest, .notice: false; default: true } }

    private static var known: [String: CGFloat] = [:]
    private static func width(of s: String, _ size: CGFloat) -> CGFloat {
        if let w = known[s] { return w }
        if known.count > 200 { known = [:] }
        let w = (s as NSString).size(withAttributes: [.font: NSFont.fig(size)]).width.rounded(.up)
        known[s] = w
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
        dismissing?.cancel(); hovered = nil
        let quick = next == .search || next == .switcher || surface == .search || surface == .switcher
        surface = next
        if next == .rest { typing = false }
        // The keyboard first, then the picture: letters typed right after the shortcut must not be lost.
        Panel.shared.surfaceChanged()
        Room.shared.surfaceChanged()
        Bar.shared.apply(glide ?? (quick ? Motion.summoning : next == .rest ? Motion.closing : Motion.opening))
    }

    func open(_ t: Tab, from w: Widget? = nil) {
        // A page opened from the strip beside the notch stays there.
        if w == nil, Crown.shared.tab != nil { return Crown.shared.open(t) }
        guard surface != .panel(t) || (w != nil && w != card?.from) else { return }
        // Going on from a card, the next one stays by the same island.
        opener = w ?? (t.isLink || t == .controls ? card?.from : nil)
        Crown.shared.close()
        if surface == .panel(t) { Bar.shared.apply(Motion.opening) } else { show(.panel(t)) }
        Self.prepare(t)
    }
    /// What a page needs to be up to date.
    static func prepare(_ t: Tab) {
        switch t {
        case .controls: System.shared.refresh(); Devices.shared.refresh(after: 20)
        case .settings: Switcher.shared.checkPermissions()
        case .github: GitHub.shared.refresh()
        case .leetcode: LeetCode.shared.refresh()
        case .contests: Contests.shared.refresh(opened: true)
        case .ai: AIUsage.shared.refresh()
        case .ports: Ports.shared.refresh()
        case .today: Weather.shared.refresh(); GitHub.shared.refresh()
        case .sound: Outputs.shared.refresh()
        case .wifi: WiFi.shared.start(); WiFi.shared.read(); WiFi.shared.scan()
        case .bluetooth: Devices.shared.refresh()
        default: break
        }
    }

    func close() { Crown.shared.close(); if surface == .switcher { Switcher.shared.cancel() } else { show(.rest) } }

    func toggleSearch() {
        if surface == .search { return close() }
        Search.shared.reset()
        show(.search)
    }
    /// The same list, holding what was copied.
    func toggleClips() {
        if surface == .search { let was = Search.shared.mode; close(); if was == .clips { return } }
        Search.shared.reset(.clips)
        show(.search)
    }

    // MARK: The pointer

    /// Which island a point is on. The screen's edge belongs to the island above it, and half the gap to each
    /// neighbour: a pointer thrown at the bottom of the screen always lands on something.
    func widget(at p: CGPoint) -> Widget? {
        if pillOpen != nil, let f = frames[.pill], f.contains(p) { return .pill }
        let top = Prefs.shared.atTop
        return frames.first { _, f in
            let r = top ? CGRect(x: f.minX - Self.gap / 2, y: f.minY - 2, width: f.width + Self.gap, height: canvas.height - f.minY + 4) : CGRect(x: f.minX - Self.gap / 2, y: -2, width: f.width + Self.gap, height: f.maxY + 4)
            return r.contains(p)
        }?.key
    }
    /// On what the pill has opened into.
    func isInside(_ p: CGPoint, margin m: CGFloat = 0) -> Bool { pillOpen != nil && frames[.pill]?.insetBy(dx: -m, dy: -m).contains(p) == true }

    /// Pointing only lights an island up. Opening one takes a click, for all of them alike.
    func pointer(on w: Widget?) {
        let on = isOpen ? nil : w
        guard on != hovered else { return }
        hovered = on
        Bar.shared.light(on)
    }

    /// Like a menu: the same click that opened it closes it.
    func clicked(_ w: Widget) {
        guard let t = w.tab else { return }
        if case .panel(let now) = surface, now == t, card?.from == w { show(.rest); return }
        open(t, from: w)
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
        carried = (w, x)
        Bar.shared.apply(Motion.making)
    }
    func putDown() { carried = nil; Bar.shared.apply(Motion.landing) }

    // MARK: Notices

    func announce(_ n: Notice) {
        switch surface { case .rest, .notice: break; default: return }
        show(.notice(n), by: Motion.opening)
        let stay: Double = switch n { case .finished: 9; case .soon(_, _, let join): join == nil ? 7 : 20; case .contest: 20; default: 3.2 }
        dismissing = Task {
            try? await Task.sleep(for: .seconds(stay))
            guard !Task.isCancelled, case .notice = surface else { return }
            show(.rest)
        }
    }

    func connect() {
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
        if Prefs.shared.row.contains(.leetcode) { LeetCode.shared.refresh() }
        if Prefs.shared.row.contains(.contests) { Contests.shared.refresh() }
        if Prefs.shared.row.contains(.ai) { AIUsage.shared.refresh() }
        Weather.shared.refresh()
        if !remindOfEvent() { remindOfContest() }
    }
    /// Not while a card is open or another app has the whole screen: nobody would see it. It is still due when that is over.
    func remindOfContest() {
        guard Prefs.shared.contestReminders, Prefs.shared.row.contains(.contests), surface == .rest, !Room.shared.isFull,
              let r = Coding.reminder(Contests.shared.all, now: .now, told: announced) else { return }
        announced.insert(r.key)
        announce(.contest(r.contest, minutes: r.minutes))
    }
    private func remindOfEvent() -> Bool {
        guard let e = Agenda.shared.next else { return false }
        let minutes = Int((e.start.timeIntervalSinceNow / 60).rounded(.up))
        for mark in e.join == nil ? [30, 5] : [30, 5, 1] where minutes <= mark && minutes > mark - 2 && announced.insert("\(e.id)-\(mark)").inserted {
            announce(.soon(e.title, minutes: minutes, join: minutes <= 5 ? e.join : nil))
            return true
        }
        return false
    }
}
