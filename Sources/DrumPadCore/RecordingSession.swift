// RecordingSession.swift — Pure-logic record-gesture state machine.

import Foundation

// MARK: - RecordState

/// The recording session's current state.
enum RecordState: Equatable {
    case idle
    case recording(pad: Int)
}

// MARK: - RecordAction

/// An action returned by RecordingSession methods.
///
/// Public so the app target (RecordingGesture's record lifecycle) can branch on the
/// gesture's transitions; the session itself stays internal.
public enum RecordAction: Equatable {
    case pendingLongPress(pad: Int)
    case recordingStarted(pad: Int)
    case cancelled
    case stopped(pad: Int, reason: StopReason)
}

// MARK: - StopReason

/// Why a recording stopped.
public enum StopReason: Equatable {
    case manual
    case autoCap
    /// A manual stop (release or second press) less than
    /// `minimumRecordingDuration` after arming: an accidental micro-recording
    /// the app layer discards instead of committing as the pad's sound.
    case tooShort
}

// MARK: - RecordingSession

/// Pure-logic state machine for the record gesture lifecycle.
///
/// Converts pad press/release events and time ticks into recording state transitions:
/// - Long-press (0.6 s) arms recording (red pulse).
/// - Long-press again or 8 s auto-cap stops it.
/// - `commit` delegates to `VoicePool.setOverride` for validation and normalization.
///
/// The session holds no timers; the caller supplies elapsed time via `at:` and `now:` parameters.
final class RecordingSession {
    /// Long-press threshold in seconds (PLAN.md §8).
    static let longPressThreshold: Double = 0.6

    /// Auto-cap duration in seconds (PLAN.md §8): the single definition of the
    /// 8-second recording limit. `VoicePool.maxDurationSeconds` — the override
    /// buffer cap the pool accepts and the app backend truncates captures to —
    /// derives from it, so the gesture's stop and the buffer's cap cannot drift
    /// apart and silently truncate a full-length recording.
    static let autoCapSeconds: Double = 8.0

    /// Minimum recording duration in seconds: a manual stop (release or
    /// second press) with less elapsed recording time is `.tooShort`, so an
    /// accidental micro-recording never replaces the pad's kit sound. The
    /// 8 s auto-cap path is never `.tooShort` (8 s ≥ any floor).
    static let minimumRecordingDuration: Double = 0.5

    /// The session's current state.
    private(set) var state: RecordState = .idle

    /// The candidate pad index during a pending long-press (nil when idle or recording).
    private var candidatePad: Int?

    /// The candidate pad read-out: non-nil only while a long-press is held
    /// below `longPressThreshold` (`.idle` with a held candidate). Cleared by
    /// `padUp` and by the arming `tick`, so it is never stale.
    var pendingPad: Int? { candidatePad }

    /// The time the candidate pad was pressed.
    private var candidateDownTime: Double?

    /// The time the current recording started (nil when not recording).
    /// Set exactly when `state` is `.recording(pad:)`, cleared with it; the
    /// recording pad itself lives in the state's associated value, so there
    /// is no second copy of it to drift.
    private var recordingStartTime: Double?

    /// Handles a pad press.
    ///
    /// - During `.idle`, starts a candidate long-press and returns `.pendingLongPress(pad:)`.
    /// - During `.recording`, stops the current recording and returns
    ///   `.stopped(pad:, reason: .tooShort)` when less than
    ///   `minimumRecordingDuration` have elapsed since arming, else
    ///   `.stopped(pad:, reason: .manual)`.
    ///
    /// - Parameters:
    ///   - pad: The pad index (0–15) that was pressed.
    ///   - time: The current elapsed time in seconds.
    /// - Returns: The action, or nil if the press is invalid (should not happen in practice).
    func padDown(pad: Int, at time: Double) -> RecordAction? {
        // A press outside 0–15 carries no pad: ignore it without changing state.
        guard PadLayout.isValid(pad) else { return nil }
        switch state {
        case .idle:
            // Start a candidate long-press.
            candidatePad = pad
            candidateDownTime = time
            return .pendingLongPress(pad: pad)
        case .recording:
            // Any press during recording stops it. The pad comes from the
            // state's associated value — no force-unwrap needed.
            return stopManual(at: time)
        }
    }

    /// Handles a pad release.
    ///
    /// Ends the hold in every case: a release means the finger has left the
    /// pad, so the gesture is over.
    ///
    /// - If a candidate long-press is pending (held less than the threshold or
    ///   more), cancels the candidate and returns `.cancelled` — the candidate
    ///   can no longer be held, so a later `tick` must not arm it.
    /// - If currently recording, stops the recording and returns
    ///   `.stopped(pad:, reason: .tooShort)` when less than
    ///   `minimumRecordingDuration` have elapsed since arming (an accidental
    ///   micro-recording the app layer discards), else
    ///   `.stopped(pad:, reason: .manual)` — the recording must not continue
    ///   on a pad the child is no longer touching.
    /// - If there is no candidate and no recording, returns `nil` (no-op).
    ///
    /// - Parameter time: The current elapsed time in seconds (the release clock).
    /// - Returns: `.cancelled`, `.stopped(pad:, reason:)`, or nil when there
    ///   was no gesture.
    func padUp(at time: Double) -> RecordAction? {
        switch state {
        case .recording:
            // Releasing the recording pad ends the recording; the pad comes
            // from the state's associated value.
            return stopManual(at: time)
        case .idle:
            break
        }
        guard candidatePad != nil, candidateDownTime != nil else {
            return nil
        }
        // Candidate cleared either way: the finger left before a tick() armed
        // the recording, so the gesture is abandoned — a later tick must not
        // start a recording on a pad that is no longer held.
        candidatePad = nil
        candidateDownTime = nil
        return .cancelled
    }

    /// Advances the session state based on elapsed time.
    ///
    /// - If a candidate long-press has been held for `longPressThreshold`, starts the recording
    ///   and returns `.recordingStarted(pad:)`.
    /// - If currently recording and `autoCapSeconds` have elapsed, stops the recording and
    ///   returns `.stopped(pad:, reason: .autoCap)`.
    /// - Otherwise returns `nil`.
    ///
    /// - Parameter now: The current elapsed time in seconds.
    /// - Returns: The action if a transition occurred, or nil.
    func tick(now: Double) -> RecordAction? {
        switch state {
        case .idle:
            // Check if the candidate long-press has reached the threshold.
            guard let pad = candidatePad, let downTime = candidateDownTime else {
                return nil
            }
            let heldDuration = now - downTime
            if heldDuration >= RecordingSession.longPressThreshold {
                // Long-press threshold reached: start recording.
                candidatePad = nil
                candidateDownTime = nil
                recordingStartTime = now
                state = .recording(pad: pad)
                return .recordingStarted(pad: pad)
            }
            return nil

        case .recording:
            // Check if the auto-cap has been reached. The start time is set
            // whenever the state is `.recording`, so a nil here would mean
            // drifted state; treat it as "nothing to cap" rather than trap.
            guard let startTime = recordingStartTime else {
                return nil
            }
            let elapsed = now - startTime
            if elapsed >= RecordingSession.autoCapSeconds {
                // Auto-cap reached: stop recording.
                return stopRecording(reason: .autoCap)
            }
            return nil
        }
    }

    /// Seconds left before the auto-cap stops the recording, or nil when no
    /// recording is running.
    ///
    /// Pure read-out of the recording clock: computed from `recordingStartTime`
    /// — the same state `tick(now:)` consults — so a drifted state (recording
    /// without a start time) reports nil rather than trapping. Clamped at 0,
    /// so a `now` past the cap never goes negative. No state change.
    ///
    /// - Parameter now: The current elapsed time in seconds.
    /// - Returns: The remaining seconds, or nil unless the state is `.recording`.
    func recordingRemaining(now: Double) -> Double? {
        guard case .recording = state, let startTime = recordingStartTime else {
            return nil
        }
        return max(0, RecordingSession.autoCapSeconds - (now - startTime))
    }

    /// Commits the current recording by calling `VoicePool.setOverride`.
    ///
    /// Ends the current recording (state returns to `.idle`) regardless of whether the commit
    /// succeeds or throws. Propagates the pool's `VoicePoolError` (pad range, empty buffer,
    /// buffer too long, non-finite sample).
    ///
    /// - Parameters:
    ///   - buffer: The recorded audio samples.
    ///   - pad: The pad index to set the override for.
    ///   - pool: The voice pool to update.
    /// - Throws: `VoicePoolError` from the pool's `setOverride` method.
    func commit(_ buffer: [Float], forPad pad: Int, to pool: VoicePool) throws {
        // End the recording regardless of the commit outcome.
        endRecording()

        // Delegate to the pool's validation and normalization.
        try pool.setOverride(buffer, forPad: pad)
    }

    // MARK: - Private

    /// Ends the current recording: clears the recording start time and
    /// returns the state to `.idle`. The recording pad itself lives in the
    /// state's associated value, so there is no second copy of it to clear.
    /// Returns no action — `commit` uses this when the stop action itself is
    /// not part of the outcome.
    private func endRecording() {
        recordingStartTime = nil
        state = .idle
    }

    /// Stops a running recording from a manual end (release or second press):
    /// `.tooShort` when less than `minimumRecordingDuration` have elapsed
    /// since arming, `.manual` otherwise. Both end the recording. The pad
    /// comes from the state's associated value via `stopRecording`.
    private func stopManual(at time: Double) -> RecordAction? {
        let elapsed = time - (recordingStartTime ?? time)
        return stopRecording(reason: elapsed < RecordingSession.minimumRecordingDuration
            ? .tooShort : .manual)
    }

    /// Ends the current recording and returns its `.stopped` action. The pad
    /// comes from the state's associated value — no force-unwrap needed. If
    /// the state is not `.recording` (drifted state), returns nil rather than
    /// trapping.
    private func stopRecording(reason: StopReason) -> RecordAction? {
        guard case .recording(let stoppedPad) = state else { return nil }
        endRecording()
        return .stopped(pad: stoppedPad, reason: reason)
    }
}
