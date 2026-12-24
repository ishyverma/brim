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

    var welcomed: Bool { didSet { d.set(welcomed, forKey: "welcomed") } }
    var opensOnHover: Bool { didSet { d.set(opensOnHover, forKey: "opensOnHover") } }
    var lyrics: Bool { didSet { d.set(lyrics, forKey: "lyrics") } }
    var personalFolders: Bool { didSet { d.set(personalFolders, forKey: "personalFolders") } }
    var city: String { didSet { d.set(city, forKey: "city") } }
    var searchKey: HotKey.Choice { didSet { d.set(searchKey.rawValue, forKey: "searchKey") } }
    var left: Glance { didSet { d.set(left.rawValue, forKey: "left") } }
    var right: Glance { didSet { d.set(right.rawValue, forKey: "right") } }

    private init() {
        d.register(defaults: ["opensOnHover": true])
        welcomed = d.bool(forKey: "welcomed")
        opensOnHover = d.bool(forKey: "opensOnHover")
        lyrics = d.bool(forKey: "lyrics")
        personalFolders = d.bool(forKey: "personalFolders")
        city = d.string(forKey: "city") ?? ""
        searchKey = HotKey.Choice(rawValue: d.string(forKey: "searchKey") ?? "") ?? .shiftCommandSpace
        left = Glance(rawValue: d.string(forKey: "left") ?? "") ?? .weather
        right = Glance(rawValue: d.string(forKey: "right") ?? "") ?? .cpu
    }
}

/// What sits either side of the notch when nothing is going on.
enum Glance: String, CaseIterable, Identifiable {
    case none, weather, cpu, memory, battery, next
    var id: String { rawValue }
    var name: String {
        switch self {
        case .none: "Nothing"
        case .weather: "Weather"
        case .cpu: "Processor"
        case .memory: "Memory"
        case .battery: "Battery"
        case .next: "Next event"
        }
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
