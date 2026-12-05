import AppKit
import Foundation

/// All user settings, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    @Published var lang: AppLang { didSet { L.lang = lang; d.set(lang.rawValue, forKey: "lang") } }
    @Published var theme: Int { didSet { d.set(theme, forKey: "theme"); applyTheme() } }   // 0 system, 1 light, 2 dark
    @Published var clickSound: Bool { didSet { d.set(clickSound, forKey: "click") } }

    @Published var inputUID: String { didSet { d.set(inputUID, forKey: "inputUID") } }
    @Published var outputUID: String { didSet { d.set(outputUID, forKey: "outputUID") } }
    @Published var monitorUID: String { didSet { d.set(monitorUID, forKey: "monitorUID") } }

    @Published var voiceOn: Bool { didSet { d.set(voiceOn, forKey: "voiceOn") } }
    @Published var hearSelf: Bool { didSet { d.set(hearSelf, forKey: "hearSelf") } }
    @Published var micMuted = false
    @Published var voiceId: String { didSet { d.set(voiceId, forKey: "voiceId") } }
    @Published var custom: VoiceParams { didSet { store("custom", custom) } }
    @Published var customVoices: [CustomVoice] { didSet { store("customVoices", customVoices) } }
    @Published var mic: MicParams { didSet { store("mic", mic) } }

    @Published var soundVolume: Double { didSet { d.set(soundVolume, forKey: "soundVolume") } }
    @Published var userSounds: [SoundItem] { didSet { store("userSounds", userSounds) } }
    @Published var hotkeys: [String: HotKey] { didSet { store("hotkeys", hotkeys) } }

    @Published var appMix: [String: AppMix] { didSet { store("appMix", appMix) } }
    @Published var channelVol: [Double] { didSet { store("channelVol", channelVol) } }
    @Published var channelMute: [Bool] { didSet { store("channelMute", channelMute) } }

    @Published var replaySeconds: Int { didSet { d.set(replaySeconds, forKey: "replaySeconds") } }

    private init() {
        let d = UserDefaults.standard
        func load<T: Decodable>(_ k: String, _ def: T) -> T {
            guard let data = d.data(forKey: k), let v = try? JSONDecoder().decode(T.self, from: data) else { return def }
            return v
        }
        lang = AppLang(rawValue: d.string(forKey: "lang") ?? "ar") ?? .ar
        theme = d.object(forKey: "theme") as? Int ?? 0
        clickSound = d.object(forKey: "click") as? Bool ?? true
        inputUID = d.string(forKey: "inputUID") ?? ""
        outputUID = d.string(forKey: "outputUID") ?? ""
        monitorUID = d.string(forKey: "monitorUID") ?? ""
        voiceOn = d.object(forKey: "voiceOn") as? Bool ?? true
        hearSelf = d.object(forKey: "hearSelf") as? Bool ?? false
        voiceId = d.string(forKey: "voiceId") ?? "normal"
        custom = load("custom", VoiceParams())
        customVoices = load("customVoices", [])
        mic = load("mic", MicParams())
        soundVolume = d.object(forKey: "soundVolume") as? Double ?? 0.8
        userSounds = load("userSounds", [])
        hotkeys = load("hotkeys", [
            "voice": HotKey(keyCode: 9, mods: 6144, label: "⌃⌥V"),
            "mute": HotKey(keyCode: 7, mods: 6144, label: "⌃⌥X"),
            "rec": HotKey(keyCode: 15, mods: 6144, label: "⌃⌥R"),
            "moment": HotKey(keyCode: 46, mods: 6144, label: "⌃⌥M"),
            "shot": HotKey(keyCode: 1, mods: 6144, label: "⌃⌥S"),
        ])
        appMix = load("appMix", [:])
        channelVol = load("channelVol", [1, 1, 1, 1])
        channelMute = load("channelMute", [false, false, false, false])
        replaySeconds = d.object(forKey: "replaySeconds") as? Int ?? 30
        L.lang = lang
    }

    private func store<T: Encodable>(_ k: String, _ v: T) {
        d.set(try? JSONEncoder().encode(v), forKey: k)
    }

    func applyTheme() {
        switch theme {
        case 1: NSApp?.appearance = NSAppearance(named: .aqua)
        case 2: NSApp?.appearance = NSAppearance(named: .darkAqua)
        default: NSApp?.appearance = nil
        }
    }

    var allVoices: [Voice] {
        Catalog.voices + customVoices.map { Voice(id: $0.id, icon: "⭐", name: $0.name, cat: "أصواتي", params: $0.params, custom: true) }
    }

    var allSounds: [SoundItem] { Catalog.sounds + userSounds }

    func pick(_ v: Voice) {
        voiceId = v.id
        custom = v.params
        voiceOn = true
    }

    var currentVoice: Voice? { allVoices.first { $0.id == voiceId } }

    /// Click feedback for buttons (the "click sound" setting).
    func click() {
        guard clickSound else { return }
        let s = NSSound(named: NSSound.Name("Tink"))
        s?.volume = 0.25
        s?.play()
    }
}
