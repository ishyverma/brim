import AppKit
import ImageIO
import Observation
import SwiftUI

struct Palette: Equatable, Sendable {
    /// Five colours, darkest first.
    var colors: [Color]
    /// The liveliest one, lifted until it reads on black.
    var accent: Color
    /// How bright the wallpaper is along the top and the bottom, where the islands lie. 0 to 1, as the eye sees it.
    var edges = 0.4
    /// The colour there is most of, as deep as an island has to be for white words.
    var deep = Color(red: 0.13, green: 0.2, blue: 0.3)

    nonisolated static let fallback = Palette(
        colors: [Color(red: 0.07, green: 0.11, blue: 0.2), Color(red: 0.14, green: 0.24, blue: 0.4), Color(red: 0.25, green: 0.42, blue: 0.55),
                 Color(red: 0.62, green: 0.45, blue: 0.5), Color(red: 0.95, green: 0.72, blue: 0.5)],
        accent: Color(red: 1, green: 0.76, blue: 0.5))
    /// Wood and lamplight.
    nonisolated static let brown = Palette(
        colors: [Color(red: 0.13, green: 0.09, blue: 0.07), Color(red: 0.28, green: 0.2, blue: 0.15), Color(red: 0.5, green: 0.35, blue: 0.24), Color(red: 0.72, green: 0.52, blue: 0.36), Color(red: 0.95, green: 0.78, blue: 0.6)],
        accent: Color(red: 1, green: 0.77, blue: 0.54), deep: Color(red: 0.24, green: 0.178, blue: 0.14))
}

/// Pulls a palette out of a picture by clustering its pixels in OKLab, where distance matches what the eye sees.
nonisolated enum PaletteReader {
    static func read(url: URL) -> Palette? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap(read)
    }
    static func read(data: Data) -> Palette? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap(read)
    }

    private static func read(_ source: CGImageSource) -> Palette? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 56] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options).flatMap(read)
    }
    static func read(_ image: CGImage) -> Palette? {
        // Anything larger is averaged down as it is drawn.
        let k = min(1, 56 / Double(max(image.width, image.height))), w = max(3, Int(Double(image.width) * k)), h = max(3, Int(Double(image.height) * k))
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let points = stride(from: 0, to: pixels.count, by: 4).map { lab(SIMD3(Float(pixels[$0]), Float(pixels[$0 + 1]), Float(pixels[$0 + 2])) / 255) }
        guard points.count >= 5 else { return nil }

        let sorted = points.sorted { $0.x < $1.x }
        var centres = (0..<5).map { sorted[(sorted.count - 1) * (2 * $0 + 1) / 10] }
        // One seat is kept for the most colourful spot, or a small bright sun would be averaged away.
        centres[3] = points.max { chroma($0) < chroma($1) }!
        var many = [Float](repeating: 0, count: 5)
        for _ in 0..<10 {
            var sums = [SIMD3<Float>](repeating: .zero, count: 5), counts = [Float](repeating: 0, count: 5)
            for p in points {
                let n = centres.indices.min { distance(p, centres[$0]) < distance(p, centres[$1]) }!
                sums[n] += p; counts[n] += 1
            }
            for i in 0..<5 where counts[i] > 0 { centres[i] = sums[i] / counts[i] }
            many = counts
        }
        // Much of it, or much colour in it. Its hue stays; the rest is set to what an island needs.
        let main = centres.indices.max { many[$0] * (0.02 + chroma(centres[$0])) < many[$1] * (0.02 + chroma(centres[$1])) }!
        var deep = centres[main]
        let much = chroma(deep), keep = much > 0 ? min(much, 0.062) / much : 0
        deep = SIMD3(min(max(deep.x * 0.5, 0.29), 0.37), deep.y * keep, deep.z * keep)
        centres.sort { $0.x < $1.x }
        var accent = centres.max { chroma($0) * (0.4 + $0.x) < chroma($1) * (0.4 + $1.x) }!
        if chroma(accent) < 0.025 { accent = SIMD3(0.88, accent.y, accent.z) } else {
            accent.x = min(max(accent.x, 0.76), 0.88)
            let boost = min(max(0.11 / chroma(accent), 1), 1.8)
            accent.y *= boost; accent.z *= boost
        }
        // The brighter part of it: words have to be readable there too.
        let rows = Array(points.prefix(w * max(1, h / 18))) + Array(points.suffix(w * max(1, h / 12))), bright = rows.map(\.x).sorted()
        return Palette(colors: centres.map(color), accent: color(accent), edges: Double(bright[bright.count * 85 / 100]), deep: color(deep))
    }

    private static func distance(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { let d = a - b; return (d * d).sum() }
    private static func chroma(_ c: SIMD3<Float>) -> Float { (c.y * c.y + c.z * c.z).squareRoot() }

    private static func lab(_ s: SIMD3<Float>) -> SIMD3<Float> {
        func linear(_ c: Float) -> Float { c <= 0.04045 ? c / 12.92 : powf((c + 0.055) / 1.055, 2.4) }
        let r = linear(s.x), g = linear(s.y), b = linear(s.z)
        let l = cbrtf(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrtf(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let n = cbrtf(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return SIMD3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * n,
                     1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * n,
                     0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * n)
    }

    private static func color(_ c: SIMD3<Float>) -> Color {
        let l = powf(c.x + 0.3963377774 * c.y + 0.2158037573 * c.z, 3)
        let m = powf(c.x - 0.1055613458 * c.y - 0.0638541728 * c.z, 3)
        let s = powf(c.x - 0.0894841775 * c.y - 1.2914855480 * c.z, 3)
        func encode(_ v: Float) -> Double {
            let v = min(max(v, 0), 1)
            return Double(v <= 0.0031308 ? v * 12.92 : 1.055 * powf(v, 1 / 2.4) - 0.055)
        }
        return Color(.sRGB, red: encode(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                     green: encode(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                     blue: encode(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }
}

/// Follows the wallpaper, so the island always belongs to the desktop it hangs from.
@Observable final class Theme {
    static let shared = Theme()
    private(set) var palette = Palette.fallback
    /// The wallpaper's, whatever the islands are made of.
    @ObservationIgnored private var wall = Palette.fallback
    var accent: Color { palette.accent }
    /// The islands' colour.
    private(set) var body = Color(red: 0.05, green: 0.06, blue: 0.09)
    private(set) var glow: NSImage?
    /// How much black the glass needs so that white words keep a contrast of 4.5 to 1 over this wallpaper.
    func shade(for look: Look) -> CGFloat {
        let through = look.gain * wall.edges + look.lift, most = 0.44
        return max(0.08, 1 - most / through)
    }
    @ObservationIgnored private var current: URL?
    @ObservationIgnored private var modified: Date?

    func start() {
        restyle()
        refresh()
        let centre = NSWorkspace.shared.notificationCenter
        centre.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Theme.shared.refresh() }
        }
        // macOS announces no wallpaper change; asking for its address now and then costs nothing.
        let timer = Timer(timeInterval: 20, repeats: true) { _ in MainActor.assumeIsolated { Theme.shared.refresh() } }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
    }

    func refresh() { if Demo.isOn { named() } else { Paper.look() } }

    /// By the picture macOS names, which is not always the one that is there.
    func named() {
        guard let screen = Panel.screen, let url = Demo.wallpaper ?? NSWorkspace.shared.desktopImageURL(for: screen) else { return }
        let date = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        guard url != current || date != modified else { return }
        current = url; modified = date
        Task { if let p = await Self.read(url) { saw(p) } }
    }
    func saw(_ p: Palette) {
        guard p != wall else { return }
        wall = p
        withAnimation(.easeInOut(duration: 0.8)) { restyle() }
    }
    func restyle() {
        let look = Prefs.shared.look, p = look == .brown ? .brown : wall
        if p != palette || glow == nil { glow = Glow.draw(p) }
        palette = p
        body = look == .brown || look == .wallpaper ? p.deep : Self.body(p)
    }

    @concurrent private static func read(_ url: URL) async -> Palette? { PaletteReader.read(url: url) }

    private static func body(_ p: Palette) -> Color {
        Color(nsColor: NSColor(p.colors[1]).usingColorSpace(.sRGB)?.blended(withFraction: 0.7, of: .black) ?? .black)
    }
}
