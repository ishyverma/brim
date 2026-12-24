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
    static func threshold(_ color: CGColor) -> NSObject? { make("alphaThreshold", "threshold", ["inputColor": color]) }
}

/// The islands' bodies, as one liquid. They are blurred together and cut off sharp again, so two that come close
/// reach for each other, and one that leaves another stretches a neck and snaps free. All of it is drawn by the
/// window server; Brim only says where the bodies go.
final class Goo {
    let layer = CALayer()
    private var bodies: [String: CALayer] = [:]
    /// How far apart bodies must be to let go of each other: a little less than the bar's gap.
    private static let reach: CGFloat = 6
    private(set) var isLiquid = false

    init() { layer.name = "goo" }

    func body(_ key: String) -> CALayer {
        if let b = bodies[key] { return b }
        let b = CALayer()
        b.anchorPoint = .zero; b.cornerCurve = .continuous; b.isHidden = true
        bodies[key] = b
        layer.addSublayer(b)
        return b
    }
    func paint(_ color: CGColor) {
        for b in bodies.values { b.backgroundColor = color }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency, let blur = Filter.blur(Self.reach), let cut = Filter.threshold(color) else { layer.filters = nil; isLiquid = false; return }
        layer.filters = [blur, cut]
        isLiquid = true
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
