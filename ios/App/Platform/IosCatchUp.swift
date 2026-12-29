import AVFoundation
import Foundation
import UIKit

#if canImport(MessMachine)
import MessMachine

// Dec 28 catch-up: the Swift side of everything the shared code gained since the pin at d0cde66 (Kotlin's default
// methods do not cross into Swift, so every member needs a body here). Shares as M4A, the clip video, the locked
// store for the Command Center key, uploads to Hubbub's media API, the FAQ voice.

// MARK: - the phone

extension IosDevice {
    func clipboardText(done: @escaping (String) -> Void) { done(clipboardText()) }

    func doCopyUri(uri: String, dest: String) -> Bool {
        guard let url = URL(string: uri), url.isFileURL else { return false }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let to = URL(fileURLWithPath: dest)
        try? FileManager.default.removeItem(at: to)
        do { try FileManager.default.copyItem(at: url, to: to); return true } catch { return false }
    }

    var canEncodeM4a: Bool { true }
    func encodeM4a(lr: KotlinFloatArray, rate: Int32, dest: String) -> Bool { MediaOut.m4a(lr: lr, rate: Int(rate), dest: dest) }

    var canEncodeClip: Bool { true }
    func encodeClip(w: Int32, h: Int32, fps: Int32, frames: Int32, frame: @escaping (KotlinInt, KotlinIntArray) -> Void,
                    lr: KotlinFloatArray, rate: Int32, dest: String, progress: @escaping (KotlinFloat) -> Void) -> Bool {
        MediaOut.clip(w: Int(w), h: Int(h), fps: Int(fps), frames: Int(frames), frame: frame, lr: lr, rate: Int(rate), dest: dest, progress: progress)
    }

    func sleepMs(ms: Int64) { if ms > 0 { Thread.sleep(forTimeInterval: Double(ms) / 1000.0) } }

    /// The owner tools (Command Center, engineering switches) show on Tyler's own builds: a debug build, or one whose
    /// Info.plist says MMOwnerBuild. A store build has neither.
    var ownerBuild: Bool {
        #if DEBUG
        return true
        #else
        return (Bundle.main.object(forInfoDictionaryKey: "MMOwnerBuild") as? Bool) ?? false
        #endif
    }

    func putSecret(name: String, value: String) { if value.isEmpty { Keychain.remove("secret-" + name) } else { Keychain.set("secret-" + name, value) } }
    func getSecret(name: String) -> String { Keychain.get("secret-" + name) ?? "" }

    /// Links are read with readUri on a worker here, as on Android.
    func fetchLink(uri: String, done: @escaping (KotlinByteArray?) -> Void) -> Bool { false }

    var canHttpSend: Bool { true }
    /// One HTTPS request with a body, on a worker thread. Only Hubbub's media API, as on Android.
    func httpSend(method: String, url: String, headers: [String: String], body: KotlinByteArray?) -> KotlinPair<KotlinInt, NSString>? {
        guard url.hasPrefix("https://universe-canon.netlify.app/api/media"), let u = URL(string: url) else { return nil }
        var req = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 120)
        req.httpMethod = method
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if let b = body { req.httpBody = b.fastData() }
        let box = HttpBox()
        let sem = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: req) { d, r, e in
            if let h = r as? HTTPURLResponse { box.code = Int32(h.statusCode); box.text = String(data: d ?? Data(), encoding: .utf8) ?? "" }
            else { box.code = 0; box.text = e?.localizedDescription ?? "" }
            sem.signal()
        }.resume()
        sem.wait()
        return KotlinPair(first: KotlinInt(int: box.code), second: box.text as NSString)
    }
}

private final class HttpBox { var code: Int32 = 0; var text = "" }

extension KotlinByteArray {
    /// The bytes in one copy (data() crosses into Kotlin once per byte).
    func fastData() -> Data {
        let n = Int(size)
        var d = Data(count: n)
        if n > 0 { d.withUnsafeMutableBytes { p in IosCopy.shared.bytes(src: self, dst: p.baseAddress, n: Int32(n)) } }
        return d
    }
}

// MARK: - M4A and the clip

enum MediaOut {
    /// Interleaved stereo floats as AAC (160 kbit/s) in an M4A.
    static func m4a(lr: KotlinFloatArray, rate: Int, dest: String) -> Bool {
        let total = Int(lr.size)
        let frames = total / 2
        guard frames > 0 else { return false }
        var inter = [Float](repeating: 0, count: total)
        inter.withUnsafeMutableBytes { p in IosCopy.shared.floats(src: lr, dst: p.baseAddress, n: Int32(total)) }
        let url = URL(fileURLWithPath: dest)
        try? FileManager.default.removeItem(at: url)
        let ok = writeAac(inter, frames: frames, rate: rate, url: url)
        return ok && FileManager.default.fileExists(atPath: dest)
    }

    /// In its own function, so the file is closed (it closes when it is let go) before anyone reads it.
    private static func writeAac(_ inter: [Float], frames: Int, rate: Int, url: URL) -> Bool {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Double(rate), AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 160_000,
        ]
        do {
            let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            let chunk = 16384
            guard let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(chunk)),
                  let ch = buf.floatChannelData else { return false }
            var at = 0
            while at < frames {
                let n = min(chunk, frames - at)
                let l = ch[0], r = ch[1]
                for i in 0..<n { l[i] = inter[(at + i) * 2]; r[i] = inter[(at + i) * 2 + 1] }
                buf.frameLength = AVAudioFrameCount(n)
                try file.write(from: buf)
                at += n
            }
            return true
        } catch { return false }
    }

    /// A video of drawn frames (H.264, 2 Mbit/s) with the loop as its sound: the picture is written first, the sound
    /// as an M4A, then the two are put in one MP4 without encoding either again.
    static func clip(w: Int, h: Int, fps: Int, frames: Int, frame: @escaping (KotlinInt, KotlinIntArray) -> Void,
                     lr: KotlinFloatArray, rate: Int, dest: String, progress: @escaping (KotlinFloat) -> Void) -> Bool {
        guard w > 0, h > 0, fps > 0, frames > 0 else { return false }
        let tmp = FileManager.default.temporaryDirectory
        let vUrl = tmp.appendingPathComponent("mm-clip-video.mp4")
        let aPath = tmp.appendingPathComponent("mm-clip-sound.m4a").path
        let out = URL(fileURLWithPath: dest)
        for u in [vUrl, URL(fileURLWithPath: aPath), out] { try? FileManager.default.removeItem(at: u) }
        defer { try? FileManager.default.removeItem(at: vUrl); try? FileManager.default.removeItem(atPath: aPath) }
        guard picture(w: w, h: h, fps: fps, frames: frames, frame: frame, url: vUrl, progress: progress) else { return false }
        guard m4a(lr: lr, rate: rate, dest: aPath) else { return false }
        let ok = join(video: vUrl, sound: URL(fileURLWithPath: aPath), to: out)
        progress(KotlinFloat(float: 1))
        return ok && FileManager.default.fileExists(atPath: dest)
    }

    private static func picture(w: Int, h: Int, fps: Int, frames: Int, frame: @escaping (KotlinInt, KotlinIntArray) -> Void,
                                url: URL, progress: @escaping (KotlinFloat) -> Void) -> Bool {
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return false }
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 2_000_000],
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false
        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attrs)
        guard writer.canAdd(input) else { return false }
        writer.add(input)
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)
        // Kotlin draws each frame as ARGB ints; in memory that is B, G, R, A, which is the buffer's own order
        let px = KotlinIntArray(size: Int32(w * h))
        var scratch = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<frames {
            var waited = 0
            while !input.isReadyForMoreMediaData && waited < 2000 { Thread.sleep(forTimeInterval: 0.005); waited += 1 }
            guard input.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { writer.cancelWriting(); return false }
            var made: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
            guard let pb = made else { writer.cancelWriting(); return false }
            frame(KotlinInt(int: Int32(i)), px)
            CVPixelBufferLockBaseAddress(pb, [])
            if let base = CVPixelBufferGetBaseAddress(pb) {
                let stride = CVPixelBufferGetBytesPerRow(pb)
                if stride == w * 4 { IosCopy.shared.ints(src: px, dst: base, n: Int32(w * h)) }
                else {
                    scratch.withUnsafeMutableBytes { s in
                        IosCopy.shared.ints(src: px, dst: s.baseAddress, n: Int32(w * h))
                        if let from = s.baseAddress { for y in 0..<h { memcpy(base + y * stride, from + y * w * 4, w * 4) } }
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            if !adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps))) { writer.cancelWriting(); return false }
            if i % 4 == 0 { progress(KotlinFloat(float: Float(i) / Float(frames) * 0.9)) }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames), timescale: CMTimeScale(fps)))
        let sem = DispatchSemaphore(value: 0)
        writer.finishWriting { sem.signal() }
        sem.wait()
        return writer.status == .completed
    }

    private static func join(video: URL, sound: URL, to out: URL) -> Bool {
        let v = AVURLAsset(url: video), a = AVURLAsset(url: sound)
        let mix = AVMutableComposition()
        guard let vt = v.tracks(withMediaType: .video).first, let at = a.tracks(withMediaType: .audio).first,
              let mv = mix.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let ma = mix.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return false }
        let len = CMTimeMinimum(v.duration, a.duration)
        do {
            try mv.insertTimeRange(CMTimeRange(start: .zero, duration: len), of: vt, at: .zero)
            try ma.insertTimeRange(CMTimeRange(start: .zero, duration: len), of: at, at: .zero)
        } catch { return false }
        guard let ex = AVAssetExportSession(asset: mix, presetName: AVAssetExportPresetPassthrough) else { return false }
        ex.outputURL = out
        ex.outputFileType = .mp4
        let sem = DispatchSemaphore(value: 0)
        ex.exportAsynchronously { sem.signal() }
        sem.wait()
        return ex.status == .completed
    }
}

// MARK: - the rest of the Platform

extension IosPlatform {
    func voice() -> VoicePlayer { IosVoice.shared }
    /// Playing live through the pedals and Vox needs a low-latency mic path nobody has heard on a real iPhone yet:
    /// until then live play stays record-then-hear here (PARITY-IOS.md).
    func liveMic(rate: Int32) -> LiveMicIn? { nil }
    /// Pull apart's network is not on iPhone (as on the Play build and the web).
    func splitter() -> Splitter? { nil }
}

/// What the FAQ's voice: a clip from the bundled assets/voice folder; a new one stops the last.
final class IosVoice: NSObject, VoicePlayer {
    static let shared = IosVoice()
    private var player: AVAudioPlayer?
    func play(file: String) {
        stop()
        let path = Bundle.main.bundlePath + "/assets/voice/" + file
        guard !file.contains(".."), FileManager.default.fileExists(atPath: path) else { return }
        player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
        player?.play()
    }
    func stop() { player?.stop(); player = nil }
}

extension IosNoteBook {
    /// False: a pasted GitHub key still works here and brings replies into the app. With no key a note goes to Hubbub
    /// (IosNoteBook.send), as on Android's sideload build.
    var keyless: Bool { false }
}

/// Tyler's Hubbub inbox for notes sent with no GitHub key (the same endpoint Android posts to).
enum HubbubNotes {
    static var underTest: Bool {
        let a = ProcessInfo.processInfo.arguments
        return a.contains("-soundProbe") || a.contains("-dayOne") || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Posts one note; done gets the HTTP code on the main thread, or -1 with no connection.
    static func post(kind: String, text: String, build: String, done: @escaping (Int) -> Void) {
        guard let url = URL(string: "https://universe-canon.netlify.app/api/play-note") else { done(-1); return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("MessMachine-iOS", forHTTPHeaderField: "User-Agent")
        let body: [String: Any] = ["project": "mess-machine", "kind": kind, "text": String(text.prefix(4000)), "build": build]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: req) { _, r, _ in
            let code = (r as? HTTPURLResponse)?.statusCode ?? -1
            DispatchQueue.main.async { done(code) }
        }.resume()
    }
}

extension IosAppUpdater {
    /// TestFlight and the App Store do the updating.
    var selfUpdates: Bool { false }
}
#endif
