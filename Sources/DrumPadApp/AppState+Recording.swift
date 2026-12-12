// AppState+Recording.swift — AppState's record-gesture forwarding
// lifecycle, split out of AppState.swift as a pure move (bodies and doc
// comments unchanged): the press/release/tick/abort seam that forwards to
// `RecordingGesture`, the countdown mirror refresh, the mic-permission
// request, and the session's recorded-override restore. The class's stored
// state, `init`, `launch`, `sync()`, and the audio forwarders stay in
// AppState.swift.

import Foundation
import DrumPadCore

extension AppState {
    // MARK: - Record gesture lifecycle

    /// Starts (or manually stops) the record gesture on a pad; the lifecycle
    /// state machine lives in `RecordingGesture`. Async: a manual stop awaits
    /// the mic backend's finalization, which suspends instead of blocking the
    /// caller. No-op while microphone access is not granted, and no-op while
    /// remap learn mode is armed (`learningPad != nil`): a long-press then is
    /// refused, leaving the gesture slot free and learn mode untouched.
    /// A record press ends an in-flight "Test all pads" sweep:
    /// `stopTestSweep()` runs before the press so the sweep's remaining pads
    /// never sound into the mic — the counterpart of `toggleTestSweep`'s
    /// armed-recording guard, with the child's long-press (explicit intent)
    /// winning over the grown-up's diagnostic. The `learningPad` guard stays
    /// first: a press refused in learn mode never touches the sweep.
    func recordPress(pad: Int) async {
        guard learningPad == nil else { return }
        stopTestSweep()
        await recording.press(pad: pad)
    }

    /// Ends the in-flight record gesture on the held pad; see
    /// `RecordingGesture.release()`. Async for the same reason as
    /// `recordPress`.
    func recordRelease() async {
        await recording.release()
    }

    /// Advances the record gesture's state machine to the injected clock;
    /// see `RecordingGesture.tick()`. Async for the same reason as
    /// `recordPress`.
    func tickRecordGesture() async {
        await recording.tick()
        refreshCountdownMirror()
    }

    /// Aborts the in-flight record gesture without committing — the app is
    /// going to the background, or the MIDI session has just dropped to
    /// `.disconnected` (the pad's release note never arrives, so the
    /// auto-cap would commit the severed stream's last seconds), so a
    /// recording the child never chose to finish must not commit what the
    /// mic captured meanwhile (see
    /// `RecordingGesture.abort()`). Async for the same reason as
    /// `recordPress`.
    ///
    /// Announces `recordAborted` ("Recording Pad N stopped — not saved")
    /// through the accessibility seam when a real armed capture is
    /// discarded — the `recordingPad` mirror is non-nil only while the
    /// capture is armed, so idle aborts, pending-candidate aborts, and
    /// too-short discards (which never reach here through this path) stay
    /// silent. The pad is captured before the abort so the announcement
    /// names the pad whose capture was discarded.
    func abortRecordGesture() async {
        let abortedPad = recordingPad
        await recording.abort()
        refreshCountdownMirror()
        if let abortedPad {
            announcer.announce(AccessibilityAnnouncement.recordAborted(pad: abortedPad))
        }
    }

    /// Refreshes the `recordingSecondsRemaining` mirror from the session's
    /// recording clock, assigning only when the value differs so idle updates
    /// (no recording, mirror already nil) do not republish. After a stop or
    /// auto-cap the session reports nil, so the countdown clears.
    private func refreshCountdownMirror() {
        let remaining = session.recordingRemainingSeconds(now: now())
        if remaining != recordingSecondsRemaining {
            recordingSecondsRemaining = remaining
        }
    }

    /// Requests microphone access through the permission seam and reports
    /// whether it was granted; see `RecordingGesture.requestPermission`.
    func requestMicPermission(completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        recording.requestPermission(completion: completion)
    }

    /// Restores every pad to its kit sound for this session — the grown-ups
    /// "restore pad sounds": discards this session's recorded overrides via
    /// `PadSession.resetOverrides()`, the app-layer model of the brief's
    /// "recordings vanish when the app restarts". Nothing is persisted (there
    /// is nothing to persist) and no published state beyond the existing
    /// mirrors changes; the reset is observable per strike through
    /// `PadSessionOutcome.voiceIsOverride`. Remap bindings, master volume,
    /// and flash state are untouched.
    ///
    /// Announces `recordingsRestored` through the accessibility seam when the
    /// reset reverts at least one recording; a no-recordings restore (and any
    /// repeat restore) stays silent, per the no-op-paths-announce-nothing
    /// contract.
    func restorePadSounds() {
        let hadRecordings = !session.recordedPads().isEmpty
        session.resetOverrides()
        if hadRecordings {
            announcer.announce(AccessibilityAnnouncement.recordingsRestored)
        }
        sync()
    }
}
