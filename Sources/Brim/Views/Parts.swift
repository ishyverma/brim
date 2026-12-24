import SwiftUI

private struct LiveKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    /// False inside a surface that is built but not showing. Clocks and rain wait for it.
    var live: Bool { get { self[LiveKey.self] } set { self[LiveKey.self] = newValue } }
}

/// Watches the Mac's vitals for as long as it is really on screen.
private struct Watching: ViewModifier {
    let close: Bool
    @Environment(\.live) private var live
    @Local private var watching = false
    func body(content: Content) -> some View {
        content.onAppear { set(live) }.onChange(of: live) { set(live) }.onDisappear { set(false) }
    }
    private func set(_ on: Bool) {
        guard on != watching else { return }
        watching = on
        if on { Vitals.shared.watch(close: close) } else { Vitals.shared.unwatch(close: close) }
    }
}

/// An icon that never holds up a frame: if it is not in memory it arrives a moment later.
struct FileIcon: View {
    let path: String
    @Local private var loaded: (path: String, image: NSImage)?
    var body: some View {
        if let i = Icons.cached(path) ?? (loaded?.path == path ? loaded?.image : nil) { Image(nsImage: i).resizable() } else {
            Image(systemName: "doc.fill").resizable().aspectRatio(contentMode: .fit).padding(6).foregroundStyle(.white.opacity(0.25))
                .task(id: path) { loaded = (path, await Icons.load(path)) }
        }
    }
}

/// Click for the next choice.
struct Cycle<T: Hashable & Identifiable>: View {
    @Binding var value: T
    let all: [T]
    let name: (T) -> String
    var body: some View {
        Button { withAnimation(Motion.select) { value = all[((all.firstIndex(of: value) ?? 0) + 1) % all.count] } } label: {
            HStack(spacing: 5) {
                Text(name(value)).id(value).transition(.asymmetric(insertion: .offset(y: 9).combined(with: .opacity), removal: .offset(y: -9).combined(with: .opacity)))
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .bold)).opacity(0.5)
            }
            .font(.system(size: 12, weight: .semibold)).padding(.horizontal, 10).frame(height: 25).background(.white.opacity(0.1), in: .capsule).clipShape(.capsule)
        }
        .buttonStyle(Press()).accessibilityValue(name(value))
    }
}

extension View {
    func card(_ radius: CGFloat = 18, fill: Double = 0.07) -> some View {
        background(.white.opacity(fill), in: .rect(cornerRadius: radius, style: .continuous))
    }
    func watchingVitals(close: Bool) -> some View { modifier(Watching(close: close)) }
}

/// The small line at the top of a card: what it is, and how much of it there is.
struct Label2: View {
    let symbol: String, name: String
    var detail = ""
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).frame(width: 15)
            Text(name)
            Spacer(minLength: 4)
            Text(detail).monospacedDigit().foregroundStyle(.white.opacity(0.45))
        }
        .font(.fig(12.5, .medium)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
    }
}

/// A page behind the first one, and the way back.
struct PageHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 8) {
            Button { Island.shared.open(.today, pin: true) } label: { Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).frame(width: 30, height: 30).background(.white.opacity(0.08), in: .circle) }
                .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Back to today")
            Text(title).font(.fig(18, .semibold))
            Spacer()
            trailing()
        }
        .frame(height: 32)
    }
}

/// A row or tile that lights up under the pointer.
struct Lit: ButtonStyle {
    var radius: CGFloat = 12, base = 0.0
    func makeBody(configuration: Configuration) -> some View { Look(c: configuration, radius: radius, base: base) }
    private struct Look: View {
        let c: Configuration, radius: CGFloat, base: Double
        @Local private var over = false
        var body: some View {
            c.label.contentShape(.rect)
                .background(.white.opacity(base + (c.isPressed ? 0.12 : over ? 0.06 : 0)), in: .rect(cornerRadius: radius, style: .continuous))
                .scaleEffect(c.isPressed && !Motion.reduced ? 0.98 : 1)
                .animation(.easeOut(duration: c.isPressed ? 0.05 : 0.14), value: c.isPressed).animation(.easeOut(duration: 0.12), value: over)
                .onHover { over = $0 }
        }
    }
}

/// Gives under the pointer on the way down, not after the click.
struct Press: ButtonStyle {
    var scale = 0.95
    func makeBody(configuration: Configuration) -> some View { Look(configuration: configuration, scale: scale) }
    private struct Look: View {
        let configuration: Configuration, scale: Double
        @Local private var over = false
        var body: some View {
            configuration.label
                .contentShape(.rect)
                .brightness(over ? 0.08 : 0)
                .scaleEffect(configuration.isPressed && !Motion.reduced ? scale : 1)
                .animation(configuration.isPressed ? .easeOut(duration: 0.06) : Motion.bounce, value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: over)
                .onHover { over = $0 }
        }
    }
}

/// The system switch turns grey in a window without the keyboard, which is most of the time here.
struct Switch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button { withAnimation(Motion.bounce) { c.isOn.toggle() } } label: {
            Capsule().fill(c.isOn ? AnyShapeStyle(Theme.shared.accent) : AnyShapeStyle(.white.opacity(0.16))).frame(width: 36, height: 21)
                .overlay(alignment: c.isOn ? .trailing : .leading) { Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 1.5, y: 1).padding(2.5) }
        }
        .buttonStyle(Press()).accessibilityAddTraits(.isToggle).accessibilityValue(c.isOn ? "On" : "Off")
    }
}

struct Ring: View {
    let value: Double
    var color: Color
    var line: CGFloat = 2.5
    var animated = true
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.16), lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, min(1, value))).stroke(color, style: .init(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .padding(line / 2)
        .animation(animated ? Motion.settle : nil, value: value)
    }
}

struct Artwork: View {
    let size: CGFloat, radius: CGFloat
    let media = Media.shared
    var body: some View {
        ZStack {
            if let a = media.artwork {
                Image(nsImage: a).resizable().interpolation(.high).aspectRatio(contentMode: .fill).frame(width: size, height: size).id(ObjectIdentifier(a)).transition(.opacity)
            } else {
                LinearGradient(colors: [Theme.shared.palette.colors[2], Theme.shared.palette.colors[1]], startPoint: .top, endPoint: .bottom)
                Image(systemName: "music.note").font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
    }
}

/// Bars that dance while music plays. The window server runs the loop, so it costs Brim nothing.
struct Spectrum: NSViewRepresentable {
    var color: Color
    var playing: Bool
    func makeNSView(context: Context) -> Bars { Bars() }
    func updateNSView(_ v: Bars, context: Context) { v.set(NSColor(color).cgColor, playing: playing && !Motion.reduced) }

    final class Bars: NSView {
        private let bars = (0..<5).map { _ in CALayer() }
        private var playing: Bool?
        private var laidOut = CGSize.zero
        override init(frame: CGRect) {
            super.init(frame: frame)
            wantsLayer = true
            bars.forEach { layer?.addSublayer($0) }
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        func set(_ color: CGColor, playing p: Bool) {
            bars.forEach { $0.backgroundColor = color }
            if p != playing { playing = p; animate() }
        }
        override func layout() {
            super.layout()
            guard bounds.size != laidOut else { return }
            laidOut = bounds.size
            CATransaction.begin(); CATransaction.setDisableActions(true)
            let w = bounds.width / 9 * 1.15, step = (bounds.width - w) / 4
            for (i, b) in bars.enumerated() {
                b.bounds = CGRect(x: 0, y: 0, width: w, height: w)
                b.cornerRadius = w / 2
                b.position = CGPoint(x: w / 2 + CGFloat(i) * step, y: bounds.midY)
            }
            CATransaction.commit()
            animate()
        }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window != nil { animate() } }
        private func animate() {
            let peaks: [[CGFloat]] = [[0.3, 0.75, 0.4, 0.9, 0.3], [0.6, 0.35, 1, 0.5, 0.6], [0.9, 0.5, 0.7, 0.3, 0.9], [0.4, 0.95, 0.5, 0.8, 0.4], [0.25, 0.5, 0.8, 0.35, 0.25]]
            for (i, b) in bars.enumerated() {
                b.removeAnimation(forKey: "dance")
                guard playing == true, bounds.height > 0 else { continue }
                let a = CAKeyframeAnimation(keyPath: "bounds.size.height")
                a.values = peaks[i].map { $0 * bounds.height }
                a.duration = [1.1, 0.9, 1.25, 1, 1.15][i]
                a.calculationMode = .cubic
                a.repeatCount = .infinity
                b.add(a, forKey: "dance")
            }
        }
    }
}

struct CountdownText: View {
    var size: CGFloat
    /// Rolling digits are for looking at. At rest they would keep the whole island drawing all day.
    var rolls = true
    let countdown = Countdown.shared
    @Environment(\.live) private var live
    var body: some View {
        // Paused or out of sight, there is nothing to redraw.
        if countdown.run?.pausedWith != nil || !live { label(.now).opacity(0.5) } else {
            TimelineView(.periodic(from: countdown.run?.ends ?? .now, by: 1)) { label($0.date) }
        }
    }
    private func label(_ d: Date) -> some View {
        let left = countdown.left(at: d)
        return Text(Countdown.clock(left)).font(.fig(size, .semibold)).monospacedDigit()
            .contentTransition(rolls ? .numericText(countsDown: true) : .identity).animation(rolls ? Motion.settle : nil, value: Int(left.rounded(.up)))
    }
}

/// Two rings, one in the other: the week outside, the hours inside.
struct Rings: View {
    var outer: Double?, inner: Double?
    var line: CGFloat = 7
    var body: some View {
        let a = Theme.shared.accent
        ZStack {
            if let outer { ring(outer, a.opacity(0.75), 0) }
            ring(inner ?? 0, (inner ?? 0) >= 0.9 ? .orange : outer == nil ? a : .white.opacity(0.88), outer == nil ? 0 : line * 1.45)
        }
        .animation(Motion.settle, value: inner).animation(Motion.settle, value: outer)
    }
    private func ring(_ v: Double, _ c: Color, _ inset: CGFloat) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.13), lineWidth: line)
            Circle().trim(from: 0, to: max(0.004, min(1, v))).stroke(c, style: .init(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .padding(line / 2 + inset)
    }
}

/// Seven days, today last.
struct WeekBars: View {
    let days: [Double]
    var text: ((Double) -> String)?
    var body: some View {
        let top = max(days.max() ?? 0, 0.0001), accent = Theme.shared.accent
        HStack(spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, v in
                let day = Calendar.current.date(byAdding: .day, value: i - 6, to: .now) ?? .now
                VStack(spacing: 6) {
                    GeometryReader { g in
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(0.06))
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(accent.opacity(i == 6 ? 1 : 0.55)).frame(height: v <= 0 ? 0 : max(5, g.size.height * v / top))
                        }
                    }
                    Text(day, format: .dateTime.weekday(.narrow)).font(.fig(11.5)).foregroundStyle(.white.opacity(i == 6 ? 0.95 : 0.45))
                }
                .help(text?(v) ?? "")
                .accessibilityElement().accessibilityLabel(day.formatted(.dateTime.weekday(.wide))).accessibilityValue(text?(v) ?? "")
            }
        }
        .animation(Motion.settle, value: days)
    }
}

/// The quiet name at the top of a card.
struct CardTitle<Trailing: View>: View {
    let name: String
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 8) { Text(name).font(.fig(13.5, .medium)).foregroundStyle(.white.opacity(0.5)); Spacer(); trailing() }.frame(height: 26)
    }
}

struct Chip: View {
    let text: String
    var symbol: String?
    var bright = false
    var body: some View {
        HStack(spacing: 5) { if let symbol { Image(systemName: symbol).font(.system(size: 10.5, weight: .bold)) }; Text(text) }
            .font(.fig(12)).foregroundStyle(bright ? .black.opacity(0.85) : .white.opacity(0.85)).padding(.horizontal, 11).frame(height: 26)
            .background(bright ? AnyShapeStyle(Theme.shared.accent) : AnyShapeStyle(.white.opacity(0.1)), in: .capsule)
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color
    /// The top of the scale; nil fits the tallest value.
    var top: Double?
    var body: some View {
        Canvas { c, s in
            let peak = max(top ?? (values.max() ?? 1) * 1.15, 0.0001), step = s.width / CGFloat(max(1, values.count - 1))
            var line = Path()
            for (i, v) in values.enumerated() {
                let p = CGPoint(x: CGFloat(i) * step, y: s.height - 1.5 - (s.height - 3) * min(1, max(0, v / peak)))
                if i == 0 { line.move(to: p) } else { line.addLine(to: p) }
            }
            var area = line
            area.addLine(to: CGPoint(x: s.width, y: s.height)); area.addLine(to: CGPoint(x: 0, y: s.height)); area.closeSubpath()
            c.fill(area, with: .linearGradient(Gradient(colors: [color.opacity(0.32), color.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))
            c.stroke(line, with: .color(color), style: .init(lineWidth: 1.5, lineJoin: .round))
        }
    }
}

/// A slider you can grab anywhere, that thickens in the hand and gives a little past its ends.
struct FatSlider: View {
    let symbol: String, label: String
    let value: Double
    var color: Color
    let change: (Double) -> Void
    var tapIcon: (() -> Void)?
    var showsValue = true
    @Local private var start: Double?
    @Local private var pull: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Rectangle().fill(.white.opacity(0.08))
                Rectangle().fill(color).frame(width: max(0, g.size.width * value))
                    .animation(start == nil ? Motion.settle : nil, value: value)
                HStack {
                    Button { tapIcon?() } label: { Image(systemName: symbol).contentTransition(.symbolEffect(.replace)).font(.system(size: 15, weight: .semibold)).frame(width: 44, height: g.size.height) }
                        .buttonStyle(Press()).allowsHitTesting(tapIcon != nil)
                        .foregroundStyle(value > 0.1 ? .black.opacity(0.75) : .white.opacity(0.8))
                    Spacer()
                    Text(showsValue ? "\(Int((value * 100).rounded()))" : "").font(.fig(13, .semibold)).monospacedDigit().padding(.trailing, 14)
                        .foregroundStyle(value > 0.94 ? .black.opacity(0.7) : .white.opacity(0.6))
                }
            }
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .scaleEffect(x: 1 + abs(pull) / 900, y: start == nil ? 1 : 1.05 - abs(pull) / 500, anchor: pull < 0 ? .trailing : .leading)
            .animation(Motion.bounce, value: start == nil)
            .gesture(DragGesture(minimumDistance: 3).onChanged { d in
                let from = start ?? value
                if start == nil { start = from }
                let raw = from + d.translation.width / g.size.width, kept = min(1, max(0, raw))
                let past = (raw - kept) * g.size.width
                pull = past * 0.55 * 60 / (60 + 0.55 * abs(past))
                change(kept)
            }.onEnded { _ in withAnimation(Motion.bounce) { start = nil; pull = 0 } })
        }
        .accessibilityElement().accessibilityLabel(label).accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { change(min(1, max(0, value + ($0 == .increment ? 0.1 : -0.1)))) }
    }
}

/// A plain text field without the system's chrome.
struct Field: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var size: CGFloat = 13
    var weight: NSFont.Weight = .medium
    /// The search field, which the panel hands the keyboard to itself. Doing that from inside a SwiftUI update can make other views miss theirs.
    var isSearch = false
    var editing: ((Bool) -> Void)?
    var command: ((Selector) -> Bool)?
    var submit: (() -> Void)?

    func makeNSView(context: Context) -> Input {
        let f = Input()
        f.delegate = context.coordinator
        f.isBordered = false; f.drawsBackground = false; f.focusRingType = .none; f.lineBreakMode = .byTruncatingTail
        f.cell?.usesSingleLineMode = true; f.cell?.isScrollable = true
        f.font = .fig(size, weight); f.textColor = .white
        f.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [.font: f.font!, .foregroundColor: NSColor.white.withAlphaComponent(0.38)])
        if isSearch { Input.search = f }
        f.stringValue = text
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return f
    }
    func updateNSView(_ f: Input, context: Context) {
        context.coordinator.field = self
        if f.stringValue != text { f.stringValue = text; f.currentEditor()?.selectedRange = NSRange(location: text.utf16.count, length: 0) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Input: NSTextField {
        static weak var search: Input?
        override func becomeFirstResponder() -> Bool {
            let ok = super.becomeFirstResponder()
            (currentEditor() as? NSTextView)?.insertionPointColor = NSColor(Theme.shared.accent)
            return ok
        }
    }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var field: Field
        init(_ f: Field) { field = f }
        func controlTextDidBeginEditing(_: Notification) { field.editing?(true) }
        func controlTextDidEndEditing(_: Notification) { field.editing?(false) }
        func controlTextDidChange(_ n: Notification) { if let f = n.object as? NSTextField { field.text = f.stringValue } }
        func control(_: NSControl, textView _: NSTextView, doCommandBy s: Selector) -> Bool {
            if field.command?(s) == true { return true }
            if s == #selector(NSResponder.insertNewline(_:)), let submit = field.submit { submit(); return true }
            return false
        }
    }
}
