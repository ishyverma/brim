// Makes the app's icon of Support/icon.jpg, which web/art/icon.mjs photographs: a square gets the corners and the shadow that
// icons have on a Mac, in every size there is.
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let photograph = NSImage(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "icon.jpg"))!
    .cgImage(forProposedRect: nil, context: nil, hints: nil)!

/// The corners of an icon are no quarter circles: they begin earlier and turn slowly.
func tile(_ r: CGRect) -> CGPath {
    let p = CGMutablePath(), n = 5.0, steps = 240
    for i in 0..<steps {
        let t = Double(i) / Double(steps) * 2 * .pi, c = cos(t), s = sin(t)
        let at = CGPoint(x: r.midX + r.width / 2 * copysign(pow(abs(c), 2 / n), c), y: r.midY + r.height / 2 * copysign(pow(abs(s), 2 / n), s))
        if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
    }
    p.closeSubpath()
    return p
}

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext, s = CGFloat(px) / 1024
    c.scaleBy(x: s, y: s)
    c.interpolationQuality = .high
    // A small one has no room to give away: there it fills nearly all of it, and one comes closer.
    let small = px <= 32, edge: CGFloat = small ? 48 : 100, box = CGRect(x: edge, y: edge, width: 1024 - 2 * edge, height: 1024 - 2 * edge), path = tile(box)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 24 * s, color: CGColor(gray: 0, alpha: 0.35))
    c.addPath(path); c.setFillColor(.black); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(path); c.clip()
    let near: CGFloat = small ? 1.16 : 1, w = box.width * near
    c.draw(photograph, in: CGRect(x: box.midX - w / 2, y: box.minY - (w - box.height) * 0.42, width: w, height: w))
    // One knows it by its eyes, so a small one has bigger ones.
    if small {
        let left = box.midX - w / 2, low = box.minY - (w - box.height) * 0.42
        for x in [0.4055, 0.5945] {
            let e = CGSize(width: w * 0.118, height: w * 0.18), at = CGPoint(x: left + w * x, y: low + w * 0.565)
            c.setFillColor(CGColor(srgbRed: 0.09, green: 0.045, blue: 0.03, alpha: 1))
            c.fillEllipse(in: CGRect(x: at.x - e.width / 2, y: at.y - e.height / 2, width: e.width, height: e.height))
        }
    }
    // The light along the upper edge.
    c.addPath(path); c.setLineWidth(6); c.replacePathWithStrokedPath(); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [CGColor(gray: 1, alpha: 0.5), CGColor(gray: 1, alpha: 0.04)] as CFArray, locations: [0, 1])!, start: CGPoint(x: 512, y: box.maxY), end: CGPoint(x: 512, y: box.midY), options: [.drawsAfterEndLocation])
    c.restoreGState()
    return rep.representation(using: .png, properties: [:])!
}
for (n, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! draw(px).write(to: out.appending(path: "icon_\(n).png"))
}
