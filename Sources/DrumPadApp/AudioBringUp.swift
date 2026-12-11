// AudioBringUp.swift — the audio bring-up / degraded-recovery seam, split
// out of `AppState` (the coordinator): session configuration, engine start,
// the held retry closure, and the "never silent" degraded contract. The
// `@Published audioDegraded` mirror stays on the coordinator; this seam
// reports every change through `onDegradedChanged`. Same extraction pattern
// as `RecordingGesture`: the seam is created by `AppState.init` and wired
// through callback properties at the END of init (self cannot be captured
// before full initialization). AppState reaches these methods through four
// one-line forwarders with signatures unchanged from before the split.

import Foundation
import os

/// Owns audio bring-up: the session-configuration + engine-start path shared
/// by `launch` and the degraded-state retry, the held retry closure, and the
/// degraded flag's failure contract ("never silent": log the failing stage,
/// flip `audioDegraded`, retry on foreground return).
@MainActor
final class AudioBringUp {
    // MARK: - Coordinator callbacks (set at the end of AppState.init)

    /// Sets the coordinator's `@Published private(set) audioDegraded` mirror
    /// (replaces the direct assignments this seam made before the split).
    var onDegradedChanged: (Bool) -> Void = { _ in }
    /// Reads the coordinator's degraded mirror — the guard `retryAudio()` and
    /// `restartAudioIfStopped()` check. The mirror is the single source of
    /// truth, so `launch`'s catch can flip it directly without desyncing.
    var isDegraded: () -> Bool = { false }
    /// Assigns the coordinator's `audio` engine property (replaces
    /// `audio = playback` in `startEngine`).
    var onEngineStarted: (PadAudio) -> Void = { _ in }
    /// Ends an in-flight record gesture through the coordinator's pinned
    /// abort path (replaces the `[weak self]` capture in the
    /// `SystemAudioInterruptionRecovery.onInterruptionBegan` hook).
    var onRecordGestureAbort: () async -> Void = {}
    /// Sets the coordinator's `audioInterruptionRecovery` property at the
    /// point `startEngine` assigns it (the property stays on the coordinator:
    /// `AudioInterruptionRecoveryTests` reads `state.audioInterruptionRecovery`
    /// to pin the retention).
    var onRecoveryRetained: (AudioInterruptionRecovering) -> Void = { _ in }
    /// Returns the coordinator's current engine for
    /// `restartAudioIfStopped`'s `AudioPlaybackRestarting` cast.
    var currentEngine: () -> PadAudio = { SilentAudio() }
    /// The `PadLayout.padRange` × `session.voiceBuffer(forPad:)` gather
    /// `startEngine` builds before `AudioPlayback` start.
    var voiceBuffers: () -> [Int: [Float]] = { [:] }

    // MARK: - Seam state

    /// Retry closure re-running the session configuration and engine start:
    /// held from the first successful `startEngine` (and by `launch`'s audio
    /// catch when bring-up fails), so even a restart failure deep in a
    /// session has the full bring-up available as its recovery. `retryAudio()`
    /// guards on the degraded mirror; `startEngine` refreshes the closure on
    /// every success.
    private var audioRetry: (() async throws -> Void)?

    // MARK: - Bring-up

    /// The audio bring-up path shared by `launch` and the degraded-state
    /// retry (`retryAudio()`): configure the play-and-record session first,
    /// then start the engine and wire interruption recovery. Each stage logs
    /// one line naming itself when it throws, so a degraded launch leaves a
    /// diagnosable trace instead of a silent catch-all.
    func startEngine(audioSession: AudioSessionConfiguring,
                     sampleRate: Double,
                     sessionConfigTimeout: TimeInterval,
                     interruptionRecovery: AudioInterruptionRecovering) async throws {
        do {
            // Bounded: the system's activation completion may never fire, and
            // an unbounded await would hang launch forever. A timeout throws
            // into this same catch — the stage is logged like any other
            // session failure, and launch's degrade contract takes over.
            try await audioSession.configureForPlayRecord(boundedBy: sessionConfigTimeout)
        } catch {
            logAudioFailure(stage: "session configuration", error: error)
            throw error
        }
        let buffers = voiceBuffers()
        let playback = AudioPlayback(sampleRate: sampleRate, buffers: buffers)
        do {
            try playback.start()
        } catch {
            logAudioFailure(stage: "engine start", error: error)
            throw error
        }
        onEngineStarted(playback)
        // Wire interruption/route-change recovery to the started engine:
        // after an iOS interruption the pads would otherwise stay silent
        // for the rest of the session. The no-op default keeps tests and
        // non-iOS hosts unchanged.
        interruptionRecovery.startObserving(on: playback)
        // A BEGAN interruption (Siri, a call, an alarm) takes the mic and
        // stops the recorder: end any in-flight record gesture through the
        // pinned abort path so the truncated capture is discarded, never
        // committed. The seam is captured weakly — the coordinator retains
        // this seam, so a strong capture would be a retain cycle.
        // The downcast keeps the protocol unchanged: tests, previews, and
        // macOS hosts keep the no-op recovery.
        if let system = interruptionRecovery as? SystemAudioInterruptionRecovery {
            system.onInterruptionBegan = { [weak self] in
                await self?.onRecordGestureAbort()
            }
            // A restart that fails after an interruption or route change is
            // reported here instead of vanishing into silence: logged and
            // flagged like any other audio failure, with the held bring-up
            // retry available on the next foreground return.
            system.onRestartFailure = { [weak self] error in
                self?.handleAudioRestartFailure(error)
            }
            // The success counterpart: a notification-path restart that
            // brings the engine back after an earlier failure cleared this
            // state's degrade flag — audio is live again, the status note
            // goes away without waiting for a foreground return.
            system.onRestartSuccess = { [weak self] in
                self?.handleAudioRestartSuccess()
            }
        }
        // Retain the recovery for the life of the state (see the property
        // doc on the coordinator): its observer blocks capture it weakly.
        onRecoveryRetained(interruptionRecovery)
        // Hold the bring-up retry from every successful bring-up, so a
        // restart failure later in the session (`handleAudioRestartFailure`)
        // still has the full recovery available, not just another plain
        // restart attempt.
        holdAudioRetry(audioSession: audioSession,
                       sampleRate: sampleRate,
                       sessionConfigTimeout: sessionConfigTimeout,
                       interruptionRecovery: interruptionRecovery)
    }

    /// Stores the closure `retryAudio()` runs: a full re-run of the session
    /// configuration and engine start with the parameters this state's last
    /// bring-up used. Held from the first successful `startEngine` (and by
    /// `launch`'s audio catch when bring-up fails itself).
    func holdAudioRetry(audioSession: AudioSessionConfiguring,
                                sampleRate: Double,
                                sessionConfigTimeout: TimeInterval,
                                interruptionRecovery: AudioInterruptionRecovering) {
        audioRetry = { [weak self] in
            guard let self else { return }
            try await self.startEngine(audioSession: audioSession,
                                       sampleRate: sampleRate,
                                       sessionConfigTimeout: sessionConfigTimeout,
                                       interruptionRecovery: interruptionRecovery)
        }
    }

    /// Attempts to recover degraded audio: re-runs the session
    /// configuration and engine start that the held retry closure captured.
    /// On success the started engine replaces the dead backend and
    /// `audioDegraded` clears; a failure stays degraded (`startEngine` has
    /// logged it) for the next foreground return. No-op when the state never
    /// degraded.
    func retryAudio() async {
        guard isDegraded(), let retry = audioRetry else { return }
        do {
            try await retry()
            onDegradedChanged(false)
        } catch {
            // startEngine logged this failure; stay degraded.
        }
    }

    /// Re-arms the audio engine when the app returns to the foreground:
    /// iOS stops the `AVAudioEngine` on backgrounding, and a switch that was
    /// not an interruption posts no notification for
    /// `SystemAudioInterruptionRecovery` to act on, so the engine would stay
    /// stopped for the rest of the session. The conditional cast keeps the
    /// default `SilentAudio` backend (and any non-restartable fake) a safe
    /// no-op, and the guarded no-op-while-running behavior lives in
    /// `AudioPlayback.restartIfStopped` — this adds no second start path and
    /// never double-starts a running engine. A restart that throws is never
    /// swallowed: it logs, flips `audioDegraded` (so the status area shows
    /// it and the next foreground return's `retryAudio()` runs the full
    /// bring-up), and a restart that succeeds clears the flag — the engine
    /// is live again.
    func restartAudioIfStopped() {
        guard let playback = currentEngine() as? AudioPlaybackRestarting else { return }
        do {
            try playback.restartIfStopped()
            if isDegraded() {
                onDegradedChanged(false)
            }
        } catch {
            handleAudioRestartFailure(error)
        }
    }

    /// Reports an engine restart that failed (an ended interruption or a
    /// route change the foreground restart could not undo): one logged line
    /// naming the stage and error, and `audioDegraded` for the status area —
    /// the same "never silent" contract the launch degrade path holds. The
    /// held bring-up retry (from the last successful `startEngine`) is the
    /// recovery the next foreground return runs.
    private func handleAudioRestartFailure(_ error: any Error) {
        logAudioFailure(stage: "engine restart", error: error)
        onDegradedChanged(true)
    }

    /// Reports a notification-path restart that succeeded (the recovery's
    /// `onRestartSuccess` hook): the engine is live again, so the degrade
    /// flag a failed restart set clears here — the same "cleared when audio
    /// is live again" contract `retryAudio()` and `restartAudioIfStopped()`
    /// hold, and no stale "Audio unavailable" note survives a recovered
    /// restart.
    private func handleAudioRestartSuccess() {
        guard isDegraded() else { return }
        onDegradedChanged(false)
    }

    /// One line naming the audio stage that failed and the error, so a
    /// degraded launch leaves a diagnosable trace instead of pure silence
    /// (BUGS.md, found 2026-12-11). `os.Logger` needs macOS 14; below that
    /// floor nothing is logged (the same availability floor as
    /// `ScreenAwakeRearm`).
    private func logAudioFailure(stage: String, error: any Error) {
        if #available(macOS 14, iOS 17, *) {
            Logger(subsystem: "com.drumpad.DrumPadApp", category: "Audio")
                .error("audio unavailable at \(stage, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}
