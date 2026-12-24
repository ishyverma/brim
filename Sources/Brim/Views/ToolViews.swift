import SwiftUI

// MARK: AI limits

struct AIView: View {
    let ai = AIUsage.shared
    static func short(_ n: Int) -> String { n >= 1_000_000_000 ? String(format: "%.1fB", Double(n) / 1e9) : n >= 1_000_000 ? "\(n / 1_000_000)M" : n >= 1000 ? "\(n / 1000)K" : "\(n)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(name: "AI limits") { Button { ai.refresh(force: true) } label: { Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.5)).frame(width: 28, height: 28) }.buttonStyle(Press()).accessibilityLabel("Read again") }
            ToolBlock(name: "Claude", chip: ai.claude.model, tool: ai.claude, isEstimate: true)
            ToolBlock(name: "Codex", chip: "", tool: ai.codex, isEstimate: false)
            VStack(alignment: .leading, spacing: 8) {
                WeekBars(days: ai.claude.days) { "$" + String(format: "%.2f", $0) + " at API prices" }.frame(height: 66)
                Text(ai.claude.short.used == nil ? "Claude, day by day. Percentages appear once you have reached a limit, which is how Brim learns its size." : "Claude, day by day. Its percentage is estimated from the last time you reached the limit.")
                    .font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.42)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
        .padding(18).frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct ToolBlock: View {
    let name: String, chip: String, tool: AIUsage.Tool, isEstimate: Bool
    var body: some View {
        let used = tool.short.used ?? tool.week.used, quiet = tool.seen == nil
        HStack(spacing: 16) {
            ZStack {
                Rings(outer: tool.week.used, inner: tool.short.used, line: 6.5)
                if let used {
                    VStack(spacing: -1) { Text("\(Int(((1 - used) * 100).rounded()))").font(.fig(17)).monospacedDigit(); Text("left").font(.fig(9.5)).foregroundStyle(.white.opacity(0.5)) }
                } else { Image(systemName: quiet ? "zzz" : "sparkle").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.4)) }
            }
            .frame(width: 78, height: 78)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Text(name).font(.fig(15.5))
                    if !chip.isEmpty { Text(chip).font(.fig(11)).foregroundStyle(.white.opacity(0.75)).padding(.horizontal, 8).frame(height: 20).background(.white.opacity(0.1), in: .capsule) }
                }
                if quiet { Text("Nothing in the last week").font(.fig(13, .medium)).foregroundStyle(.white.opacity(0.45)) } else {
                    line("5 hours", tool.short, 18000)
                    line("Week", tool.week, 7 * 86400)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14).card(18, fill: 0.055)
        .accessibilityElement(children: .combine)
    }
    private func line(_ what: String, _ w: AIUsage.Window, _ length: Double) -> some View {
        HStack(spacing: 6) {
            Text(what).foregroundStyle(.white.opacity(0.55)).frame(width: 52, alignment: .leading)
            Text(w.used.map { (isEstimate && $0 < 1 ? "~" : "") + "\(Int(($0 * 100).rounded()))%" } ?? (w.tokens > 0 ? AIView.short(w.tokens) + " tokens" : "unused"))
            Spacer(minLength: 4)
            if w.used ?? 0 >= 1 { Text(w.resets.map { "back " + $0.formatted(date: .omitted, time: .shortened) } ?? "used up").foregroundStyle(.orange) }
            else if let t = AIUsage.runsOut(w, length: length) { Text("gone in " + ScreenTime.words(t)).foregroundStyle(.orange) }
            else if let r = w.resets { Text(r.timeIntervalSinceNow < 86400 ? "resets in " + ScreenTime.words(max(60, r.timeIntervalSinceNow)) : "resets " + r.formatted(.dateTime.weekday(.abbreviated).hour())).foregroundStyle(.white.opacity(0.45)) }
        }
        .font(.fig(13)).monospacedDigit().lineLimit(1)
    }
}

// MARK: Screen time

struct ScreenTimeView: View {
    let time = ScreenTime.shared, theme = Theme.shared
    var body: some View {
        let top = time.top, most = top.first?.seconds ?? 1, week = time.week, used = week.filter { $0 > 0 }
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(name: "Screen time") {}
            VStack(alignment: .leading, spacing: 1) {
                Text(ScreenTime.words(time.today)).font(.fig(30)).monospacedDigit().tracking(-0.5)
                Text("at the Mac today").font(.fig(13, .medium)).foregroundStyle(.white.opacity(0.5))
            }
            VStack(spacing: 4) {
                ForEach(top.prefix(5), id: \.path) { a in
                    HStack(spacing: 10) {
                        FileIcon(path: a.path).frame(width: 22, height: 22)
                        Text(FileManager.default.displayName(atPath: a.path).replacing(/\.app$/, with: "")).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(ScreenTime.words(a.seconds)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
                        Capsule().fill(.white.opacity(0.1)).frame(width: 56, height: 5).overlay(alignment: .leading) { Capsule().fill(theme.accent).frame(width: max(5, 56 * a.seconds / most)) }
                    }
                    .font(.fig(13.5)).frame(height: 28)
                }
                if top.isEmpty { Text("Brim counts from now on. Come back in a while.").font(.fig(13, .medium)).foregroundStyle(.white.opacity(0.45)).frame(maxWidth: .infinity, minHeight: 90) }
            }
            Spacer(minLength: 0)
            WeekBars(days: week, text: ScreenTime.words).frame(height: 74)
            Text(used.count > 1 ? "\(ScreenTime.words(used.reduce(0, +) / Double(used.count))) a day on average" : "Counted by Brim, kept on this Mac").font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.42))
        }
        .padding(18)
    }
}

// MARK: Localhost

struct PortsView: View {
    let ports = Ports.shared, theme = Theme.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(name: "Running on localhost") { Text(ports.servers.isEmpty ? "" : "\(ports.servers.count)").font(.fig(13)).foregroundStyle(.white.opacity(0.5)) }
            if ports.servers.isEmpty {
                VStack(spacing: 6) {
                    Text("Nothing is listening").font(.fig(15))
                    Text("Start a dev server and it shows up here.").font(.fig(13, .medium)).foregroundStyle(.white.opacity(0.45))
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(ports.servers) { s in
                            HStack(spacing: 6) {
                                Button { ports.open(s) } label: {
                                    HStack(spacing: 11) {
                                        Text(String(s.port)).font(.fig(16)).monospacedDigit().foregroundStyle(theme.accent).frame(width: 52, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(s.folder.isEmpty ? s.name : s.folder).font(.fig(14)).lineLimit(1)
                                            Text(s.folder.isEmpty ? "Open in browser" : s.name).font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                        Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.4))
                                    }.padding(.horizontal, 13).frame(height: 48)
                                }.buttonStyle(Lit(radius: 14, base: 0.06)).accessibilityLabel("Open port \(s.port), \(s.folder)")
                                Button { ports.stop(s) } label: { Image(systemName: "stop.fill").font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).frame(width: 44, height: 48) }
                                    .buttonStyle(Lit(radius: 14, base: 0.06)).help("Stop it, like Control-C").accessibilityLabel("Stop port \(s.port)")
                            }
                            .transition(.materialise)
                        }
                    }
                }
                .scrollIndicators(.never)
                .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: ports.servers.count > 4 ? 26 : 0) } }
            }
        }
        .padding(18)
    }
}

// MARK: Colours

struct ColoursView: View {
    @Bindable var swatches = Swatches.shared
    @Bindable var prefs = Prefs.shared
    @Local private var copied = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(name: "Colours") { Button { swatches.pick() } label: { Chip(text: "Pick", symbol: "eyedropper", bright: true) }.buttonStyle(Press()) }
            if let s = swatches.now {
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(s.color).frame(width: 84, height: 84).overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1) }
                    VStack(alignment: .leading, spacing: 7) {
                        contrast("White text", s.contrast(white: true)); contrast("Black text", s.contrast(white: false))
                    }
                    Spacer(minLength: 0)
                }
                Button {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s.text(prefs.format), forType: .string)
                    withAnimation(Motion.settle) { copied = true }
                    Task { try? await Task.sleep(for: .seconds(1.2)); withAnimation(Motion.settle) { copied = false } }
                } label: {
                    HStack { Text(s.text(prefs.format)).font(.fig(14)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 6); Image(systemName: copied ? "checkmark" : "square.on.square").contentTransition(.symbolEffect(.replace)).font(.system(size: 12, weight: .semibold)).foregroundStyle(copied ? Theme.shared.accent : .white.opacity(0.5)) }
                        .padding(.horizontal, 14).frame(height: 44)
                }.buttonStyle(Lit(radius: 14, base: 0.07)).accessibilityLabel("Copy \(s.text(prefs.format))")
                Pick(all: Swatches.Format.allCases, value: $prefs.format, name: \.name)
                Spacer(minLength: 0)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                    ForEach(Array(swatches.all.enumerated()), id: \.element.id) { i, x in
                        Button { withAnimation(Motion.select) { swatches.chosen = i } } label: {
                            Circle().fill(x.color).frame(width: 34, height: 34).overlay { Circle().strokeBorder(.white.opacity(i == swatches.chosen ? 0.95 : 0.14), lineWidth: i == swatches.chosen ? 2 : 1) }
                        }.buttonStyle(Press(scale: 0.9)).accessibilityLabel(x.hex)
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Text("Pick any colour on your screen").font(.fig(15))
                    Text("It is copied, and kept here with its contrast.").font(.fig(13, .medium)).foregroundStyle(.white.opacity(0.45))
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(18)
    }
    private func contrast(_ what: String, _ c: Double) -> some View {
        HStack(spacing: 8) {
            Text(what).foregroundStyle(.white.opacity(0.55)).frame(width: 68, alignment: .leading)
            Text(String(format: "%.1f", c)).monospacedDigit().frame(width: 32, alignment: .trailing)
            Text(c >= 7 ? "AAA" : c >= 4.5 ? "AA" : c >= 3 ? "Large only" : "Too low").foregroundStyle(c >= 4.5 ? .green : c >= 3 ? .orange : .red.opacity(0.9))
        }
        .font(.fig(13)).lineLimit(1)
    }
}
