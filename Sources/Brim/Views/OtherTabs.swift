import QuickLookThumbnailing
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

// MARK: Shelf

struct ShelfView: View {
    let shelf = Shelf.shared, theme = Theme.shared
    @Local private var over = false
    var body: some View {
        VStack(spacing: 12) {
            PageHeader(title: "Shelf") {
                if !shelf.files.isEmpty {
                    small("AirDrop", "dot.radiowaves.up.forward", shelf.airDrop)
                    small("Clear", "xmark", shelf.clear)
                }
            }
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(over ? 0.13 : 0.06))
                if shelf.files.isEmpty {
                    VStack(spacing: 9) {
                        Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 24)).foregroundStyle(theme.accent)
                        Text("Drag files to the pill to keep them at hand").font(.fig(13, .medium)).foregroundStyle(.white.opacity(0.55))
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 4) { ForEach(shelf.files, id: \.self) { FileTile(url: $0).transition(.scale(scale: 0.8).combined(with: .opacity)) } }.padding(8)
                    }
                    .scrollIndicators(.never)
                }
            }
            .animation(.easeOut(duration: 0.12), value: over)
        }
        .padding(18)
        .onDrop(of: [.fileURL], isTargeted: $over) { take($0) }
    }
    private func small(_ s: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Label(s, systemImage: symbol).font(.fig(12, .semibold)).padding(.horizontal, 11).frame(height: 28).background(.white.opacity(0.09), in: .capsule) }.buttonStyle(Press())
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
            Text(url.lastPathComponent).font(.fig(11, .medium)).lineLimit(1).truncationMode(.middle).foregroundStyle(.white.opacity(0.8))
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
            Text(over ? "Let go" : "Drop to keep on the shelf").font(.fig(13, .semibold)).contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.accent.opacity(over ? 0.18 : 0.05), in: .rect(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(theme.accent.opacity(over ? 0.9 : 0.35), style: .init(lineWidth: 1.5, dash: [6, 5])) }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
    let system = System.shared, theme = Theme.shared, wifi = WiFi.shared, devices = Devices.shared
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                TimelineView(.everyMinute) { Text($0.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.fig(18, .semibold)) }
                Spacer()
                Button { Island.shared.open(.settings) } label: { Image(systemName: "gearshape.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).frame(width: 30, height: 30).background(.white.opacity(0.09), in: .circle) }
                    .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Settings")
            }
            .padding(.leading, 4).frame(height: 30)
            HStack(spacing: 10) {
                link(.wifi, "Wi-Fi", wifi.isOn ? wifi.name ?? (wifi.bars > 0 ? "Connected" : "Not connected") : "Off", wifi.isOn ? "wifi" : "wifi.slash", on: wifi.isOn, wifi.toggle)
                link(.bluetooth, "Bluetooth", !devices.isOn ? "Off" : devices.here.first?.name ?? "On", devices.here.first?.symbol ?? "headphones", on: devices.isOn, devices.togglePower)
            }
            HStack(spacing: 10) {
                tile("Dark", "circle.lefthalf.filled", on: system.dark, system.toggleDark)
                tile("Awake", "cup.and.saucer.fill", on: system.awake, system.toggleAwake)
                tile("Sound", "airplay.audio") { Island.shared.open(.sound) }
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
            Button { Island.shared.open(.battery) } label: { HStack(spacing: 6) {
                Image(systemName: system.charging ? "bolt.fill" : "battery.75percent").foregroundStyle(theme.accent)
                Text(system.battery.map { "\($0)%" } ?? "On mains power")
                Text(power).foregroundStyle(.white.opacity(0.5))
                Spacer()
                Text(system.output).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
            .font(.fig(12.5, .medium)).padding(.horizontal, 6).frame(height: 26) }.buttonStyle(Lit(radius: 9))
        }
        .padding(18)
    }
    private var power: String {
        guard let m = system.minutesLeft else { return system.charging ? "Plugged in" : "" }
        return "\(m / 60)h \(m % 60)m " + (system.charging ? "to full" : "left")
    }
    /// The sign switches it; the rest of it opens what is behind.
    private func link(_ t: Tab, _ name: String, _ detail: String, _ symbol: String, on: Bool, _ toggle: @escaping () -> Void) -> some View {
        Button { Island.shared.open(t) } label: {
            HStack(spacing: 10) {
                Color.clear.frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) { Text(name).font(.fig(13)); Text(detail).font(.fig(11.5, .medium)).foregroundStyle(.white.opacity(0.5)).contentTransition(.opacity) }.lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white.opacity(0.3))
            }
            .padding(.leading, 11).padding(.trailing, 12).frame(maxWidth: .infinity).frame(height: 58)
        }
        .buttonStyle(Lit(radius: 16, base: 0.08))
        .overlay(alignment: .leading) {
            Button(action: toggle) { Image(systemName: symbol).contentTransition(.symbolEffect(.replace)).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(on ? .black.opacity(0.8) : .white.opacity(0.85)).frame(width: 34, height: 34).background(on ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.white.opacity(0.12)), in: .circle) }
                .buttonStyle(Press(scale: 0.88)).padding(.leading, 11).accessibilityLabel("\(name) \(on ? "off" : "on")")
        }
    }
    private func tile(_ name: String, _ symbol: String, on: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.settle) { run() } } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).frame(height: 19)
                Text(name).font(.fig(11, .semibold)).lineLimit(1)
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
                Text("This Mac").font(.fig(18, .semibold))
                Spacer()
                Button { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")); Island.shared.close() } label: { Text("Activity Monitor").font(.fig(11.5, .semibold)).padding(.horizontal, 11).frame(height: 26).background(.white.opacity(0.09), in: .capsule) }.buttonStyle(Press())
            }
            .padding(.leading, 4).frame(height: 26)
            VitalsGrid()
        }
        .padding(18)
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
            Text(name).font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.6))
            Text(detail).font(.fig(11, .medium)).foregroundStyle(.white.opacity(0.35))
            Spacer()
            Text(value).font(.fig(13, .semibold)).monospacedDigit().contentTransition(.numericText()).animation(Motion.settle, value: value)
        }
    }
}

// MARK: Settings

struct SettingsView: View {
    @Bindable var prefs = Prefs.shared
    @Environment(\.live) private var live
    let search = Search.shared, switcher = Switcher.shared, theme = Theme.shared
    @Local private var login = SMAppService.mainApp.status == .enabled
    @Local private var city = Prefs.shared.city
    @Local private var github = Prefs.shared.github
    @Local private var leetcode = Prefs.shared.leetcode

    var body: some View {
        VStack(spacing: 12) {
            PageHeader(title: "Settings") {
                Button { NSApp.terminate(nil) } label: { Text("Quit Brim").font(.fig(12, .semibold)).padding(.horizontal, 12).frame(height: 28).background(.white.opacity(0.09), in: .capsule) }.buttonStyle(Press())
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section("Islands", "Drag them along the bar to arrange them. Drag apps too, and pull one off to remove it.") {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
                            ForEach(Widget.allCases.filter { $0 != .pill && $0 != .apps }) { w in
                                let on = prefs.row.contains(w)
                                Button { prefs.toggle(w) } label: {
                                    HStack(spacing: 9) {
                                        Image(systemName: w.symbol).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(on ? theme.accent : .white.opacity(0.4)).frame(width: 20)
                                        Text(w.name).foregroundStyle(.white.opacity(on ? 0.95 : 0.55))
                                        Spacer()
                                        Image(systemName: on ? "checkmark.circle.fill" : "plus.circle").contentTransition(.symbolEffect(.replace)).foregroundStyle(on ? theme.accent : .white.opacity(0.35))
                                    }
                                    .font(.fig(13, .semibold)).padding(.horizontal, 12).frame(height: 40)
                                }
                                .buttonStyle(Lit(radius: 13, base: 0.06)).accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                    section("The bar") {
                        rows {
                            row("Colour") { Pick(all: Look.allCases, value: $prefs.look, name: \.name) }
                            row("Size") { Pick(all: Prefs.Size.allCases, value: $prefs.size, name: \.name) }
                            row("Place") { Pick(all: [Side.bottom, .top], value: Binding(get: { prefs.atTop ? .top : .bottom }, set: { prefs.atTop = $0 == .top; Panel.shared.place() }), name: \.name) }
                            row("Icons grow under the pointer") { Toggle("", isOn: $prefs.magnifies) }
                            row("Unread counts on apps") { Toggle("", isOn: $prefs.badges) }
                            row("Put the Dock away", "It comes back when you quit Brim") { Toggle("", isOn: $prefs.replacesDock) }.onChange(of: prefs.replacesDock) { Panel.shared.applyDock() }
                            row("Take the menu bar’s place", switcher.canReach ? "Menus and status beside the notch" : "Needs Accessibility, to read apps’ menus") { if switcher.canReach { Toggle("", isOn: $prefs.replacesMenuBar) } else { allow(false, switcher.askToReach) } }
                            row("Open at login") { Toggle("", isOn: $login) }
                                .onChange(of: login) { _, on in
                                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { login = SMAppService.mainApp.status == .enabled }
                                }
                        }
                    }
                    section("Windows") {
                        rows {
                            row("Reach every window", switcher.canReach ? "⌥Tab brings any of them forward" : "Needs Accessibility, for ⌥Tab") { allow(switcher.canReach, switcher.askToReach) }
                            row("Pictures of windows", switcher.canSee ? "Rest on a running app to see them" : "Needs Screen Recording") { allow(switcher.canSee, switcher.askToSee) }
                        }
                    }
                    section("Keys") {
                        rows {
                            row("Search", prefs.searchKey.takenByMac ? "macOS is using this one. Free it in Keyboard settings." : nil) { Cycle(value: $prefs.searchKey, all: HotKey.Choice.allCases, name: \.label) }.onChange(of: prefs.searchKey) { HotKey.setSearch() }
                            row("Switch windows") { Key("⌥Tab") }
                            row("Open the menus", "Arrows to walk, Return to choose") { Key("⌃⌥M") }
                            row("Move windows", Arrange.rival.map { "⌃⌥ and arrows. \($0) uses these too" } ?? "⌃⌥ and arrows, Return to fill, C to centre") { Toggle("", isOn: $prefs.windowKeys) }
                            row("Remember what I copy", "⌃⌥V shows it. Memory only, no passwords") { Toggle("", isOn: $prefs.clips) }
                            row("Walk along the apps", "Arrows to move, Return to open, or type a letter") { Key("⌃⌥B") }
                        }
                    }
                    section("What it knows") {
                        rows {
                            row("GitHub name") { entry($github, "Your name there") { prefs.github = github.trimmingCharacters(in: .whitespaces); GitHub.shared.refresh(force: true) } }
                            row("LeetCode name") { entry($leetcode, "Your name there") { prefs.leetcode = leetcode.trimmingCharacters(in: .whitespaces); LeetCode.shared.refresh(force: true) } }.onChange(of: prefs.leetcode) { leetcode = prefs.leetcode }
                            row("Town for the weather") {
                                HStack(spacing: 6) {
                                    Button { Locator.shared.find() } label: { Image(systemName: Locator.shared.looking ? "location.fill" : "location").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.accent).frame(width: 28, height: 28).background(.white.opacity(0.08), in: .circle) }.buttonStyle(Press()).help("Use where I am").accessibilityLabel("Use where I am")
                                    entry($city, Weather.shared.place) { prefs.city = city; Weather.shared.refresh(force: true) }
                                }
                            }
                            .onChange(of: prefs.city) { city = prefs.city }
                            row("Search my own folders", "Desktop, Documents, Downloads, media") { Toggle("", isOn: $prefs.personalFolders) }.onChange(of: prefs.personalFolders) { search.reindex() }
                        }
                        Text(search.indexing ? "Reading file names…" : "\(search.fileCount.formatted()) file names in memory. None leave this Mac.").font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.42)).padding(.leading, 4)
                    }
                }
                .toggleStyle(Switch()).labelsHidden().padding(.top, 4)
            }
            .scrollIndicators(.never)
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
        }
        .padding(18)
        // Permission is given in another window, so look while this one is up.
        .task(id: live) { while live, !Task.isCancelled { switcher.checkPermissions(); try? await Task.sleep(for: .seconds(1.5)) } }
    }
    private enum Side: Identifiable { case bottom, top; var id: Self { self }; var name: String { self == .top ? "Top" : "Bottom" } }

    private func section(_ title: String, _ detail: String? = nil, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.fig(13, .semibold)).foregroundStyle(.white.opacity(0.6))
                if let detail { Text(detail).font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.42)).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.leading, 4)
            content()
        }
    }
    private func rows(@ViewBuilder _ content: () -> some View) -> some View { VStack(spacing: 0) { content() }.padding(.vertical, 4).card(18, fill: 0.06) }
    private func row(_ name: String, _ detail: String? = nil, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.fig(13.5, .medium))
                if let detail { Text(detail).font(.fig(11.5, .medium)).foregroundStyle(.white.opacity(0.45)) }
            }
            Spacer(minLength: 4)
            control().fixedSize()
        }
        .lineLimit(1).padding(.horizontal, 14).frame(height: detail == nil ? 42 : 52)
        .accessibilityElement(children: .combine)
    }
    private func entry(_ text: Binding<String>, _ hint: String, _ done: @escaping () -> Void) -> some View {
        Field(text: text, placeholder: hint, size: 12.5, editing: { Island.shared.typing = $0; if !$0 { done() } }, submit: done).padding(.horizontal, 10).frame(width: 140, height: 28).background(.white.opacity(0.08), in: .rect(cornerRadius: 9, style: .continuous))
    }
    @ViewBuilder private func allow(_ on: Bool, _ ask: @escaping () -> Void) -> some View {
        if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(theme.accent) } else {
            Button(action: ask) { Text("Allow").font(.fig(12, .semibold)).foregroundStyle(.black.opacity(0.85)).padding(.horizontal, 13).frame(height: 26).background(theme.accent, in: .capsule) }.buttonStyle(Press())
        }
    }
}

/// A few choices side by side.
struct Pick<T: Identifiable & Equatable>: View {
    let all: [T]
    @Binding var value: T
    let name: (T) -> String
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(all) { x in
                Button { withAnimation(Motion.select) { value = x } } label: {
                    Text(name(x)).font(.fig(12, .semibold)).foregroundStyle(.white.opacity(x == value ? 1 : 0.5)).padding(.horizontal, 11).frame(height: 24)
                        .background { if x == value { Capsule().fill(.white.opacity(0.18)).matchedGeometryEffect(id: "on", in: ns) } }.contentShape(.rect)
                }.buttonStyle(.plain).accessibilityAddTraits(x == value ? .isSelected : [])
            }
        }
        .padding(2).background(.white.opacity(0.07), in: .capsule)
    }
}

// MARK: Welcome

struct WelcomeView: View {
    let island = Island.shared, theme = Theme.shared
    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 5) {
                Text("This is Brim").font(.fig(27, .semibold)).tracking(-0.4)
                Text("Your Dock, in islands. Quit and the old one comes back.").font(.fig(13.5, .medium)).foregroundStyle(.white.opacity(0.55))
            }
            VStack(spacing: 4) {
                hint("cursorarrow.click", "Click the time", "Your day, a timer and your files")
                hint("hand.draw.fill", "Drag anything along the bar", "Islands and apps go where you put them")
                hint("magnifyingglass", "Press \(Prefs.shared.searchKey.label)", "Apps, files, sums, or “timer 10 min”")
                hint("rectangle.on.rectangle", "Hold ⌥ and press Tab", "Every window, by name")
                hint("contextualmenu.and.cursorarrow", "Right-click the bar", "Add islands, change its size, or quit")
            }
            Button { Prefs.shared.welcomed = true; island.open(.today) } label: {
                Text("Take a look").font(.fig(14, .semibold)).foregroundStyle(.black.opacity(0.85)).padding(.horizontal, 22).frame(height: 38).background(theme.accent, in: .capsule)
            }
            .buttonStyle(Press())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func hint(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.fig(14, .semibold))
                Text(detail).font(.fig(12.5, .medium)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
        }
        .frame(width: 330, height: 42)
    }
}
