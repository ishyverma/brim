import QuickLookThumbnailing
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

// MARK: Shelf

struct ShelfView: View {
    let shelf = Shelf.shared, theme = Theme.shared
    @Local private var over = false
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Shelf").font(.system(size: 15, weight: .semibold))
                Text(shelf.files.isEmpty ? "" : "\(shelf.files.count)").font(.system(size: 13, design: .rounded)).foregroundStyle(.white.opacity(0.45))
                Spacer()
                if !shelf.files.isEmpty {
                    small("AirDrop", "dot.radiowaves.up.forward", shelf.airDrop)
                    small("Clear", "xmark", shelf.clear)
                }
            }
            .frame(height: 26)
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(over ? 0.13 : 0.07))
                if shelf.files.isEmpty {
                    VStack(spacing: 7) {
                        Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 22)).foregroundStyle(theme.accent)
                        Text("Drag files to the pill to keep them at hand").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.55))
                    }
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) { ForEach(shelf.files, id: \.self) { FileTile(url: $0).transition(.scale(scale: 0.7).combined(with: .opacity)) } }.padding(.horizontal, 10)
                    }
                    .scrollIndicators(.never)
                }
            }
            .animation(.easeOut(duration: 0.12), value: over)
        }
        .onDrop(of: [.fileURL], isTargeted: $over) { take($0) }
    }
    private func small(_ s: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Label(s, systemImage: symbol).font(.system(size: 11.5, weight: .semibold)).padding(.horizontal, 10).frame(height: 26).background(.white.opacity(0.09), in: .capsule) }.buttonStyle(Press())
    }
}

func take(_ providers: [NSItemProvider]) -> Bool {
    var any = false
    for p in providers where p.canLoadObject(ofClass: URL.self) {
        any = true
        _ = p.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in Shelf.shared.add([url]) }
        }
    }
    return any
}

struct FileTile: View {
    let url: URL
    @Local private var picture: NSImage?
    @Local private var over = false
    var body: some View {
        VStack(spacing: 6) {
            Group { if let picture { Image(nsImage: picture).resizable().aspectRatio(contentMode: .fit) } else { FileIcon(path: url.path) } }.frame(width: 62, height: 62)
                .clipShape(.rect(cornerRadius: 6, style: .continuous)).shadow(color: .black.opacity(0.35), radius: 5, y: 3)
            Text(url.lastPathComponent).font(.system(size: 11, weight: .medium)).lineLimit(1).truncationMode(.middle).foregroundStyle(.white.opacity(0.8))
        }
        .frame(width: 88, height: 108)
        .background(.white.opacity(over ? 0.08 : 0), in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if over { Button { Shelf.shared.remove(url) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 15)).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6)).padding(5) }.buttonStyle(Press()).accessibilityLabel("Remove from shelf") }
        }
        .contentShape(.rect)
        .onHover { h in withAnimation(.easeOut(duration: 0.1)) { over = h } }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .help(url.path)
        .task {
            let r = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 62, height: 62), scale: 2, representationTypes: .thumbnail)
            if let t = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { picture = t.nsImage }
        }
    }
}

struct DropView: View {
    let island = Island.shared, theme = Theme.shared
    @Local private var over = false
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 26)).foregroundStyle(theme.accent).scaleEffect(over ? 1.22 : 1)
            Text(over ? "Let go" : "Drop to keep on the shelf").font(.system(size: 13, weight: .semibold)).contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.accent.opacity(over ? 0.18 : 0.05), in: .rect(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(theme.accent.opacity(over ? 0.9 : 0.35), style: .init(lineWidth: 1.5, dash: [6, 5])) }
        .padding(12)
        .frame(width: 400, height: 150)
        .animation(Motion.bounce, value: over)
        .contentShape(.rect)
        .onDrop(of: [.fileURL], isTargeted: $over) { p in
            let ok = take(p)
            if ok { island.open(.shelf) }
            return ok
        }
    }
}

// MARK: Controls

struct ControlsView: View {
    let system = System.shared, theme = Theme.shared
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                TimelineView(.everyMinute) { Text($0.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 15, weight: .semibold)) }
                Spacer()
                Button { Island.shared.open(.settings, pin: true) } label: { Image(systemName: "gearshape.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).frame(width: 30, height: 30).background(.white.opacity(0.09), in: .circle) }
                    .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Settings")
            }
            .padding(.leading, 4).frame(height: 30)
            HStack(spacing: 10) {
                tile("Wi-Fi", "wifi", on: system.wifi, system.toggleWiFi)
                tile("Dark", "circle.lefthalf.filled", on: system.dark, system.toggleDark)
                tile("Awake", "cup.and.saucer.fill", on: system.awake, system.toggleAwake)
            }
            FatSlider(symbol: system.muted || system.volume == 0 ? "speaker.slash.fill" : system.volume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill", label: "Volume",
                      value: system.muted ? 0 : Double(system.volume), color: theme.accent, change: { system.setVolume(Float($0)) }, tapIcon: system.toggleMute).frame(height: 46)
            FatSlider(symbol: (system.brightness ?? 1) < 0.4 ? "sun.min.fill" : "sun.max.fill", label: "Brightness", value: Double(system.brightness ?? 1), color: .white.opacity(0.92), change: { system.setBrightness(Float($0)) })
                .frame(height: 46).opacity(system.brightness == nil ? 0.4 : 1).allowsHitTesting(system.brightness != nil)
            HStack(spacing: 10) {
                tile("Capture", "camera.viewfinder") { Island.shared.close(); system.screenshot() }
                tile("Display off", "moon.zzz.fill", system.sleepDisplay)
                tile("Lock", "lock.fill", system.lock)
            }
            HStack(spacing: 6) {
                Image(systemName: system.charging ? "bolt.fill" : "battery.75percent").foregroundStyle(theme.accent)
                Text(system.battery.map { "\($0)%" } ?? "On mains power")
                Text(power).foregroundStyle(.white.opacity(0.5))
                Spacer()
                Text(system.output).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
            .font(.system(size: 12, weight: .medium)).padding(.horizontal, 6).frame(height: 18)
        }
    }
    private var power: String {
        guard let m = system.minutesLeft else { return system.charging ? "Plugged in" : "" }
        return "\(m / 60)h \(m % 60)m " + (system.charging ? "to full" : "left")
    }
    private func tile(_ name: String, _ symbol: String, on: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.settle) { run() } } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).frame(height: 19)
                Text(name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(on ? .black.opacity(0.8) : .white.opacity(0.85))
            .frame(maxWidth: .infinity).frame(height: 62)
            .background(on ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.white.opacity(0.08)), in: .rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct VitalsView: View {
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("This Mac").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")); Island.shared.close() } label: { Text("Activity Monitor").font(.system(size: 11.5, weight: .semibold)).padding(.horizontal, 11).frame(height: 26).background(.white.opacity(0.09), in: .capsule) }.buttonStyle(Press())
            }
            .padding(.leading, 4).frame(height: 26)
            VitalsGrid()
        }
    }
}

private struct VitalsGrid: View {
    @Environment(\.live) private var live
    var body: some View {
        // Out of sight it reads nothing, so a new sample does not redraw it.
        let v = live ? Vitals.shared : nil
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            vital("Processor", "\(Int((v?.cpu ?? 0) * 100))%", "cpu", v?.cpuHistory ?? [], top: 1)
            vital("Network", Vitals.rate(v?.down ?? 0), "arrow.down", v?.netHistory ?? [], top: nil, detail: "↑ " + Vitals.rate(v?.up ?? 0))
            gauge("Memory", String(format: "%.1f GB", v?.usedGB ?? 0), "memorychip", v?.memory ?? 0, "of \(ProcessInfo.processInfo.physicalMemory >> 30) GB")
            gauge("Storage", "\(Int(v?.freeGB ?? 0)) GB free", "internaldrive", v?.disk ?? 0, "")
        }
        .watchingVitals(close: true)
    }
    private func vital(_ name: String, _ value: String, _ symbol: String, _ history: [Double], top: Double?, detail: String = "") -> some View {
        VStack(alignment: .leading, spacing: 4) {
            head(name, value, symbol, detail)
            Sparkline(values: history, color: Theme.shared.accent, top: top).frame(height: 30)
        }
        .padding(12).frame(height: 82).card()
    }
    private func gauge(_ name: String, _ value: String, _ symbol: String, _ fraction: Double, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            head(name, value, symbol, detail)
            GeometryReader { g in
                ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.12)); Capsule().fill(Theme.shared.accent).frame(width: g.size.width * min(1, fraction)).animation(Motion.settle, value: fraction) }
            }.frame(height: 6)
        }
        .padding(.horizontal, 12).frame(height: 62).card()
    }
    private func head(_ name: String, _ value: String, _ symbol: String, _ detail: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.45)).frame(width: 16)
            Text(name).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            Text(detail).font(.system(size: 11, design: .rounded)).foregroundStyle(.white.opacity(0.35))
            Spacer()
            Text(value).font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText()).animation(Motion.settle, value: value)
        }
    }
}

// MARK: Paintings

struct Painting: Identifiable {
    let title: String, by: String, file: String
    var id: String { file }
    func url(_ width: Int) -> URL {
        var c = URLComponents(string: "https://commons.wikimedia.org")!
        c.path = "/wiki/Special:FilePath/" + file
        c.queryItems = [.init(name: "width", value: String(width))]
        return c.url!
    }
    /// All out of copyright, from Wikimedia Commons.
    static let all = [
        Painting(title: "The Starry Night", by: "Vincent van Gogh", file: "Van Gogh - Starry Night - Google Art Project.jpg"),
        Painting(title: "The Great Wave", by: "Hokusai", file: "Tsunami by hokusai 19th century.jpg"),
        Painting(title: "Twilight in the Wilderness", by: "Frederic Edwin Church", file: "Twilight in the Wilderness by Frederic Edwin Church (3).jpg"),
        Painting(title: "Impression, Sunrise", by: "Claude Monet", file: "Monet - Impression, Sunrise.jpg"),
        Painting(title: "The Ninth Wave", by: "Ivan Aivazovsky", file: "Hovhannes Aivazovsky - The Ninth Wave - Google Art Project.jpg"),
        Painting(title: "Red Fuji", by: "Hokusai", file: "Red Fuji southern wind clear morning.jpg"),
        Painting(title: "Aurora Borealis", by: "Frederic Edwin Church", file: "Frederic Edwin Church - Aurora Borealis - Google Art Project.jpg"),
        Painting(title: "Starry Night Over the Rhône", by: "Vincent van Gogh", file: "Starry Night Over the Rhone.jpg"),
        Painting(title: "The Fighting Temeraire", by: "J. M. W. Turner", file: "The Fighting Temeraire, JMW Turner, National Gallery.jpg"),
        Painting(title: "Among the Sierra Nevada", by: "Albert Bierstadt", file: "Albert Bierstadt - Among the Sierra Nevada, California - Google Art Project.jpg"),
        Painting(title: "Almond Blossom", by: "Vincent van Gogh", file: "Vincent van Gogh - Almond blossom - Google Art Project.jpg"),
        Painting(title: "The Kiss", by: "Gustav Klimt", file: "The Kiss - Gustav Klimt - Google Cultural Institute.jpg"),
    ]
}

@Observable final class Gallery {
    static let shared = Gallery()
    private(set) var small: [String: NSImage] = [:]
    private(set) var hanging: String?
    private(set) var hung = UserDefaults.standard.string(forKey: "painting")
    private(set) var failed: String?
    @ObservationIgnored private var asked = Set<String>()
    private let folder: URL = {
        let f = Disk.folder.appending(path: "Paintings", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()

    private func fetch(_ p: Painting, _ width: Int) async -> URL? {
        let to = folder.appending(path: "\(width)-" + p.file)
        if FileManager.default.fileExists(atPath: to.path) { return to }
        var r = URLRequest(url: p.url(width))
        r.setValue("Brim/0.1 (macOS desktop app)", forHTTPHeaderField: "User-Agent")
        guard let (temp, reply) = try? await URLSession.shared.download(for: r), (reply as? HTTPURLResponse)?.statusCode == 200, reply.mimeType?.hasPrefix("image/") == true else { return nil }
        try? FileManager.default.moveItem(at: temp, to: to)
        return FileManager.default.fileExists(atPath: to.path) ? to : nil
    }
    func load(_ p: Painting) async {
        guard small[p.id] == nil, asked.insert(p.id).inserted else { return }
        if let u = await fetch(p, 500), let i = NSImage(contentsOf: u) { withAnimation(.easeOut(duration: 0.25)) { small[p.id] = i } } else { asked.remove(p.id) }
    }
    func hang(_ p: Painting) {
        guard hanging == nil, !Demo.isOn else { return }
        withAnimation(Motion.settle) { hanging = p.id; failed = nil }
        Task {
            var ok = false
            if let u = await fetch(p, 3840) {
                ok = true
                for s in NSScreen.screens { do { try NSWorkspace.shared.setDesktopImageURL(u, for: s, options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true]) } catch { ok = false } }
            }
            withAnimation(Motion.settle) { hanging = nil; if ok { hung = p.id } else { failed = p.id } }
            if ok { UserDefaults.standard.set(p.id, forKey: "painting"); Theme.shared.refresh() }
        }
    }
}

struct PaintingsView: View {
    let gallery = Gallery.shared
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Paintings").font(.system(size: 15, weight: .semibold))
                Text("Hang one, and Brim takes its colours").font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button { if let p = Painting.all.filter({ $0.id != gallery.hung }).randomElement() { gallery.hang(p) } } label: {
                    Label("Surprise me", systemImage: "dice.fill").font(.system(size: 11.5, weight: .semibold)).padding(.horizontal, 11).frame(height: 26).background(.white.opacity(0.09), in: .capsule)
                }.buttonStyle(Press())
            }
            .frame(height: 26)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) { ForEach(Painting.all) { PaintingTile(painting: $0) } }
        }
    }
}

private struct PaintingTile: View {
    let painting: Painting
    let gallery = Gallery.shared
    @Environment(\.live) private var live
    @Local private var over = false
    var body: some View {
        let hanging = gallery.hanging == painting.id, hung = gallery.hung == painting.id, failed = gallery.failed == painting.id
        Button { gallery.hang(painting) } label: {
            Color.white.opacity(0.07)
                .overlay { if let i = gallery.small[painting.id] { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill).scaleEffect(over && !Motion.reduced ? 1.06 : 1).transition(.opacity) } }
                .overlay(alignment: .bottomLeading) {
                    if over || hanging || failed {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(failed ? "Could not fetch it" : painting.title).font(.system(size: 11, weight: .semibold))
                            Text(hanging ? "Hanging…" : failed ? "Click to try again" : painting.by).font(.system(size: 10)).opacity(0.75)
                        }
                        .lineLimit(1).padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                        .transition(.opacity)
                    }
                }
                .frame(height: 92)
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                .overlay { if hung { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.shared.accent, lineWidth: 2) } }
                .overlay(alignment: .topTrailing) { if hanging { ProgressView().controlSize(.small).padding(8) } }
        }
        .buttonStyle(Press(scale: 0.97)).accessibilityLabel("\(painting.title), \(painting.by)")
        .onHover { h in withAnimation(.easeOut(duration: 0.18)) { over = h } }
        .task(id: live) { if live { await gallery.load(painting) } }
    }
}

// MARK: Settings

struct SettingsView: View {
    @Bindable var prefs = Prefs.shared
    let search = Search.shared
    @Local private var login = SMAppService.mainApp.status == .enabled
    @Local private var city = Prefs.shared.city

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    row("Search shortcut", prefs.searchKey.takenByMac ? "macOS is using this one. Free it in Keyboard settings." : nil) { Cycle(value: $prefs.searchKey, all: HotKey.Choice.allCases, name: \.label) }
                        .onChange(of: prefs.searchKey) { HotKey.setSearch() }
                    line
                    row("Windows make room for the bar", Switcher.shared.canReach ? "And ⌥Tab reaches every window" : "Needs Accessibility. Until then the bar slides away") {
                        if !Switcher.shared.canReach { Button("Allow") { Switcher.shared.askToReach() }.controlSize(.small) } else { Image(systemName: "checkmark").foregroundStyle(Theme.shared.accent) }
                    }
                    line
                    row("Put the Dock away", "It comes back when you quit Brim") { Toggle("", isOn: $prefs.replacesDock) }.onChange(of: prefs.replacesDock) { Panel.shared.applyDock() }
                    line
                    row("Open the pill when I point at it") { Toggle("", isOn: $prefs.opensOnHover) }
                    line
                    row("Town for the weather") {
                        Field(text: $city, placeholder: Weather.shared.place, size: 12, editing: { Island.shared.typing = $0 }, submit: { prefs.city = city; Weather.shared.refresh(force: true) }).frame(width: 110)
                    }
                }
                .card()
                VStack(spacing: 0) {
                    row("Open at login") { Toggle("", isOn: $login) }
                        .onChange(of: login) { _, on in
                            do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { login = SMAppService.mainApp.status == .enabled }
                        }
                    line
                    row("Lyrics in the pill", "Looks songs up on lrclib.net") { Toggle("", isOn: $prefs.lyrics) }.onChange(of: prefs.lyrics) { Media.shared.fetchLyrics() }
                    line
                    row("Colours from the wallpaper", "Pick a painting to change them") { Button("Choose") { Island.shared.open(.paintings, pin: true) }.controlSize(.small) }
                    line
                    row("Search my folders", "Desktop, Documents, Downloads, media") { Toggle("", isOn: $prefs.personalFolders) }.onChange(of: prefs.personalFolders) { search.reindex() }
                    line
                    row("Window previews", Switcher.shared.canSee ? "On" : "Needs Screen Recording") {
                        if !Switcher.shared.canSee { Button("Allow") { Switcher.shared.askToSee() }.controlSize(.small) } else { Image(systemName: "checkmark").foregroundStyle(Theme.shared.accent) }
                    }
                }
                .card()
            }
            .toggleStyle(Switch()).controlSize(.small).labelsHidden()
            HStack {
                Text(search.indexing ? "Reading file names…" : "\(search.fileCount.formatted()) file names in memory. None leave this Mac.").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button { NSApp.terminate(nil) } label: { Text("Quit Brim").font(.system(size: 11.5, weight: .semibold)).padding(.horizontal, 12).frame(height: 26).background(.white.opacity(0.09), in: .capsule) }.buttonStyle(Press())
            }
            .padding(.horizontal, 4)
        }
    }
    private var line: some View { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.leading, 12) }
    private func row(_ name: String, _ detail: String? = nil, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(size: 12.5, weight: .medium))
                if let detail { Text(detail).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.45)).lineLimit(2) }
            }
            Spacer(minLength: 4)
            control().fixedSize()
        }
        .padding(.horizontal, 12).frame(height: 60)
    }
}

// MARK: Welcome

struct WelcomeView: View {
    let island = Island.shared, theme = Theme.shared
    @Local private var shown = 0
    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text("This is Brim").font(.system(size: 26, weight: .semibold)).tracking(-0.4)
                Text("Your Dock, in islands. Quit and the old one comes back.").font(.system(size: 14)).foregroundStyle(.white.opacity(0.55))
            }
            .modifier(Materialise(hidden: shown < 1, offset: CGSize(width: 0, height: 10)))
            VStack(spacing: 4) {
                hint(1, "cursorarrow.rays", "Point at the pill in the middle", "Music, weather, a timer and your day")
                hint(2, "magnifyingglass", "Press \(Prefs.shared.searchKey.label)", "Apps, files, sums, or “timer 10 min”")
                hint(3, "rectangle.on.rectangle", "Hold ⌥ and press Tab", "Every window, by name")
                hint(4, "capsule.fill", "Click any island", "Controls, this Mac, and paintings to hang")
            }
            Button { Prefs.shared.welcomed = true; island.open(.today, pin: true) } label: {
                Text("Take a look").font(.system(size: 13, weight: .semibold)).foregroundStyle(.black.opacity(0.85)).padding(.horizontal, 20).frame(height: 34).background(theme.accent, in: .capsule)
            }
            .buttonStyle(Press()).modifier(Materialise(hidden: shown < 6))
        }
        .padding(.top, 26)
        .frame(width: 480, height: 372, alignment: .top)
        .task {
            for i in 1...6 { withAnimation(Motion.settle) { shown = i }; try? await Task.sleep(for: .milliseconds(70)) }
        }
    }
    private func hint(_ n: Int, _ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
        }
        .frame(width: 330, height: 42)
        .modifier(Materialise(hidden: shown < n + 1, offset: CGSize(width: 0, height: 10)))
    }
}
