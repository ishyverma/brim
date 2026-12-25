import AppKit
import Observation
import SwiftUI

// Newer SDKs ship @State as a macro whose plugin comes only with Xcode. This alias reaches
// the property wrapper itself, so Brim builds with just the command line tools.
typealias Local = SwiftUI.State

/// Settings, saved as they change.
@Observable final class Prefs {
    static let shared = Prefs()
    @ObservationIgnored private let d = UserDefaults.standard

    /// Demos change settings to show them, and must not leave them changed.
    private func save(_ value: Any, forKey key: String) { if !Demo.isOn { d.set(value, forKey: key) } }

    enum Size: String, CaseIterable, Identifiable {
        case small, medium, large
        var id: String { rawValue }
        var name: String { rawValue.capitalized }
        var bar: CGFloat { switch self { case .small: 38; case .medium: 44; case .large: 54 } }
        var icon: CGFloat { switch self { case .small: 26; case .medium: 31; case .large: 40 } }
    }

    var welcomed: Bool { didSet { save(welcomed, forKey: "welcomedToBar") } }
    var personalFolders: Bool { didSet { save(personalFolders, forKey: "personalFolders") } }
    var city: String { didSet { save(city, forKey: "city") } }
    var searchKey: HotKey.Choice { didSet { save(searchKey.rawValue, forKey: "searchKey") } }
    /// The bar takes the Dock's place while Brim runs.
    var replacesDock: Bool { didSet { save(replacesDock, forKey: "replacesDock") } }
    /// The menu bar gives way to the strip beside the notch.
    var replacesMenuBar: Bool { didSet { save(replacesMenuBar, forKey: "replacesMenuBar"); Crown.shared.check() } }
    /// Other apps' icons on it, all or folded away.
    var showsExtras: Bool { didSet { save(showsExtras, forKey: "showsExtras") } }
    /// The islands, left to right. Drag them on the bar to change it.
    var row: [Widget] { didSet { save(row.map(\.rawValue), forKey: "row") } }
    var look: Look { didSet { save(look.rawValue, forKey: "look"); Theme.shared.restyle() } }
    var size: Size { didSet { save(size.rawValue, forKey: "size") } }
    var magnifies: Bool { didSet { save(magnifies, forKey: "magnifies") } }
    var atTop: Bool { didSet { save(atTop, forKey: "atTop") } }
    var badges: Bool { didSet { save(badges, forKey: "badges") } }
    var github: String { didSet { save(github, forKey: "github") } }
    var leetcode: String { didSet { save(leetcode, forKey: "leetcode") } }
    /// A word from the pill shortly before a contest.
    var contestReminders: Bool { didSet { save(contestReminders, forKey: "contestReminders") } }
    /// Remembering what is copied. Off until someone turns it on.
    var clips: Bool { didSet { save(clips, forKey: "clips"); Clips.shared.start() } }
    /// ⌃⌥ and the arrows move windows.
    var windowKeys: Bool { didSet { save(windowKeys, forKey: "windowKeys"); HotKey.setWindows() } }
    var zones: [String] { didSet { save(zones, forKey: "zones") } }

    static let defaultRow: [Widget] = [.ai, .status, .music, .pill, .apps, .focus, .notes, .devices, .github]

    private init() {
        d.register(defaults: ["replacesDock": true, "replacesMenuBar": true, "magnifies": true, "badges": true, "contestReminders": true, "windowKeys": Arrange.rival == nil])
        welcomed = d.bool(forKey: "welcomedToBar")
        personalFolders = d.bool(forKey: "personalFolders")
        city = d.string(forKey: "city") ?? ""
        searchKey = HotKey.Choice(rawValue: d.string(forKey: "searchKey") ?? "") ?? .shiftCommandSpace
        replacesDock = d.bool(forKey: "replacesDock")
        replacesMenuBar = d.bool(forKey: "replacesMenuBar")
        showsExtras = Demo.isOn ? Demo.arguments.contains("--extras") : d.bool(forKey: "showsExtras")
        var seen = Set<Widget>()
        let saved = Demo.isOn ? [] : (d.stringArray(forKey: "row") ?? []).compactMap(Widget.init).filter { seen.insert($0).inserted }
        // The pill and the apps are the bar; the rest is up to you.
        row = saved.isEmpty ? Self.defaultRow : saved + [.pill, .apps].filter { !saved.contains($0) }
        size = Size(rawValue: Demo.value("--size") ?? d.string(forKey: "size") ?? "") ?? .medium
        look = Look(rawValue: Demo.value("--look") ?? d.string(forKey: "look") ?? "") ?? .brown
        magnifies = d.bool(forKey: "magnifies")
        atTop = Demo.isOn ? Demo.arguments.contains("--top") : d.bool(forKey: "atTop")
        badges = d.bool(forKey: "badges")
        github = Demo.isOn ? "alex" : d.string(forKey: "github") ?? ""
        leetcode = Demo.isOn ? "alex" : d.string(forKey: "leetcode") ?? ""
        contestReminders = Demo.isOn || d.bool(forKey: "contestReminders")
        clips = Demo.isOn || d.bool(forKey: "clips")
        windowKeys = d.bool(forKey: "windowKeys")
        zones = d.stringArray(forKey: "zones") ?? ["Europe/London", "America/New_York", "Asia/Tokyo"]
        // Islands that came later join a bar that was there before them, next to the apps, once.
        if !Demo.isOn, !saved.isEmpty, !d.bool(forKey: "metNewIslands"), let at = row.firstIndex(of: .apps) {
            row.insert(contentsOf: [.focus, .notes, .devices].filter { !row.contains($0) }, at: at + 1)
            if !row.contains(.music) { row.insert(.music, at: at) }
            d.set(row.map(\.rawValue), forKey: "row")
        }
        if !Demo.isOn { d.set(true, forKey: "metNewIslands") }
        if let r = Demo.value("--row") { row = r.split(separator: ",").compactMap { Widget(rawValue: String($0)) } }
    }

    /// Which way colours are copied.
    var format = Swatches.Format(rawValue: UserDefaults.standard.string(forKey: "format") ?? "") ?? .hex { didSet { save(format.rawValue, forKey: "format") } }

    func toggle(_ w: Widget) {
        if let i = row.firstIndex(of: w) { if w != .pill, w != .apps { row.remove(at: i) }; return }
        // A new one goes to the side that brings the apps nearer to the middle, where the Dock is behind them. A pill at the
        // end keeps the corner.
        if let apps = Island.shared.homes[.apps], apps.midX < Island.shared.canvas.width / 2, let at = row.firstIndex(of: .apps) { row.insert(w, at: at) }
        else { row.insert(w, at: row.last == .pill ? row.count - 1 : row.count) }
    }
}

/// JSON files in Application Support.
enum Disk {
    static let folder: URL = {
        let u = URL.applicationSupportDirectory.appending(path: "Brim", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard !Demo.isOn else { return nil }
        return (try? Data(contentsOf: folder.appending(path: name + ".json"))).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
    static func save(_ value: some Encodable, _ name: String) {
        guard !Demo.isOn else { return }
        try? JSONEncoder().encode(value).write(to: folder.appending(path: name + ".json"), options: .atomic)
    }
}
