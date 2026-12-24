import AppKit
import ImageIO
import Observation
import SwiftUI

struct Palette: Equatable, Sendable {
    /// Five colours, darkest first.
    var colors: [Color]
    /// The liveliest one, lifted until it reads on black.
    var accent: Color

    nonisolated static let fallback = Palette(
        colors: [Color(red: 0.07, green: 0.11, blue: 0.2), Color(red: 0.14, green: 0.24, blue: 0.4), Color(red: 0.25, green: 0.42, blue: 0.55),
                 Color(red: 0.62, green: 0.45, blue: 0.5), Color(red: 0.95, green: 0.72, blue: 0.5)],
        accent: Color(red: 1, green: 0.76, blue: 0.5))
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
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let points = stride(from: 0, to: pixels.count, by: 4).map { lab(SIMD3(Float(pixels[$0]), Float(pixels[$0 + 1]), Float(pixels[$0 + 2])) / 255) }
        guard points.count >= 5 else { return nil }

        let sorted = points.sorted { $0.x < $1.x }
        var centres = (0..<5).map { sorted[(sorted.count - 1) * (2 * $0 + 1) / 10] }
        // One seat is kept for the most colourful spot, or a small bright sun would be averaged away.
        centres[3] = points.max { chroma($0) < chroma($1) }!
        for _ in 0..<10 {
            var sums = [SIMD3<Float>](repeating: .zero, count: 5), counts = [Float](repeating: 0, count: 5)
            for p in points {
                let n = centres.indices.min { distance(p, centres[$0]) < distance(p, centres[$1]) }!
                sums[n] += p; counts[n] += 1
            }
            for i in 0..<5 where counts[i] > 0 { centres[i] = sums[i] / counts[i] }
        }
        centres.sort { $0.x < $1.x }
        var accent = centres.max { chroma($0) * (0.4 + $0.x) < chroma($1) * (0.4 + $1.x) }!
        if chroma(accent) < 0.025 { accent = SIMD3(0.88, accent.y, accent.z) } else {
            accent.x = min(max(accent.x, 0.76), 0.88)
            let boost = min(max(0.11 / chroma(accent), 1), 1.8)
            accent.y *= boost; accent.z *= boost
        }
        return Palette(colors: centres.map(color), accent: color(accent))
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
    var accent: Color { palette.accent }
    /// What the islands are made of: nearly black, with a breath of the wallpaper.
    private(set) var body = Color(red: 0.05, green: 0.06, blue: 0.09)
    private(set) var glow: NSImage?
    /// The wallpaper itself, small, for its own island.
    private(set) var picture: NSImage?
    @ObservationIgnored private var current: URL?
    @ObservationIgnored private var modified: Date?

    func start() {
        glow = Glow.draw(palette)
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

    func refresh() {
        let override = Demo.wallpaper
        guard let screen = Panel.screen, let url = override ?? NSWorkspace.shared.desktopImageURL(for: screen) else { return }
        let date = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        guard url != current || date != modified else { return }
        current = url; modified = date
        Task {
            guard let p = await Self.read(url) else { return }
            let small = await Self.shrink(url)
            let light = Glow.draw(p)
            withAnimation(.easeInOut(duration: 0.8)) { glow = light; palette = p; body = Self.body(p); picture = small }
        }
    }

    @concurrent private static func read(_ url: URL) async -> Palette? { PaletteReader.read(url: url) }

    private static func body(_ p: Palette) -> Color {
        Color(nsColor: NSColor(p.colors[1]).usingColorSpace(.sRGB)?.blended(withFraction: 0.7, of: .black) ?? .black)
    }
    @concurrent private static func shrink(_ url: URL) async -> NSImage? {
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil),
              let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 200] as CFDictionary) else { return nil }
        return NSImage(cgImage: i, size: CGSize(width: i.width / 2, height: i.height / 2))
    }
}
