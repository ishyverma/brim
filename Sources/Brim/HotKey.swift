import AppKit
import BrimCore
import Carbon.HIToolbox

/// System-wide shortcuts through the one API that needs no permission.
enum HotKey {
    enum Choice: String, CaseIterable, Identifiable {
        case shiftCommandSpace, optionSpace, controlSpace, commandSpace
        var id: String { rawValue }
        var label: String {
            switch self { case .shiftCommandSpace: "⇧⌘Space"; case .optionSpace: "⌥Space"; case .controlSpace: "⌃Space"; case .commandSpace: "⌘Space" }
        }
        var modifiers: Int {
            switch self { case .shiftCommandSpace: shiftKey | cmdKey; case .optionSpace: optionKey; case .controlSpace: controlKey; case .commandSpace: cmdKey }
        }
        private var flags: Int {
            switch self {
            case .shiftCommandSpace: 0x120000
            case .optionSpace: 0x80000
            case .controlSpace: 0x40000
            case .commandSpace: 0x100000
            }
        }
        /// macOS keeps its own shortcuts for itself, so say when a choice would do nothing.
        var takenByMac: Bool {
            guard let all = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys") else { return self == .commandSpace }
            return all.contains { _, v in
                guard let v = v as? [String: Any], v["enabled"] as? Bool == true, let p = (v["value"] as? [String: Any])?["parameters"] as? [Int], p.count == 3 else { return false }
                return p[1] == kVK_Space && p[2] == flags
            }
        }
    }

    private static var search: EventHotKeyRef?
    private static let signature: OSType = 0x4252_494D // BRIM

    static func install() {
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let pressed = id.id
            MainActor.assumeIsolated {
                switch pressed {
                case 1: Island.shared.toggleSearch()
                case 2: Switcher.shared.step(1)
                case 3: Switcher.shared.step(-1)
                case 4: Panel.shared.startKeys()
                case 5: Island.shared.toggleClips()
                case 6: Crown.shared.toggleKeys()
                case 20...25: if let k = Crown.Key(rawValue: Int(pressed) - 20) { Crown.shared.key(k) }
                default: HotKey.move(pressed)
                }
            }
            return noErr
        }, 1, &kind, nil, nil)
        register(kVK_Tab, optionKey, 2)
        register(kVK_Tab, optionKey | shiftKey, 3)
        register(kVK_ANSI_B, optionKey | controlKey, 4)
        register(kVK_ANSI_V, optionKey | controlKey, 5)
        register(kVK_ANSI_M, optionKey | controlKey, 6)
        setSearch()
        setWindows()
    }

    private static let windows: [(id: UInt32, key: Int, place: Place)] = [(10, kVK_LeftArrow, .left), (11, kVK_RightArrow, .right), (12, kVK_UpArrow, .top), (13, kVK_DownArrow, .bottom), (14, kVK_Return, .fill), (15, kVK_ANSI_C, .centre)]
    private static var held: [EventHotKeyRef] = []
    private static func move(_ id: UInt32) { if let w = windows.first(where: { $0.id == id }) { Arrange.put(w.place) } }
    static func setWindows() {
        guard !Demo.isOn else { return }
        held.forEach { UnregisterEventHotKey($0) }
        held = Prefs.shared.windowKeys ? windows.compactMap { register($0.key, optionKey | controlKey, $0.id) } : []
    }

    /// Arrows, Return and Escape belong to an open menu, and to nobody else for that long. The app underneath keeps the
    /// keyboard, so what its menus do still happens to the window you were in.
    private static var lent: [EventHotKeyRef] = []
    static func menuKeys(_ on: Bool) {
        lent.forEach { UnregisterEventHotKey($0) }
        lent = []
        guard on, !Demo.isOn else { return }
        let keys = Crown.shared.tab == nil ? [(kVK_UpArrow, 20), (kVK_DownArrow, 21), (kVK_LeftArrow, 22), (kVK_RightArrow, 23), (kVK_Return, 24), (kVK_Escape, 25)] : [(kVK_Escape, 25)]
        lent = keys.compactMap { register($0.0, 0, UInt32($0.1)) }
    }

    static func setSearch() {
        if let search { UnregisterEventHotKey(search) }
        search = register(kVK_Space, Prefs.shared.searchKey.modifiers, 1)
    }

    @discardableResult private static func register(_ key: Int, _ modifiers: Int, _ id: UInt32) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(key), UInt32(modifiers), EventHotKeyID(signature: signature, id: id), GetApplicationEventTarget(), 0, &ref)
        return ref
    }
}
