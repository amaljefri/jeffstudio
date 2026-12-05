import Accelerate
import AVFoundation
import AudioToolbox
import Combine
import Foundation
import os

/// Lock-protected stereo ring buffer used to hand audio from the main engine to the monitor engine.
final class Ring {
    private var buf: [Float]
    private let cap: Int
    private var w = 0, r = 0, count = 0
    private var primed = false
    private let lock: UnsafeMutablePointer<os_unfair_lock>
    var rate: Double = 48000

    init() {
        cap = 192_000 * 2
        buf = [Float](repeating: 0, count: cap)
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
    }

    deinit { lock.deallocate() }

    func clear() {
        os_unfair_lock_lock(lock); w = 0; r = 0; count = 0; primed = false; os_unfair_lock_unlock(lock)
    }

    func write(_ b: AVAudioPCMBuffer) {
        guard let ch = b.floatChannelData else { return }
        let n = Int(b.frameLength), c = Int(b.format.channelCount)
        guard n > 0, c > 0 else { return }
        let inter = b.format.isInterleaved
        os_unfair_lock_lock(lock)
        for i in 0..<n {
            let l: Float, rr: Float
            if inter { l = ch[0][i * c]; rr = c > 1 ? ch[0][i * c + 1] : l } else { l = ch[0][i]; rr = c > 1 ? ch[1][i] : l }
            buf[w] = l; buf[w + 1] = rr
            w = (w + 2) % cap
            if count < cap { count += 2 } else { r = (r + 2) % cap }
        }
        // keep latency bounded (~0.3 s)
        let maxCount = Int(rate * 0.3) * 2
        if count > maxCount { let drop = count - maxCount; r = (r + drop) % cap; count -= drop }
        os_unfair_lock_unlock(lock)
    }

    /// Adds up to n frames into l/r. Called on the real-time thread.
    func readAdd(_ l: UnsafeMutablePointer<Float>, _ rp: UnsafeMutablePointer<Float>, _ n: Int, gain: Float) {
        guard os_unfair_lock_trylock(lock) else { return }
        if !primed && count >= Int(rate * 0.12) * 2 { primed = true }
        if primed {
            var i = 0
            while i < n && count >= 2 {
                l[i] += buf[r] * gain; rp[i] += buf[r + 1] * gain
                r = (r + 2) % cap; count -= 2; i += 1
            }
            if count < 2 { primed = false }
        }
        os_unfair_lock_unlock(lock)
    }
}

/// All the nodes of one engine run. A fresh graph is built on every (re)start.
final class Graph {
    let engine = AVAudioEngine()
    let micEQ = AVAudioUnitEQ(numberOfBands: 4)
    let dyn = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_DynamicsProcessor,
        componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    let pitch = AVAudioUnitTimePitch()
    let dist = AVAudioUnitDistortion()
    let eq = AVAudioUnitEQ(numberOfBands: 5)
    let delay = AVAudioUnitDelay()
    let reverb = AVAudioUnitReverb()
    let voiceMix = AVAudioMixerNode()
    let soundMix = AVAudioMixerNode()
    let players: [AVAudioPlayerNode] = (0..<10).map { _ in AVAudioPlayerNode() }
    var hasInput = false
    var reverbPreset = -1
}

/// Second engine that plays the voice + reactions to the user's own speakers while the main engine feeds BlackHole.
final class Monitor {
    let voice = Ring()
    let sounds = Ring()
    var voiceGain: Float = 0
    private var engine: AVAudioEngine?

    func start(rate: Double, deviceUID: String) {
        stop()
        voice.rate = rate; sounds.rate = rate
        voice.clear(); sounds.clear()
        let e = AVAudioEngine()
        if let id = AudioDevices.id(uid: deviceUID) { AudioDevices.setDevice(e.outputNode.audioUnit, id) }
        let fmt = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        let src = AVAudioSourceNode(format: fmt) { [unowned self] _, _, frames, abl -> OSStatus in
            let list = UnsafeMutableAudioBufferListPointer(abl)
            let n = Int(frames)
            guard let l0 = list[0].mData else { return noErr }
            let l = l0.assumingMemoryBound(to: Float.self)
            let r = (list.count > 1 ? list[1].mData : l0)!.assumingMemoryBound(to: Float.self)
            for i in 0..<n { l[i] = 0; r[i] = 0 }
            self.voice.readAdd(l, r, n, gain: self.voiceGain)
            self.sounds.readAdd(l, r, n, gain: 1)
            return noErr
        }
        e.attach(src)
        e.connect(src, to: e.mainMixerNode, format: fmt)
        do { try e.start(); engine = e } catch { NSLog("JeffStudio monitor: \(error)") }
    }

    func stop() {
        engine?.stop()
        engine = nil
    }

    var running: Bool { engine != nil }
}

final class VoiceEngine: ObservableObject {
    static let shared = VoiceEngine()

    @Published var running = false
    @Published var level: Float = 0
    @Published var status = ""

    private var g: Graph?
    private let monitor = Monitor()
    private var subs = Set<AnyCancellable>()
    private var nextPlayer = 0
    private var lastLevelPush = Date.distantPast
    private var restartKey = ""
    private var micAllowed = false

    private var s: AppSettings { AppSettings.shared }

    func boot(micAllowed: Bool) {
        self.micAllowed = micAllowed
        start()
        s.objectWillChange
            .debounce(for: .milliseconds(60), scheduler: RunLoop.main)
            .sink { [weak self] in self?.settingsChanged() }
            .store(in: &subs)
        NotificationCenter.default.publisher(for: .AVAudioEngineConfigurationChange)
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.start() }
            .store(in: &subs)
    }

    private func key() -> String {
        "\(s.inputUID)|\(s.outputUID)|\(s.monitorUID)|\(s.mic.noise)"
    }

    /// True when the main output goes to a separate device (e.g. BlackHole) and the user listens elsewhere.
    private var virtualMode: Bool {
        guard !s.outputUID.isEmpty else { return false }
        let mon = s.monitorUID.isEmpty ? (AudioDevices.defaultOutputUID() ?? "") : s.monitorUID
        return mon != s.outputUID
    }

    private func settingsChanged() {
        if key() != restartKey { start(); return }
        applyAll()
    }

    func stop() {
        monitor.stop()
        if let g {
            g.voiceMix.removeTap(onBus: 0)
            g.soundMix.removeTap(onBus: 0)
            if g.hasInput { g.dyn.removeTap(onBus: 0) }
            g.engine.stop()
        }
        g = nil
        running = false
    }

    func start() {
        stop()
        restartKey = key()
        let g = Graph()
        let e = g.engine

        if !s.outputUID.isEmpty, let id = AudioDevices.id(uid: s.outputUID) {
            AudioDevices.setDevice(e.outputNode.audioUnit, id)
        }

        var inFmt: AVAudioFormat?
        if micAllowed || AVCaptureDevice.authorizationStatus(for: .audio) == .authorized {
            if let id = AudioDevices.id(uid: s.inputUID) { AudioDevices.setDevice(e.inputNode.audioUnit, id) }
            if s.mic.noise {
                do {
                    try e.inputNode.setVoiceProcessingEnabled(true)
                } catch { NSLog("JeffStudio: voice processing unavailable: \(error)") }
            }
            let f = e.inputNode.outputFormat(forBus: 0)
            if f.sampleRate > 0 && f.channelCount > 0 { inFmt = f }
        }

        let outRate = e.outputNode.outputFormat(forBus: 0).sampleRate
        let rate = inFmt?.sampleRate ?? (outRate > 0 ? outRate : 48000)
        let stereo = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!

        for n in [g.micEQ, g.dyn, g.pitch, g.dist, g.eq, g.delay, g.reverb, g.voiceMix, g.soundMix] as [AVAudioNode] { e.attach(n) }
        g.players.forEach { e.attach($0) }

        if let inFmt {
            g.hasInput = true
            e.connect(e.inputNode, to: g.micEQ, format: inFmt)
            e.connect(g.micEQ, to: g.dyn, format: inFmt)
            e.connect(g.dyn, to: g.pitch, format: inFmt)
            e.connect(g.pitch, to: g.dist, format: inFmt)
            e.connect(g.dist, to: g.eq, format: inFmt)
            e.connect(g.eq, to: g.delay, format: inFmt)
            e.connect(g.delay, to: g.reverb, format: inFmt)
            e.connect(g.reverb, to: g.voiceMix, format: inFmt)
        }
        e.connect(g.voiceMix, to: e.mainMixerNode, format: stereo)
        for p in g.players { e.connect(p, to: g.soundMix, format: Synth.format) }
        e.connect(g.soundMix, to: e.mainMixerNode, format: stereo)

        // taps: mic level + feeding the monitor engine
        if g.hasInput {
            g.dyn.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] b, _ in self?.meter(b) }
        }
        g.voiceMix.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] b, _ in self?.monitor.voice.write(b) }
        g.soundMix.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] b, _ in self?.monitor.sounds.write(b) }

        self.g = g
        applyAll()
        e.prepare()
        do {
            try e.start()
            running = true
            status = g.hasInput ? L.t("الصوت يعمل") : (micAllowed ? L.t("لم يتم العثور على ميكروفون") : L.t("لا يوجد إذن للميكروفون"))
        } catch {
            running = false
            status = L.t("تعذّر تشغيل الصوت") + " (\(error.localizedDescription))"
            NSLog("JeffStudio engine: \(error)")
        }
        if virtualMode { monitor.start(rate: rate, deviceUID: s.monitorUID) }
        applyAll()
    }

    private func meter(_ b: AVAudioPCMBuffer) {
        guard let ch = b.floatChannelData, b.frameLength > 0 else { return }
        var rms: Float = 0
        vDSP_rmsqv(ch[0], 1, &rms, vDSP_Length(b.frameLength))
        let now = Date()
        guard now.timeIntervalSince(lastLevelPush) > 0.05 else { return }
        lastLevelPush = now
        let v = min(1, max(0, (20 * log10(max(rms, 1e-6)) + 60) / 60))
        DispatchQueue.main.async { self.level = v }
    }

    // MARK: - Parameters

    private func setParam(_ u: AVAudioUnit, _ id: AudioUnitParameterID, _ v: Double) {
        AudioUnitSetParameter(u.audioUnit, id, kAudioUnitScope_Global, 0, AudioUnitParameterValue(v), 0)
    }

    func applyAll() {
        guard let g else { return }
        applyMic(s.mic, g)
        applyVoice(s.voiceOn ? s.custom : VoiceParams(), g)
        g.soundMix.outputVolume = Float(s.soundVolume)
        if virtualMode {
            g.voiceMix.outputVolume = 1
            monitor.voiceGain = s.hearSelf ? 1 : 0
        } else {
            // output goes to the user's own speakers: only play the voice there if they want to hear it
            g.voiceMix.outputVolume = s.hearSelf ? 1 : 0
            monitor.voiceGain = 0
        }
    }

    private func applyMic(_ m: MicParams, _ g: Graph) {
        let b = g.micEQ.bands
        b[0].filterType = .highPass; b[0].frequency = 85; b[0].bypass = !m.lowCut
        b[1].filterType = .lowShelf; b[1].frequency = 120; b[1].gain = Float(m.bass); b[1].bypass = m.bass == 0
        b[2].filterType = .parametric; b[2].frequency = 2000; b[2].bandwidth = 1.5; b[2].gain = Float(m.mid); b[2].bypass = m.mid == 0
        b[3].filterType = .highShelf; b[3].frequency = 6000; b[3].gain = Float(m.treble); b[3].bypass = m.treble == 0

        // AUDynamicsProcessor: 0 threshold, 1 headroom, 2 expansion ratio, 3 expansion threshold, 4 attack, 5 release, 6 overall gain
        setParam(g.dyn, 0, m.comp ? m.compDb : 20)
        setParam(g.dyn, 1, m.comp ? 6 : 40)
        setParam(g.dyn, 2, m.gate ? 30 : 1)
        setParam(g.dyn, 3, m.gate ? m.gateDb : -100)
        setParam(g.dyn, 4, 0.002)
        setParam(g.dyn, 5, 0.12)
        setParam(g.dyn, 6, m.makeup)
        g.dyn.bypass = !m.comp && !m.gate && m.makeup == 0
    }

    private func applyVoice(_ v0: VoiceParams, _ g: Graph) {
        var v = v0
        if v.robot { v.ringHz = max(v.ringHz, 55); v.ringMix = max(v.ringMix, 70); v.chorus = max(v.chorus, 45) }
        if v.whisper { v.lowCut = max(v.lowCut, 700); v.crush = max(v.crush, 18); v.treble += 4 }

        g.pitch.pitch = Float(v.pitch * 100)
        g.pitch.bypass = v.pitch == 0

        let b = g.eq.bands
        b[0].filterType = .highPass; b[0].frequency = Float(max(20, v.lowCut)); b[0].bypass = v.lowCut <= 20
        b[1].filterType = .lowShelf; b[1].frequency = 150; b[1].gain = Float(v.bass); b[1].bypass = v.bass == 0
        b[2].filterType = .parametric; b[2].frequency = 1200; b[2].bandwidth = 1; b[2].gain = Float(v.mid); b[2].bypass = v.mid == 0
        b[3].filterType = .highShelf; b[3].frequency = 5000; b[3].gain = Float(v.treble); b[3].bypass = v.treble == 0
        b[4].filterType = .lowPass; b[4].frequency = Float(v.highCut > 0 ? v.highCut : 20000); b[4].bypass = v.highCut <= 0 || v.highCut >= 19000
        let vol = max(0.01, v.volume / 100)
        g.eq.globalGain = s.micMuted ? -96 : Float(max(-96, min(24, 20 * log10(vol))))
        g.eq.bypass = false

        g.delay.delayTime = v.echoMs / 1000
        g.delay.feedback = Float(v.echoFb)
        g.delay.lowPassCutoff = 9000
        g.delay.wetDryMix = Float(v.echoMix)
        g.delay.bypass = v.echoMix <= 0 || v.echoMs <= 0

        let preset: AVAudioUnitReverbPreset = v.reverb < 30 ? .mediumRoom : (v.reverb < 60 ? .largeHall : .cathedral)
        if g.reverbPreset != preset.rawValue { g.reverb.loadFactoryPreset(preset); g.reverbPreset = preset.rawValue }
        g.reverb.wetDryMix = Float(v.reverb)
        g.reverb.bypass = v.reverb <= 0

        // Apple Distortion AU raw parameters:
        // 0 delay ms, 1 decay, 2 delay mix, 3 decimation, 4 rounding, 5 decimation mix, 6 linear, 7 squared, 8 cubic,
        // 9 polynomial mix, 10 ring freq1, 11 ring freq2, 12 ring balance, 13 ring mix, 14 soft-clip gain, 15 final mix
        let active = v.dist > 0 || v.crush > 0 || (v.ringHz > 0 && v.ringMix > 0) || v.chorus > 0
        g.dist.bypass = !active
        if active {
            setParam(g.dist, 0, v.chorus > 0 ? 14 : 0.1)
            setParam(g.dist, 1, v.robot ? 20 : 4)
            setParam(g.dist, 2, v.chorus * 0.6)
            setParam(g.dist, 3, v.crush)
            setParam(g.dist, 4, v.crush * 0.5)
            setParam(g.dist, 5, v.crush)
            setParam(g.dist, 6, 1)
            setParam(g.dist, 7, v.dist / 10)
            setParam(g.dist, 8, v.dist / 8)
            setParam(g.dist, 9, v.dist)
            setParam(g.dist, 10, max(0.5, v.ringHz))
            setParam(g.dist, 11, max(0.5, v.ringHz))
            setParam(g.dist, 12, 50)
            setParam(g.dist, 13, v.ringHz > 0 ? v.ringMix : 0)
            setParam(g.dist, 14, -6)
            setParam(g.dist, 15, 100)
        }
    }

    // MARK: - Soundboard

    func play(_ item: SoundItem) {
        if g == nil { start() }
        guard let g, running, let buf = Synth.buffer(for: item) else { return }
        let p = g.players[nextPlayer % g.players.count]
        nextPlayer += 1
        p.stop()
        p.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        p.play()
    }

    func stopSounds() {
        g?.players.forEach { $0.stop() }
    }
}
