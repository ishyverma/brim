import AppKit

/// A menu, as one picture and a light that moves over it. The words are drawn once when it opens; following the
/// pointer after that costs nothing.
final class MenuCard: BodyView {
    let level: Int
    private(set) var list: [MenuEntry] = []
    /// The line with the light on it, and the one whose own list is open.
    private(set) var on: Int?
    var opened: Int?
    /// Which of the menus along the top this is.
    var owner: CrownView.Spot?
    private(set) var isUp = false
    private var rows: [CGRect] = [], full = CGSize.zero, offset: CGFloat = 0
    private var words = CALayer()
    private let light = CALayer(), stage = CALayer(), fade = CAGradientLayer()
    /// The menus side by side, as in `Reel`: only this moves, and each picture keeps its place on it.
    private let strip = CALayer()
    private var slot: CGFloat = 0, leaving: [(picture: CALayer, x: CGFloat, width: CGFloat)] = []
    private var going: Task<Void, Never>?
    static let pad: CGFloat = 6
    private static let row: CGFloat = 26, line: CGFloat = 11, inset: CGFloat = 12

    init(level n: Int) {
        level = n
        super.init()
        clip.layer?.addSublayer(stage)
        light.cornerCurve = .continuous; light.cornerRadius = 8; light.opacity = 0
        strip.anchorPoint = .zero
        stage.addSublayer(light); stage.addSublayer(strip); strip.addSublayer(words)
        fade.startPoint = CGPoint(x: 0.5, y: 0); fade.endPoint = CGPoint(x: 0.5, y: 1)
        setAccessibilityRole(.menu)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func isAccessibilityElement() -> Bool { isUp }
    override func accessibilityChildren() -> [Any]? { [] }

    /// The words need a thicker glass than the strip.
    func paint() { stage.backgroundColor = Look.now.veil }

    /// `corner` is the top left. It unrolls from its upper edge; already up, it glides over and changes shape,
    /// and its words turn like a page: `way` is 1 when the new menu is to the right of the old one, and -1 to the left.
    func show(_ l: [MenuEntry], corner: CGPoint, in canvas: CGSize, beside: CGRect? = nil, way: CGFloat = 0, quick: Bool) {
        going?.cancel(); going = nil
        let before = words
        words = CALayer()
        list = l; on = nil; opened = nil; offset = 0; light.opacity = 0
        draw()
        let h = min(full.height, corner.y - 14)
        var x = corner.x, y = corner.y - h
        if x + full.width > canvas.width - 8 { x = beside.map { $0.minX - 7 - full.width } ?? canvas.width - 8 - full.width }
        x = max(8, x).rounded(); y = max(10, y).rounded()
        // A list near the bottom moves up rather than being cut.
        if beside != nil, full.height > h { let more = min(full.height, canvas.height - 60); y = max(10, corner.y - more); return place(CGRect(x: x, y: y, width: full.width, height: more), before, way, quick) }
        place(CGRect(x: x, y: y, width: full.width, height: h), before, way, quick)
    }
    private func place(_ f: CGRect, _ before: CALayer, _ way: CGFloat, _ quick: Bool) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer?.removeAnimation(forKey: "gone")
        if !isUp, blob.isHidden { set(CGRect(x: f.minX, y: f.minY + f.height * 0.2, width: f.width, height: f.height * 0.8), radius: 16); layer?.fade(from: 0, over: 0.09) }
        let was = stage.frame, turns = isUp && way != 0 && !Motion.reduced
        isUp = true; blob.isHidden = false; alphaValue = 1
        let glide = turns ? Glide(response: 0.3, damping: 0.96) : Glide(response: quick ? 0.24 : 0.32, damping: quick ? 0.92 : 0.84)
        move(to: f, showing: f, radius: 16, shadow: 1, centred: false, glide)
        before.position.y += was.minY - f.minY
        stage.frame = f
        if turns {
            let last = slot
            slot = way > 0 ? last + was.width : last - f.width
            for o in leaving where o.x < slot + f.width && o.x + o.width > slot { o.picture.removeFromSuperlayer() }
            leaving = leaving.filter { $0.picture.superlayer != nil } + [(before, last, was.width)]
            settle()
            strip.addSublayer(words)
            strip.position.x = -slot
            glide.add("position.x", from: was.minX - f.minX, to: stage)
            glide.add("position.x", from: slot - last, to: strip)
            before.opacity = 0; before.fade(from: 1, over: 0.2)
            words.fade(from: 0, over: 0.08)
            Task { try? await Task.sleep(for: .seconds(0.26 * Demo.slow)); before.removeFromSuperlayer() }
            CATransaction.commit()
            return setAccessibilityHidden(false)
        }
        settle()
        strip.addSublayer(words)
        before.position.x += was.minX - f.minX
        before.opacity = 0; before.fade(from: 1, over: 0.07)
        Task { try? await Task.sleep(for: .milliseconds(140)); before.removeFromSuperlayer() }
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 0; a.toValue = 1; a.duration = (quick ? 0.09 : 0.16) * Demo.slow; words.add(a, forKey: "arrive")
        if !quick { words.focus(from: 6, over: 0.24) }
        CATransaction.commit()
        setAccessibilityHidden(false)
    }
    /// The same menu, read again.
    func renew(_ l: [MenuEntry]) {
        guard isUp, l.count != list.count || zip(l, list).contains(where: { !$0.looks(like: $1) }) else { if l.count == list.count { list = l }; return }
        let same = l.count == list.count, keep = on, open = opened, top = body.maxY, was = full
        list = l
        CATransaction.begin(); CATransaction.setDisableActions(true)
        draw()
        if full != was {
            let f = CGRect(x: body.minX, y: max(10, top - full.height), width: full.width, height: min(full.height, top - 10))
            move(to: f, showing: f, radius: 16, shadow: 1, centred: false, Motion.making)
            stage.frame = f
        }
        settle()
        CATransaction.commit()
        on = nil; opened = same ? open : nil
        if same { point(keep) } else { light.opacity = 0 }
    }
    func hide() {
        guard isUp else { return }
        isUp = false; on = nil; opened = nil
        CATransaction.begin(); CATransaction.setDisableActions(true)
        // A menu that has been used is in the way: it only fades, and at once.
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1; a.toValue = 0; a.duration = 0.1 * Demo.slow; a.fillMode = .forwards; a.isRemovedOnCompletion = false
        layer?.add(a, forKey: "gone")
        CATransaction.commit()
        setAccessibilityHidden(true)
        going = Task { try? await Task.sleep(for: .seconds(0.11 * Demo.slow)); if !Task.isCancelled { blob.isHidden = true; alphaValue = 0; light.opacity = 0; layer?.removeAnimation(forKey: "gone") } }
    }

    // MARK: Drawing

    private func draw() {
        let font = NSFont.fig(13, .medium), small = NSFont.fig(12, .medium)
        func text(_ s: String, _ f: NSFont, _ a: CGFloat) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: NSColor.white.withAlphaComponent(a)]) }
        let marked = list.contains { !$0.mark.isEmpty }, start = Self.inset + (marked ? 17 : 0)
        var wide: CGFloat = 0, keys: CGFloat = 0, high = 2 * Self.pad
        var names: [NSAttributedString] = [], sizes: [CGSize] = []
        for e in list {
            var name = text(e.title, font, e.isEnabled ? 0.96 : 0.32)
            var z = name.size()
            if z.width > 380 {
                // Bookmarks and history can be endless.
                var s = e.title; while z.width > 372, s.count > 8 { s.removeLast(max(1, s.count / 12)); name = text(s.trimmingCharacters(in: .whitespaces) + "…", font, e.isEnabled ? 0.96 : 0.32); z = name.size() }
            }
            names.append(name); sizes.append(z)
            wide = max(wide, z.width); keys = max(keys, e.hasMore ? 10 : e.keys.isEmpty ? 0 : text(e.keys, small, 1).size().width)
            high += e.isLine ? Self.line : Self.row
        }
        full = CGSize(width: max(176, start + wide + (keys > 0 ? 30 + keys : 0) + Self.inset + 2 * Self.pad).rounded(.up), height: high)
        rows = []
        var y = high - Self.pad
        for e in list { let h = e.isLine ? Self.line : Self.row; y -= h; rows.append(CGRect(x: Self.pad, y: y, width: full.width - 2 * Self.pad, height: h)) }
        let list = list, rows = rows, scale = window?.backingScaleFactor ?? 2, full = full
        let i = NSImage(size: full, flipped: false) { _ in
            for (n, e) in list.enumerated() {
                let r = rows[n]
                if e.isLine { NSColor.white.withAlphaComponent(0.1).setFill(); CGRect(x: r.minX + 10, y: r.midY.rounded(.down), width: r.width - 20, height: 1).fill(); continue }
                names[n].draw(at: CGPoint(x: r.minX + start, y: r.minY + ((r.height - sizes[n].height) / 2).rounded()))
                let a = e.isEnabled ? 0.45 : 0.2
                if !e.mark.isEmpty { let m = text(e.mark == "✓" ? "✓" : e.mark, font, 0.9); m.draw(at: CGPoint(x: r.minX + 9, y: r.minY + ((r.height - m.size().height) / 2).rounded())) }
                if e.hasMore {
                    let p = NSBezierPath(); p.move(to: CGPoint(x: r.maxX - 14, y: r.midY + 3.5)); p.line(to: CGPoint(x: r.maxX - 10.5, y: r.midY)); p.line(to: CGPoint(x: r.maxX - 14, y: r.midY - 3.5))
                    p.lineWidth = 1.5; p.lineCapStyle = .round; p.lineJoinStyle = .round; NSColor.white.withAlphaComponent(a).setStroke(); p.stroke()
                } else if !e.keys.isEmpty { let k = text(e.keys, small, a), z = k.size(); k.draw(at: CGPoint(x: r.maxX - Self.inset - z.width, y: r.minY + ((r.height - z.height) / 2).rounded())) }
            }
            return true
        }
        words.contentsScale = scale
        words.contents = i.layerContents(forContentsScale: scale)
        words.bounds.size = full
    }
    /// Puts the picture where the scrolling has it, and lets the ends fade where there is more.
    private func settle() {
        let h = body.height
        offset = min(max(0, full.height - h), max(0, offset))
        words.anchorPoint = .zero; words.position = CGPoint(x: slot, y: h - full.height + offset)
        guard full.height > h + 1 else { stage.mask = nil; return }
        let on = CGColor(gray: 0, alpha: 1), off = CGColor(gray: 0, alpha: 0)
        fade.frame = stage.bounds
        fade.colors = [offset < full.height - h - 1 ? off : on, on, on, offset > 1 ? off : on]
        fade.locations = [0, NSNumber(value: 26 / h), NSNumber(value: 1 - 26 / h), 1]
        stage.mask = fade
    }
    func scroll(by d: CGFloat) {
        guard isUp, full.height > body.height + 1 else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        offset -= d; settle()
        CATransaction.commit()
    }

    // MARK: Lines

    /// Where a line is on the canvas.
    func frame(of n: Int) -> CGRect { rows[n].offsetBy(dx: body.minX, dy: body.minY + body.height - full.height + offset) }
    func row(at p: CGPoint) -> Int? { let y = p.y - body.minY - (body.height - full.height + offset); return rows.firstIndex { y >= $0.minY && y < $0.maxY }.flatMap { list[$0].isLine ? nil : $0 } }

    func point(_ n: Int?) {
        // The line whose list is open keeps the light while the pointer is over there.
        let n = n ?? opened
        guard n != on else { return }
        on = n
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if let n, !list[n].isLine {
            light.frame = rows[n].offsetBy(dx: 0, dy: body.height - full.height + offset)
            light.backgroundColor = CGColor(gray: 1, alpha: list[n].isEnabled ? 0.14 : 0.05); light.opacity = 1
        } else { light.opacity = 0 }
        CATransaction.commit()
    }
    func step(_ by: Int) {
        guard list.contains(where: { !$0.isLine && $0.isEnabled }) else { return }
        var n = on ?? (by > 0 ? -1 : list.count)
        repeat { n = (n + by + list.count) % list.count } while list[n].isLine || !list[n].isEnabled
        let r = rows[n], low = body.height - full.height + offset
        if r.minY + low < Self.pad { offset += Self.pad - r.minY - low } else if r.maxY + low > body.height - Self.pad { offset -= r.maxY + low - body.height + Self.pad }
        CATransaction.begin(); CATransaction.setDisableActions(true); settle(); CATransaction.commit()
        point(n)
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: list[n].title, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    var mistake: String? {
        guard isUp else { return blob.isHidden ? nil : "menu \(level) should have gone" }
        return drift(from: body, showing: body.origin).map { "menu \(level) \($0)" }
    }
}
