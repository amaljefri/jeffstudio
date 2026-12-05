import AVFoundation
import Foundation

/// Built-in reaction sounds are synthesized, so the app ships without audio files.
enum Synth {
    static let rate = 48000.0
    static let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!

    private static var cache: [String: AVAudioPCMBuffer] = [:]

    static func buffer(for item: SoundItem) -> AVAudioPCMBuffer? {
        if let b = cache[item.id] { return b }
        let b: AVAudioPCMBuffer?
        if let f = item.file { b = load(URL(fileURLWithPath: f)) } else { b = make(item.id) }
        if let b { cache[item.id] = b }
        return b
    }

    static func forget(_ id: String) { cache[id] = nil }

    // MARK: - File loading

    static func load(_ url: URL) -> AVAudioPCMBuffer? {
        guard let f = try? AVAudioFile(forReading: url), f.length > 0,
              let src = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)) else { return nil }
        do { try f.read(into: src) } catch { return nil }
        guard let conv = AVAudioConverter(from: f.processingFormat, to: format) else { return nil }
        if f.processingFormat.channelCount == 1 { conv.channelMap = [0, 0] }
        let cap = AVAudioFrameCount(Double(src.frameLength) * rate / f.processingFormat.sampleRate) + 4096
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: cap) else { return nil }
        var fed = false
        var err: NSError?
        conv.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return src
        }
        return err == nil && out.frameLength > 0 ? out : nil
    }

    // MARK: - Synthesis

    private static func render(_ seconds: Double, _ f: (Double) -> Double) -> AVAudioPCMBuffer {
        let n = AVAudioFrameCount(seconds * rate)
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n)!
        b.frameLength = n
        let l = b.floatChannelData![0], r = b.floatChannelData![1]
        for i in 0..<Int(n) {
            let t = Double(i) / rate
            var v = f(t)
            // short fades avoid clicks
            v *= min(1, t / 0.004) * min(1, (seconds - t) / 0.02)
            let s = Float(max(-1, min(1, v)))
            l[i] = s
            r[i] = s
        }
        return b
    }

    private static func frac(_ x: Double) -> Double { x - floor(x) }
    private static func sine(_ p: Double) -> Double { sin(2 * .pi * p) }
    private static func saw(_ p: Double) -> Double { 2 * frac(p) - 1 }
    private static func square(_ p: Double) -> Double { frac(p) < 0.5 ? 1 : -1 }
    private static func tri(_ p: Double) -> Double { 1 - 4 * abs(frac(p) - 0.5) }
    private static func noise() -> Double { Double.random(in: -1...1) }
    private static func dec(_ t: Double, _ k: Double) -> Double { exp(-t * k) }

    /// A sequence of notes: (start, frequency, length).
    private static func notes(_ list: [(Double, Double, Double)], wave: (Double) -> Double, total: Double, gain: Double = 0.4) -> AVAudioPCMBuffer {
        var phases = [Double](repeating: 0, count: list.count)
        return render(total) { t in
            var s = 0.0
            for (i, n) in list.enumerated() where t >= n.0 && t < n.0 + n.2 {
                phases[i] += n.1 / rate
                let lt = t - n.0
                s += wave(phases[i]) * min(1, lt / 0.01) * dec(lt, 3 / n.2)
            }
            return s * gain
        }
    }

    static func make(_ id: String) -> AVAudioPCMBuffer {
        switch id {
        case "b_airhorn":
            var p1 = 0.0, p2 = 0.0, p3 = 0.0
            return render(1.7) { t in
                p1 += 452 / rate; p2 += 568 / rate; p3 += 677 / rate
                let on = (t < 0.28 || (t > 0.38 && t < 0.62) || t > 0.75) ? 1.0 : 0.0
                return 0.22 * (saw(p1) + saw(p2) + saw(p3)) * on
            }
        case "b_rimshot":
            var p = 0.0, lp = 0.0
            return render(1.4) { t in
                func hit(_ at: Double, _ f: Double) -> Double {
                    guard t >= at else { return 0 }
                    let lt = t - at
                    return sine(lt * f) * dec(lt, 18) * 0.7
                }
                p += 1 / rate
                let cym = t > 0.42 ? noise() * dec(t - 0.42, 3.5) * 0.35 : 0
                lp += 0.6 * (cym - lp)
                return hit(0, 180) + hit(0.2, 140) + (cym - lp)
            }
        case "b_clap":
            return render(2.2) { t in
                var s = 0.0
                for k in 0..<26 {
                    let at = Double(k) * 0.075 + Double((k * 37) % 11) * 0.004
                    if t >= at { s += noise() * dec(t - at, 40) * 0.35 }
                }
                return s * min(1, (2.2 - t) * 2)
            }
        case "b_sad":
            var p = 0.0
            return render(2.2) { t in
                let steps: [Double] = [392, 370, 349, 330]
                let i = min(3, Int(t / 0.45))
                let lt = t - Double(i) * 0.45
                var f = steps[i]
                if i == 3 { f *= 1 + 0.03 * sin(2 * .pi * 6 * lt) }
                p += f / rate
                let env = i == 3 ? dec(lt, 1.2) : min(1, lt / 0.03) * (lt < 0.4 ? 1 : 0.2)
                return 0.35 * saw(p) * env
            }
        case "b_boom":
            var p = 0.0, lp = 0.0
            return render(1.8) { t in
                p += (40 + 80 * dec(t, 6)) / rate
                lp += 0.05 * (noise() - lp)
                return sine(p) * dec(t, 2.2) * 0.9 + lp * dec(t, 3) * 1.5
            }
        case "b_ding":
            return notes([(0, 1046, 0.6), (0.14, 1318, 1.2)], wave: sine, total: 1.4, gain: 0.5)
        case "b_buzzer":
            var p = 0.0
            return render(0.9) { _ in p += 110 / rate; return 0.3 * (square(p) + 0.5 * saw(p * 2.01)) }
        case "b_cricket":
            var p = 0.0
            return render(2.4) { t in
                p += 4300 / rate
                let chirp = frac(t / 0.45) < 0.12 && frac(t * 30) < 0.5 ? 1.0 : 0.0
                return 0.25 * sine(p) * chirp
            }
        case "b_laser":
            var p = 0.0
            return render(0.5) { t in p += (2400 * dec(t, 6) + 200) / rate; return 0.35 * square(p) * dec(t, 4) }
        case "b_coin":
            return notes([(0, 988, 0.09), (0.08, 1319, 0.5)], wave: square, total: 0.6, gain: 0.25)
        case "b_levelup":
            return notes([(0, 523, 0.12), (0.1, 659, 0.12), (0.2, 784, 0.12), (0.3, 1046, 0.5)], wave: square, total: 0.85, gain: 0.22)
        case "b_siren":
            var p = 0.0
            return render(2.4) { t in p += (750 + 350 * sin(2 * .pi * 1.2 * t)) / rate; return 0.3 * tri(p) + 0.1 * saw(p) }
        case "b_drumroll":
            var lp = 0.0
            return render(2.2) { t in
                let hitT = frac(t * 22) / 22
                lp += 0.3 * (noise() - lp)
                let crash = t > 1.8 ? noise() * dec(t - 1.8, 4) * 0.5 : 0
                return lp * dec(hitT, 50) * (0.3 + 0.3 * t / 1.8) + sine(t * 120) * dec(hitT, 30) * 0.3 + crash
            }
        case "b_heart":
            return render(1.8) { t in
                let lt = frac(t / 0.9) * 0.9
                func th(_ at: Double) -> Double { lt >= at ? sine((lt - at) * 55) * dec(lt - at, 14) : 0 }
                return 0.9 * (th(0) + 0.7 * th(0.22))
            }
        case "b_boing":
            var p = 0.0
            return render(1.0) { t in p += (240 + 120 * sin(2 * .pi * 14 * t) * dec(t, 2)) / rate; return 0.5 * sine(p) * dec(t, 2.8) }
        case "b_slide":
            var p = 0.0
            return render(1.2) { t in p += (1800 - 1500 * t / 1.2) / rate; return 0.35 * sine(p) * (1 + 0.1 * sin(2 * .pi * 7 * t)) }
        case "b_pop":
            var p = 0.0
            return render(0.25) { t in p += (900 * dec(t, 30) + 300) / rate; return 0.8 * sine(p) * dec(t, 35) + noise() * dec(t, 120) * 0.3 }
        case "b_phone":
            var p1 = 0.0, p2 = 0.0
            return render(2.4) { t in
                p1 += 1300 / rate; p2 += 1500 / rate
                let on = frac(t / 1.2) < 0.75 && frac(t * 20) < 0.5 ? 1.0 : 0.0
                return 0.2 * (sine(p1) + sine(p2)) * on
            }
        case "b_gameover":
            return notes([(0, 494, 0.25), (0.25, 466, 0.25), (0.5, 440, 0.25), (0.75, 415, 0.9)], wave: square, total: 1.7, gain: 0.2)
        case "b_tada":
            return notes([(0, 523, 0.12), (0.12, 659, 1.3), (0.12, 784, 1.3), (0.12, 1046, 1.3)], wave: saw, total: 1.5, gain: 0.15)
        case "b_thunder":
            var lp = 0.0, lp2 = 0.0
            return render(3.0) { t in
                lp += 0.02 * (noise() - lp)
                lp2 += 0.2 * (noise() - lp2)
                let crack = t < 0.3 ? lp2 * dec(t, 10) * 0.8 : 0
                return lp * 5 * dec(t, 1.0) * (1 + 0.5 * sin(2 * .pi * 3 * t)) + crack
            }
        default:
            return notes([(0, 880, 0.3)], wave: sine, total: 0.35)
        }
    }
}
