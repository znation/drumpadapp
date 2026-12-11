// MicCapture.swift — App-layer seams for recording microphone audio. Keeps
// RecordingGesture's record lifecycle hardware-free: the gesture is driven through
// this protocol, tests inject a fake, and `AVMicCapture` is the real
// AVFoundation backend attached at launch (recording plan part 2/2). The
// permission seam (`MicPermissionProvider`) gates the gesture on mic access.

import AVFoundation
import DrumPadCore

// MARK: - MicCaptureError

/// Errors a `MicCapture` backend can throw.
enum MicCaptureError: Error {
    /// The backend cannot record (no microphone permission or hardware).
    case unavailable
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
        guard let samples = AVMicCapture.samples(from: fileURL,
                                                 targetSampleRate: sampleRate) else { return nil }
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
    /// and returns nil when the file is missing or holds no frames.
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
    /// `targetSampleRate`, deletes the file, and returns nil when the file
    /// is missing, holds no frames, or cannot be converted. The read-back is
    /// converted to the session's rate BEFORE any caller's max-duration cap,
    /// so a capture file written at a foreign rate (a Bluetooth headset can
    /// force the input route to 8/16 kHz under `.playAndRecord`) commits
    /// session-rate samples that play at the right speed. A conversion
    /// failure returns nil: the gesture's commit path treats nil as "no
    /// capture" and discards, so nothing wrong-speed is ever committed.
    /// `nonisolated`: a pure file read that touches no capture state, so
    /// tests (off the main actor) can call it synchronously.
    nonisolated static func samples(from fileURL: URL, targetSampleRate: Double) -> [Float]? {
        defer { try? FileManager.default.removeItem(at: fileURL) }
        guard let file = try? AVAudioFile(forReading: fileURL), file.length > 0 else {
            return nil
        }
        let fileRate = file.fileFormat.sampleRate
        guard let samples = readWholeFile(file) else { return nil }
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
        else { return nil }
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
                  let outputChannel = outputBuffer.floatChannelData?[0] else { return nil }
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
                return nil
            case .haveData, .inputRanDry, .endOfStream:
                if outputBuffer.frameLength > 0 {
                    converted.append(contentsOf:
                        UnsafeBufferPointer(start: outputChannel,
                                            count: Int(outputBuffer.frameLength)))
                }
                if status == .endOfStream {
                    return converted.isEmpty ? nil : converted
                }
                // No progress (no output frames) would spin forever.
                if outputBuffer.frameLength == 0 { return nil }
                // `.haveData`/`.inputRanDry`: loop recreates the output
                // buffer and the converter keeps going (the input block
                // now reports end-of-input, so the next call flushes).
            @unknown default:
                return nil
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
        return samples
    }
}

// MARK: - MicPermission seam

/// The microphone-access state the permission seam reports.
enum MicPermission {
    case granted
    case denied
    case notDetermined
}

/// Seam for microphone permission: RecordingGesture gates the record gesture on
/// `status` and asks RootView's pre-prompt to `request()` when it is
/// `.notDetermined`. Injectable so tests (and the default backend) never hit
/// the system permission dialog.
protocol MicPermissionProvider {
    /// The current access state.
    var status: MicPermission { get }
    /// Requests access; the completion reports whether it was granted.
    func request(completion: @escaping (Bool) -> Void)
}

/// Default provider used in tests and previews: access is always granted, so
/// the record lifecycle proceeds without any permission machinery.
struct GrantedMicPermissionProvider: MicPermissionProvider {
    var status: MicPermission { .granted }
    func request(completion: @escaping (Bool) -> Void) { completion(true) }
}

/// The system provider: `AVAudioApplication`'s record-permission status and
/// request under iOS 17 / macOS 14; older hosts report granted so dev builds
/// proceed without a permission dialog.
struct SystemMicPermissionProvider: MicPermissionProvider {
    var status: MicPermission {
        if #available(iOS 17, macOS 14, *) {
            switch AVAudioApplication.shared.recordPermission {
            case .granted: return .granted
            case .denied: return .denied
            case .undetermined: return .notDetermined
            @unknown default: return .notDetermined
            }
        }
        return .granted
    }

    func request(completion: @escaping (Bool) -> Void) {
        if #available(iOS 17, macOS 14, *) {
            AVAudioApplication.requestRecordPermission { granted in
                completion(granted)
            }
        } else {
            completion(true)
        }
    }
}
