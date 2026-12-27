import AppKit
import AVFoundation
import ScreenCaptureKit

/// Films Brim for its website: the real islands and cards, with the made-up data of the demos, on a stage of their own.
///
/// The stage is a window that lies below the desktop, where nobody sees it, and only that window is filmed. Everything on it is
/// drawn as many times larger as the film needs, not enlarged afterwards, so a film of 3840 by 2160 is sharp in every point.
///
///     Brim --demo stage --scene day --wallpaper fuji.jpg --canvas 1280x720 --out day.mov --slow 4
///
/// With `--slow 4` everything takes four times as long and the film is played four times as fast: no frame is ever missed.
enum Film {
    static let isOn = Demo.surface == "stage"
    static let pixels = size("--pixels") ?? CGSize(width: 3840, height: 2160)
    /// The screen Brim believes it is on.
    static let canvas = size("--canvas") ?? CGSize(width: 1280, height: 720)
    /// Pixels for a point.
    static let sharp = pixels.width / canvas.width

    private static func size(_ flag: String) -> CGSize? {
        let n = (Demo.value(flag) ?? "").split(separator: "x").compactMap { Double($0) }
        return n.count == 2 ? CGSize(width: n[0], height: n[1]) : nil
    }

    private static var stage: Stage!
    private static var camera: Camera?

    static func run() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        let scene = Demo.value("--scene") ?? "day", hangs = ["menus", "battery", "wifi"].contains(scene)
        stage = Stage()
        if hangs {
            Crown.shared.demo()
            Crown.shared.panel.orderOut(nil)
            stage.put(Crown.shared.view)
            // A narrow screen has no notch: both rows need the width.
            let notch: CGFloat = canvas.width < 900 ? 0 : 190
            Crown.shared.view.fit(canvas, strip: 38, left: (canvas.width - notch) / 2 - 10, right: (canvas.width + notch) / 2 + 10)
            if notch > 0 { stage.addNotch(notch) }
        } else {
            stage.put(Bar.shared)
            Island.shared.fit(canvas, margin: 14)
        }
        Panel.shared.orderOut(nil)
        stage.orderBack(nil)
        await rest(2.2, slow: false)
        if let out = Demo.value("--out") {
            let c = Camera(to: URL(fileURLWithPath: out))
            do { try await c.start(stage) } catch { print("no film: \(error)"); return NSApp.terminate(nil) }
            camera = c
        }
        await rest(0.5)
        await play(scene)
        await rest(0.5)
        await camera?.stop()
        NSApp.terminate(nil)
    }

    private static func rest(_ s: Double, slow: Bool = true) async { try? await Task.sleep(for: .seconds(s * (slow ? Demo.slow : 1))) }

    // MARK: Scenes

    /// Where things are on the film, from the upper left and as shares of it: the website lets the next film grow out of them.
    private static func tell() {
        for (w, f) in Island.shared.frames {
            print("place \(w.rawValue)", [f.minX / canvas.width, 1 - f.maxY / canvas.height, f.width / canvas.width, f.height / canvas.height].map { String(format: "%.4f", $0) }.joined(separator: " "))
        }
    }

    /// One opens, is there for long enough to be read, and closes. Nobody is seen doing it: what is worth looking at is the island.
    private static func open(_ tab: Tab, for s: Double, _ meanwhile: () async -> Void = {}) async {
        await rest(0.35)
        Island.shared.open(tab); await rest(0.9)
        await meanwhile()
        await rest(s); Island.shared.close(); await rest(1)
    }

    private static func play(_ scene: String) async {
        let island = Island.shared, crown = Crown.shared.view
        tell()
        switch scene {
        case "day": await open(.today, for: 2.4)
        case "focus":
            await open(.focus, for: 1.9) { await rest(0.35); Focus.shared.begin(); await rest(0.6) }
            // As it was at the start, so that the film can go round.
            Countdown.shared.stop(); await rest(0.7)
        case "music":
            await open(.music, for: 1.4) { await rest(0.5); Music.shared.toggle(); await rest(0.75); Music.shared.toggle() }
        case "clips":
            await rest(0.35); island.toggleClips(); await rest(0.9)
            for _ in 0..<3 { Search.shared.move(1); await rest(0.34) }
            await rest(1); island.close(); await rest(1)
        case "windows":
            func art(_ n: String) -> CGImage? { Demo.wallpaper.flatMap { NSImage(contentsOf: $0.deletingLastPathComponent().appending(path: n + ".jpg")) }?.cgImage(forProposedRect: nil, context: nil, hints: nil).map(small) }
            await rest(0.35)
            // As many as there is width for.
            let few = [("Trip to Fuji", "Maps", art("fuji")), ("The great wave", "Preview", art("wave")), ("Among the Sierra", "Preview", art("sierra"))]
            Switcher.shared.demo(canvas.width < 900 ? few : [("Almond blossom", "Photos", art("blossom")), few[1], few[0], few[2], ("Packing list", "Notes", nil)])
            await rest(0.9)
            for _ in 0..<2 { Switcher.shared.move(1); await rest(0.42) }
            await rest(0.5); Switcher.shared.demoType("w"); await rest(0.3); Switcher.shared.demoType("wa"); await rest(1.4)
            island.close(); await rest(1)
        case "menus":
            await rest(0.35); crown.open(.menu(2)); await rest(0.75)
            for n in 3...5 { crown.open(.menu(n)); await rest(0.55) }
            await rest(0.25); crown.close(); await rest(0.4)
            // Across to the other side, and from one page to the next.
            crown.open(.tab(.battery)); await rest(1.35)
            crown.open(.tab(.wifi)); await rest(1.6)
            crown.close(); await rest(0.9)
        case "apps":
            // A wave through the apps, and back.
            guard let f = island.frames[.apps] else { return }
            await rest(0.3)
            let steps = Int(170 * Demo.slow)
            for i in 0...steps {
                Bar.shared.apps.pointer(f.width * (0.5 - 0.46 * cos(Double(i) / Double(steps) * 2 * .pi)))
                try? await Task.sleep(for: .milliseconds(16))
            }
            Bar.shared.apps.pointer(nil); await rest(0.7)
        case "arrive":
            // One island after another takes its place beside the apps.
            let all = (Demo.value("--then") ?? "").split(separator: ",").compactMap { Widget(rawValue: String($0)) }
            await rest(0.5)
            for w in all { Prefs.shared.toggle(w); await rest(0.25) }
            await rest(1.6)
        case "search":
            await rest(0.35); island.toggleSearch(); await rest(0.6)
            let words = (Demo.value("--type") ?? "18% of 240").split(separator: "|").map(String.init)
            for (n, all) in words.enumerated() {
                // What stands before a > is there at once: single letters would list the apps of whoever films this.
                let word = all.replacing(">", with: ""), given = all.split(separator: ">").count > 1 ? all.prefix { $0 != ">" }.count : 1
                if n > 0 { Search.shared.query = ""; await rest(0.12) }
                for i in given...word.count { Search.shared.query = String(word.prefix(i)); await rest(0.055) }
                await rest(0.95)
            }
            island.close(); await rest(0.9)
        default:
            // Any other island, by its name.
            if let t = Tab(rawValue: scene) { await open(t, for: 2.2) } else { await rest(3) }
        }
    }
    /// A window on a card is never larger than this.
    private static func small(_ i: CGImage) -> CGImage {
        let k = 900 / CGFloat(i.width), w = 900, h = Int(CGFloat(i.height) * k)
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        c?.interpolationQuality = .high; c?.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c?.makeImage() ?? i
    }
}

/// A pane of wallpaper with Brim on it, as large as the film.
private final class Stage: NSWindow {
    /// Twice as many pixels as points is what the screen has. The rest is made by drawing everything larger.
    private let zoom = Film.pixels.width / 2 / Film.canvas.width
    private let world = NSView()

    init() {
        let size = CGSize(width: Film.pixels.width / 2, height: Film.pixels.height / 2)
        super.init(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false; ignoresMouseEvents = true; hasShadow = false; backgroundColor = .black
        appearance = NSAppearance(named: .darkAqua)
        let content = NSView(frame: CGRect(origin: .zero, size: size))
        content.wantsLayer = true
        contentView = content
        if let u = Demo.wallpaper, let i = NSImage(contentsOf: u)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            content.layer?.contents = i; content.layer?.contentsGravity = .resizeAspectFill; content.layer?.masksToBounds = true
        }
        world.frame = content.bounds
        world.bounds = CGRect(origin: .zero, size: Film.canvas)
        world.wantsLayer = true
        content.addSubview(world)
    }
    override var backingScaleFactor: CGFloat { Film.sharp }
    /// It is larger than the screen, and may be.
    override func constrainFrameRect(_ r: NSRect, to _: NSScreen?) -> NSRect { r }

    func put(_ v: NSView) {
        v.removeFromSuperview()
        v.autoresizingMask = []
        v.frame = CGRect(origin: .zero, size: Film.canvas)
        world.addSubview(v)
    }

    func addNotch(_ w: CGFloat) {
        let l = CAShapeLayer(), h: CGFloat = 37
        let r = CGRect(x: (Film.canvas.width - w) / 2, y: Film.canvas.height - h, width: w, height: h + 20)
        l.path = CGPath(roundedRect: r, cornerWidth: 11, cornerHeight: 11, transform: nil); l.fillColor = .black
        world.layer?.addSublayer(l)
    }
}

/// Films one window, and nothing else that is on the screen.
private final class Camera: NSObject, SCStreamOutput, @unchecked Sendable {
    private nonisolated(unsafe) let writer: AVAssetWriter, input: AVAssetWriterInput
    private var stream: SCStream?
    private nonisolated let queue = DispatchQueue(label: "film")
    private nonisolated(unsafe) var began = false, count = 0

    init(to url: URL) {
        try? FileManager.default.removeItem(at: url)
        writer = try! AVAssetWriter(outputURL: url, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: Int(Film.pixels.width), AVVideoHeightKey: Int(Film.pixels.height),
            // Nearly nothing is lost here: this film is only what the ones for the website are made of.
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 260_000_000, AVVideoExpectedSourceFrameRateKey: 60, AVVideoMaxKeyFrameIntervalKey: 30],
        ])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
        super.init()
    }

    func start(_ w: NSWindow) async throws {
        let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let window = all.windows.first(where: { $0.windowID == CGWindowID(w.windowNumber) }) else { throw CocoaError(.fileNoSuchFile) }
        let c = SCStreamConfiguration()
        c.width = Int(Film.pixels.width); c.height = Int(Film.pixels.height)
        c.minimumFrameInterval = CMTime(value: 1, timescale: 60); c.queueDepth = 8
        c.pixelFormat = kCVPixelFormatType_32BGRA; c.colorSpaceName = CGColorSpace.sRGB
        c.showsCursor = false; c.ignoreShadowsSingleWindow = true; c.captureResolution = .best
        writer.startWriting()
        let s = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: c, delegate: nil)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await s.startCapture()
        stream = s
    }

    nonisolated func stream(_: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of _: SCStreamOutputType) {
        guard b.isValid, CMSampleBufferGetImageBuffer(b) != nil else { return }
        if !began { began = true; writer.startSession(atSourceTime: b.presentationTimeStamp) }
        if input.isReadyForMoreMediaData { input.append(b); count += 1 } else { print("a frame was missed") }
    }

    func stop() async {
        try? await stream?.stopCapture()
        input.markAsFinished()
        await writer.finishWriting()
        print("\(count) frames", writer.error.map(String.init(describing:)) ?? "")
    }
}
