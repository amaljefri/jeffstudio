import Accelerate
import AppKit
import AudioToolbox
import CoreAudio
import Foundation

struct AudioApp: Identifiable, Equatable {
    let id: String          // bundle id, or "pid:<n>"
    let object: AudioObjectID
    let pid: pid_t
    let name: String
    let playing: Bool
    static func == (a: AudioApp, b: AudioApp) -> Bool { a.id == b.id && a.object == b.object && a.playing == b.playing && a.name == b.name }
}

/// One tapped app: the app's own output is muted by the tap and replayed at our gain
/// through a private aggregate device (default output + process tap).
@available(macOS 14.4, *)
final class AppTap {
    private(set) var tapID = AudioObjectID(kAudioObjectUnknown)
    private(set) var aggID = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let gainPtr: UnsafeMutablePointer<Float>
    private let queue = DispatchQueue(label: "jeff.tap", qos: .userInteractive)

    var gain: Float {
        get { gainPtr.pointee }
        set { gainPtr.pointee = newValue }
    }

    init?(process: AudioObjectID, outputUID: String, gain: Float) {
        gainPtr = .allocate(capacity: 1)
        gainPtr.initialize(to: gain)

        let desc = CATapDescription(stereoMixdownOfProcesses: [process])
        desc.uuid = UUID()
        desc.muteBehavior = CATapMuteBehavior.mutedWhenTapped
        desc.isPrivate = true
        desc.name = "JeffStudio tap"
        var tap = AudioObjectID(kAudioObjectUnknown)
        guard AudioHardwareCreateProcessTap(desc, &tap) == noErr else { return nil }
        tapID = tap

        let dict: [String: Any] = [
            kAudioAggregateDeviceNameKey: "JeffStudio-\(process)",
            kAudioAggregateDeviceUIDKey: "JeffStudio-" + UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: desc.uuid.uuidString]],
        ]
        var agg = AudioObjectID(kAudioObjectUnknown)
        guard AudioHardwareCreateAggregateDevice(dict as CFDictionary, &agg) == noErr else {
            destroy(); return nil
        }
        aggID = agg

        let g = gainPtr
        var procID: AudioDeviceIOProcID?
        let st = AudioDeviceCreateIOProcIDWithBlock(&procID, agg, queue) { _, inData, _, outData, _ in
            let ins = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
            let outs = UnsafeMutableAudioBufferListPointer(outData)
            var gain = g.pointee
            for i in 0..<outs.count {
                guard let o = outs[i].mData else { continue }
                let ob = Int(outs[i].mDataByteSize)
                if i < ins.count, let src = ins[i].mData {
                    let n = min(ob, Int(ins[i].mDataByteSize)) / MemoryLayout<Float>.size
                    vDSP_vsmul(src.assumingMemoryBound(to: Float.self), 1, &gain, o.assumingMemoryBound(to: Float.self), 1, vDSP_Length(n))
                    if n * 4 < ob { memset(o + n * 4, 0, ob - n * 4) }
                } else {
                    memset(o, 0, ob)
                }
            }
        }
        guard st == noErr, let procID else { destroy(); return nil }
        proc = procID
        if AudioDeviceStart(agg, procID) != noErr { destroy(); return nil }
    }

    func destroy() {
        if let proc {
            AudioDeviceStop(aggID, proc)
            AudioDeviceDestroyIOProcID(aggID, proc)
        }
        proc = nil
        if aggID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggID); aggID = AudioObjectID(kAudioObjectUnknown) }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID); tapID = AudioObjectID(kAudioObjectUnknown) }
    }

    deinit {
        destroy()
        gainPtr.deallocate()
    }
}

/// Per-app volume with Game / Chat / Media / Aux channels (macOS 14.4+).
final class AppMixer: ObservableObject {
    static let shared = AppMixer()
    static let channels = ["الألعاب", "الدردشة", "الوسائط", "إضافي"]
    static let channelIcons = ["gamecontroller.fill", "bubble.left.and.bubble.right.fill", "play.rectangle.fill", "square.stack.3d.up.fill"]

    @Published var apps: [AudioApp] = []
    let supported: Bool
    private var taps: [AudioObjectID: AnyObject] = [:]
    private var timer: Timer?
    private var outputUID = ""

    init() {
        if #available(macOS 14.4, *) { supported = true } else { supported = false }
    }

    func start() {
        guard supported else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        guard #available(macOS 14.4, *) else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        var list: [AudioApp] = []
        for obj in CA.ids(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList) {
            guard let pid = CA.i32(obj, kAudioProcessPropertyPID), pid != me else { continue }
            let playing = (CA.u32(obj, kAudioProcessPropertyIsRunningOutput) ?? 0) != 0
            let running = NSRunningApplication(processIdentifier: pid)
            let bundle = CA.string(obj, kAudioProcessPropertyBundleID) ?? running?.bundleIdentifier ?? ""
            // keep apps with a UI, or anything currently playing
            guard playing || running?.activationPolicy == .regular else { continue }
            let name = running?.localizedName ?? (bundle.isEmpty ? "PID \(pid)" : bundle.components(separatedBy: ".").last ?? bundle)
            list.append(AudioApp(id: bundle.isEmpty ? "pid:\(pid)" : bundle, object: obj, pid: pid, name: name, playing: playing))
        }
        // merge helper processes of one app (e.g. browsers) by id; prefer the playing one
        var seen: [String: AudioApp] = [:]
        for a in list { if let old = seen[a.id], old.playing && !a.playing { continue }; seen[a.id] = a }
        let merged = seen.values.sorted { ($0.playing ? 0 : 1, $0.name) < ($1.playing ? 0 : 1, $1.name) }
        if merged != apps { apps = merged }

        // output device changed → rebuild taps
        let out = AudioDevices.defaultOutputUID() ?? ""
        if out != outputUID { outputUID = out; removeAll() }
        applyAll()
    }

    static func guessChannel(_ id: String) -> Int {
        let s = id.lowercased()
        let chat = ["discord", "slack", "zoom", "teams", "skype", "whatsapp", "telegram", "facetime", "signal", "messenger"]
        let media = ["spotify", "music", "tv", "chrome", "safari", "firefox", "vlc", "iina", "podcasts", "edge", "arc", "brave", "opera", "quicktime"]
        let game = ["steam", "epic", "minecraft", "roblox", "battle", "riot", "game", "unity", "unreal", "league", "valorant", "crossover", "whisky"]
        if chat.contains(where: { s.contains($0) }) { return 1 }
        if game.contains(where: { s.contains($0) }) { return 0 }
        if media.contains(where: { s.contains($0) }) { return 2 }
        return 3
    }

    func mix(for app: AudioApp) -> AppMix {
        AppSettings.shared.appMix[app.id] ?? AppMix(channel: Self.guessChannel(app.id), volume: 1, muted: false)
    }

    func setMix(_ m: AppMix, for app: AudioApp) {
        AppSettings.shared.appMix[app.id] = m
        applyAll()
    }

    func gain(for app: AudioApp) -> Float {
        let s = AppSettings.shared
        let m = mix(for: app)
        let ch = max(0, min(3, m.channel))
        if m.muted || s.channelMute[ch] { return 0 }
        return Float(m.volume * s.channelVol[ch])
    }

    func applyAll() {
        guard #available(macOS 14.4, *), !outputUID.isEmpty else { return }
        var live = Set<AudioObjectID>()
        for app in apps {
            let g = gain(for: app)
            live.insert(app.object)
            if abs(g - 1) < 0.001 {
                if let t = taps.removeValue(forKey: app.object) as? AppTap { t.destroy() }
                continue
            }
            if let t = taps[app.object] as? AppTap {
                t.gain = g
            } else if let t = AppTap(process: app.object, outputUID: outputUID, gain: g) {
                taps[app.object] = t
            }
        }
        for (obj, t) in taps where !live.contains(obj) {
            (t as? AppTap)?.destroy()
            taps[obj] = nil
        }
    }

    func removeAll() {
        guard #available(macOS 14.4, *) else { return }
        for t in taps.values { (t as? AppTap)?.destroy() }
        taps.removeAll()
    }
}
