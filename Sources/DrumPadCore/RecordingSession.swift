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
enum RecordAction: Equatable {
    case pendingLongPress(pad: Int)
    case recordingStarted(pad: Int)
    case cancelled
    case stopped(pad: Int, reason: StopReason)
}

// MARK: - StopReason

/// Why a recording stopped.
enum StopReason: Equatable {
    case manual
    case autoCap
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

    /// Auto-cap duration in seconds (PLAN.md §8).
    static let autoCapSeconds: Double = 8.0

    /// The session's current state.
    private(set) var state: RecordState = .idle

    /// The candidate pad index during a pending long-press (nil when idle or recording).
    private var candidatePad: Int?

    /// The time the candidate pad was pressed.
    private var candidateDownTime: Double?

    /// The pad index currently recording (nil when idle or candidate pending).
    private var recordingPad: Int?

    /// The time the current recording started (nil when not recording).
    private var recordingStartTime: Double?

    /// Handles a pad press.
    ///
    /// - During `.idle`, starts a candidate long-press and returns `.pendingLongPress(pad:)`.
    /// - During `.recording`, stops the current recording (manual stop) and returns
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
            // Any press during recording stops it manually.
            return stopRecording(reason: .manual)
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
    /// - If currently recording, stops the recording (manual stop) and returns
    ///   `.stopped(pad:, reason: .manual)` — the recording must not continue
    ///   on a pad the child is no longer touching.
    /// - If there is no candidate and no recording, returns `nil` (no-op).
    ///
    /// - Returns: `.cancelled` or `.stopped(pad:, reason: .manual)` when the
    ///   release ended a gesture, or nil when there was none.
    func padUp() -> RecordAction? {
        switch state {
        case .recording:
            // Releasing the recording pad ends the recording manually.
            return stopRecording(reason: .manual)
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
                recordingPad = pad
                recordingStartTime = now
                state = .recording(pad: pad)
                return .recordingStarted(pad: pad)
            }
            return nil

        case .recording:
            // Check if the auto-cap has been reached.
            guard let pad = recordingPad, let startTime = recordingStartTime else {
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

    /// Ends the current recording: clears the recording pad and start time and
    /// returns the state to `.idle`. Returns no action — `commit` uses this
    /// when the stop action itself is not part of the outcome.
    private func endRecording() {
        recordingPad = nil
        recordingStartTime = nil
        state = .idle
    }

    /// Ends the current recording and returns its `.stopped` action. The
    /// caller must be in the `.recording` state, which guarantees
    /// `recordingPad` is set.
    private func stopRecording(reason: StopReason) -> RecordAction {
        let stoppedPad = recordingPad!
        endRecording()
        return .stopped(pad: stoppedPad, reason: reason)
    }
}
