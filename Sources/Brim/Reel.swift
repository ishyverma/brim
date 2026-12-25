import AppKit

/// Pages side by side on one strip of film, behind a window that shows one of them.
///
/// Only the strip moves. A page keeps its place on it, so however fast one follows another they stay edge to edge, and
/// going back halfway finds the last one where it was left.
final class Reel: NSView {
    private struct Slot { let page: NSView; var x: CGFloat, width: CGFloat }
    private var slots: [Slot] = []
    private weak var now: NSView?
    /// What of the strip is behind the window's left edge, and where on the canvas that edge is.
    private var offset: CGFloat = 0, left: CGFloat = 0

    init() { super.init(frame: CGRect(x: 0, y: 0, width: 1, height: 2000)); wantsLayer = true }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    /// Pages lie all along the strip, and it has no size of its own to speak of.
    override func hitTest(_ p: NSPoint) -> NSView? { let q = superview.map { convert(p, from: $0) } ?? p; return now?.hitTest(q) }

    /// Brings `next` into the window, whose left edge goes to `edge`. `way` is the side it belongs to: 1 for the right, -1 for
    /// the left, 0 for the same place. Answers with where on the strip it is to be.
    func turn(to next: NSView, width: CGFloat, way: CGFloat, edge: CGFloat, _ glide: Glide?) -> CGFloat {
        if next.superview !== self { addSubview(next) }
        let was = left - offset
        slots.removeAll { $0.page !== now && $0.page !== next && !Self.isSeen($0.page) }
        var x = offset
        if let last = slots.first(where: { $0.page === now }), last.page !== next, way != 0 {
            let there = slots.first { $0.page === next && ($0.x - last.x) * way > 0 && Self.isSeen(next) }
            x = there?.x ?? (way > 0 ? last.x + last.width : last.x - width)
            // Whatever is still on its way out of that very place has to be gone.
            for s in slots where s.page !== next && s.page !== now && s.x < x + width && s.x + s.width > x { s.page.layer?.removeAllAnimations(); s.page.alphaValue = 0 }
        }
        slots.removeAll { $0.page === next }
        slots.append(Slot(page: next, x: x, width: width))
        now = next; offset = x; left = edge
        setFrameOrigin(CGPoint(x: left - offset, y: 0))
        glide?.add("position.x", from: was - (left - offset), to: layer)
        return x
    }
    /// The window is somewhere else, with nothing on show that could be seen to jump.
    func stand(at edge: CGFloat) { left = edge; setFrameOrigin(CGPoint(x: left - offset, y: 0)); layer?.removeAllAnimations() }

    static func isSeen(_ v: NSView) -> Bool { v.alphaValue > 0 || (v.layer?.presentation()?.opacity ?? 0) > 0.02 }
    /// Where the page on show is drawn, for the check.
    var drawn: CGFloat? { guard let p = layer?.presentation(), let q = now?.layer?.presentation() else { return nil }; return p.position.x + q.position.x }
}
