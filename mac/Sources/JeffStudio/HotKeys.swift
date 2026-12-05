import AppKit
import Carbon

/// System-wide hotkeys through Carbon's RegisterEventHotKey (no Accessibility permission needed).
final class HotKeys {
    static let shared = HotKeys()
    private var refs: [EventHotKeyRef] = []
    fileprivate var actions: [UInt32: () -> Void] = [:]
    private var handler: EventHandlerRef?
    private var nextId: UInt32 = 1

    func install() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            let st = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                       nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            guard st == noErr else { return st }
            let id = hk.id
            DispatchQueue.main.async { HotKeys.shared.actions[id]?() }
            return noErr
        }, 1, &spec, nil, &handler)
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        actions.removeAll()
    }

    func register(_ k: HotKey, _ action: @escaping () -> Void) {
        let id = nextId
        nextId += 1
        var ref: EventHotKeyRef?
        let hid = EventHotKeyID(signature: OSType(0x4A46_5354), id: id)   // 'JFST'
        if RegisterEventHotKey(k.keyCode, k.mods, hid, GetEventDispatcherTarget(), 0, &ref) == noErr, let ref {
            refs.append(ref)
            actions[id] = action
        }
    }

    // MARK: - Helpers for the key recorder

    static func carbonMods(_ f: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if f.contains(.command) { m |= UInt32(cmdKey) }
        if f.contains(.shift) { m |= UInt32(shiftKey) }
        if f.contains(.option) { m |= UInt32(optionKey) }
        if f.contains(.control) { m |= UInt32(controlKey) }
        return m
    }

    static let fKeys: [UInt16: String] = [122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
                                          101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15"]

    static func label(_ e: NSEvent) -> String {
        var s = ""
        let f = e.modifierFlags
        if f.contains(.control) { s += "⌃" }
        if f.contains(.option) { s += "⌥" }
        if f.contains(.shift) { s += "⇧" }
        if f.contains(.command) { s += "⌘" }
        if let fk = fKeys[e.keyCode] { return s + fk }
        let special: [UInt16: String] = [49: "Space", 36: "↩", 48: "⇥", 123: "←", 124: "→", 125: "↓", 126: "↑"]
        if let sp = special[e.keyCode] { return s + sp }
        return s + (e.charactersIgnoringModifiers ?? "?").uppercased()
    }
}

/// Things a hotkey (or the menu bar) can do.
enum Actions {
    static let global: [(id: String, title: String)] = [
        ("voice", "تشغيل/إيقاف مغيّر الصوت"),
        ("mute", "كتم المايك"),
        ("rec", "تسجيل الشاشة"),
        ("moment", "حفظ آخر لحظة"),
        ("shot", "لقطة شاشة"),
        ("stopsounds", "إيقاف كل الأصوات"),
    ]

    static func registerAll() {
        let s = AppSettings.shared
        HotKeys.shared.unregisterAll()
        for (id, k) in s.hotkeys { HotKeys.shared.register(k) { run(id) } }
    }

    static func run(_ id: String) {
        let s = AppSettings.shared
        switch id {
        case "voice": s.voiceOn.toggle()
        case "mute":
            s.micMuted.toggle()
            if s.micMuted { Toast.shared.show(L.t("المايك مكتوم")) }
        case "rec": ScreenCapture.shared.toggleRecording()
        case "moment": ScreenCapture.shared.saveMoment()
        case "shot": ScreenCapture.shared.screenshot()
        case "stopsounds": VoiceEngine.shared.stopSounds()
        default:
            if id.hasPrefix("sound:") {
                let sid = String(id.dropFirst(6))
                if let item = s.allSounds.first(where: { $0.id == sid }) { VoiceEngine.shared.play(item) }
            }
        }
    }
}
