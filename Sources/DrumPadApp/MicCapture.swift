// MicCapture.swift — App-layer seams for recording microphone audio. Keeps
// AppState's record lifecycle hardware-free: the gesture is driven through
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

// MARK: - MicCapture

/// Seam for recording one microphone session.
///
/// `start()` begins capture; `stop()` ends it and returns the recorded mono
/// samples at the session's sample rate, or nil when nothing was recorded.
protocol MicCapture {
    /// Begins capturing. Throws when capture cannot start.
    func start() throws
    /// Ends capture, returning the recorded mono samples (nil for none).
    func stop() throws -> [Float]?
}

// MARK: - UnavailableMicCapture

/// Default `MicCapture` backend: recording is unavailable, so `start()`
/// always throws `.unavailable` and the record gesture ends without
/// committing — the same pattern as `SilentAudio` for playback.
struct UnavailableMicCapture: MicCapture {
    func start() throws { throw MicCaptureError.unavailable }
    func stop() throws -> [Float]? { nil }
}

// MARK: - AVMicCapture

/// The real `MicCapture` backend: records mono LinearPCM through
/// `AVAudioRecorder` into a unique temp file, then reads the file back to
/// `[Float]` on `stop()`, truncating to `VoicePool.maxDurationSeconds` so the
/// pool's override validation can never reject a committed capture.
final class AVMicCapture: MicCapture {
    private let sampleRate: Double
    /// Unique per capture session so two recordings never share a file.
    private let fileURL: URL
    private var recorder: AVAudioRecorder?

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        let name = "drumpad-capture-\(UUID().uuidString).caf"
        self.fileURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name)
    }

    func start() throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: sampleRate,
        ]
        guard let recorder = try? AVAudioRecorder(url: fileURL, settings: settings) else {
            throw MicCaptureError.unavailable
        }
        recorder.isMeteringEnabled = false
        guard recorder.record() else {
            throw MicCaptureError.unavailable
        }
        self.recorder = recorder
    }

    func stop() throws -> [Float]? {
        guard let recorder else { return nil }
        self.recorder = nil
        recorder.stop()
        // AVAudioRecorder finalizes the file asynchronously; poll briefly
        // until the file exists and holds at least one frame.
        let deadline = Date().addingTimeInterval(2.0)
        while Date() < deadline {
            if let file = try? AVAudioFile(forReading: fileURL), file.length > 0 {
                break
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        guard let samples = AVMicCapture.samples(from: fileURL) else { return nil }
        let cap = Int(VoicePool.maxDurationSeconds * sampleRate)
        return samples.count > cap ? Array(samples.prefix(cap)) : samples
    }

    /// Reads a recorded file back to mono `[Float]` samples through
    /// `AVAudioFile` (any source format converts to float), deletes the file,
    /// and returns nil when the file is missing or holds no frames.
    static func samples(from fileURL: URL) -> [Float]? {
        defer { try? FileManager.default.removeItem(at: fileURL) }
        guard let file = try? AVAudioFile(forReading: fileURL), file.length > 0 else {
            return nil
        }
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                         sampleRate: file.fileFormat.sampleRate,
                                         channels: 1,
                                         interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(file.length)),
              let channel = buffer.floatChannelData?[0] else {
            return nil
        }
        do {
            try file.read(into: buffer)
        } catch {
            return nil
        }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }
}

// MARK: - MicPermission seam

/// The microphone-access state the permission seam reports.
enum MicPermission {
    case granted
    case denied
    case notDetermined
}

/// Seam for microphone permission: AppState gates the record gesture on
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
