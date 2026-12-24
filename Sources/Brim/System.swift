import AppKit
import AudioToolbox
import CoreAudio
import CoreWLAN
import IOKit.ps
import IOKit.pwr_mgt
import Observation
import SwiftUI

/// Private system calls, looked up by name so a missing one is a hidden button and not a crash.
enum Private {
    static func function<T>(_ framework: String, _ name: String, as type: T.Type) -> T? {
        guard let h = dlopen("/System/Library/PrivateFrameworks/\(framework).framework/\(framework)", RTLD_LAZY), let s = dlsym(h, name) else { return nil }
        return unsafeBitCast(s, to: type)
    }
    static let getBrightness = function("DisplayServices", "DisplayServicesGetBrightness", as: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self)
    static let setBrightness = function("DisplayServices", "DisplayServicesSetBrightness", as: (@convention(c) (UInt32, Float) -> Int32).self)
    static let setDark = function("SkyLight", "SLSSetAppearanceThemeLegacy", as: (@convention(c) (Bool) -> Void).self)
    static let lock = function("login", "SACLockScreenImmediate", as: (@convention(c) () -> Int32).self)
}

@Observable final class System {
    static let shared = System()
    private(set) var volume: Float = 0
    private(set) var muted = false
    private(set) var output = ""
    private(set) var brightness: Float?
    private(set) var wifi = false
    private(set) var dark = false
    private(set) var awake = false
    private(set) var battery: Int?
    private(set) var charging = false
    private(set) var minutesLeft: Int?

    var onPower: ((_ charging: Bool, _ level: Int) -> Void)?
    var onOutput: ((String) -> Void)?
    @ObservationIgnored private var device = AudioObjectID(kAudioObjectUnknown)
    @ObservationIgnored private var assertion = IOPMAssertionID(0)
    @ObservationIgnored private var warnedLow = false

    func start() {
        if Demo.isOn { volume = 0.55; output = "MacBook Pro Speakers"; brightness = 0.7; wifi = true; dark = true; battery = 84; minutesLeft = 320; return }
        readPower(first: true)
        let source = IOPSNotificationCreateRunLoopSource({ _ in MainActor.assumeIsolated { System.shared.readPower() } }, nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }

        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { _, _ in
            MainActor.assumeIsolated { System.shared.outputChanged() }
        }
        outputChanged(first: true)
    }

    /// Read when the controls come on screen, not on a clock.
    func refresh() {
        guard !Demo.isOn else { return }
        dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        wifi = CWWiFiClient.shared().interface()?.powerOn() ?? false
        var b: Float = 0
        if let get = Private.getBrightness, get(CGMainDisplayID(), &b) == 0 { brightness = b } else { brightness = nil }
        readVolume()
    }

    // MARK: Sound

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func get<T>(_ id: AudioObjectID, _ a: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var a = a, value = initial, size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(id, &a, 0, nil, &size, $0) } == noErr ? value : nil
    }
    private static let volumeAddress = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    private static let muteAddress = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)

    private func outputChanged(first: Bool = false) {
        guard let id = Self.get(AudioObjectID(kAudioObjectSystemObject), Self.address(kAudioHardwarePropertyDefaultOutputDevice), AudioObjectID(0)), id != 0 else { return }
        let changed = id != device
        device = id
        var name: Unmanaged<CFString>?
        var a = Self.address(kAudioObjectPropertyName), size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        if AudioObjectGetPropertyData(id, &a, 0, nil, &size, &name) == noErr { output = name?.takeRetainedValue() as String? ?? "" }
        if changed {
            for var address in [Self.volumeAddress, Self.muteAddress] {
                AudioObjectAddPropertyListenerBlock(id, &address, .main) { _, _ in MainActor.assumeIsolated { System.shared.readVolume() } }
            }
        }
        readVolume()
        if changed, !first { onOutput?(output) }
    }
    private func readVolume() {
        volume = Self.get(device, Self.volumeAddress, Float(0)) ?? 0
        muted = (Self.get(device, Self.muteAddress, UInt32(0)) ?? 0) != 0
    }
    func setVolume(_ v: Float) {
        volume = v
        guard !Demo.isOn else { return }
        var a = Self.volumeAddress, x = v
        AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float>.size), &x)
        if muted, v > 0 { toggleMute() }
    }
    func toggleMute() {
        muted.toggle()
        guard !Demo.isOn else { return }
        var a = Self.muteAddress, x: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &x)
    }

    // MARK: Switches

    func setBrightness(_ v: Float) { brightness = v; if !Demo.isOn { _ = Private.setBrightness?(CGMainDisplayID(), v) } }
    func toggleWiFi() {
        guard let i = CWWiFiClient.shared().interface() else { return }
        do { try i.setPower(!wifi); wifi.toggle() } catch { Self.openSettings("com.apple.wifi-settings-extension") }
    }
    func toggleDark() { dark.toggle(); Private.setDark?(dark) }
    func toggleAwake() {
        if awake { IOPMAssertionRelease(assertion); awake = false; return }
        awake = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Keep awake, from Brim" as CFString, &assertion) == kIOReturnSuccess
    }
    func lock() { _ = Private.lock?() }
    func screenshot() { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")) }
    func sleep() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset"); p.arguments = ["sleepnow"]
        try? p.run()
    }
    /// This Mac's own address on the network it is on.
    static var address: String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var found: [(String, String)] = []
        for p in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let i = p?.pointee, let a = i.ifa_addr, a.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: i.ifa_name)
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard name.hasPrefix("en"), getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            found.append((name, String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)))
        }
        return found.min { $0.0 < $1.0 }?.1
    }
    func sleepDisplay() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset"); p.arguments = ["displaysleepnow"]
        try? p.run()
    }
    static func openSettings(_ pane: String) {
        if let u = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(u) }
    }

    // MARK: Power

    private func readPower(first: Bool = false) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for s in list {
            guard let d = IOPSGetPowerSourceDescription(blob, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let level = d[kIOPSCurrentCapacityKey] as? Int else { continue }
            let plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let minutes = d[plugged ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1
            let was = charging
            battery = level; charging = plugged; minutesLeft = minutes > 0 ? minutes : nil
            if !first, plugged != was { onPower?(plugged, level) }
            else if !plugged, level <= 10, !warnedLow { warnedLow = true; onPower?(false, level) }
            if level > 15 || plugged { warnedLow = false }
        }
    }
}

/// Processor, memory, network and disk. Sampled only while something on screen shows them.
@Observable final class Vitals {
    static let shared = Vitals()
    private(set) var cpu = 0.0
    private(set) var memory = 0.0
    private(set) var usedGB = 0.0
    private(set) var down = 0.0
    private(set) var up = 0.0
    private(set) var disk = 0.0
    private(set) var freeGB = 0.0
    private(set) var cpuHistory = [Double](repeating: 0, count: 40)
    private(set) var netHistory = [Double](repeating: 0, count: 40)
    /// The same two in whole percents, for the bar.
    private(set) var restingCPU = 0.0
    private(set) var restingMemory = 0.0
    @ObservationIgnored private var closely = 0
    @ObservationIgnored private var glancing = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var ticks: (busy: Double, total: Double)?
    @ObservationIgnored private var bytes: (down: UInt64, up: UInt64, at: Date)?
    @ObservationIgnored private let host = mach_host_self()

    /// `close` is for the Controls tab; a glance needs far less.
    func watch(close: Bool) {
        if close { closely += 1 } else { glancing += 1 }
        if Demo.isOn { return demo() }
        if close, closely == 1 { readDisk() }
        schedule()
    }
    func unwatch(close: Bool) {
        if close { closely = max(0, closely - 1) } else { glancing = max(0, glancing - 1) }
        schedule()
    }
    private func schedule() {
        let every: Double? = closely > 0 ? 2 : glancing > 0 ? 5 : nil
        guard every != timer?.timeInterval else { return }
        timer?.invalidate(); timer = nil
        guard let every else { ticks = nil; bytes = nil; return }
        sample()
        let t = Timer(timeInterval: every, repeats: true) { _ in MainActor.assumeIsolated { Vitals.shared.sample() } }
        t.tolerance = every / 4
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    private func readDisk() {
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
           let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage, total > 0 {
            disk = 1 - Double(free) / Double(total); freeGB = Double(free) / 1e9
        }
    }

    private func sample() {
        var load = host_cpu_load_info(), n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &load) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n) } }
        if ok == KERN_SUCCESS {
            let t = load.cpu_ticks, busy = Double(t.0) + Double(t.1) + Double(t.3), total = busy + Double(t.2)
            if let last = ticks, total > last.total { cpu = min(1, max(0, (busy - last.busy) / (total - last.total))) }
            ticks = (busy, total)
        }
        var vm = vm_statistics64(), m = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let ok2 = withUnsafeMutablePointer(to: &vm) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(m)) { host_statistics64(host, HOST_VM_INFO64, $0, &m) } }
        if ok2 == KERN_SUCCESS {
            // The same sum Activity Monitor calls "memory used".
            let used = (Double(vm.internal_page_count) - Double(vm.purgeable_count) + Double(vm.wire_count) + Double(vm.compressor_page_count)) * Double(getpagesize())
            memory = min(1, max(0, used / Double(ProcessInfo.processInfo.physicalMemory))); usedGB = used / 1_073_741_824
        }
        var list: UnsafeMutablePointer<ifaddrs>?, d: UInt64 = 0, u: UInt64 = 0
        if getifaddrs(&list) == 0 {
            var at = list
            while let i = at {
                if i.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), String(cString: i.pointee.ifa_name).hasPrefix("en"), let p = i.pointee.ifa_data {
                    let data = p.assumingMemoryBound(to: if_data.self).pointee
                    d += UInt64(data.ifi_ibytes); u += UInt64(data.ifi_obytes)
                }
                at = i.pointee.ifa_next
            }
            freeifaddrs(list)
        }
        if let last = bytes, d >= last.down, u >= last.up {
            let s = max(0.1, Date.now.timeIntervalSince(last.at))
            down = Double(d - last.down) / s; up = Double(u - last.up) / s
        }
        bytes = (d, u, .now)
        let steps = (cpu: (cpu * 100).rounded() / 100, memory: (memory * 100).rounded() / 100)
        if steps.cpu != restingCPU { restingCPU = steps.cpu }
        if steps.memory != restingMemory { restingMemory = steps.memory }
        cpuHistory.removeFirst(); cpuHistory.append(cpu)
        netHistory.removeFirst(); netHistory.append(down)
    }

    private func demo() {
        restingCPU = 0.35; restingMemory = 0.7; cpu = 0.37; memory = 0.68; usedGB = 5.4; down = 2_400_000; up = 180_000; disk = 0.61; freeGB = 194
        cpuHistory = Self.wave(0.3, 0.16, 3, 0.08, 1.7)
        netHistory = Self.wave(1, 0.7, 4, 0.3, 2.1)
    }
    private static func wave(_ mid: Double, _ a: Double, _ slow: Double, _ b: Double, _ fast: Double) -> [Double] {
        (0..<40).map { i -> Double in
            let x = Double(i)
            return mid + a * sin(x / slow) + b * sin(x * fast)
        }
    }

    static func rate(_ b: Double) -> String { b < 1000 ? "0 KB/s" : b < 1e6 ? "\(Int(b / 1000)) KB/s" : String(format: "%.1f MB/s", b / 1e6) }
}
