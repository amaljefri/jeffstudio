import AppKit
import AVFoundation
import CoreImage
import Foundation
import ScreenCaptureKit
import UniformTypeIdentifiers

/// Encodes screen frames + system audio to one movie file.
final class MovieWriter {
    let url: URL
    private let w: AVAssetWriter
    private let v: AVAssetWriterInput
    private let a: AVAssetWriterInput
    private(set) var started = false
    private(set) var startTime = CMTime.zero
    private var finished = false

    init(url: URL, width: Int, height: Int) throws {
        self.url = url
        try? FileManager.default.removeItem(at: url)
        w = try AVAssetWriter(outputURL: url, fileType: .mp4)
        v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: max(4_000_000, width * height * 5),
                AVVideoMaxKeyFrameIntervalKey: 60,
            ],
        ])
        v.expectsMediaDataInRealTime = true
        a = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192_000,
        ])
        a.expectsMediaDataInRealTime = true
        if w.canAdd(v) { w.add(v) }
        if w.canAdd(a) { w.add(a) }
    }

    func video(_ sb: CMSampleBuffer) {
        guard !finished else { return }
        if !started {
            guard w.startWriting() else { return }
            startTime = sb.presentationTimeStamp
            w.startSession(atSourceTime: startTime)
            started = true
        }
        if v.isReadyForMoreMediaData { v.append(sb) }
    }

    func audio(_ sb: CMSampleBuffer) {
        guard started, !finished, sb.presentationTimeStamp >= startTime, a.isReadyForMoreMediaData else { return }
        a.append(sb)
    }

    func finish(_ done: @escaping (URL?) -> Void) {
        guard started, !finished else { finished = true; done(nil); return }
        finished = true
        v.markAsFinished()
        a.markAsFinished()
        w.finishWriting { [self] in done(w.status == .completed ? url : nil) }
    }
}

/// Screen recording, the "moments" replay buffer and screenshots, using ScreenCaptureKit.
final class ScreenCapture: NSObject, ObservableObject, SCStreamOutput, SCStreamDelegate {
    static let shared = ScreenCapture()

    @Published var recording = false
    @Published var replayOn = false
    @Published var needsPermission = false
    @Published var recordStart: Date?

    private var stream: SCStream?
    private let q = DispatchQueue(label: "jeff.capture")
    private var size = (w: 1920, h: 1080)
    private var filter: SCContentFilter?

    // touched only on q
    private var rec: MovieWriter?
    private var seg: MovieWriter?
    private var segs: [URL] = []
    private var lastFrame: CMSampleBuffer?
    private let segLen = 5.0

    static var moviesDir: URL {
        let u = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].appendingPathComponent("JeffStudio")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static var picturesDir: URL {
        let u = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("JeffStudio")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private static var replayDir: URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("JeffReplay")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date())
    }

    // MARK: - Stream lifecycle

    private func ensureStream(_ then: @escaping (Bool) -> Void) {
        if stream != nil { then(true); return }
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            DispatchQueue.main.async {
                guard let content, let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first else {
                    NSLog("JeffStudio capture: \(String(describing: error))")
                    self.needsPermission = true
                    Toast.shared.show(L.t("تعذّر بدء التقاط الشاشة"))
                    then(false)
                    return
                }
                self.needsPermission = false
                let scale = NSScreen.main?.backingScaleFactor ?? 2
                var w = Int(Double(display.width) * scale), h = Int(Double(display.height) * scale)
                if w > 3840 { h = h * 3840 / w; w = 3840 }
                w -= w % 2; h -= h % 2
                self.size = (w, h)
                let filter = SCContentFilter(display: display, excludingWindows: [])
                self.filter = filter
                let cfg = SCStreamConfiguration()
                cfg.width = w
                cfg.height = h
                cfg.minimumFrameInterval = CMTime(value: 1, timescale: 60)
                cfg.queueDepth = 6
                cfg.showsCursor = true
                cfg.pixelFormat = kCVPixelFormatType_32BGRA
                cfg.capturesAudio = true
                cfg.sampleRate = 48000
                cfg.channelCount = 2
                cfg.excludesCurrentProcessAudio = false
                let s = SCStream(filter: filter, configuration: cfg, delegate: self)
                do {
                    try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: self.q)
                    try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: self.q)
                } catch {
                    then(false); return
                }
                s.startCapture { err in
                    DispatchQueue.main.async {
                        if let err {
                            NSLog("JeffStudio capture start: \(err)")
                            self.needsPermission = true
                            Toast.shared.show(L.t("تعذّر بدء التقاط الشاشة"))
                            then(false)
                        } else {
                            self.stream = s
                            then(true)
                        }
                    }
                }
            }
        }
    }

    private func stopStreamIfIdle() {
        guard !recording && !replayOn, let s = stream else { return }
        stream = nil
        s.stopCapture { _ in }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            self.stream = nil
            if self.recording { self.stopRecording() }
            self.replayOn = false
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sb.isValid else { return }
        switch type {
        case .screen:
            guard let arr = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let raw = arr.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete else { return }
            lastFrame = sb
            rec?.video(sb)
            if replayOn {
                let pts = sb.presentationTimeStamp
                if let s = seg {
                    if s.started && (pts - s.startTime).seconds >= segLen { rotate() }
                } else {
                    rotate()
                }
                seg?.video(sb)
            }
        case .audio:
            rec?.audio(sb)
            seg?.audio(sb)
        default:
            break
        }
    }

    // MARK: - Recording

    func toggleRecording() { recording ? stopRecording() : startRecording() }

    func startRecording() {
        guard !recording else { return }
        ensureStream { ok in
            guard ok else { return }
            let url = Self.moviesDir.appendingPathComponent("JeffStudio \(Self.stamp()).mp4")
            let size = self.size
            self.q.async { self.rec = try? MovieWriter(url: url, width: size.w, height: size.h) }
            self.recording = true
            self.recordStart = Date()
        }
    }

    func stopRecording() {
        guard recording else { return }
        recording = false
        recordStart = nil
        q.async {
            let r = self.rec
            self.rec = nil
            r?.finish { url in
                DispatchQueue.main.async {
                    if let url { Toast.shared.show(L.t("تم حفظ التسجيل"), reveal: url) }
                    self.stopStreamIfIdle()
                }
            }
        }
    }

    // MARK: - Moments (replay buffer)

    func setReplay(_ on: Bool) {
        if on {
            ensureStream { ok in self.replayOn = ok }
        } else {
            replayOn = false
            q.async {
                let s = self.seg
                self.seg = nil
                s?.finish { _ in }
                for u in self.segs { try? FileManager.default.removeItem(at: u) }
                self.segs.removeAll()
            }
            stopStreamIfIdle()
        }
    }

    /// Runs on q.
    private func rotate() {
        if let old = seg {
            old.finish { url in
                self.q.async {
                    guard let url else { return }
                    self.segs.append(url)
                    let keep = Int(ceil(Double(AppSettings.shared.replaySeconds) / self.segLen)) + 2
                    while self.segs.count > keep { try? FileManager.default.removeItem(at: self.segs.removeFirst()) }
                }
            }
        }
        seg = try? MovieWriter(url: Self.replayDir.appendingPathComponent(UUID().uuidString + ".mp4"), width: size.w, height: size.h)
    }

    func saveMoment() {
        guard replayOn else { Toast.shared.show(L.t("شغّل «اللحظات» أولاً")); return }
        let seconds = Double(AppSettings.shared.replaySeconds)
        q.async {
            let cur = self.seg
            self.seg = nil   // the next frame starts a fresh segment
            let go: (URL?) -> Void = { url in
                self.q.async {
                    if let url { self.segs.append(url) }
                    self.export(self.segs, seconds: seconds)
                }
            }
            if let cur { cur.finish(go) } else { go(nil) }
        }
    }

    private func export(_ urls: [URL], seconds: Double) {
        let comp = AVMutableComposition()
        guard let vt = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let at = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return }
        var cursor = CMTime.zero
        for u in urls {
            let asset = AVURLAsset(url: u)
            guard let v = asset.tracks(withMediaType: .video).first else { continue }
            let range = v.timeRange
            guard range.duration.seconds > 0 else { continue }
            do { try vt.insertTimeRange(range, of: v, at: cursor) } catch { continue }
            if let a = asset.tracks(withMediaType: .audio).first {
                let ar = CMTimeRangeGetIntersection(a.timeRange, otherRange: range)
                if ar.duration.seconds > 0 { try? at.insertTimeRange(ar, of: a, at: cursor + (ar.start - range.start)) }
            }
            cursor = cursor + range.duration
        }
        guard cursor.seconds > 0.5 else { return }
        if at.segments.isEmpty { comp.removeTrack(at) }
        let want = CMTime(seconds: seconds, preferredTimescale: 600)
        let start = cursor > want ? cursor - want : .zero
        let out = Self.moviesDir.appendingPathComponent("Moment \(Self.stamp()).mp4")
        guard let ex = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else { return }
        ex.outputURL = out
        ex.outputFileType = .mp4
        ex.timeRange = CMTimeRange(start: start, end: cursor)
        ex.exportAsynchronously {
            DispatchQueue.main.async {
                if ex.status == .completed { Toast.shared.show(L.t("تم حفظ اللحظة"), reveal: out) } else {
                    NSLog("JeffStudio moment export: \(String(describing: ex.error))")
                }
            }
        }
    }

    // MARK: - Screenshots

    func screenshot() {
        if #available(macOS 14.0, *) {
            SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, _ in
                guard let content, let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first else {
                    DispatchQueue.main.async { self.needsPermission = true; Toast.shared.show(L.t("تعذّر بدء التقاط الشاشة")) }
                    return
                }
                let cfg = SCStreamConfiguration()
                let scale = NSScreen.main?.backingScaleFactor ?? 2
                cfg.width = Int(Double(display.width) * scale)
                cfg.height = Int(Double(display.height) * scale)
                cfg.showsCursor = false
                SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, excludingWindows: []), configuration: cfg) { img, _ in
                    DispatchQueue.main.async {
                        if let img { self.saveImage(img) } else { self.needsPermission = true; Toast.shared.show(L.t("تعذّر بدء التقاط الشاشة")) }
                    }
                }
            }
        } else {
            // macOS 13: use the latest frame of a running capture
            q.async {
                guard let sb = self.lastFrame, let px = sb.imageBuffer,
                      let cg = CIContext().createCGImage(CIImage(cvPixelBuffer: px), from: CIImage(cvPixelBuffer: px).extent) else {
                    DispatchQueue.main.async { Toast.shared.show(L.t("اللقطات تحتاج macOS 14 أو أحدث")) }
                    return
                }
                DispatchQueue.main.async { self.saveImage(cg) }
            }
        }
    }

    private func saveImage(_ img: CGImage) {
        let url = Self.picturesDir.appendingPathComponent("Screenshot \(Self.stamp()).png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, img, nil)
        guard CGImageDestinationFinalize(dest) else { return }
        let ns = NSImage(cgImage: img, size: NSSize(width: img.width, height: img.height))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([ns])
        Toast.shared.show(L.t("تم حفظ اللقطة ونسخها"), reveal: url)
    }
}
