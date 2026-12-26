import AppKit
import SwiftUI

// MARK: Now playing

struct Cover: View {
    let side: CGFloat, radius: CGFloat
    let music = Music.shared
    var body: some View {
        ZStack {
            if let a = music.art { Image(nsImage: a).resizable().aspectRatio(contentMode: .fill).frame(width: side, height: side).transition(.opacity).id(music.artID) } else {
                Rectangle().fill(.white.opacity(0.1)).overlay { Image(systemName: "music.note").font(.system(size: side * 0.38, weight: .semibold)).foregroundStyle(.white.opacity(0.45)) }
            }
        }
        .frame(width: side, height: side).clipShape(.rect(cornerRadius: radius, style: .continuous))
        .animation(.easeOut(duration: 0.25), value: music.artID)
    }
}

/// Three bars that dance while something plays. The window server moves them, a few times a second: nobody looks at them closely.
struct Dancing: NSViewRepresentable {
    let on: Bool
    var color: Color
    func makeNSView(context _: Context) -> Bars { Bars() }
    func updateNSView(_ v: Bars, context _: Context) { v.set(on && !Motion.reduced, NSColor(color)) }
    func sizeThatFits(_: ProposedViewSize, nsView _: Bars, context _: Context) -> CGSize? { CGSize(width: 13, height: 14) }
    final class Bars: NSView {
        private let bars = (0..<3).map { _ in CALayer() }
        private var dancing: Bool?
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for (n, b) in bars.enumerated() { b.frame = CGRect(x: CGFloat(n) * 5, y: 1, width: 3, height: 12); b.anchorPoint = CGPoint(x: 0.5, y: 0); b.position = CGPoint(x: CGFloat(n) * 5 + 1.5, y: 1); b.cornerRadius = 1.5; layer?.addSublayer(b) }
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_: NSPoint) -> NSView? { nil }
        func set(_ on: Bool, _ c: NSColor) {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for b in bars { b.backgroundColor = c.cgColor }
            if on != dancing {
                dancing = on
                for (n, b) in bars.enumerated() {
                    b.removeAnimation(forKey: "dance")
                    b.transform = CATransform3DMakeScale(1, 0.28, 1)
                    guard on else { continue }
                    let a = CAKeyframeAnimation(keyPath: "transform.scale.y"), steps: [[CGFloat]] = [[0.35, 0.9, 0.5, 1, 0.4, 0.75, 0.35], [0.8, 0.4, 1, 0.55, 0.9, 0.35, 0.8], [0.5, 0.75, 0.35, 0.85, 0.6, 1, 0.5]]
                    a.values = steps[n]; a.duration = (1.7 + 0.22 * Double(n)) * Demo.slow; a.repeatCount = .infinity; a.calculationMode = .cubic
                    a.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 20, preferred: 15)
                    b.add(a, forKey: "dance")
                }
            }
            CATransaction.commit()
        }
    }
}

struct MusicRest: View {
    let music = Music.shared
    var body: some View {
        HStack(spacing: 9) {
            if let s = music.song {
                Cover(side: 24, radius: 7).padding(.leading, -5)
                Glide1(strong: s.title, limit: 96, moves: false)
                Dancing(on: music.isPlaying, color: Theme.shared.accent).frame(width: 13, height: 14)
            } else { Image(systemName: "music.note").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.55)) }
        }
    }
}

struct MusicView: View {
    let music = Music.shared, theme = Theme.shared
    @Environment(\.live) private var live
    @Local private var held: Double?
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Button { music.openApp() } label: { Cover(side: 84, radius: 16).shadow(color: .black.opacity(0.3), radius: 8, y: 4) }.buttonStyle(Press()).accessibilityLabel("Open the app that is playing")
                VStack(alignment: .leading, spacing: 5) {
                    if let s = music.song {
                        Glide1(strong: s.title, size: 17, moves: live)
                        Text(s.artist.isEmpty ? app(s) : s.artist).font(.fig(13.5, .medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    } else {
                        Text("Nothing is playing").font(.fig(17))
                        Text("Music, films and browser tabs show up here").font(.fig(13, .medium)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(height: 84)
            if let s = music.song {
                HStack(spacing: 4) {
                    if s.duration > 0 {
                        TimelineView(.animation(minimumInterval: 0.5, paused: !live || !music.isPlaying)) { t in line(s, held ?? music.position(t.date)) }
                    } else { Text(app(s)).font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.4)); Spacer() }
                }
                .frame(height: 18)
                HStack(spacing: 22) {
                    button("backward.fill", 17, "Previous", music.previous)
                    button(music.isPlaying ? "pause.fill" : "play.fill", 25, music.isPlaying ? "Pause" : "Play", music.toggle)
                    button("forward.fill", 17, "Next", music.next)
                }
                .frame(height: 32)
            } else { Spacer(minLength: 0) }
        }
        .padding(18)
        // The cover's own light, behind everything.
        .background {
            if let a = music.art { Image(nsImage: a).resizable().aspectRatio(contentMode: .fill).frame(width: 364, height: 208).blur(radius: 46, opaque: true).saturation(1.4).opacity(0.34).mask(LinearGradient(colors: [.black, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)).id(music.artID).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.35), value: music.artID)
    }
    private func app(_ s: Music.Song) -> String { NSWorkspace.shared.urlForApplication(withBundleIdentifier: s.app).map { ($0.deletingPathExtension().lastPathComponent) } ?? "" }
    private func button(_ symbol: String, _ size: CGFloat, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).font(.system(size: size, weight: .semibold)).contentTransition(.symbolEffect(.replace.downUp)).frame(width: 46, height: 36) }.buttonStyle(Press(scale: 0.86)).accessibilityLabel(name)
    }
    private func line(_ s: Music.Song, _ now: Double) -> some View {
        HStack(spacing: 10) {
            Text(Countdown.clock(now.rounded(.down))).frame(width: 38, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    Capsule().fill(.white.opacity(0.92)).frame(width: max(5, g.size.width * now / s.duration))
                }
                .frame(height: held == nil ? 5 : 9).frame(maxHeight: .infinity)
                .animation(Motion.bounce, value: held == nil)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { held = min(1, max(0, $0.location.x / g.size.width)) * s.duration }.onEnded { _ in if let h = held { music.seek(h) }; held = nil })
            }
            Text(Countdown.clock(s.duration)).frame(width: 38, alignment: .trailing)
        }
        .font(.fig(11.5, .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
        .accessibilityElement().accessibilityLabel("Position").accessibilityValue(Countdown.clock(now))
    }
}

// MARK: Focus

struct FocusRest: View {
    let countdown = Countdown.shared, focus = Focus.shared
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: focus.isResting ? "cup.and.saucer.fill" : "moon.fill").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(focus.isWorking || focus.isResting ? Theme.shared.accent : .white.opacity(0.85))
            if focus.isWorking || focus.isResting { CountdownText(size: 13, rolls: false) }
        }
    }
}

struct FocusView: View {
    let countdown = Countdown.shared, theme = Theme.shared
    @Bindable var focus = Focus.shared
    @Environment(\.live) private var live
    private struct Length: Identifiable, Hashable { let id: Int }
    var body: some View {
        let run = countdown.run, mine = focus.isWorking || focus.isResting
        VStack(spacing: 14) {
            HStack {
                Text(focus.isResting ? "On a break" : focus.isWorking ? "Focus" : "Focus").font(.fig(18)).contentTransition(.opacity)
                Spacer()
                HStack(spacing: 5) { ForEach(0..<4, id: \.self) { n in Capsule().fill(n < (focus.rounds == 0 ? 0 : (focus.rounds - 1) % 4 + 1) ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.white.opacity(0.16))).frame(width: n < focus.rounds ? 14 : 7, height: 7) } }
                    .animation(Motion.bounce, value: focus.rounds).help("Rounds. After four, a longer break").accessibilityLabel("\(focus.rounds) rounds")
            }
            .frame(height: 26)
            ZStack {
                Circle().stroke(.white.opacity(0.09), lineWidth: 9)
                TimelineView(.animation(minimumInterval: 0.25, paused: !live || !mine || run?.pausedWith != nil)) { t in
                    Circle().trim(from: 0, to: mine ? max(0.0001, countdown.left(at: t.date) / max(1, run?.total ?? 1)) : 1).stroke(theme.accent.opacity(mine ? 1 : 0.35), style: .init(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                VStack(spacing: 2) {
                    if mine { CountdownText(size: 38) } else { Text("\(focus.length):00").font(.fig(38)).monospacedDigit().contentTransition(.numericText(value: Double(focus.length))).animation(Motion.settle, value: focus.length) }
                    Text(mine ? run?.pausedWith != nil ? "Paused" : "until \((run?.ends ?? .now).formatted(date: .omitted, time: .shortened))" : "then \(focus.rest) minutes off").font(.fig(12.5, .medium)).foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: 164, height: 164)
            Group {
                if mine {
                    HStack(spacing: 10) {
                        pill(run?.pausedWith != nil ? "Resume" : "Pause", run?.pausedWith != nil ? "play.fill" : "pause.fill", bright: true, countdown.togglePause)
                        pill(focus.isResting ? "Skip" : "Stop", focus.isResting ? "forward.end.fill" : "stop.fill", bright: false) { let rest = focus.isResting; countdown.stop(); if rest { focus.begin() } }
                    }
                    .transition(.materialise)
                } else {
                    HStack(spacing: 10) {
                        Pick(all: [15, 25, 50].map(Length.init), value: Binding(get: { Length(id: focus.length) }, set: { focus.length = $0.id }), name: { "\($0.id)" })
                        pill("Start", "play.fill", bright: true, focus.begin)
                    }
                    .transition(.materialise)
                }
            }
            .frame(height: 36)
            VStack(spacing: 8) {
                Label2(symbol: "chart.bar.fill", name: "This week", detail: focus.today >= 1 ? ScreenTime.words(focus.today * 60) + " today" : "")
                WeekBars(days: focus.week) { ScreenTime.words($0 * 60) }.frame(height: 56)
            }
        }
        .padding(18)
        .animation(Motion.settle, value: mine)
    }
    private func pill(_ name: String, _ symbol: String, bright: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 7) { Image(systemName: symbol).font(.system(size: 11.5, weight: .bold)).contentTransition(.symbolEffect(.replace)); Text(name).font(.fig(13.5)).contentTransition(.opacity) }
                .foregroundStyle(bright ? .black.opacity(0.85) : .white.opacity(0.9)).padding(.horizontal, 18).frame(height: 36)
                .background(bright ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.white.opacity(0.1)), in: .capsule)
        }.buttonStyle(Press())
    }
}

// MARK: Notes

struct NotesRest: View {
    let notes = Notes.shared
    var body: some View {
        // A dot says there is something on it.
        Image(systemName: "note.text").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            .overlay(alignment: .topTrailing) { if !notes.first.isEmpty { Circle().fill(Theme.shared.accent).frame(width: 5, height: 5).offset(x: 4, y: -2).transition(.scale(scale: 0.4).combined(with: .opacity)) } }
            .animation(Motion.bounce, value: notes.first.isEmpty)
    }
}

struct NotesView: View {
    @Bindable var notes = Notes.shared
    @Local private var copied = false
    var body: some View {
        let words = notes.text.split { $0.isWhitespace || $0.isNewline }.count
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("Notes").font(.fig(18))
                Text(words == 0 ? "" : words == 1 ? "1 word" : "\(words) words").font(.fig(12.5, .medium)).foregroundStyle(.white.opacity(0.4)).contentTransition(.numericText())
                Spacer()
                if words > 0 {
                    Button {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(notes.text, forType: .string)
                        withAnimation(Motion.bounce) { copied = true }
                        Task { try? await Task.sleep(for: .seconds(1.4)); withAnimation(Motion.settle) { copied = false } }
                    } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc").contentTransition(.symbolEffect(.replace)).font(.system(size: 12, weight: .semibold)).foregroundStyle(copied ? Theme.shared.accent : .white.opacity(0.75)).frame(width: 30, height: 30).background(.white.opacity(0.09), in: .circle) }
                        .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Copy it all")
                }
            }
            .padding(.leading, 4).frame(height: 30)
            Page(text: $notes.text).padding(.vertical, 4).card(16, fill: 0.06)
        }
        .padding(18)
    }

    /// AppKit's own text view, for undo, dictation and everything else people expect of one.
    struct Page: NSViewRepresentable {
        @Binding var text: String
        @Environment(\.live) private var live
        func makeCoordinator() -> Keeper { Keeper(self) }
        func makeNSView(context: Context) -> NSScrollView {
            let s = NSTextView.scrollableTextView(), t = s.documentView as! NSTextView
            s.drawsBackground = false; s.hasVerticalScroller = false; s.borderType = .noBorder
            t.delegate = context.coordinator
            t.drawsBackground = false; t.isRichText = false; t.allowsUndo = true
            t.font = .fig(14, .medium); t.textColor = NSColor.white.withAlphaComponent(0.92); t.insertionPointColor = NSColor(Theme.shared.accent)
            t.textContainerInset = NSSize(width: 9, height: 9)
            t.isContinuousSpellCheckingEnabled = false; t.isAutomaticQuoteSubstitutionEnabled = false; t.isAutomaticDashSubstitutionEnabled = false
            let p = NSMutableParagraphStyle(); p.lineSpacing = 4; t.defaultParagraphStyle = p
            t.typingAttributes = [.font: t.font!, .foregroundColor: t.textColor!, .paragraphStyle: p]
            t.string = text
            t.textStorage?.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: t.string.utf16.count))
            t.setAccessibilityLabel("Notes")
            return s
        }
        func updateNSView(_ s: NSScrollView, context: Context) {
            context.coordinator.page = self
            guard let t = s.documentView as? NSTextView else { return }
            if t.string != text, !t.hasMarkedText() { t.string = text }
            // Ready to type the moment it is open.
            if live, !context.coordinator.was, !Demo.isOn { Task { t.window?.makeKeyAndOrderFront(nil); t.window?.makeFirstResponder(t) } }
            context.coordinator.was = live
        }
        final class Keeper: NSObject, NSTextViewDelegate {
            var page: Page, was = false
            init(_ p: Page) { page = p }
            func textDidChange(_ n: Notification) { if let t = n.object as? NSTextView { page.text = t.string } }
            func textDidBeginEditing(_: Notification) { Island.shared.typing = true }
            func textDidEndEditing(_: Notification) { Island.shared.typing = false }
        }
    }
}

// MARK: Devices

struct DevicesRest: View {
    let devices = Devices.shared
    var body: some View {
        HStack(spacing: 9) {
            if devices.here.isEmpty { Image(systemName: "headphones").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.5)) } else {
                ForEach(devices.here.prefix(3)) { d in
                    HStack(spacing: 5) {
                        Image(systemName: d.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                        // One says how full it is. Several only speak up when they run low.
                        if let b = d.battery.min(), devices.here.count == 1 || b <= 20 { Text("\(b)%").fixedSize().foregroundStyle(b <= 20 ? .red : .white.opacity(0.95)) }
                    }
                }
            }
        }
        .task { while !Task.isCancelled { devices.refresh(after: 20); try? await Task.sleep(for: .seconds(45)) } }
    }
}
