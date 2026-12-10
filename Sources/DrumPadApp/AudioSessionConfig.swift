// AudioSessionConfig.swift — the app-layer audio-session seam: the only file
// in the repo referencing AVAudioSession. On iOS the shared session must be
// put in `.playAndRecord` before the engine starts, so pads sound with the
// hardware mute switch off and the mic path can record; the default
// `NoAudioSessionConfig` makes tests, previews, and macOS hosts need
// nothing, following the `SilentHaptics`/`NoRemapStore` precedent.

import Foundation

/// Configures the shared audio session for simultaneous playback and record.
protocol AudioSessionConfiguring {
    /// Puts the session in play-and-record and activates it. Throws when the
    /// system refuses; the caller degrades to silence (the launch contract).
    func configureForPlayRecord() throws
}

/// No-op `AudioSessionConfiguring`: the default backend for tests and previews.
struct NoAudioSessionConfig: AudioSessionConfiguring {
    func configureForPlayRecord() throws {}
}

#if os(iOS)
import AVFoundation

/// `AudioSessionConfiguring` backed by `AVAudioSession`: category
/// `.playAndRecord` with `.defaultToSpeaker` (iPad has no earpiece, and the
/// speaker route plays even with the hardware mute switch set), activated so
/// the engine and the mic path share one live session.
struct SystemAudioSessionConfig: AudioSessionConfiguring {
    func configureForPlayRecord() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)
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
