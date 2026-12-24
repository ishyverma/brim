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

    var welcomed: Bool { didSet { d.set(welcomed, forKey: "welcomedToBar") } }
    var opensOnHover: Bool { didSet { d.set(opensOnHover, forKey: "opensOnHover") } }
    var lyrics: Bool { didSet { d.set(lyrics, forKey: "lyrics") } }
    var personalFolders: Bool { didSet { d.set(personalFolders, forKey: "personalFolders") } }
    var city: String { didSet { d.set(city, forKey: "city") } }
    var searchKey: HotKey.Choice { didSet { d.set(searchKey.rawValue, forKey: "searchKey") } }
    /// The bar takes the Dock's place while Brim runs.
    var replacesDock: Bool { didSet { d.set(replacesDock, forKey: "replacesDock") } }

    private init() {
        d.register(defaults: ["opensOnHover": true, "replacesDock": true])
        welcomed = d.bool(forKey: "welcomedToBar")
        opensOnHover = d.bool(forKey: "opensOnHover")
        lyrics = d.bool(forKey: "lyrics")
        personalFolders = d.bool(forKey: "personalFolders")
        city = d.string(forKey: "city") ?? ""
        searchKey = HotKey.Choice(rawValue: d.string(forKey: "searchKey") ?? "") ?? .shiftCommandSpace
        replacesDock = d.bool(forKey: "replacesDock")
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
