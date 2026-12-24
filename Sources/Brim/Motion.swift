import AppKit
import SwiftUI

/// Every movement in Brim comes from here.
///
/// Things you reach for with the pointer get a little life. Things you summon from the keyboard,
/// many times a day, get out of the way: quick, and with no bounce.
enum Motion {
    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private static func spring(_ response: Double, _ damping: Double) -> Animation {
        reduced ? .easeOut(duration: 0.15) : .spring(response: response * Demo.slow, dampingFraction: damping)
    }
    /// The island opening under the pointer.
    static var open: Animation { spring(0.42, 0.78) }
    /// And folding away: no overshoot, or it would dip below its neighbours.
    static var close: Animation { spring(0.34, 1) }
    /// Search and the switcher.
    static var summon: Animation { spring(0.22, 0.92) }
    /// Moving between tabs, and content changing size.
    static var move: Animation { spring(0.34, 0.88) }
    static var select: Animation { spring(0.16, 0.95) }
    static var settle: Animation { spring(0.35, 1) }
    static var magnify: Animation { spring(0.2, 0.85) }
    static var bounce: Animation { spring(0.4, 0.68) }
}

/// Content comes into focus as the shape makes room for it.
struct Materialise: ViewModifier {
    let hidden: Bool
    var offset: CGSize = .zero
    func body(content: Content) -> some View {
        content
            .scaleEffect(hidden && !Motion.reduced ? 0.95 : 1, anchor: .top)
            .offset(hidden && !Motion.reduced ? offset : .zero)
            .blur(radius: hidden && !Motion.reduced ? 10 : 0)
            .opacity(hidden ? 0 : 1)
    }
}

extension AnyTransition {
    static var materialise: AnyTransition {
        .asymmetric(insertion: .modifier(active: Materialise(hidden: true, offset: CGSize(width: 0, height: -10)), identity: Materialise(hidden: false)),
                    removal: .modifier(active: Materialise(hidden: true), identity: Materialise(hidden: false)).animation(.easeOut(duration: 0.12 * Demo.slow)))
    }
}
