import AppKit
import SwiftUI

/// Every movement in Brim comes from here.
///
/// Islands move by Core Animation springs: Brim says once where something is going and the window server draws
/// every frame of the way, so a busy Mac, or a busy Brim, cannot make them stutter.
struct Glide {
    var response: Double, damping: Double
    var swiftUI: Animation { Motion.reduced ? .easeOut(duration: 0.12) : .spring(response: response * Demo.slow, dampingFraction: damping) }

    /// Each spring carries the distance still to go down to nothing, on top of whatever is already moving. That is
    /// what lets a movement turn round halfway without a jump or a stop.
    func add(_ path: String, from delta: CGFloat, to layer: CALayer?) {
        guard abs(delta) > 0.01, let layer, !Motion.reduced else { return }
        let a = CASpringAnimation(perceptualDuration: response * Demo.slow, bounce: 1 - damping)
        a.keyPath = path
        a.fromValue = delta; a.toValue = 0; a.isAdditive = true
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        layer.add(a, forKey: nil)
    }
}

enum Motion {
    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Opening under the pointer: a touch of life.
    static let opening = Glide(response: 0.42, damping: 0.78)
    /// Folding away: quicker, and no overshoot.
    static let closing = Glide(response: 0.32, damping: 1)
    /// Search and the switcher come from the keyboard, many times a day. They get out of the way.
    static let summoning = Glide(response: 0.2, damping: 1)
    /// From one open card to the next. Two pages side by side must not overshoot, or a gap would show between them.
    static let turning = Glide(response: 0.3, damping: 0.97)
    /// Neighbours making room, and changes of size.
    static let making = Glide(response: 0.36, damping: 0.86)
    /// Let go of in the air.
    static let landing = Glide(response: 0.4, damping: 0.7)

    // The same feel for what moves inside a panel.
    static var summon: Animation { summoning.swiftUI }
    static var select: Animation { Glide(response: 0.16, damping: 0.95).swiftUI }
    static var settle: Animation { Glide(response: 0.32, damping: 1).swiftUI }
    static var bounce: Animation { Glide(response: 0.36, damping: 0.72).swiftUI }
}

extension CALayer {
    /// A plain fade, for things that only appear or leave.
    func fade(from old: Float, over seconds: Double) {
        guard abs(old - opacity) > 0.001 else { return }
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = old - opacity; a.toValue = 0; a.isAdditive = true
        a.duration = seconds * Demo.slow; a.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1)
        add(a, forKey: nil)
    }
}

extension CALayer {
    /// Comes into focus, or goes out of it, while it fades. The window server does the blurring.
    func focus(from radius: CGFloat, over seconds: Double) {
        guard !Motion.reduced, let f = Filter.blur(0) else { return }
        filters = [f]
        let a = CABasicAnimation(keyPath: "filters.blur.inputRadius")
        a.fromValue = radius; a.toValue = 0; a.duration = seconds * Demo.slow
        a.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
        CATransaction.begin()
        // A filter that does nothing still costs a pass, so it goes when it is done.
        CATransaction.setCompletionBlock { [weak self] in MainActor.assumeIsolated { if self?.animation(forKey: "focus") == nil { self?.filters = nil } } }
        add(a, forKey: "focus")
        CATransaction.commit()
    }
}

/// Content comes into focus as it arrives.
struct Materialise: ViewModifier {
    let hidden: Bool
    var offset: CGSize = .zero
    func body(content: Content) -> some View {
        content
            .scaleEffect(hidden && !Motion.reduced ? 0.96 : 1)
            .offset(hidden && !Motion.reduced ? offset : .zero)
            .opacity(hidden ? 0 : 1)
    }
}

extension AnyTransition {
    static var materialise: AnyTransition {
        .asymmetric(insertion: .modifier(active: Materialise(hidden: true, offset: CGSize(width: 0, height: 6)), identity: Materialise(hidden: false)),
                    removal: .opacity.animation(.easeOut(duration: 0.1 * Demo.slow)))
    }
}

extension CGFloat {
    /// -1, 0 or 1; anything within `slack` of nothing is nothing.
    func sign(of slack: CGFloat) -> CGFloat { self > slack ? 1 : self < -slack ? -1 : 0 }
}
