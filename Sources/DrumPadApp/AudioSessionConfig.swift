// AudioSessionConfig.swift — the app-layer audio-session configuration seam:
// puts the shared AVAudioSession in `.playAndRecord` on iOS so pads sound
// with the hardware mute switch off and the mic path can record; the default
// `NoAudioSessionConfig` makes tests, previews, and macOS hosts need
// nothing, following the `SilentHaptics`/`NoRemapStore` precedent.
// (`AudioInterruptionRecovery.swift` also references `AVAudioSession` for
// interruption notifications.)

import Foundation

/// Configures the shared audio session for simultaneous playback and record.
/// `Sendable`: the bounded wrapper (`configureForPlayRecord(boundedBy:)`)
/// runs a configuration inside a detached `Task`, so the existential crosses
/// isolation boundaries — backends are stateless (or test doubles guarded
/// to main-actor use, marked `@unchecked Sendable`).
protocol AudioSessionConfiguring: Sendable {
    /// Puts the session in play-and-record and activates it, awaiting the
    /// system's asynchronous activation so the main thread never blocks on
    /// audio hardware. Throws when the system refuses; the caller degrades
    /// to silence (the launch contract).
    func configureForPlayRecord() async throws
}

/// No-op `AudioSessionConfiguring`: the default backend for tests and previews.
struct NoAudioSessionConfig: AudioSessionConfiguring {
    func configureForPlayRecord() async throws {}
}

/// Thrown when a session-configuration await ran past its bound without
/// completing: the system's activation completion never fired, or the
/// off-main `setActive` never returned. The caller's degrade-to-silence
/// contract turns the hang into a surfaced, retryable state instead of a
/// launch that never settles.
enum AudioSessionConfigError: Error, LocalizedError {
    /// The configuration await ran past its bound without completing.
    case timeout(seconds: Double)

    var errorDescription: String? {
        switch self {
        case .timeout(let seconds):
            return "Audio session activation did not complete within \(seconds) seconds"
        }
    }
}

/// Resumes a checked continuation at most once: the configuration task and
/// the timeout task race, the first to resolve wins, and later resolutions
/// are dropped. `@unchecked Sendable` because the state is guarded by
/// `lock`; the continuation itself is resumed exactly once.
private final class FirstResolver: @unchecked Sendable {
    private let lock = NSLock()
    private var resolved = false
    private let continuation: CheckedContinuation<Void, Error>

    init(_ continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    func resolve(_ result: Result<Void, Error>) {
        lock.lock()
        guard !resolved else {
            lock.unlock()
            return
        }
        resolved = true
        lock.unlock()
        switch result {
        case .success:
            continuation.resume()
        case .failure(let error):
            continuation.resume(throwing: error)
        }
    }
}

extension AudioSessionConfiguring {
    /// Awaits `configureForPlayRecord()` bounded by `timeout` seconds.
    ///
    /// The system's activation completion (or the off-main `setActive`
    /// below iOS 27) may never return: an unbounded await would leave
    /// `AppState.launch` showing its ProgressView forever — the app
    /// unusable until a force-quit. Racing the configuration against a
    /// bounded sleep turns that hang into a thrown
    /// `AudioSessionConfigError.timeout`, which the caller's existing
    /// degrade contract (log the stage, flip `audioDegraded`, retry on the
    /// next foreground return) already handles.
    ///
    /// Whichever side settles first wins; the continuation resumes exactly
    /// once (`FirstResolver`). On a timeout the configuration task is
    /// cancelled and its eventual result dropped: a cooperative
    /// configuration ends on cancellation, while a parked system
    /// completion leaks one suspended task per attempt — the price of not
    /// waiting on it.
    func configureForPlayRecord(boundedBy timeout: TimeInterval) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let resolver = FirstResolver(continuation)
            let configTask = Task {
                do {
                    try await self.configureForPlayRecord()
                    resolver.resolve(.success(()))
                } catch {
                    resolver.resolve(.failure(error))
                }
            }
            Task {
                do {
                    try await Task.sleep(nanoseconds: UInt64(max(0, timeout) * 1_000_000_000))
                } catch {
                    // Nothing cancels this task; the bound must fire even
                    // under cancellation pressure. Resolving anyway keeps
                    // the race first-wins either way.
                }
                // Resolve BEFORE cancelling: a cooperative configuration
                // throws CancellationError the moment it is cancelled, and
                // that must not win the race against the timeout.
                resolver.resolve(.failure(AudioSessionConfigError.timeout(seconds: timeout)))
                configTask.cancel()
            }
        }
    }
}

/// Runs `work` on a background queue and awaits the result, so a blocking
/// synchronous call never executes on (or blocks) the caller's thread. Used
/// by the below-iOS-27 activation path, where the only available API —
/// synchronous `setActive` — warns and can hang the main thread while audio
/// hardware responds when called from it.
func performOffMain<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { (cont: CheckedContinuation<T, Error>) in
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                cont.resume(returning: try work())
            } catch {
                cont.resume(throwing: error)
            }
        }
    }
}

#if os(iOS)
import AVFoundation

/// `AudioSessionConfiguring` backed by `AVAudioSession`: category
/// `.playAndRecord` with `.defaultToSpeaker` (iPad has no earpiece, and the
/// speaker route plays even with the hardware mute switch set). Activation
/// awaits the system's asynchronous activate API on iOS 27+; below iOS 27
/// there is no asynchronous API, and the synchronous `setActive` warns and
/// can block the main thread while audio hardware responds when called from
/// it — so it runs off the main thread via `performOffMain` and is awaited.
struct SystemAudioSessionConfig: AudioSessionConfiguring {
    func configureForPlayRecord() async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        if #available(iOS 27.0, *) {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                session.activate(options: []) { activated, error in
                    if let error {
                        cont.resume(throwing: error)
                    } else if activated {
                        cont.resume()
                    } else {
                        cont.resume(throwing: NSError(
                            domain: NSPOSIXErrorDomain, code: Int(EACCES),
                            userInfo: [NSLocalizedDescriptionKey:
                                "Audio session activation failed without an error"]))
                    }
                }
            }
        } else {
            try await performOffMain { try session.setActive(true) }
        }
    }
}
#endif

/// The launch-time audio-session factory: `SystemAudioSessionConfig` on iOS,
/// where `AVAudioSession` exists; the no-op everywhere else (macOS dev
/// builds) — the same platform-guard precedent as `launchDefaultHaptics()`.
func launchDefaultAudioSessionConfig() -> AudioSessionConfiguring {
    #if os(iOS)
    return SystemAudioSessionConfig()
    #else
    return NoAudioSessionConfig()
    #endif
}
