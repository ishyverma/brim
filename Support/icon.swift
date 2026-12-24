// Draws Brim's icon: a dusk sky with the island hanging from its top edge.
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext, s = CGFloat(px) / 1024
    c.scaleBy(x: s, y: s)
    let box = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tile = CGPath(roundedRect: box, cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 24 * s, color: CGColor(gray: 0, alpha: 0.35)); c.addPath(tile); c.setFillColor(.black); c.fillPath(); c.restoreGState()
    c.addPath(tile); c.clip()
    func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    let sky = CGGradient(colorsSpace: nil, colors: [rgb(0.10, 0.13, 0.33), rgb(0.36, 0.27, 0.53), rgb(0.90, 0.45, 0.42), rgb(1, 0.78, 0.48)] as CFArray, locations: [0, 0.42, 0.78, 1])!
    c.drawLinearGradient(sky, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    let sun = CGGradient(colorsSpace: nil, colors: [rgb(1, 0.95, 0.78, 0.95), rgb(1, 0.8, 0.5, 0)] as CFArray, locations: [0, 1])!
    c.drawRadialGradient(sun, startCenter: CGPoint(x: 512, y: 100), startRadius: 0, endCenter: CGPoint(x: 512, y: 100), endRadius: 430, options: [])
    // The island, flaring from the top edge.
    let l: CGFloat = 282, r: CGFloat = 742, top: CGFloat = 924, low: CGFloat = 668, f: CGFloat = 52, b: CGFloat = 112
    let p = CGMutablePath()
    p.move(to: CGPoint(x: l - f, y: top)); p.addQuadCurve(to: CGPoint(x: l, y: top - f), control: CGPoint(x: l, y: top))
    p.addLine(to: CGPoint(x: l, y: low + b)); p.addCurve(to: CGPoint(x: l + b, y: low), control1: CGPoint(x: l, y: low + b * 0.36), control2: CGPoint(x: l + b * 0.36, y: low))
    p.addLine(to: CGPoint(x: r - b, y: low)); p.addCurve(to: CGPoint(x: r, y: low + b), control1: CGPoint(x: r - b * 0.36, y: low), control2: CGPoint(x: r, y: low + b * 0.36))
    p.addLine(to: CGPoint(x: r, y: top - f)); p.addQuadCurve(to: CGPoint(x: r + f, y: top), control: CGPoint(x: r, y: top)); p.closeSubpath()
    c.addPath(p); c.setFillColor(.black); c.fillPath()
    for (i, h) in [CGFloat(46), 92, 62].enumerated() {
        c.addPath(CGPath(roundedRect: CGRect(x: 590 + CGFloat(i) * 34, y: 776 - h / 2, width: 20, height: h), cornerWidth: 10, cornerHeight: 10, transform: nil)); c.setFillColor(rgb(1, 0.78, 0.48)); c.fillPath()
    }
    c.addEllipse(in: CGRect(x: 346, y: 738, width: 76, height: 76)); c.setFillColor(rgb(0.93, 0.5, 0.45)); c.fillPath()
    return rep.representation(using: .png, properties: [:])!
}
for (n, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! draw(px).write(to: out.appending(path: "icon_\(n).png"))
}
