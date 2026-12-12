// RecordingGesture.swift — App-layer record-gesture state machine: owns the
// mic-capture and permission seams and routes the `RecordAction` stream from
// `PadSession`'s `RecordingSession`, so `AppState` stays a mirroring/routing
// coordinator. Extracted from AppState.swift by the organize role 2026-12-09.

import Foundation
import DrumPadCore

/// Drives one record gesture across `PadSession`'s owned `RecordingSession`:
/// a fresh press begins the pending long-press, the session arms the
/// recording at its long-press threshold (0.6 s) or stops it at the auto-cap
/// (8 s), and captured samples commit through the session as the pad's audio
/// override.
///
/// `AppState` owns one gesture and forwards its public record API
/// (`recordPress`, `recordRelease`, `tickRecordGesture`,
/// `requestMicPermission`, `permissionStatus`) here. The gesture reports back
/// through the two wiring callbacks `AppState.init` sets:
/// `onRecordingPadChange` republishes the `recordingPad` mirror, and
/// `onOverrideCommit` swaps the committed buffer through the audio seam.
///
/// The mic and permission seams are injected like `AppState`'s other seams:
/// tests run headlessly with fakes, and `launch` attaches the real
/// `AVMicCapture` backend via `attachMic(_:)`.
@MainActor
final class RecordingGesture {
    private let session: PadSession
    private let now: () -> Double
    /// The microphone capture seam the gesture records through. Injected so
    /// tests run headlessly; the default backend records nothing. `launch`
    /// swaps in the real `AVMicCapture` backend.
    private var mic: MicCapture
    /// The microphone-permission seam gating the gesture: presses no-op
    /// while access is not granted. Injected so tests never hit the system
    /// dialog; the default grants so dev builds proceed.
    private let permission: MicPermissionProvider
    /// Whether the mic actually started for the armed gesture: distinguishes
    /// "capture is running" from "gesture armed but capture failed", so a
    /// failed start can never commit a buffer from a capture that never ran.
    private var captureArmed = false

    /// Reports the pad whose gesture is armed (nil when idle) — `AppState`
    /// sets this in `init` to update its `recordingPad` mirror. Default
    /// no-op; wiring happens after full state initialization.
    var onRecordingPadChange: (Int?) -> Void = { _ in }
    /// Swaps a committed override through the audio seam — `AppState` sets
    /// this in `init` to call `PadAudio.replace`. Default no-op.
    var onOverrideCommit: (Int, [Float]) -> Void = { _, _ in }
    /// Reports a recording that was lost: either its finalization threw
    /// (`mic.stop()` failed) or the pool rejected the captured buffer (a
    /// corrupt, non-finite, or over-length capture from a glitchy mic
    /// backend). Carries the 0-based pad whose capture was lost. The app
    /// layer surfaces that — flag and VoiceOver announcement — instead of
    /// letting the child's recording vanish silently. `AppState` wires this
    /// in `init`; the default no-op keeps non-wired hosts (tests, previews)
    /// unchanged.
    var onCaptureFailure: (Int) -> Void = {_ in }

    init(session: PadSession,
         now: @escaping () -> Double,
         mic: MicCapture,
         permission: MicPermissionProvider) {
        self.session = session
        self.now = now
        self.mic = mic
        self.permission = permission
    }

    /// The current microphone-access state, for the view's pre-prompt
    /// ordering (RootView shows the explanation only while `.notDetermined`).
    var permissionStatus: MicPermission { permission.status }

    /// Attaches the launch-time capture backend: `AppState.launch` swaps in
    /// the real `AVMicCapture` once the state exists.
    func attachMic(_ mic: MicCapture) {
        self.mic = mic
    }

    /// Requests microphone access through the permission seam and reports
    /// whether it was granted — RootView's pre-prompt confirm button calls
    /// this before starting the pending gesture.
    func requestPermission(completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        permission.request(completion: completion)
    }

    /// Starts (or manually stops) the record gesture on a pad: a fresh press
    /// begins the pending long-press, and a press while the pad records
    /// stops it manually. No-op while microphone access is not granted (the
    /// pre-prompt flow in `RootView` requests it first). Drives `PadSession`'s
    /// owned `RecordingSession` with the injected clock. Async: a manual
    /// stop awaits the mic backend's finalization, which suspends instead of
    /// blocking the caller.
    func press(pad: Int) async {
        guard permission.status == .granted else { return }
        await handle(session.record(pad: pad, at: now()))
    }

    /// Ends the in-flight record gesture on the held pad: a candidate
    /// long-press is cancelled, an armed recording stops manually (and,
    /// when the mic captured samples, commits them). Async for the same
    /// reason as `press`.
    func release() async {
        await handle(session.release(at: now()))
    }

    /// Advances the record gesture's state machine to the injected clock:
    /// arms the recording at the 0.6 s long-press threshold, or stops it at
    /// the 8 s auto-cap. Async for the same reason as `press`.
    func tick() async {
        await handle(session.recordTick(now: now()))
    }

    /// Aborts the in-flight record gesture without committing — the app is
    /// going to the background, so the child never chose to finish the
    /// recording (the privacy promise: nothing the child did not mean to
    /// record keeps running unattended). An armed capture is disarmed and
    /// stopped with its buffer discarded (the backend's `stop()` finalizes
    /// the recorder and its defer deletes the capture file); a pending
    /// long-press below the threshold is simply cancelled. The mic-stop
    /// await suspends instead of blocking the ticker, like `.stopped`'s.
    func abort() async {
        guard captureArmed else {
            // No capture is running (idle, or a pending candidate): the
            // session's release clears the candidate, and the `.cancelled`
            // branch of `handle` commits nothing.
            await handle(session.release(at: now()))
            return
        }
        // Disarm FIRST: `handle`'s `.stopped` branch guards on `captureArmed`
        // and returns before its `mic.stop()`/`applyRecordingOverride`
        // commit path, so routing the session's release now ends the gesture
        // and clears the mirror without committing the half-captured buffer.
        captureArmed = false
        await handle(session.release(at: now()))
        // The await suspends while the backend finalizes the discarded
        // capture; a NEW gesture may arm during it, so republish the pad
        // actually recording when it returns.
        _ = try? await mic.stop()
        onRecordingPadChange(session.recordingPad)
    }

    /// Routes one `RecordAction` from the session: reports the armed pad
    /// through `onRecordingPadChange` and drives the injected `MicCapture`
    /// seam.
    ///
    /// - `.recordingStarted`: announces the pad and starts capture; a failed
    ///   start ends the gesture immediately so nothing stays armed, and is
    ///   reported through `onCaptureFailure(pad)` — the capture never began, but
    ///   the child's hold and voice were for a recording that cannot exist.
    /// - `.stopped`: clears the mirror and commits only when capture actually
    ///   started (`captureArmed`); a committed override goes to
    ///   `onOverrideCommit`, which swaps the pad's audio buffer; a lost
    ///   capture is reported through `onCaptureFailure(pad)`. The mic's
    ///   `stop()` await suspends during backend finalization instead of
    ///   blocking the caller, so the grid and ticker keep running while a
    ///   capture's file settles.
    /// - `.pendingLongPress` / `.cancelled`: no state change.
    private func handle(_ action: RecordAction?) async {
        guard let action else { return }
        switch action {
        case .recordingStarted(let pad):
            onRecordingPadChange(pad)
            do {
                try mic.start()
                captureArmed = true
            } catch {
                // Capture cannot run: end the gesture now so no armed state
                // survives and no buffer can commit from a capture that
                // never started. The child held the pad and spoke for a
                // recording that could not exist — report the loss (the
                // release above republishes a nil pad, which never clears
                // the flag; only arming a NEW gesture does).
                await handle(session.release(at: now()))
                onCaptureFailure(pad)
            }
        case .stopped(let pad, let reason):
            onRecordingPadChange(nil)
            guard captureArmed else { return }
            captureArmed = false
            if reason == .tooShort {
                // An accidental micro-recording: finalize the capture (the
                // backend's stop() deletes the capture file, as `abort`'s
                // does) and discard it — no commit, no override, and no
                // capture-failure flag: a discard is intended, not a failed
                // capture. The pad's strike already sounded its kit voice at
                // note-on, so the pad keeps its kit sound.
                _ = try? await mic.stop()
                onRecordingPadChange(session.recordingPad)
                return
            }
            // The await suspends while the backend finalizes the capture —
            // the caller is never held — and during that suspension the user
            // may arm a NEW recording on another pad. A throw is NOT the same
            // as "nothing recorded": the backend failed to finalize, so the
            // child's recording is lost and must be reported, not swallowed.
            let buffer: [Float]?
            do {
                buffer = try await mic.stop()
            } catch {
                // Republish in case a newer gesture armed while we waited,
                // then surface the failure.
                onRecordingPadChange(session.recordingPad)
                onCaptureFailure(pad)
                return
            }
            guard let buffer else {
                // Republish in case a newer gesture armed while we waited.
                onRecordingPadChange(session.recordingPad)
                return
            }
            // Commit through the pool's validation and peak normalization via
            // `applyRecordingOverride`, which never touches the gesture state:
            // the gesture this buffer belongs to already ended when `.stopped`
            // was reported, and `commitRecording` would end whatever recording
            // is in progress now — possibly a newer one armed during the await.
            var commitRejected = false
            do {
                try session.applyRecordingOverride(buffer, forPad: pad)
                if let override = session.voiceBuffer(forPad: pad) {
                    onOverrideCommit(pad, override)
                }
            } catch {
                // The pool rejected the capture (corrupt, non-finite, or
                // over-length samples — what a glitchy mic backend can hand
                // back): the child's recording is lost, so report it the
                // same way a thrown `mic.stop()` is, not swallow it into a
                // silent no-commit. The report is deferred until AFTER the
                // republish below: `AppState`'s `onRecordingPadChange` clears
                // the failure flag when a NON-nil pad republishes, so a newer
                // gesture armed during the await would otherwise wipe the
                // freshly raised flag.
                commitRejected = true
            }
            // The gesture state may have moved on during the await (a newer
            // recording armed on another pad); republish the pad actually
            // recording so the UI mirror is never left stale.
            onRecordingPadChange(session.recordingPad)
            if commitRejected {
                onCaptureFailure(pad)
            }
        case .pendingLongPress, .cancelled:
            break
        }
    }
}
