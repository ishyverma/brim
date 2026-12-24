import AppKit
import Observation
import SwiftUI

struct Track: Equatable {
    var title: String, artist: String, album: String
    var duration: Double
    var app: String?
    func isSameSong(as o: Track?) -> Bool { title == o?.title && artist == o?.artist }
}

@Observable final class Media {
    static let shared = Media()
    private(set) var track: Track?
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    private(set) var tint: Color?
    private(set) var line: String?
    var onNewSong: (() -> Void)?

    @ObservationIgnored private var elapsed = 0.0
    @ObservationIgnored private var stamp = Date.now
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var input: FileHandle?
    @ObservationIgnored private var restarts = 0
    @ObservationIgnored private var lyrics: [(at: Double, text: String)] = []
    @ObservationIgnored private var lyricsFor: Track?
    @ObservationIgnored private var lineTask: Task<Void, Never>?
    @ObservationIgnored private var announcing: Task<Void, Never>?
    @ObservationIgnored private var announced: [(track: Track, at: Date)] = []

    func position(at date: Date = .now) -> Double {
        let p = isPlaying ? elapsed + date.timeIntervalSince(stamp) : elapsed
        let end = track?.duration ?? 0
        return max(0, end > 0 ? min(p, end) : p)
    }

    // MARK: The helper

    func start() {
        guard process == nil, let dir = Bundle.main.resourceURL else { return }
        let p = Process(), out = Pipe(), into = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [dir.appending(path: "media.pl").path, dir.appending(path: "brimmedia.dylib").path]
        p.standardOutput = out; p.standardInput = into; p.standardError = FileHandle.nullDevice
        p.terminationHandler = { _ in Task { @MainActor in Media.shared.stopped() } }
        guard (try? p.run()) != nil else { return }
        process = p; input = into.fileHandleForWriting
        let reading = out.fileHandleForReading
        Task {
            do {
                for try await line in reading.bytes.lines { receive(line) }
            } catch {}
        }
    }

    private func stopped() {
        process = nil; input = nil
        restarts += 1
        guard restarts < 4 else { return }
        Task { try? await Task.sleep(for: .seconds(5)); start() }
    }

    private struct Message: Decodable {
        var title: String?, artist: String?, album: String?, app: String?, art: String?
        var duration: Double?, elapsed: Double?, at: Double?
        var playing: Bool?, noart: Bool?
    }

    private func receive(_ json: String) {
        guard let m = try? JSONDecoder().decode(Message.self, from: Data(json.utf8)) else { return }
        guard let title = m.title, !title.isEmpty else {
            withAnimation(Motion.settle) { track = nil; isPlaying = false; artwork = nil; tint = nil }
            announcing?.cancel()
            setLyrics([], for: nil)
            return
        }
        let next = Track(title: title, artist: m.artist ?? "", album: m.album ?? "", duration: m.duration ?? 0, app: m.app)
        elapsed = m.elapsed ?? 0
        stamp = m.at.map(Date.init(timeIntervalSince1970:)) ?? .now
        withAnimation(Motion.settle) {
            track = next
            isPlaying = m.playing ?? false
            if m.noart == true { artwork = nil; tint = nil }
            if let s = m.art, let data = Data(base64Encoded: s) {
                artwork = NSImage(data: data)
                tint = PaletteReader.read(data: data)?.accent
            }
        }
        announce(next)
        fetchLyrics()
        followLyrics()
    }

    /// Videos on a web page start and stop as they scroll by, and two players can trade places. So a song is
    /// announced once it has kept playing for a moment, and not again for a while.
    private func announce(_ t: Track) {
        announcing?.cancel()
        announced.removeAll { $0.at.timeIntervalSinceNow < -600 }
        guard isPlaying, !announced.contains(where: { $0.track.isSameSong(as: t) }) else { return }
        announcing = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, isPlaying, t.isSameSong(as: track) else { return }
            announced.append((t, .now))
            onNewSong?()
        }
    }

    private func send(_ s: String) {
        guard process?.isRunning == true else { return }
        try? input?.write(contentsOf: Data((s + "\n").utf8))
    }
    func toggle() {
        elapsed = position(); stamp = .now
        // Answer the press now; the player confirms a moment later.
        withAnimation(Motion.settle) { isPlaying.toggle() }
        followLyrics()
        send("toggle")
    }
    func next() { send("next") }
    func previous() { send("previous") }
    func seek(to t: Double) { elapsed = t; stamp = .now; send("seek \(t)"); followLyrics() }

    // MARK: Lyrics, from LRCLIB, only once they are switched on

    func fetchLyrics() {
        guard Prefs.shared.lyrics, !Demo.isOn, let t = track, !t.artist.isEmpty else { return setLyrics([], for: nil) }
        guard !t.isSameSong(as: lyricsFor) else { return }
        setLyrics([], for: t)
        var c = URLComponents(string: "https://lrclib.net/api/get")!
        c.queryItems = [.init(name: "track_name", value: t.title), .init(name: "artist_name", value: t.artist)]
            + (t.album.isEmpty ? [] : [.init(name: "album_name", value: t.album)])
            + (t.duration > 0 ? [.init(name: "duration", value: String(Int(t.duration)))] : [])
        guard let url = c.url else { return }
        Task {
            struct Reply: Decodable { var syncedLyrics: String? }
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let text = (try? JSONDecoder().decode(Reply.self, from: data))?.syncedLyrics,
                  t.isSameSong(as: track) else { return }
            setLyrics(Self.parse(text), for: t)
            followLyrics()
        }
    }

    static func parse(_ lrc: String) -> [(at: Double, text: String)] {
        lrc.split(separator: "\n").compactMap { row in
            guard let m = row.firstMatch(of: #/^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/#), let min = Double(m.1), let s = Double(m.2) else { return nil }
            return (min * 60 + s, String(m.3))
        }
    }

    private func setLyrics(_ l: [(at: Double, text: String)], for t: Track?) {
        lyrics = l; lyricsFor = t
        if l.isEmpty { lineTask?.cancel(); if line != nil { withAnimation(Motion.settle) { line = nil } } }
    }

    /// Sleeps from one line to the next, rather than checking the clock.
    private func followLyrics() {
        lineTask?.cancel()
        guard !lyrics.isEmpty, isPlaying else { return }
        lineTask = Task {
            while !Task.isCancelled {
                let now = position() + 0.15
                let at = lyrics.lastIndex { $0.at <= now }
                let text = at.map { lyrics[$0].text } ?? ""
                if (line ?? "") != text { withAnimation(Motion.settle) { line = text.isEmpty ? nil : text } }
                guard let next = lyrics.first(where: { $0.at > now }) else { return }
                try? await Task.sleep(for: .seconds(max(0.05, next.at - now)))
            }
        }
    }

    func demo() {
        track = Track(title: Demo.value("--title") ?? "Clair de lune", artist: "Claude Debussy", album: "Suite bergamasque", duration: 302, app: nil)
        elapsed = 84; stamp = .now; isPlaying = true
        if let url = Demo.wallpaper, let data = try? Data(contentsOf: url) {
            artwork = NSImage(contentsOf: url); tint = PaletteReader.read(data: data)?.accent
        }
    }
}
