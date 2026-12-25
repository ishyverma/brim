import AppKit
import SwiftUI

/// Filters the window server applies by itself. They are private, looked up by name: where one is missing the
/// islands are simply plain shapes.
enum Filter {
    private static func make(_ type: String, _ name: String, _ values: [String: Any]) -> NSObject? {
        guard let c = NSClassFromString("CAFilter") as? NSObject.Type, c.responds(to: NSSelectorFromString("filterWithType:")),
              let types = c.perform(NSSelectorFromString("filterTypes"))?.takeUnretainedValue() as? [String], types.contains(type),
              let f = c.perform(NSSelectorFromString("filterWithType:"), with: type)?.takeUnretainedValue() as? NSObject else { return nil }
        f.setValue(name, forKey: "name")
        for (k, v) in values { f.setValue(v, forKey: k) }
        return f
    }
    static func blur(_ radius: CGFloat) -> NSObject? { make("gaussianBlur", "blur", ["inputRadius": radius]) }
    static func saturate(_ amount: CGFloat) -> NSObject? { make("colorSaturate", "saturate", ["inputAmount": amount]) }
    /// Every colour times `gain`, plus `lift`: white comes down to where white words can be read on it, and black comes up a little.
    static func level(gain: CGFloat, lift: CGFloat) -> NSObject? {
        var m = [Float](repeating: 0, count: 20)
        for i in 0..<3 { m[i * 6] = Float(gain); m[i * 5 + 4] = Float(lift) }
        m[18] = 1
        return make("colorMatrix", "level", ["inputColorMatrix": NSValue(bytes: &m, objCType: "{CAColorMatrix=ffffffffffffffffffff}")])
    }
}

/// What the islands are made of.
enum Look: String, CaseIterable, Identifiable {
    /// A warm brown, the wallpaper's own colour, glass, or nearly black.
    case brown, wallpaper, clear, dark
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var isGlass: Bool { self == .clear }
    /// Glass: how much of what is behind shows, and how far black is lifted.
    var gain: CGFloat { 0.6 }
    var lift: CGFloat { 0.08 }
    /// Glass cards carry many small words and lie over windows, so they are thicker than the islands.
    var veil: CGColor { CGColor(gray: isGlass ? 0.17 : 0, alpha: isGlass ? 0.32 : 0) }
    /// An open panel goes from the island's colour, by the bar, to a deeper one.
    var depths: [CGColor] {
        switch self {
        case .brown, .wallpaper: [0, 0.08, 0.17, 0.24].map { CGColor(gray: 0, alpha: $0) }
        case .clear: [veil, veil, veil, veil]
        case .dark: [0, 0.55, 0.9, 1].map { CGColor(gray: 0, alpha: $0) }
        }
    }
    /// How much of the wallpaper's light is in it, and how bright its edge is.
    var glow: Float { self == .dark ? 0.55 : self == .clear ? 0.3 : 0.38 }
    var rim: CGFloat { switch self { case .brown, .wallpaper: 0.13; case .clear: 0.2; case .dark: 0 } }

    static var now: Look { let l = Prefs.shared.look; return l.isGlass && (NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency || !Glass.isThere) ? .dark : l }
}

/// A piece of glass: what is behind the window, blurred, a little richer in colour, and evened out so that white words
/// can be read on all of it. The window server keeps it up to date; Brim draws nothing.
final class Glass {
    private static let kind = NSClassFromString("CABackdropLayer") as? CALayer.Type
    static let isThere = kind != nil && Filter.level(gain: 1, lift: 0) != nil && Filter.blur(1) != nil
    let layer = CALayer()
    private let behind: CALayer?, tint = CALayer()

    init(_ name: String) {
        behind = Self.kind?.init()
        behind?.setValue(true, forKey: "windowServerAware"); behind?.setValue("brim." + name, forKey: "groupName")
        // A quarter of the pixels is plenty for something this blurred.
        behind?.setValue(0.25, forKey: "scale")
        if let behind { layer.addSublayer(behind) }
        layer.addSublayer(tint)
    }
    var frame: CGRect { get { tint.frame } set { behind?.frame = newValue; tint.frame = newValue } }
    func paint(extra: CGFloat = 0) {
        let look = Look.now, body = NSColor(Theme.shared.body)
        guard look.isGlass, let behind else { behind?.isHidden = true; tint.backgroundColor = body.cgColor; return }
        behind.isHidden = false
        behind.filters = [Filter.blur(30), Filter.saturate(1.7), Filter.level(gain: look.gain, lift: look.lift)].compactMap { $0 }
        let v = min(0.8, Theme.shared.shade(for: look) + extra)
        tint.backgroundColor = (body.usingColorSpace(.sRGB)?.blended(withFraction: 0.5, of: .black) ?? .black).withAlphaComponent(v).cgColor
    }
}

// MARK: Type

/// Figtree: plain, round and even, and its capitals sit in the exact middle of the line, which is what makes a small
/// pill look centred.
extension Font {
    static func fig(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .custom("Figtree", fixedSize: size).weight(weight) }
}
extension NSFont {
    static func fig(_ size: CGFloat, _ weight: NSFont.Weight = .semibold) -> NSFont {
        let d = NSFontDescriptor(fontAttributes: [.family: "Figtree", .traits: [NSFontDescriptor.TraitKey.weight: weight.rawValue]])
        guard let f = NSFont(descriptor: d, size: size), f.familyName == "Figtree" else { return .systemFont(ofSize: size, weight: weight) }
        return f
    }
    /// Every digit as wide as the next, so that nothing beside a clock moves when the minute does.
    var evenDigits: NSFont {
        NSFont(descriptor: fontDescriptor.addingAttributes([.featureSettings: [[NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]]]), size: pointSize) ?? self
    }
}

/// One line of text that never ends in dots. If it is too long its end fades away, and it glides along to show the
/// rest. The window server moves it.
struct Glide1: NSViewRepresentable {
    var strong: String, soft = ""
    var size: CGFloat = 13
    var limit: CGFloat = .infinity
    var moves = true
    func makeNSView(context: Context) -> Line { Line() }
    func updateNSView(_ v: Line, context: Context) { v.set(strong, soft, size, moves: moves && !Motion.reduced) }
    func sizeThatFits(_ p: ProposedViewSize, nsView: Line, context: Context) -> CGSize? {
        let natural = nsView.natural
        return CGSize(width: min(natural.width, limit, p.width ?? .infinity), height: natural.height)
    }

    final class Line: NSView {
        private let text = CALayer(), fade = CAGradientLayer()
        private(set) var natural = CGSize.zero
        private var shown = "", moves = true, laid = CGFloat(-1)
        private static let edge: CGFloat = 22
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = true
            layer?.addSublayer(text)
            setAccessibilityElement(true); setAccessibilityRole(.staticText)
            fade.startPoint = CGPoint(x: 0, y: 0.5); fade.endPoint = CGPoint(x: 1, y: 0.5)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_: NSPoint) -> NSView? { nil }

        func set(_ a: String, _ b: String, _ size: CGFloat, moves m: Bool) {
            let key = "\(a)|\(b)|\(size)"
            guard key != shown || m != moves else { return }
            shown = key; moves = m
            let s = NSMutableAttributedString(string: a, attributes: [.font: NSFont.fig(size), .foregroundColor: NSColor.white.withAlphaComponent(0.96)])
            if !b.isEmpty { s.append(NSAttributedString(string: (a.isEmpty ? "" : "  ") + b, attributes: [.font: NSFont.fig(size, .medium), .foregroundColor: NSColor.white.withAlphaComponent(0.55)])) }
            // Drawn whole, once, as a picture. A label draws only what shows of it, and the rest would glide in empty.
            let size = s.size(), scale = window?.backingScaleFactor ?? 2
            natural = CGSize(width: size.width.rounded(.up) + 1, height: size.height.rounded(.up))
            text.contentsScale = scale
            text.contents = NSImage(size: natural, flipped: false) { s.draw(at: CGPoint(x: 0, y: $0.minY)); return true }.layerContents(forContentsScale: scale)
            setAccessibilityValue(a + (b.isEmpty ? "" : ", " + b))
            laid = -1
            invalidateIntrinsicContentSize(); needsLayout = true
        }
        override var intrinsicContentSize: NSSize { natural }
        override func layout() {
            super.layout()
            guard bounds.width != laid else { return }
            laid = bounds.width
            CATransaction.begin(); CATransaction.setDisableActions(true)
            text.frame = CGRect(x: 0, y: ((bounds.height - natural.height) / 2).rounded(), width: natural.width, height: natural.height)
            text.removeAnimation(forKey: "along"); fade.removeAnimation(forKey: "along")
            let over = natural.width - bounds.width
            if over > 1, bounds.width > 0 {
                let e = min(0.4, Self.edge / bounds.width), clear = CGColor(gray: 0, alpha: 0), full = CGColor(gray: 0, alpha: 1)
                fade.frame = bounds
                fade.colors = [full, full, full, clear]
                fade.locations = [0, NSNumber(value: Double(e) * 0.6), NSNumber(value: 1 - Double(e)), 1]
                layer?.mask = fade
                if moves {
                    // Waits, reads along, waits, and comes back.
                    let far = -(over + Self.edge * 0.7), go = max(1.2, Double(over) / 32), total = 2.2 + go + 2 + 0.9
                    let times = [0, 2.2, 2.2 + go, 4.2 + go, total].map { NSNumber(value: $0 / total) }
                    let ease = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.25, 1)
                    let a = CAKeyframeAnimation(keyPath: "transform.translation.x")
                    a.values = [0, 0, far, far, 0]; a.keyTimes = times; a.duration = total; a.repeatCount = .infinity; a.timingFunctions = [ease, ease, ease, ease]
                    text.add(a, forKey: "along")
                    let c = CAKeyframeAnimation(keyPath: "colors"), still = [full, full, full, clear], along = [clear, full, full, clear]
                    c.values = [still, still, along, along, still]
                    c.keyTimes = [0, 2.2 / total, 2.5 / total, (4.2 + go) / total, 1].map { NSNumber(value: $0) }; c.duration = total; c.repeatCount = .infinity
                    fade.add(c, forKey: "along")
                }
            } else { layer?.mask = nil }
            CATransaction.commit()
        }
    }
}
