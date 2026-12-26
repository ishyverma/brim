import AppKit
import BrimCore
import EventKit
import Observation
import SwiftUI

struct DayEvent: Identifiable, Equatable { let id: String, title: String, start: Date, end: Date, allDay: Bool, color: Color
    /// The video call, if there is one.
    var join: URL?
    var isOn: Bool { !allDay && start.timeIntervalSinceNow < 900 && end > .now }
}

/// The week, from the Mac's own calendars.
@Observable final class Agenda {
    static let shared = Agenda()
    @ObservationIgnored private let store = EKEventStore()
    private(set) var events: [DayEvent] = []
    private(set) var access = EKEventStore.authorizationStatus(for: .event)
    var canRead: Bool { access == .fullAccess || Demo.isOn }

    var week: [Date] {
        let c = Calendar.current
        let start = c.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return (0..<7).compactMap { c.date(byAdding: .day, value: $0, to: start) }
    }
    func on(_ day: Date) -> [DayEvent] { events.filter { Calendar.current.isDate($0.start, inSameDayAs: day) } }
    var next: DayEvent? { events.first { !$0.allDay && $0.start > .now && Calendar.current.isDateInToday($0.start) } }

    /// The call that is on, or about to be.
    var call: DayEvent? { events.first { $0.join != nil && $0.isOn } }

    func start() {
        reload()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated { Agenda.shared.reload() }
        }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Agenda.shared.reload() }
        }
    }

    func ask() {
        guard !Demo.isOn else { return }
        if access == .denied { return System.openSettings("com.apple.preference.security?Privacy_Calendars") }
        Task {
            _ = try? await store.requestFullAccessToEvents()
            access = EKEventStore.authorizationStatus(for: .event)
            reload()
        }
    }

    func reload() {
        guard !Demo.isOn else { return }
        access = EKEventStore.authorizationStatus(for: .event)
        guard access == .fullAccess, let first = week.first, let end = Calendar.current.date(byAdding: .day, value: 8, to: first) else { return }
        events = store.events(matching: store.predicateForEvents(withStart: first, end: end, calendars: nil)).map {
            DayEvent(id: ($0.eventIdentifier ?? UUID().uuidString) + "\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "Untitled", start: $0.startDate, end: $0.endDate,
                     allDay: $0.isAllDay, color: Color(cgColor: $0.calendar?.cgColor ?? CGColor(gray: 0.7, alpha: 1)), join: MeetingLink.find(in: [$0.url?.absoluteString, $0.location, $0.notes]))
        }.sorted { $0.start < $1.start }
    }

    /// Returns false when the calendar would not take it.
    func add(_ title: String, at start: Date) -> Bool {
        guard canRead, !Demo.isOn else { return false }
        let e = EKEvent(eventStore: store)
        e.title = title; e.startDate = start; e.endDate = start.addingTimeInterval(3600); e.calendar = store.defaultCalendarForNewEvents
        guard e.calendar != nil, (try? store.save(e, span: .thisEvent)) != nil else { return false }
        reload()
        return true
    }

    func demo() {
        let c = Calendar.current, day = c.startOfDay(for: .now)
        func at(_ d: Int, _ h: Double) -> Date { c.date(byAdding: .day, value: d, to: day)!.addingTimeInterval(h * 3600) }
        events = [("Standup", 0, 9.5, Color.orange), ("Dinner with Sam", 0, 19.5, .pink), ("Dentist", 1, 11, .green), ("Gym", 2, 7, .orange), ("Gym", -1, 7, .orange)].enumerated().map { i, e in
            DayEvent(id: "\(i)", title: e.0, start: at(e.1, e.2), end: at(e.1, e.2 + 1), allDay: false, color: e.3)
        }
        events.append(DayEvent(id: "call", title: "Design review", start: .now.addingTimeInterval(240), end: .now.addingTimeInterval(3000), allDay: false, color: .cyan, join: URL(string: "https://meet.google.com/abc-defg-hij")))
        events = events.sorted { $0.start < $1.start }
    }
}

struct Todo: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var done = false
}

@Observable final class Todos {
    static let shared = Todos()
    private(set) var items: [Todo] = Disk.load([Todo].self, "todos") ?? [] { didSet { Disk.save(items, "todos") } }
    var open: [Todo] { items.filter { !$0.done } }
    func add(_ text: String) { withAnimation(Motion.settle) { items.insert(Todo(text: text), at: 0) } }
    func finish(_ t: Todo) {
        guard let i = items.firstIndex(where: { $0.id == t.id }) else { return }
        withAnimation(Motion.settle) { items[i].done.toggle() }
        // Ticked things stay a moment, in case it was a slip.
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(Motion.settle) { items.removeAll { $0.id == t.id && $0.done } }
        }
    }
    func demo() { items = [Todo(text: "Book the train to Lyon"), Todo(text: "Send Maya the drawings")] }
}

/// One countdown at a time: a timer or a focus session.
@Observable final class Countdown {
    static let shared = Countdown()
    struct Run: Equatable { var label: String, total: Double, ends: Date, pausedWith: Double?, isFocus: Bool }
    private(set) var run: Run?
    private(set) var sessionsToday = 0
    var onEnd: ((Run) -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var day = Calendar.current.startOfDay(for: .now)

    func start(seconds: Int, label: String = "", focus: Bool = false) {
        withAnimation(Motion.settle) {
            run = Run(label: label.isEmpty ? (focus ? "Focus" : "Timer") : label, total: Double(seconds), ends: .now.addingTimeInterval(Double(seconds)), pausedWith: nil, isFocus: focus)
        }
        wait()
    }
    func left(at date: Date = .now) -> Double { run.map { $0.pausedWith ?? max(0, $0.total - ($0.total - $0.ends.timeIntervalSince(date)) / Demo.slow) } ?? 0 }
    func togglePause() {
        guard var r = run else { return }
        if let p = r.pausedWith { r.ends = .now.addingTimeInterval(p); r.pausedWith = nil } else { r.pausedWith = left() }
        withAnimation(Motion.settle) { run = r }
        wait()
    }
    func addMinute() {
        guard var r = run else { return }
        if let p = r.pausedWith { r.pausedWith = p + 60 } else { r.ends += 60 }
        r.total += 60
        withAnimation(Motion.settle) { run = r }
        wait()
    }
    func stop() { task?.cancel(); if let run { Focus.shared.count(run, left: left()) }; withAnimation(Motion.settle) { run = nil } }

    private func wait() {
        task?.cancel()
        guard let r = run, r.pausedWith == nil else { return }
        task = Task {
            // A clock that keeps counting while the Mac sleeps.
            try? await Task.sleep(until: .now + .seconds(max(0, r.ends.timeIntervalSinceNow)), clock: .continuous)
            guard !Task.isCancelled else { return }
            let today = Calendar.current.startOfDay(for: .now)
            if today != day { day = today; sessionsToday = 0 }
            if r.isFocus { sessionsToday += 1 }
            Focus.shared.count(r, left: 0)
            withAnimation(Motion.settle) { run = nil }
            NSSound(named: "Glass")?.play()
            onEnd?(r)
        }
    }

    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Files parked in the island on their way somewhere else. Brim keeps where they are, not copies.
@Observable final class Shelf {
    static let shared = Shelf()
    private(set) var files: [URL] = (Disk.load([URL].self, "shelf") ?? []).filter { FileManager.default.fileExists(atPath: $0.path) } {
        didSet { Disk.save(files, "shelf") }
    }
    func add(_ urls: [URL]) {
        let new = urls.filter { $0.isFileURL && !files.contains($0) }
        withAnimation(Motion.bounce) { files.insert(contentsOf: new, at: 0) }
    }
    func remove(_ url: URL) { withAnimation(Motion.settle) { files.removeAll { $0 == url } } }
    func clear() { withAnimation(Motion.settle) { files = [] } }
    func airDrop() { NSSharingService(named: .sendViaAirDrop)?.perform(withItems: files) }
    func demo() { files = ["/System/Applications/Chess.app", "/System/Library/Fonts/Helvetica.ttc", "/usr/share/dict/words"].map { URL(fileURLWithPath: $0) } + [Demo.wallpaper].compactMap { $0 } }
}
