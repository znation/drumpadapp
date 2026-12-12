// MicCapture.swift — App-layer seams for recording microphone audio. Keeps
// RecordingGesture's record lifecycle hardware-free: the gesture is driven through
// this protocol, tests inject a fake, and `AVMicCapture` is the real
// AVFoundation backend attached at launch (recording plan part 2/2). The
// permission seam lives in MicPermission.swift.

import AVFoundation
import DrumPadCore

// MARK: - MicCaptureError

/// Errors a `MicCapture` backend can throw.
enum MicCaptureError: Error {
    /// The backend cannot record (no microphone permission or hardware).
    case unavailable
    /// A started capture could not be finalized into samples: its file is
    /// missing, unreadable, holds no frames, is truncated mid-data, or
    /// cannot be converted to the session's rate. The capture is LOST —
    /// distinct from "nothing was recorded", which the gesture discards
    /// silently.
    case finalizationFailed
}

// Conforms to `LocalizedError` like every other error enum in the project
// (see Sources/DrumPadCore/PadErrors.swift), so the thrown error renders a
// description naming the cause and where to fix it rather than a bare
// enum name.
extension MicCaptureError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Microphone recording is unavailable: no microphone permission or hardware. Grant microphone access in Settings > DrumPad."
        case .finalizationFailed:
            return "The recording could not be finalized: the captured audio file is missing, unreadable, or empty. Hold the pad again to try once more."
        }
    }
}

// MARK: - MicCapture

/// Seam for recording one microphone session.
///
/// `start()` begins capture; `stop()` ends it and returns the recorded mono
/// samples at the session's sample rate, or nil when nothing was recorded.
///
/// `@MainActor`: every caller (the gesture release, the app's flash/record
/// ticker) runs on the main actor, so conformances are main-actor-isolated
/// too — a backend's mutable capture state (the in-flight file, a test fake's
/// flags) is then race-free by isolation, not by locking.
@MainActor
protocol MicCapture {
    /// Begins capturing. Throws when capture cannot start.
    func start() throws
    /// Ends capture, returning the recorded mono samples (nil for none).
    ///
    /// A backend that started a capture but cannot produce its samples must
    /// THROW, not return nil: the gesture discards a nil result silently
    /// ("nothing was recorded"), so a lost capture reported as nil would
    /// vanish with zero signal.
    ///
    /// Async: a backend may have to wait for hardware or file finalization,
    /// and that wait must suspend rather than block the calling thread —
    /// every caller runs on the main actor (the gesture release, the app's
    /// flash/record ticker), and blocking it freezes the whole UI.
    func stop() async throws -> [Float]?
}

// MARK: - UnavailableMicCapture

/// Default `MicCapture` backend: recording is unavailable, so `start()`
/// always throws `.unavailable` and the record gesture ends without
/// committing — the same pattern as `SilentAudio` for playback.
///
/// Stays `nonisolated` (its methods touch no state) so it can be built in
/// default-argument expressions, which evaluate off the main actor.
nonisolated
struct UnavailableMicCapture: MicCapture {
    func start() throws { throw MicCaptureError.unavailable }
    func stop() async throws -> [Float]? { nil }
}

// MARK: - AVMicCapture

/// The real `MicCapture` backend: records mono LinearPCM through
/// `AVAudioRecorder` into a unique temp file per capture, then reads the
/// file back to `[Float]` on `stop()` — a suspending, monotonic-bounded wait
/// for the recorder's async finalization, never a blocking one — truncating
/// to `VoicePool.maxDurationSeconds` so the pool's override validation can
/// never reject a committed capture.
final class AVMicCapture: MicCapture {
    /// The prefix of every capture file `start()` creates, so a launch can
    /// recognize and delete files a crashed or force-quit earlier session
    /// left behind (its `stop()` never ran, so its `samples(from:)` defer —
    /// the only deletion path — never executed). internal (not private) so
    /// tests can pin the sweep against files written with the same prefix.
    /// `nonisolated`: a constant read off the main actor by the sweep below.
    nonisolated static let captureFilePrefix = "drumpad-capture-"

    private let sampleRate: Double
    /// The in-flight capture's file, generated fresh on every `start()` so
    /// two recordings never share a file — and so an overlapping `stop()`
    /// (which now suspends while the file finalizes) can never read a file
    /// a newer recording is writing.
    private var fileURL: URL?
    private var recorder: AVAudioRecorder?

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
    }

    func start() throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: sampleRate,
        ]
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("\(Self.captureFilePrefix)\(UUID().uuidString).caf")
        guard let recorder = try? AVAudioRecorder(url: url, settings: settings) else {
            throw MicCaptureError.unavailable
        }
        recorder.isMeteringEnabled = false
        guard recorder.record() else {
            throw MicCaptureError.unavailable
        }
        self.recorder = recorder
        self.fileURL = url
    }

    func stop() async throws -> [Float]? {
        guard let recorder, let fileURL else { return nil }
        self.recorder = nil
        self.fileURL = nil
        recorder.stop()
        // AVAudioRecorder finalizes the file asynchronously; wait briefly
        // until the file exists and holds at least one frame. The wait
        // suspends instead of blocking (`Thread.sleep` would freeze the
        // main actor every caller runs on), and the deadline reads the
        // monotonic system uptime — the same source as
        // `AppState.defaultClock`, read directly rather than through the
        // injected clock: a wall-clock step forward would otherwise
        // cut the wait short and silently discard a good recording, a step
        // backward would stretch the freeze.
        let deadline = ProcessInfo.processInfo.systemUptime + 2.0
        while ProcessInfo.processInfo.systemUptime < deadline {
            if let file = try? AVAudioFile(forReading: fileURL), file.length > 0 {
                break
            }
            // A cancelled task ends the wait: swallowing the throw here
            // would make every later sleep throw instantly and spin the
            // loop at full CPU rate until the deadline instead.
            do { try await Task.sleep(nanoseconds: 50_000_000) } catch { break }
        }
        // Convert to the session's rate BEFORE the cap: `AVAudioRecorder`'s
        // `AVSampleRateKey` is a request, not a guarantee — under
        // `.playAndRecord` a Bluetooth headset can force the input route to
        // 8/16 kHz — so the file's rate can differ from the session's, and
        // the cap must count session-rate samples or the committed buffer
        // plays at the wrong speed.
        // A read-back failure (missing, corrupt, empty, or unconvertible
        // file) throws rather than returning nil: the gesture's nil branch
        // is a SILENT discard, so a lost capture reported as nil would
        // vanish with no failure row. A throw is reported (`onCaptureFailure`).
        let samples = try AVMicCapture.samples(from: fileURL,
                                               targetSampleRate: sampleRate)
        let cap = Int(VoicePool.maxDurationSeconds * sampleRate)
        return samples.count > cap ? Array(samples.prefix(cap)) : samples
    }

    /// Deletes every leftover capture file in `directory` — the files a
    /// previous session's crash or force-quit orphaned, since its `stop()`
    /// never ran and its only deletion path (`samples(from:)`'s defer) never
    /// executed. The brief promises nothing the user records is ever
    /// persisted, so these mic-audio files must not survive a relaunch.
    /// Files that do not carry `captureFilePrefix` are never touched.
    /// `nonisolated`: pure file work touching no capture state, so tests
    /// (off the main actor) can call it synchronously.
    nonisolated static func sweepStaleCaptureFiles(in directory: URL) {
        let stale = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        for file in stale where file.lastPathComponent.hasPrefix(captureFilePrefix) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Reads a recorded file back to mono `[Float]` samples through
    /// `AVAudioFile` (any source format converts to float), deletes the file,
    /// and returns nil when the file is missing, unreadable, holds no frames,
    /// or is truncated mid-data (a read that stops before the file's declared
    /// `framePosition` end).
    /// `nonisolated`: a pure file read that touches no capture state, so
    /// tests (off the main actor) can call it synchronously.
    nonisolated static func samples(from fileURL: URL) -> [Float]? {
        defer { try? FileManager.default.removeItem(at: fileURL) }
        guard let file = try? AVAudioFile(forReading: fileURL), file.length > 0 else {
            return nil
        }
        return readWholeFile(file)
    }

    /// Reads a recorded file back to mono `[Float]` samples converted to
    /// `targetSampleRate`, and deletes the file. THROWS
    /// `MicCaptureError.finalizationFailed` when the file is missing,
    /// unreadable, holds no frames, is truncated mid-data, or cannot be
    /// converted: every nil
    /// outcome here is a LOST capture, and `stop()`'s gesture caller reports
    /// a throw while it would silently discard a nil. The read-back is
    /// converted to the session's rate BEFORE any caller's max-duration cap,
    /// so a capture file written at a foreign rate (a Bluetooth headset can
    /// force the input route to 8/16 kHz under `.playAndRecord`) commits
    /// session-rate samples that play at the right speed — and a conversion
    /// failure is reported, not discarded as "no capture".
    /// `nonisolated`: a pure file read that touches no capture state, so
    /// tests (off the main actor) can call it synchronously.
    nonisolated static func samples(from fileURL: URL, targetSampleRate: Double) throws -> [Float] {
        defer { try? FileManager.default.removeItem(at: fileURL) }
        guard let file = try? AVAudioFile(forReading: fileURL), file.length > 0 else {
            throw MicCaptureError.finalizationFailed
        }
        let fileRate = file.fileFormat.sampleRate
        guard let samples = readWholeFile(file) else {
            throw MicCaptureError.finalizationFailed
        }
        guard fileRate != targetSampleRate else { return samples }
        guard targetSampleRate > 0,
              let sourceFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                               sampleRate: fileRate,
                                               channels: 1,
                                               interleaved: false),
              let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                               sampleRate: targetSampleRate,
                                               channels: 1,
                                               interleaved: false),
              let converter = AVAudioConverter(from: sourceFormat, to: targetFormat),
              let inputBuffer = AVAudioPCMBuffer(pcmFormat: sourceFormat,
                                                 frameCapacity: AVAudioFrameCount(samples.count))
        else {
            throw MicCaptureError.finalizationFailed
        }
        inputBuffer.frameLength = AVAudioFrameCount(samples.count)
        let inputChannel = inputBuffer.floatChannelData![0]
        for (i, sample) in samples.enumerated() { inputChannel[i] = sample }
        // The streaming API: the single-shot `convert(to:from:)` variant
        // throws -50 paramErr on this host (measured 2026-12-11); feed the
        // whole input through one from-block call and collect until the
        // converter reports done.
        var inputSupplied = false
        let capacity = AVAudioFrameCount(Double(samples.count) * targetSampleRate / fileRate) + 4096
        var converted: [Float] = []
        while true {
            guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat,
                                                      frameCapacity: capacity),
                  let outputChannel = outputBuffer.floatChannelData?[0] else {
                throw MicCaptureError.finalizationFailed
            }
            var error: NSError?
            let status = converter.convert(to: outputBuffer, error: &error) { _, outStatus in
                if inputSupplied {
                    outStatus.pointee = .endOfStream
                    return nil // end of input; converter flushes
                }
                inputSupplied = true
                outStatus.pointee = .haveData
                return inputBuffer
            }
            switch status {
            case .error:
                throw MicCaptureError.finalizationFailed
            case .haveData, .inputRanDry, .endOfStream:
                if outputBuffer.frameLength > 0 {
                    converted.append(contentsOf:
                        UnsafeBufferPointer(start: outputChannel,
                                            count: Int(outputBuffer.frameLength)))
                }
                if status == .endOfStream {
                    guard !converted.isEmpty else {
                        throw MicCaptureError.finalizationFailed
                    }
                    return converted
                }
                // No progress (no output frames) would spin forever.
                if outputBuffer.frameLength == 0 {
                    throw MicCaptureError.finalizationFailed
                }
                // `.haveData`/`.inputRanDry`: loop recreates the output
                // buffer and the converter keeps going (the input block
                // now reports end-of-input, so the next call flushes).
            @unknown default:
                throw MicCaptureError.finalizationFailed
            }
        }
    }

    /// Reads a whole file into mono `[Float]` samples at the file's own rate.
    /// Reads in chunks of at most `readChunk` frames until end-of-file: a
    /// single `read(into:)` into a `file.length`-capacity buffer short-reads
    /// the final partial packet and silently drops the trailing frames.
    private nonisolated static func readWholeFile(_ file: AVAudioFile) -> [Float]? {
        let readChunk: AVAudioFrameCount = 4096
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                         sampleRate: file.fileFormat.sampleRate,
                                         channels: 1,
                                         interleaved: false) else {
            return nil
        }
        var samples: [Float] = []
        samples.reserveCapacity(Int(file.length))
        do {
            while true {
                guard let chunk = AVAudioPCMBuffer(pcmFormat: format,
                                                   frameCapacity: readChunk),
                      let channel = chunk.floatChannelData?[0] else {
                    return nil
                }
                try file.read(into: chunk)
                if chunk.frameLength == 0 { break }
                samples.append(contentsOf:
                    UnsafeBufferPointer(start: channel, count: Int(chunk.frameLength)))
            }
        } catch {
            // `read(into:)` throws at end-of-file; frames already read are
            // the capture. A failure before any frame arrived is nil.
            if samples.isEmpty { return nil }
        }
        // A read that stopped BEFORE the file's declared end means the file
        // was truncated mid-write (finalization never completed, or the
        // writer died mid-write): the frames present are a SHORT capture,
        // and committing them would silently swap the pad's sound for a
        // snippet of the recording. Report nil — the throwing caller turns
        // that into `.finalizationFailed`, the other into its nil contract.
        // On a clean full read every frame is consumed, so position equals
        // length here.
        if file.framePosition < file.length { return nil }
        return samples
    }
}
