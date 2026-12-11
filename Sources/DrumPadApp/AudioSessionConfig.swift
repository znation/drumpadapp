// AudioSessionConfig.swift — the app-layer audio-session configuration seam:
// puts the shared AVAudioSession in `.playAndRecord` on iOS so pads sound
// with the hardware mute switch off and the mic path can record; the default
// `NoAudioSessionConfig` makes tests, previews, and macOS hosts need
// nothing, following the `SilentHaptics`/`NoRemapStore` precedent.
// (`AudioInterruptionRecovery.swift` also references `AVAudioSession` for
// interruption notifications.)

import Foundation

/// Configures the shared audio session for simultaneous playback and record.
protocol AudioSessionConfiguring {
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

#if os(iOS)
import AVFoundation

/// `AudioSessionConfiguring` backed by `AVAudioSession`: category
/// `.playAndRecord` with `.defaultToSpeaker` (iPad has no earpiece, and the
/// speaker route plays even with the hardware mute switch set). Activation
/// awaits the system's asynchronous activate API on iOS 27+ — the synchronous
/// `setActive` warns and can block the main thread while audio hardware
/// responds; below iOS 27 there is no asynchronous API, and those platforms
/// do not warn.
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
            try session.setActive(true)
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
