import SwiftUI

/// The top of a card with one switch: its name, the way back, and on or off.
private struct LinkHeader: View {
    let title: String
    var isOn: Bool?
    var toggle: () -> Void = {}
    @Environment(\.onStrip) private var onStrip
    var body: some View {
        HStack(spacing: 10) {
            if !onStrip {
                Button { Island.shared.open(.controls) } label: { Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).frame(width: 30, height: 30).background(.white.opacity(0.08), in: .circle) }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Back to the controls")
            }
            Text(title).font(.fig(18)).padding(.leading, onStrip ? 4 : 0)
            Spacer()
            if let isOn { Toggle("", isOn: Binding(get: { isOn }, set: { _ in toggle() })).toggleStyle(Switch()).labelsHidden().accessibilityLabel(title) }
        }
        .frame(height: 32)
    }
}
private struct LinkFooter: View {
    let name: String, pane: String
    var body: some View {
        Button { Island.shared.close(); System.openSettings(pane) } label: {
            HStack { Text(name); Spacer(); Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).opacity(0.6) }
                .font(.fig(12.5, .medium)).foregroundStyle(.white.opacity(0.6)).padding(.horizontal, 12).frame(height: 32)
        }.buttonStyle(Lit(radius: 11))
    }
}
/// One line in a list: what it is, and what can be said about it.
private struct LinkRow<Trailing: View>: View {
    let symbol: String, name: String
    var detail = "", on = false, value = 1.0
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: symbol, variableValue: value).font(.system(size: 13, weight: .semibold)).foregroundStyle(on ? .black.opacity(0.8) : .white.opacity(0.85))
                .frame(width: 30, height: 30).background(on ? AnyShapeStyle(Theme.shared.accent) : AnyShapeStyle(.white.opacity(0.09)), in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.fig(13.5, on ? .semibold : .medium)).lineLimit(1)
                if !detail.isEmpty { Text(detail).font(.fig(11.5, .medium)).foregroundStyle(.white.opacity(0.48)).lineLimit(1).contentTransition(.opacity) }
            }
            Spacer(minLength: 6)
            trailing()
        }
        .padding(.horizontal, 8).frame(height: 44)
    }
}
private struct Spinner: View {
    @Environment(\.live) private var live
    @Local private var on = false
    var body: some View {
        Circle().trim(from: 0, to: 0.7).stroke(.white.opacity(0.7), style: .init(lineWidth: 2, lineCap: .round)).frame(width: 13, height: 13)
            .rotationEffect(.degrees(on ? 360 : 0)).animation(live ? .linear(duration: 0.7).repeatForever(autoreverses: false) : nil, value: on).onAppear { on = true }
    }
}
private struct Empty2: View {
    let symbol: String, title: String, text: String
    var button: (String, () -> Void)?
    var body: some View {
        VStack(spacing: 9) {
            Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.shared.accent)
            Text(title).font(.fig(14.5))
            Text(text).font(.fig(12.5, .medium)).foregroundStyle(.white.opacity(0.5)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if let button { Button(action: button.1) { Text(button.0).font(.fig(12.5)).foregroundStyle(.black.opacity(0.85)).padding(.horizontal, 15).frame(height: 30).background(Theme.shared.accent, in: .capsule) }.buttonStyle(Press()).padding(.top, 4) }
        }
        .padding(.horizontal, 26).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Wi-Fi

struct WiFiView: View {
    let wifi = WiFi.shared
    @Environment(\.live) private var live
    @Local private var password = ""
    var body: some View {
        VStack(spacing: 10) {
            LinkHeader(title: "Wi-Fi", isOn: wifi.isOn, toggle: wifi.toggle)
            if !wifi.isOn { Empty2(symbol: "wifi.slash", title: "Wi-Fi is off", text: "Turn it on to see the networks around you.") }
            else if !wifi.mayName {
                Empty2(symbol: "location.fill", title: "Names need your location", text: "macOS only tells an app what networks are called if it may know where you are. Brim keeps none of it.", button: ("Allow", { Locator.shared.askForNames() }))
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        if let n = wifi.name { LinkRow(symbol: "wifi", name: n, detail: "Connected", on: true, value: Double(max(1, wifi.bars)) / 3) { quiet("Leave", wifi.leave) } }
                        HStack(spacing: 7) { Text("Around you"); if wifi.scanning { Spinner().scaleEffect(0.8).transition(.opacity) }; Spacer() }.font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.42)).padding(.horizontal, 10).frame(height: 30)
                        ForEach(wifi.networks.filter { $0.name != wifi.name }) { n in row(n).transition(.opacity) }
                    }
                }
                .scrollIndicators(.never)
                .mask(VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14) })
            }
            LinkFooter(name: "Wi-Fi settings", pane: "com.apple.wifi-settings-extension")
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
        .task(id: live) { while live, !Task.isCancelled { wifi.read(); wifi.scan(); try? await Task.sleep(for: .seconds(10)) } }
        .onChange(of: wifi.asking) { password = "" }
    }
    private func quiet(_ s: String, _ run: @escaping () -> Void) -> some View { Button(action: run) { Text(s).font(.fig(12)).foregroundStyle(.white.opacity(0.7)).padding(.horizontal, 11).frame(height: 26).background(.white.opacity(0.09), in: .capsule) }.buttonStyle(Press()) }
    private func row(_ n: WiFi.Network) -> some View {
        let asks = wifi.asking == n.name, bad = wifi.trouble?.name == n.name ? wifi.trouble?.what : nil
        return VStack(spacing: 0) {
            Button { wifi.join(n) } label: {
                LinkRow(symbol: "wifi", name: n.name, detail: wifi.joining == n.name ? "Joining…" : bad == .password ? "That password did not work" : bad == .failed ? "Could not join it" : n.isKnown ? "Known" : "", value: Double(n.bars) / 3) {
                    if wifi.joining == n.name { Spinner() } else if n.isLocked { Image(systemName: "lock.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.35)).padding(.trailing, 6) }
                }
            }.buttonStyle(Lit(radius: 14))
            if asks {
                HStack(spacing: 8) {
                    Secret(text: $password, hint: "Password") { if password.count >= 8 { wifi.join(n, password: password) } }.padding(.horizontal, 12).frame(height: 34).background(.white.opacity(0.1), in: .rect(cornerRadius: 11, style: .continuous))
                    Button { wifi.join(n, password: password) } label: { Text("Join").font(.fig(13)).foregroundStyle(.black.opacity(0.85)).padding(.horizontal, 15).frame(height: 34).background(Theme.shared.accent, in: .rect(cornerRadius: 11, style: .continuous)) }
                        .buttonStyle(Press()).disabled(password.count < 8).opacity(password.count < 8 ? 0.45 : 1).animation(.easeOut(duration: 0.12), value: password.count < 8)
                }
                .padding(.horizontal, 8).padding(.bottom, 8).transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
        .background(.white.opacity(asks ? 0.06 : 0), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

/// A field that shows dots. What is typed goes to macOS and is not kept.
struct Secret: NSViewRepresentable {
    @Binding var text: String
    let hint: String
    let submit: () -> Void
    func makeCoordinator() -> Keeper { Keeper(self) }
    func makeNSView(context: Context) -> NSSecureTextField {
        let f = NSSecureTextField()
        f.delegate = context.coordinator
        f.isBordered = false; f.drawsBackground = false; f.focusRingType = .none; f.cell?.usesSingleLineMode = true
        f.font = .fig(13, .medium); f.textColor = .white
        f.placeholderAttributedString = NSAttributedString(string: hint, attributes: [.font: f.font!, .foregroundColor: NSColor.white.withAlphaComponent(0.38)])
        if !Demo.isOn { Task { f.window?.makeKeyAndOrderFront(nil); f.window?.makeFirstResponder(f) } }
        return f
    }
    func updateNSView(_ f: NSSecureTextField, context: Context) { context.coordinator.view = self; if f.stringValue != text { f.stringValue = text } }
    final class Keeper: NSObject, NSTextFieldDelegate {
        var view: Secret
        init(_ v: Secret) { view = v }
        func controlTextDidChange(_ n: Notification) { if let f = n.object as? NSTextField { view.text = f.stringValue } }
        func control(_: NSControl, textView _: NSTextView, doCommandBy s: Selector) -> Bool { if s == #selector(NSResponder.insertNewline(_:)) { view.submit(); return true }; return false }
    }
}

// MARK: Bluetooth

struct DevicesView: View {
    let devices = Devices.shared
    @Environment(\.live) private var live
    var body: some View {
        VStack(spacing: 10) {
            LinkHeader(title: "Bluetooth", isOn: devices.isOn, toggle: devices.togglePower)
            if !devices.isOn { Empty2(symbol: "headphones", title: "Bluetooth is off", text: "Turn it on for your headphones, mouse and keyboard.") }
            else if devices.all.isEmpty { Empty2(symbol: "headphones", title: "No devices yet", text: "Pair one in Bluetooth settings and it shows up here.") }
            else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(devices.all) { d in
                            Button { devices.toggle(d) } label: {
                                LinkRow(symbol: d.symbol, name: d.name, detail: devices.busy.contains(d.id) ? (d.isOn ? "Disconnecting…" : "Connecting…") : devices.trouble == d.id ? "Did not answer. Is it on and near?" : d.isOn ? "Connected" : "", on: d.isOn) {
                                    if devices.busy.contains(d.id) { Spinner() } else {
                                        HStack(spacing: 8) { ForEach(Array(d.battery.enumerated()), id: \.offset) { _, b in HStack(spacing: 5) { Text("\(b)%").font(.fig(12)).monospacedDigit().foregroundStyle(.white.opacity(0.7)); Ring(value: Double(b) / 100, color: b <= 15 ? .red : Theme.shared.accent).frame(width: 15, height: 15) } } }.padding(.trailing, 4)
                                    }
                                }
                            }
                            .buttonStyle(Lit(radius: 14)).help(d.isOn ? "Disconnect" : "Connect")
                        }
                    }
                }
                .scrollIndicators(.never)
            }
            LinkFooter(name: "Bluetooth settings", pane: "com.apple.BluetoothSettings")
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
        .task(id: live) { while live, !Task.isCancelled { devices.refresh(); try? await Task.sleep(for: .seconds(4)) } }
    }
}

// MARK: Sound

struct SoundView: View {
    let system = System.shared, outputs = Outputs.shared
    @Environment(\.live) private var live
    var body: some View {
        VStack(spacing: 10) {
            LinkHeader(title: "Sound")
            FatSlider(symbol: system.muted || system.volume == 0 ? "speaker.slash.fill" : system.volume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill", label: "Volume",
                      value: system.muted ? 0 : Double(system.volume), color: Theme.shared.accent, change: { system.setVolume(Float($0)) }, tapIcon: system.toggleMute).frame(height: 46)
            ScrollView {
                VStack(spacing: 2) {
                    list("Plays on", outputs.outputs, outputs.output, input: false)
                    list("Listens with", outputs.inputs, outputs.input, input: true)
                }
            }
            .scrollIndicators(.never)
            LinkFooter(name: "Sound settings", pane: "com.apple.Sound-Settings.extension")
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
        .task(id: live) { while live, !Task.isCancelled { outputs.refresh(); try? await Task.sleep(for: .seconds(3)) } }
    }
    @ViewBuilder private func list(_ title: String, _ all: [Outputs.Place], _ now: UInt32, input: Bool) -> some View {
        if !all.isEmpty {
            HStack { Text(title); Spacer() }.font(.fig(12, .medium)).foregroundStyle(.white.opacity(0.42)).padding(.horizontal, 10).frame(height: 28)
            ForEach(all) { p in
                Button { outputs.use(p, input: input) } label: { LinkRow(symbol: p.symbol, name: p.name, on: p.id == now) { if p.id == now { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.shared.accent).padding(.trailing, 6).transition(.scale(scale: 0.7).combined(with: .opacity)) } } }
                    .buttonStyle(Lit(radius: 14)).accessibilityAddTraits(p.id == now ? .isSelected : [])
            }
        }
    }
}

// MARK: Battery

struct BatteryView: View {
    let system = System.shared
    @Environment(\.live) private var live
    @Local private var facts = BatteryFacts()
    var body: some View {
        let level = Double(system.battery ?? 100) / 100
        VStack(spacing: 12) {
            LinkHeader(title: "Battery")
            HStack(spacing: 18) {
                ZStack {
                    Ring(value: level, color: system.charging ? .green : level <= 0.15 ? .red : Theme.shared.accent, line: 8)
                    VStack(spacing: 0) {
                        Text("\(system.battery ?? 100)").font(.fig(25)).monospacedDigit().contentTransition(.numericText(value: level))
                        if system.charging { Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.green) }
                    }
                }
                .frame(width: 88, height: 88)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.fig(16))
                    Text(facts.saving ? "Low Power Mode is on" : system.charging ? "On mains power" : "On battery").font(.fig(12.5, .medium)).foregroundStyle(.white.opacity(0.5))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            HStack(spacing: 8) {
                fact(facts.watts.map { String(format: "%.1f W", $0) }, system.charging ? "Coming in" : "In use")
                fact(facts.health.map { "\($0)%" }, "Health")
                fact(facts.cycles.map(String.init), "Cycles")
            }
            LinkRow(symbol: "cup.and.saucer.fill", name: "Stay awake", detail: system.awake ? "The display will not sleep" : "", on: system.awake) { Toggle("", isOn: Binding(get: { system.awake }, set: { _ in system.toggleAwake() })).toggleStyle(Switch()).labelsHidden().accessibilityLabel("Stay awake") }
            Spacer(minLength: 0)
            LinkFooter(name: "Battery settings", pane: "com.apple.Battery-Settings.extension")
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
        .task(id: live) {
            if Demo.isOn { facts = BatteryFacts(cycles: 132, health: 94, watts: 8.2); return }
            while live, !Task.isCancelled { facts = await BatteryFacts.read(); try? await Task.sleep(for: .seconds(5)) }
        }
    }
    private var title: String {
        guard let m = system.minutesLeft else { return system.charging ? (system.battery ?? 0) >= 99 ? "Full" : "Charging" : "Working out the time" }
        return "\(m / 60)h \(m % 60)m " + (system.charging ? "to full" : "left")
    }
    private func fact(_ v: String?, _ name: String) -> some View {
        VStack(spacing: 2) { Text(v ?? "–").font(.fig(15)).monospacedDigit().contentTransition(.numericText()); Text(name).font(.fig(11.5, .medium)).foregroundStyle(.white.opacity(0.48)) }.frame(maxWidth: .infinity).frame(height: 54).card(14)
    }
}
