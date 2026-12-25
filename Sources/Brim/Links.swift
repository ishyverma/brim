import AppKit
import CoreAudio
import CoreLocation
import CoreWLAN
import IOBluetooth
import IOKit
import Observation
import SwiftUI

// MARK: Wi-Fi

/// The networks around, and the one this Mac is on. macOS gives their names only to apps that may know where you are.
@Observable final class WiFi: NSObject, CWEventDelegate {
    static let shared = WiFi()
    nonisolated struct Network: Identifiable, Equatable, Sendable { let name: String; var strength: Int, isLocked: Bool, isKnown: Bool, isWork: Bool; var id: String { name }
        var bars: Int { strength > -60 ? 3 : strength > -72 ? 2 : 1 }
    }
    enum Trouble: Equatable { case password, failed }
    private(set) var isOn = false
    private(set) var name: String?
    private(set) var bars = 0
    private(set) var networks: [Network] = []
    private(set) var scanning = false
    private(set) var joining: String?
    private(set) var trouble: (name: String, what: Trouble)?
    /// The one whose password is being asked for.
    var asking: String?
    private(set) var mayName = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var scannedAt = Date.distantPast

    func start() {
        guard !Demo.isOn, !started else { return }
        started = true
        let c = CWWiFiClient.shared()
        c.delegate = self
        for e in [CWEventType.ssidDidChange, .powerDidChange, .linkDidChange] { try? c.startMonitoringEvent(with: e) }
        read()
    }
    nonisolated func ssidDidChangeForWiFiInterface(withName _: String) { Task { @MainActor in WiFi.shared.read() } }
    nonisolated func linkDidChangeForWiFiInterface(withName _: String) { Task { @MainActor in WiFi.shared.read() } }
    nonisolated func powerStateDidChangeForWiFiInterface(withName _: String) { Task { @MainActor in WiFi.shared.read() } }

    private nonisolated struct Now: Sendable { var on = false, name: String?, strength = 0, linked = false }
    /// Asked away from the main thread: the answer can take a while when the radio is busy.
    func read() {
        guard !Demo.isOn else { return }
        mayName = [.authorizedAlways, .authorized].contains(CLLocationManager().authorizationStatus)
        Task {
            let n = await Self.now()
            let b = !n.on || !n.linked ? 0 : Self.steady(n.strength, was: bars)
            withAnimation(Motion.settle) { if isOn != n.on { isOn = n.on }; if name != n.name { name = n.name }; if bars != b { bars = b }; if !n.on, !networks.isEmpty { networks = [] } }
        }
    }
    /// A signal on the edge between two signs would flicker between them all day, so it has to be well past it.
    private static func steady(_ strength: Int, was: Int) -> Int { strength > (was == 3 ? -65 : -58) ? 3 : strength > (was >= 2 ? -77 : -70) ? 2 : 1 }
    @concurrent private static func now() async -> Now {
        guard let i = CWWiFiClient.shared().interface() else { return Now() }
        let s = i.rssiValue()
        return Now(on: i.powerOn(), name: i.ssid(), strength: s, linked: s != 0)
    }

    /// What was heard last shows at once; a fresh listen takes a second or two.
    func scan(force: Bool = false) {
        guard !Demo.isOn, isOn, mayName, !scanning, force || scannedAt.timeIntervalSinceNow < -8 else { return }
        scanning = true; scannedAt = .now
        Task {
            if networks.isEmpty { let quick = await Self.around(cached: true); if !quick.isEmpty { withAnimation(Motion.settle) { networks = quick } } }
            let all = await Self.around(cached: false)
            withAnimation(Motion.settle) { if !all.isEmpty { networks = all }; scanning = false }
        }
    }
    @concurrent private static func around(cached: Bool) async -> [Network] {
        guard let i = CWWiFiClient.shared().interface() else { return [] }
        let found = cached ? i.cachedScanResults() ?? [] : (try? i.scanForNetworks(withSSID: nil)) ?? []
        let known = Set((i.configuration()?.networkProfiles.array as? [CWNetworkProfile] ?? []).compactMap(\.ssid))
        var out: [String: Network] = [:]
        for n in found {
            guard let s = n.ssid, !s.isEmpty else { continue }
            let work = n.supportsSecurity(.wpa2Enterprise) || n.supportsSecurity(.wpa3Enterprise) || n.supportsSecurity(.wpaEnterprise) || n.supportsSecurity(.dynamicWEP)
            if let o = out[s], o.strength >= n.rssiValue { continue }
            out[s] = Network(name: s, strength: n.rssiValue, isLocked: !n.supportsSecurity(.none) && !n.supportsSecurity(.OWE), isKnown: known.contains(s), isWork: work)
        }
        return out.values.sorted { ($0.isKnown ? 1 : 0, $0.strength) > ($1.isKnown ? 1 : 0, $1.strength) }
    }

    func toggle() {
        guard !Demo.isOn else { withAnimation(Motion.settle) { isOn.toggle() }; return }
        let on = !isOn
        withAnimation(Motion.settle) { isOn = on; if !on { bars = 0; name = nil; networks = [] } }
        Task {
            let ok = await Self.power(on)
            if !ok { System.openSettings("com.apple.wifi-settings-extension") }
            read()
            if on { try? await Task.sleep(for: .seconds(1.2)); read(); scan(force: true) }
        }
    }
    @concurrent private static func power(_ on: Bool) async -> Bool { (try? CWWiFiClient.shared().interface()?.setPower(on)) != nil }

    /// A network this Mac knows needs nothing more; for another it asks for the password first.
    func join(_ n: Network, password: String? = nil) {
        guard n.name != name, joining == nil else { return }
        if n.isWork, !n.isKnown { return System.openSettings("com.apple.wifi-settings-extension") }
        if n.isLocked, !n.isKnown, password == nil { withAnimation(Motion.settle) { asking = asking == n.name ? nil : n.name; trouble = nil }; return }
        guard !Demo.isOn else { return }
        withAnimation(Motion.settle) { joining = n.name; trouble = nil }
        Task {
            let result = await Self.join(n, password)
            read()
            withAnimation(Motion.settle) {
                joining = nil
                switch result {
                case nil: asking = nil
                case .password?: asking = n.name; trouble = password == nil ? nil : (n.name, .password)
                case .failed?: trouble = (n.name, .failed)
                }
            }
            if result == nil { Island.shared.announceSoon(.added("On \(n.name)")) }
        }
    }
    @concurrent private static func join(_ n: Network, _ password: String?) async -> Trouble? {
        guard let i = CWWiFiClient.shared().interface() else { return .failed }
        if password == nil, n.isKnown, n.isLocked {
            // macOS has the password and does not hand it out, so its own tool does the joining.
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup"); p.arguments = ["-setairportnetwork", i.interfaceName ?? "en0", n.name]
            p.standardOutput = out; p.standardError = out
            guard (try? p.run()) != nil else { return .failed }
            let said = String(decoding: (try? out.fileHandleForReading.readToEnd()) ?? Data(), as: UTF8.self)
            p.waitUntilExit()
            return said.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : .password
        }
        guard let to = (try? i.scanForNetworks(withName: n.name))?.max(by: { $0.rssiValue < $1.rssiValue }) else { return .failed }
        do { try i.associate(to: to, password: password); return nil } catch { return n.isLocked ? .password : .failed }
    }
    func leave() { guard !Demo.isOn else { return }; CWWiFiClient.shared().interface()?.disassociate(); read() }

    func demo() {
        isOn = true; name = "Atelier"; bars = 3; mayName = true
        networks = [Network(name: "Atelier", strength: -48, isLocked: true, isKnown: true, isWork: false), Network(name: "Phone", strength: -55, isLocked: true, isKnown: true, isWork: false), Network(name: "Café Lumière", strength: -63, isLocked: false, isKnown: false, isWork: false), Network(name: "Maison 12", strength: -69, isLocked: true, isKnown: false, isWork: false), Network(name: "Studio Guest", strength: -78, isLocked: true, isKnown: false, isWork: false)]
    }
}

// MARK: Bluetooth

private nonisolated enum Radio {
    private static func function<T>(_ n: String, as t: T.Type) -> T? { dlsym(dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY), n).map { unsafeBitCast($0, to: t) } }
    static let get = function("IOBluetoothPreferenceGetControllerPowerState", as: (@convention(c) () -> Int32).self)
    static let set = function("IOBluetoothPreferenceSetControllerPowerState", as: (@convention(c) (Int32) -> Void).self)
}

/// Headphones, mice and keyboards this Mac knows. Asked about only while they are on show, because macOS asks for permission the first time.
@Observable final class Devices {
    static let shared = Devices()
    nonisolated struct Device: Identifiable, Equatable, Sendable { let id: String, name: String, symbol: String; var isOn: Bool, battery: [Int] }
    private(set) var isOn = false
    private(set) var all: [Device] = []
    /// On its way to being connected, or not.
    private(set) var busy: Set<String> = []
    private(set) var trouble: String?
    var here: [Device] { all.filter(\.isOn) }
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var asked = Date.distantPast

    func refresh(after quiet: Double = 0) {
        guard !Demo.isOn, !reading, asked.timeIntervalSinceNow < -quiet else { return }
        reading = true; asked = .now
        Task {
            let (on, found) = await Self.read()
            reading = false
            if on != isOn || found != all { withAnimation(Motion.settle) { isOn = on; all = found } }
        }
    }
    @concurrent private static func read() async -> (Bool, [Device]) {
        let on = Radio.get?() == 1
        let charges = keyboards()
        let list = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).compactMap { d -> Device? in
            guard let id = d.addressString else { return nil }
            func level(_ k: String) -> Int? { d.responds(to: NSSelectorFromString(k)) ? (d.value(forKey: k) as? Int).flatMap { $0 > 0 ? $0 : nil } : nil }
            let connected = on && d.isConnected(), pair = [level("batteryPercentLeft"), level("batteryPercentRight")].compactMap { $0 }
            let battery = !connected ? [] : !pair.isEmpty ? pair : [level("batteryPercentSingle") ?? level("batteryPercentCombined") ?? charges[id]].compactMap { $0 }
            return Device(id: id, name: d.name ?? "Unnamed", symbol: symbol(d), isOn: connected, battery: battery)
        }
        return (on, list.sorted { ($0.isOn ? 0 : 1, $0.name) < ($1.isOn ? 0 : 1, $1.name) })
    }
    private nonisolated static func symbol(_ d: IOBluetoothDevice) -> String {
        let n = (d.name ?? "").lowercased()
        if n.contains("airpods max") { return "airpods.max" }
        if n.contains("airpods pro") { return "airpods.pro" }
        if n.contains("airpods") { return "airpods" }
        switch d.deviceClassMajor {
        case 4: return n.contains("speaker") || d.deviceClassMinor == 5 ? "hifispeaker.fill" : n.contains("bud") || n.contains("tws") ? "earbuds" : "headphones"
        case 5: return n.contains("mouse") ? "computermouse.fill" : n.contains("trackpad") ? "rectangle.and.hand.point.up.left.fill" : n.contains("keyboard") || d.deviceClassMinor & 0x10 != 0 ? "keyboard.fill" : "computermouse.fill"
        case 2: return "iphone"
        case 1: return "laptopcomputer"
        default: return "dot.radiowaves.left.and.right"
        }
    }
    /// Apple's own keyboards, mice and trackpads say how full they are elsewhere.
    private nonisolated static func keyboards() -> [String: Int] {
        var it: io_iterator_t = 0, out: [String: Int] = [:]
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &it) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            func value(_ k: String) -> Any? { IORegistryEntryCreateCFProperty(s, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            if let a = value("DeviceAddress") as? String, let b = value("BatteryPercent") as? Int { out[a.replacing(":", with: "-").lowercased()] = b }
            IOObjectRelease(s)
        }
        return out
    }

    func toggle(_ d: Device) {
        guard !Demo.isOn, !busy.contains(d.id) else { return }
        withAnimation(Motion.settle) { _ = busy.insert(d.id); trouble = nil }
        Task {
            let ok = await Self.turn(d.id, on: !d.isOn)
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(Motion.settle) { _ = busy.remove(d.id); if !ok { trouble = d.id } }
            refresh()
        }
    }
    @concurrent private static func turn(_ id: String, on: Bool) async -> Bool {
        guard let d = IOBluetoothDevice(addressString: id) else { return false }
        return (on ? d.openConnection() : d.closeConnection()) == kIOReturnSuccess
    }
    func togglePower() {
        withAnimation(Motion.settle) { isOn.toggle(); if !isOn { for i in all.indices { all[i].isOn = false } } }
        guard !Demo.isOn else { return }
        Radio.set?(isOn ? 1 : 0)
        Task { try? await Task.sleep(for: .seconds(1.5)); refresh() }
    }
    func demo() {
        isOn = true
        all = [Device(id: "1", name: "AirPods Pro", symbol: "airpods.pro", isOn: true, battery: [82, 79]), Device(id: "2", name: "Magic Mouse", symbol: "computermouse.fill", isOn: true, battery: [46]), Device(id: "3", name: "Magic Keyboard", symbol: "keyboard.fill", isOn: false, battery: []), Device(id: "4", name: "Living room", symbol: "hifispeaker.fill", isOn: false, battery: [])]
    }
}

// MARK: Sound

/// Where sound goes, and where it comes from.
@Observable final class Outputs {
    static let shared = Outputs()
    struct Place: Identifiable, Equatable { let id: AudioObjectID, name: String, symbol: String }
    private(set) var outputs: [Place] = []
    private(set) var inputs: [Place] = []
    private(set) var output: AudioObjectID = 0
    private(set) var input: AudioObjectID = 0

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress { AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain) }
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static func number(_ id: AudioObjectID, _ s: AudioObjectPropertySelector) -> UInt32 {
        var a = address(s), v: UInt32 = 0, size = UInt32(4)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? v : 0
    }
    func refresh() {
        guard !Demo.isOn else { return }
        var a = Self.address(kAudioHardwarePropertyDevices), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(Self.system, &a, 0, nil, &size) == noErr else { return }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(Self.system, &a, 0, nil, &size, &ids) == noErr else { return }
        func places(_ scope: AudioObjectPropertyScope) -> [Place] {
            ids.compactMap { id in
                var s = Self.address(kAudioDevicePropertyStreams, scope), n: UInt32 = 0
                guard AudioObjectGetPropertyDataSize(id, &s, 0, nil, &n) == noErr, n > 0, Self.number(id, kAudioDevicePropertyIsHidden) == 0 else { return nil }
                var name: Unmanaged<CFString>?, z = UInt32(MemoryLayout<Unmanaged<CFString>?>.size), q = Self.address(kAudioObjectPropertyName)
                guard AudioObjectGetPropertyData(id, &q, 0, nil, &z, &name) == noErr, let title = name?.takeRetainedValue() as String? else { return nil }
                let how = Self.number(id, kAudioDevicePropertyTransportType), low = title.lowercased()
                let symbol = scope == kAudioDevicePropertyScopeInput ? (how == kAudioDeviceTransportTypeBuiltIn ? "laptopcomputer" : "mic.fill")
                    : low.contains("airpods") ? "airpods.pro" : how == kAudioDeviceTransportTypeBuiltIn ? "laptopcomputer" : [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(how) ? "headphones" : [kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort].contains(how) ? "display" : how == kAudioDeviceTransportTypeAirPlay ? "airplay.audio" : "hifispeaker.fill"
                return Place(id: id, name: title, symbol: symbol)
            }
        }
        let o = places(kAudioDevicePropertyScopeOutput), i = places(kAudioDevicePropertyScopeInput)
        withAnimation(Motion.settle) {
            if o != outputs { outputs = o }; if i != inputs { inputs = i }
            output = Self.number(Self.system, kAudioHardwarePropertyDefaultOutputDevice); input = Self.number(Self.system, kAudioHardwarePropertyDefaultInputDevice)
        }
    }
    func use(_ p: Place, input isInput: Bool) {
        withAnimation(Motion.select) { if isInput { input = p.id } else { output = p.id } }
        guard !Demo.isOn else { return }
        var a = Self.address(isInput ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice), id = p.id
        AudioObjectSetPropertyData(Self.system, &a, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &id)
    }
    func demo() {
        outputs = [Place(id: 1, name: "MacBook Pro Speakers", symbol: "laptopcomputer"), Place(id: 2, name: "AirPods Pro", symbol: "airpods.pro"), Place(id: 3, name: "Studio Display", symbol: "display")]
        inputs = [Place(id: 4, name: "MacBook Pro Microphone", symbol: "laptopcomputer"), Place(id: 2, name: "AirPods Pro", symbol: "mic.fill")]
        output = 1; input = 4
    }
}

// MARK: Battery

/// What the battery's own chip says.
nonisolated struct BatteryFacts: Equatable, Sendable {
    var cycles: Int?, health: Int?, watts: Double?, saving = false
    /// What macOS says itself. It measures this in a way of its own, so working it out would give another figure than its
    /// settings do. It changes over months, and is asked for once.
    private actor Known { static let shared = Known(); var health: Int?
        func ask() -> Int? {
            if let health { return health }
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler"); p.arguments = ["SPPowerDataType", "-json"]
            p.standardOutput = out; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard let m = String(decoding: data, as: UTF8.self).firstMatch(of: /health_maximum_capacity"\s*:\s*"(\d+)/) else { return nil }
            health = Int(m.1)
            return health
        }
    }
    private static func health() async -> Int? { await Known.shared.ask() }
    @concurrent static func read() async -> BatteryFacts {
        var f = BatteryFacts(saving: ProcessInfo.processInfo.isLowPowerModeEnabled)
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard s != 0 else { return f }
        defer { IOObjectRelease(s) }
        func value(_ k: String) -> Int? { IORegistryEntryCreateCFProperty(s, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int }
        f.cycles = value("CycleCount")
        f.health = await Self.health()
        if let mv = value("Voltage"), let ma = value("Amperage") { f.watts = abs(Double(mv) * Double(Int64(truncatingIfNeeded: ma))) / 1e6 }
        return f
    }
}
