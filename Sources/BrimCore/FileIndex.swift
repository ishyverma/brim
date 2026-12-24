import Foundation
import Synchronization

public struct FileHit: Sendable, Identifiable {
    public let path: String
    public let name: String
    public let isDirectory: Bool
    public let score: Int32
    public var id: String { path }
}

/// Every file name under a set of folders, held in flat arrays so a search is one
/// linear pass over contiguous memory, split across cores.
public final class FileIndex: Sendable {
    struct Store: Sendable {
        var names: [UInt8] = []
        var offsets: [UInt32] = [0]
        var parents: [Int32] = []
        var masks: [UInt64] = []
        var flags: [UInt8] = []
        var depths: [UInt8] = []

        static let directory: UInt8 = 1, removed: UInt8 = 2, opaque: UInt8 = 4
        var count: Int { parents.count }

        mutating func append(_ name: UnsafeBufferPointer<UInt8>, parent: Int32, flags f: UInt8, depth: UInt8) {
            names.append(contentsOf: name)
            offsets.append(UInt32(names.count))
            parents.append(parent)
            masks.append(Matcher.mask(name))
            flags.append(f)
            depths.append(depth)
        }

        func name(_ i: Int) -> String {
            String(decoding: names[Int(offsets[i])..<Int(offsets[i + 1])], as: UTF8.self)
        }

        func path(_ i: Int) -> String {
            var parts: [String] = [], at = i
            while at >= 0 { parts.append(name(at)); at = Int(parents[at]) }
            return parts.reversed().joined(separator: "/")
        }
    }

    private let store = Mutex(Store())
    private let skipped: Set<String>

    public init(skipping: Set<String> = FileIndex.defaultSkips) { skipped = skipping }

    public static let defaultSkips: Set<String> = [
        "node_modules", "Library", "DerivedData", "Pods", "venv", "__pycache__", "bower_components", "site-packages",
    ]
    /// Folders macOS presents as single files. Listed, never opened.
    private static let packages: Set<String> = [
        "app", "bundle", "framework", "photoslibrary", "xcodeproj", "xcworkspace", "playground", "rtfd",
        "logicx", "fcpbundle", "imovielibrary", "musiclibrary", "tvlibrary", "pages", "numbers", "key", "plugin", "kext", "xcassets", "dSYM",
    ]

    public var count: Int { store.withLock { $0.count } }

    // MARK: Building

    /// Reads the folders from disk and swaps the result in. Searches keep working on the old copy meanwhile.
    public func rebuild(roots: [String], excluding: Set<String> = []) {
        var main = Store()
        var pending: [Job] = []
        for root in roots {
            let index = Int32(main.count)
            Array(root.utf8).withUnsafeBufferPointer { main.append($0, parent: -1, flags: Store.directory, depth: 0) }
            pending.append(Job(path: root, index: index, depth: 0))
        }
        // Walk the first levels alone, until there are enough folders to share between cores.
        while !pending.isEmpty, pending.count < 48 {
            let job = pending.removeFirst()
            list(job, into: &main, jobs: &pending, excluding: excluding)
        }
        let jobs = pending
        let shards = Mutex([Store?](repeating: nil, count: jobs.count))
        DispatchQueue.concurrentPerform(iterations: jobs.count) { n in
            var shard = Store()
            // Children of the shard's root point back into `main`, written as a negative index.
            var stack = [Job(path: jobs[n].path, index: -jobs[n].index - 2, depth: jobs[n].depth)]
            while let job = stack.popLast() { list(job, into: &shard, jobs: &stack, excluding: excluding) }
            shards.withLock { $0[n] = shard }
        }
        for case let shard? in shards.withLock({ $0 }) {
            let base = Int32(main.count), bytes = UInt32(main.names.count)
            main.names.append(contentsOf: shard.names)
            main.offsets.append(contentsOf: shard.offsets.dropFirst().map { $0 + bytes })
            main.parents.append(contentsOf: shard.parents.map { $0 < -1 ? -$0 - 2 : $0 + base })
            main.masks.append(contentsOf: shard.masks)
            main.flags.append(contentsOf: shard.flags)
            main.depths.append(contentsOf: shard.depths)
        }
        let finished = main
        store.withLock { $0 = finished }
    }

    private struct Job { let path: String; let index: Int32; let depth: UInt8 }

    private func list(_ job: Job, into store: inout Store, jobs: inout [Job], excluding: Set<String>) {
        guard let dir = opendir(job.path) else { return }
        defer { closedir(dir) }
        while let entry = readdir(dir) {
            let length = Int(entry.pointee.d_namlen)
            withUnsafePointer(to: &entry.pointee.d_name) { tuple in
                tuple.withMemoryRebound(to: UInt8.self, capacity: length) { p in
                    // Hidden files, "." and "..".
                    guard length > 0, p[0] != 46 else { return }
                    let bytes = UnsafeBufferPointer(start: p, count: length)
                    guard entry.pointee.d_type == DT_DIR else {
                        store.append(bytes, parent: job.index, flags: 0, depth: job.depth &+ 1)
                        return
                    }
                    let name = String(decoding: bytes, as: UTF8.self)
                    let path = job.path + "/" + name
                    if skipped.contains(name) || excluding.contains(path) || path.hasSuffix("/go/pkg") { return }
                    let package = name.lastIndex(of: ".").map { Self.packages.contains(String(name[name.index(after: $0)...])) } ?? false
                    let index = Int32(store.count)
                    store.append(bytes, parent: job.index, flags: package ? Store.opaque : Store.directory, depth: job.depth &+ 1)
                    if !package, job.depth < 40 { jobs.append(Job(path: path, index: index, depth: job.depth + 1)) }
                }
            }
        }
    }

    // MARK: Keeping up with the disk

    /// Brings one folder up to date after the file system reports a change in it.
    public func refresh(directory: String, excluding: Set<String> = []) {
        store.withLock { s in
            guard let at = Self.find(directory, in: s) else { return }
            var before: [String: Int] = [:]
            for i in 0..<s.count where s.parents[i] == Int32(at) && s.flags[i] & Store.removed == 0 { before[s.name(i)] = i }

            var fresh = Store(), jobs: [Job] = []
            list(Job(path: directory, index: -1, depth: s.depths[at]), into: &fresh, jobs: &jobs, excluding: excluding)
            var after = Set<String>()
            for i in 0..<fresh.count {
                let name = fresh.name(i)
                after.insert(name)
                guard before[name] == nil else { continue }
                let index = Int32(s.count)
                Array(name.utf8).withUnsafeBufferPointer {
                    s.append($0, parent: Int32(at), flags: fresh.flags[i], depth: fresh.depths[i])
                }
                if fresh.flags[i] & Store.directory != 0 {
                    var stack = [Job(path: directory + "/" + name, index: index, depth: fresh.depths[i])]
                    var budget = 5000
                    while budget > 0, let job = stack.popLast() { list(job, into: &s, jobs: &stack, excluding: excluding); budget -= 1 }
                }
            }
            let gone = Set(before.filter { !after.contains($0.key) }.map { Int32($0.value) })
            if !gone.isEmpty { Self.remove(gone, from: &s) }
        }
    }

    private static func remove(_ roots: Set<Int32>, from s: inout Store) {
        var dead = roots
        for i in dead { s.flags[Int(i)] |= Store.removed }
        // Parents always come before their children, so one pass reaches every descendant.
        for i in 0..<s.count where dead.contains(s.parents[i]) {
            s.flags[i] |= Store.removed
            if s.flags[i] & Store.directory != 0 { dead.insert(Int32(i)) }
        }
    }

    private static func find(_ path: String, in s: Store) -> Int? {
        guard let root = (0..<s.count).first(where: { s.parents[$0] == -1 && (path == s.name($0) || path.hasPrefix(s.name($0) + "/")) }) else { return nil }
        var at = root
        for part in path.dropFirst(s.name(root).count).split(separator: "/") {
            let bytes = Array(part.utf8)
            guard let next = (0..<s.count).first(where: {
                s.parents[$0] == Int32(at) && s.flags[$0] & Store.removed == 0
                    && Int(s.offsets[$0 + 1] - s.offsets[$0]) == bytes.count
                    && s.names[Int(s.offsets[$0])..<Int(s.offsets[$0 + 1])].elementsEqual(bytes)
            }) else { return nil }
            at = next
        }
        return at
    }

    // MARK: Searching

    public func search(_ text: String, limit: Int = 8) -> [FileHit] {
        let query = Matcher.normalise(text)
        guard query.count >= 2 else { return [] }
        let s = store.withLock { $0 }
        guard s.count > 0 else { return [] }

        let terms = query.split(separator: 32).map(Array.init)
        let wanted = terms.reduce(0 as UInt64) { m, t in m | t.withUnsafeBufferPointer(Matcher.mask) }
        let chunks = s.count < 20_000 ? 1 : ProcessInfo.processInfo.activeProcessorCount
        let size = (s.count + chunks - 1) / chunks
        let best = Mutex([(Int32, Int32)]())

        s.names.withUnsafeBufferPointer { names in
        s.offsets.withUnsafeBufferPointer { offsets in
        s.masks.withUnsafeBufferPointer { masks in
        s.flags.withUnsafeBufferPointer { flags in
        s.depths.withUnsafeBufferPointer { depths in
            nonisolated(unsafe) let names = names, offsets = offsets, masks = masks, flags = flags, depths = depths
            DispatchQueue.concurrentPerform(iterations: chunks) { c in
                var top: [(Int32, Int32)] = []
                top.reserveCapacity(limit + 1)
                var floor = Int32.min
                for i in (c * size)..<min((c + 1) * size, masks.count) {
                    if masks[i] & wanted != wanted || flags[i] & Store.removed != 0 { continue }
                    let lo = Int(offsets[i]), hi = Int(offsets[i + 1])
                    let name = UnsafeBufferPointer(rebasing: names[lo..<hi])
                    var score: Int32
                    if let whole = query.withUnsafeBufferPointer({ Matcher.score(name, $0, fuzzy: terms.count == 1 && query.count >= 3) }) {
                        score = whole
                    } else if terms.count > 1 {
                        var sum: Int32 = 0, all = true
                        for term in terms {
                            guard let one = term.withUnsafeBufferPointer({ Matcher.score(name, $0, fuzzy: false) }) else { all = false; break }
                            sum += one
                        }
                        if !all { continue }
                        score = sum / Int32(terms.count) - 40
                    } else { continue }
                    // Things near the top of the home folder are likelier to be meant.
                    score -= Int32(depths[i]) * 6
                    if flags[i] & Store.directory != 0 { score += 12 }
                    if top.count == limit && score <= floor { continue }
                    let at = top.firstIndex { $0.0 < score } ?? top.count
                    top.insert((score, Int32(i)), at: at)
                    if top.count > limit { top.removeLast() }
                    floor = top.last!.0
                }
                let mine = top
                best.withLock { $0.append(contentsOf: mine) }
            }
        } } } } }

        return best.withLock { $0 }
            .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
            .prefix(limit)
            .map { score, i in
                FileHit(path: s.path(Int(i)), name: s.name(Int(i)), isDirectory: s.flags[Int(i)] & Store.directory != 0, score: score)
            }
    }
}
