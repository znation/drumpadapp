// RecordingSessionTests.swift — Tests for RecordingSession record-gesture state machine.

import XCTest
@testable import DrumPadCore

final class RecordingSessionTests: XCTestCase {

    // MARK: - Helper

    /// Creates a VoicePool with a default kit assignment for testing.
    private func makePool() throws -> VoicePool {
        // Use the default kit (pads 0–15 map to KitSound cases in order).
        let kit = KitAssignment.defaultKit
        return try VoicePool(sampleRate: 48000.0, kitAssignment: kit.mapping)
    }

    /// Arms recording on pad 3 by pressing at time 0 and ticking past the
    /// long-press threshold (0.6 s). Use in tests that need an active recording
    /// without caring about the arm transition's return value.
    private func armRecordingOnPad3(_ session: RecordingSession) {
        _ = session.padDown(pad: 3, at: 0.0)
        _ = session.tick(now: 0.6)
    }

    /// Arms a recording on pad 3, commits `buffer` for `pad`, and asserts the
    /// commit throws `expected` (a `VoicePoolError`) — and that the recording
    /// still ends in `.idle`, because commit always ends the recording even
    /// when it throws. Returns the session and pool so callers can add
    /// residue/override assertions. Any error other than a `VoicePoolError`
    /// propagates and fails the test, matching the inlined pattern this replaces.
    private func assertCommitThrows(
        _ buffer: [Float],
        pad: Int,
        expected: VoicePoolError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> (session: RecordingSession, pool: VoicePool) {
        let session = RecordingSession()
        let pool = try makePool()
        armRecordingOnPad3(session)
        // Arming must actually take: commit ends the recording regardless of
        // its outcome, so without this check a silently-failed arm would let
        // every call site pass.
        XCTAssertEqual(session.state, .recording(pad: 3), file: file, line: line)
        do {
            try session.commit(buffer, forPad: pad, to: pool)
            XCTFail("Expected an error to be thrown", file: file, line: line)
        } catch let error as VoicePoolError {
            XCTAssertEqual(error, expected, file: file, line: line)
        }
        XCTAssertEqual(session.state, .idle, file: file, line: line)
        return (session, pool)
    }

    // MARK: - Acceptance Criteria Tests

    func testFreshSessionIsIdle() {
        let session = RecordingSession()
        XCTAssertEqual(session.state, .idle)
    }

    func testShortTapNeverStartsRecording() {
        let session = RecordingSession()

        // Press pad 3 at time 0.
        let action1 = session.padDown(pad: 3, at: 0.0)
        XCTAssertEqual(action1, .pendingLongPress(pad: 3))

        // Release at 0.3 s (before the 0.6 s threshold).
        let action2 = session.padUp(at: 0.3)
        XCTAssertEqual(action2, .cancelled)

        // State stays idle.
        XCTAssertEqual(session.state, .idle)
    }

    func testPadUpWithNoCandidateReturnsNil() {
        let session = RecordingSession()
        let action = session.padUp(at: 0.0)
        XCTAssertNil(action)
    }

    func testLongPressThresholdBoundary() {
        let session = RecordingSession()

        // Press pad 3 at time 0.
        _ = session.padDown(pad: 3, at: 0.0)

        // Tick at 0.59 s (before the threshold): no transition.
        let action1 = session.tick(now: 0.59)
        XCTAssertNil(action1)
        XCTAssertEqual(session.state, .idle)

        // Tick at 0.6 s (exactly at the threshold): recording starts.
        let action2 = session.tick(now: 0.6)
        XCTAssertEqual(action2, .recordingStarted(pad: 3))
        XCTAssertEqual(session.state, .recording(pad: 3))
    }

    /// The pending-candidate read-out tracks the held long-press: nil with no
    /// gesture, the pad index while a candidate is held below the threshold,
    /// and nil again once the tick arms the recording or a release cancels it.
    func testPendingPadTracksTheHeldCandidate() {
        let session = RecordingSession()
        XCTAssertNil(session.pendingPad, "a fresh session holds no candidate")

        _ = session.padDown(pad: 3, at: 0.0)
        XCTAssertEqual(session.pendingPad, 3, "the held candidate is readable while pending")

        // A tick below the threshold keeps the candidate pending.
        XCTAssertNil(session.tick(now: 0.5))
        XCTAssertEqual(session.pendingPad, 3)

        // The arming tick clears it: the recording lives in `state`.
        XCTAssertEqual(session.tick(now: 0.6), .recordingStarted(pad: 3))
        XCTAssertNil(session.pendingPad)

        // A release cancels the pending candidate — fresh session, so the
        // armed recording above is not in the way.
        let cancelled = RecordingSession()
        _ = cancelled.padDown(pad: 7, at: 0.0)
        XCTAssertEqual(cancelled.pendingPad, 7)
        _ = cancelled.padUp(at: 0.2)
        XCTAssertNil(cancelled.pendingPad, "a release cancels the candidate")
    }

    func testFurtherTicksBeforeCapReturnNil() {
        let session = RecordingSession()

        // Press and reach the threshold to start recording.
        armRecordingOnPad3(session)
        XCTAssertEqual(session.state, .recording(pad: 3))

        // Further ticks before the cap (8 s) return nil.
        let action1 = session.tick(now: 1.0)
        XCTAssertNil(action1)
        let action2 = session.tick(now: 5.0)
        XCTAssertNil(action2)
        let action3 = session.tick(now: 7.9)
        XCTAssertNil(action3)
        XCTAssertEqual(session.state, .recording(pad: 3))
    }

    func testAutoCapStopsRecording() {
        let session = RecordingSession()

        // Press at 0, start recording at 0.6.
        armRecordingOnPad3(session)
        XCTAssertEqual(session.state, .recording(pad: 3))

        // Tick just before the 8 s auto-cap.
        let action1 = session.tick(now: 8.5)  // 8.5 - 0.6 = 7.9 s of recording.
        XCTAssertNil(action1)
        XCTAssertEqual(session.state, .recording(pad: 3))

        // Tick at exactly 8 s of recording (8.6 s total).
        let action2 = session.tick(now: 8.6)  // 8.6 - 0.6 = 8.0 s.
        XCTAssertEqual(action2, .stopped(pad: 3, reason: .autoCap))
        XCTAssertEqual(session.state, .idle)

        // After the auto-cap the session is idle again: a fresh long-press
        // on another pad must arm cleanly, with no residue from the ended
        // recording.
        let press = session.padDown(pad: 7, at: 8.7)
        XCTAssertEqual(press, .pendingLongPress(pad: 7))
        let start = session.tick(now: 9.3)  // 9.3 - 8.7 = 0.6 s threshold.
        XCTAssertEqual(start, .recordingStarted(pad: 7))
        XCTAssertEqual(session.state, .recording(pad: 7))
    }

    // MARK: - Recording countdown read-out

    func testRecordingRemainingNilWhenIdleAndWhenCandidatePending() {
        let session = RecordingSession()
        // A fresh session is not recording: no countdown.
        XCTAssertNil(session.recordingRemaining(now: 0.0))

        // A candidate long-press below the 0.6 s threshold is not yet a
        // recording: still no countdown.
        _ = session.padDown(pad: 3, at: 0.0)
        XCTAssertNil(session.recordingRemaining(now: 0.3))
        // Releasing the candidate keeps it nil.
        _ = session.padUp(at: 0.3)
        XCTAssertNil(session.recordingRemaining(now: 0.3))
    }

    func testRecordingRemainingCountsDownFromTheAutoCap() {
        let session = RecordingSession()
        armRecordingOnPad3(session)
        XCTAssertEqual(session.recordingRemaining(now: 0.6), 8.0)
        // Halfway through the cap: 4 s left.
        XCTAssertEqual(session.recordingRemaining(now: 4.6)!, 4.0, accuracy: 1e-9)
        // Before the cap fires (elapsed 7.4 s): 0.6 s left — the read-out is
        // never negative and reaches 0 only at the cap itself.
        XCTAssertEqual(session.recordingRemaining(now: 8.0)!, 0.6, accuracy: 1e-9)
        XCTAssertEqual(session.recordingRemaining(now: 8.6)!, 0.0, accuracy: 1e-9)
        // A `now` past the cap clamps at 0 rather than going negative.
        XCTAssertEqual(session.recordingRemaining(now: 20.0), 0.0)
    }

    func testRecordingRemainingNilAfterManualStop() {
        let session = RecordingSession()
        armRecordingOnPad3(session)
        XCTAssertEqual(try XCTUnwrap(session.recordingRemaining(now: 1.0)), 7.6, accuracy: 1e-9)
        // A manual stop ends the recording: the countdown clears.
        _ = session.padUp(at: 1.2)
        XCTAssertNil(session.recordingRemaining(now: 1.0))
    }

    func testAnyPressDuringRecordingStopsItManually() {
        let session = RecordingSession()

        // Press pad 3, start recording.
        armRecordingOnPad3(session)
        XCTAssertEqual(session.state, .recording(pad: 3))

        // Press pad 7 during recording (elapsed 0.6 s, past the minimum):
        // stops the current recording manually.
        let action = session.padDown(pad: 7, at: 1.2)
        XCTAssertEqual(action, .stopped(pad: 3, reason: .manual))
        XCTAssertEqual(session.state, .idle)

        // It does not start a new candidate.
        let tickAction = session.tick(now: 1.1)
        XCTAssertNil(tickAction)
        XCTAssertEqual(session.state, .idle)
    }

    func testCandidateOnDifferentPadAfterCancelledStartsCleanly() {
        let session = RecordingSession()

        // First candidate on pad 5, cancelled by a short tap.
        _ = session.padDown(pad: 5, at: 0.0)
        let cancelAction = session.padUp(at: 0.7)
        XCTAssertEqual(cancelAction, .cancelled)
        XCTAssertEqual(session.state, .idle)

        // Second candidate on pad 5, reaches threshold.
        _ = session.padDown(pad: 5, at: 1.0)
        let startAction = session.tick(now: 1.6)
        XCTAssertEqual(startAction, .recordingStarted(pad: 5))
        XCTAssertEqual(session.state, .recording(pad: 5))
    }

    func testCommitWhileRecordingEndsAndOverrides() throws {
        let session = RecordingSession()
        let pool = try makePool()

        // Start recording pad 3.
        armRecordingOnPad3(session)
        XCTAssertEqual(session.state, .recording(pad: 3))

        // Prepare a test buffer (1 second of audio at 48 kHz).
        let buffer = Array(repeating: Float(0.5), count: 48000)

        // Commit the buffer.
        try session.commit(buffer, forPad: 3, to: pool)

        // State returns to idle.
        XCTAssertEqual(session.state, .idle)

        // The pool's voice for pad 3 is now the override (peak-normalized).
        let voice = pool.voice(forPad: 3)
        XCTAssertNotNil(voice)
        XCTAssertEqual(voice?.pad, 3)
        XCTAssertEqual(voice?.buffer.count, 48000)
        // Peak-normalized: max absolute sample is 1.0 (or within 1e-6).
        let maxSample = voice!.buffer.map { abs($0) }.max()!
        XCTAssertEqual(maxSample, 1.0, accuracy: 1e-6)
    }

    func testCommitWithEmptyBufferThrowsButEndsRecording() throws {
        // Commit an empty buffer: should throw but end the recording.
        _ = try assertCommitThrows([], pad: 3, expected: .emptyBuffer)
    }

    func testCommitPropagatesOutOfRangeError() throws {
        // Commit for pad 16 (out of range): should throw.
        let (session, _) = try assertCommitThrows(
            Array(repeating: Float(0.5), count: 48000), pad: 16, expected: .padOutOfRange(16))

        // The rejected pad left no residue: a new long-press on a valid pad
        // still arms cleanly after the failed commit.
        let press = session.padDown(pad: 3, at: 1.0)
        XCTAssertEqual(press, .pendingLongPress(pad: 3))
        let start = session.tick(now: 1.6)
        XCTAssertEqual(start, .recordingStarted(pad: 3))
        XCTAssertEqual(session.state, .recording(pad: 3))
    }

    func testCommitWithNegativePadThrowsAndLeavesIdle() throws {
        // Commit for pad -1: the pool's negative-side pad guard must fire.
        let (_, pool) = try assertCommitThrows(
            Array(repeating: Float(0.5), count: 48000), pad: -1, expected: .padOutOfRange(-1))

        // commit always ends the recording, even when it throws, and the
        // rejected negative pad left no override behind.
        XCTAssertFalse(pool.hasOverride(pad: 3))
        XCTAssertFalse(pool.hasOverride(pad: 15))
    }

    func testCommitPropagatesBufferTooLongError() throws {
        // Commit a buffer that's 8 s + 1 sample: should throw.
        _ = try assertCommitThrows(
            Array(repeating: Float(0.5), count: 48000 * 8 + 1),
            pad: 3,
            expected: .bufferTooLong(samples: 48000 * 8 + 1, cap: 48000 * 8))
    }

    func testReleaseAfterThresholdCancelsCandidate() {
        let session = RecordingSession()

        // Press pad 3 at 0.0; release at 0.7 (held past the 0.6 s threshold)
        // but before any tick() has armed the recording.
        _ = session.padDown(pad: 3, at: 0.0)
        let release = session.padUp(at: 0.7)
        XCTAssertEqual(release, .cancelled)
        XCTAssertEqual(session.state, .idle)

        // A later tick must not start a recording: the pad is no longer held.
        let tickAction = session.tick(now: 0.8)
        XCTAssertNil(tickAction)
        XCTAssertEqual(session.state, .idle)
    }

    func testReleaseDuringRecordingStopsItManually() {
        let session = RecordingSession()

        // Long-press arms a recording on pad 2.
        _ = session.padDown(pad: 2, at: 0.0)
        let start = session.tick(now: 0.6)
        XCTAssertEqual(start, .recordingStarted(pad: 2))
        XCTAssertEqual(session.state, .recording(pad: 2))

        // Releasing the pad during the recording ends it manually — the
        // finger left the pad, the recording must not continue. (Elapsed
        // 0.6 s is past the 0.5 s minimum-duration floor.)
        let stop = session.padUp(at: 1.2)
        XCTAssertEqual(stop, .stopped(pad: 2, reason: .manual))
        XCTAssertEqual(session.state, .idle)

        // And no auto-cap fires afterwards for the ended recording.
        XCTAssertNil(session.tick(now: 8.7))
        XCTAssertEqual(session.state, .idle)
    }

    func testPadDownWithOutOfRangePadIsIgnored() {
        let session = RecordingSession()

        // Pad 16 is outside 0–15: the press must be rejected (nil) and
        // must not start a candidate long-press.
        XCTAssertNil(session.padDown(pad: 16, at: 0.0))
        XCTAssertEqual(session.state, .idle)

        // Even after the threshold window, no recording starts.
        XCTAssertNil(session.tick(now: 1.0))
        XCTAssertEqual(session.state, .idle)
    }

    func testInvalidPadPressDoesNotDisturbArmedCandidate() {
        // An out-of-range press while a candidate is pending must be ignored
        // without touching the candidate: a later tick still arms the
        // recording on the originally held pad.
        let session = RecordingSession()
        _ = session.padDown(pad: 5, at: 0.0)
        XCTAssertNil(session.padDown(pad: 16, at: 0.2))
        XCTAssertNil(session.padDown(pad: -3, at: 0.3))
        XCTAssertEqual(session.tick(now: 0.6), .recordingStarted(pad: 5))
        XCTAssertEqual(session.state, .recording(pad: 5))
    }

    func testInvalidPadPressDoesNotDisturbRunningRecording() {
        // An out-of-range press during a recording must not stop it; the
        // eventual release still reports the recording's own pad.
        let session = RecordingSession()
        _ = session.padDown(pad: 9, at: 0.0)
        _ = session.tick(now: 0.6)
        XCTAssertNil(session.padDown(pad: 16, at: 0.7))
        XCTAssertNil(session.padDown(pad: -1, at: 0.8))
        XCTAssertEqual(session.state, .recording(pad: 9))
        // Elapsed 0.5 s from arming — exactly at the floor, still manual.
        XCTAssertEqual(session.padUp(at: 1.1), .stopped(pad: 9, reason: .manual))
        XCTAssertEqual(session.state, .idle)
    }

    func testPadDownWithNegativePadIsIgnored() {
        let session = RecordingSession()

        XCTAssertNil(session.padDown(pad: -1, at: 0.0))
        XCTAssertEqual(session.state, .idle)
    }

    func testInvalidPadDuringRecordingDoesNotStopIt() {
        let session = RecordingSession()

        // Start recording pad 3.
        armRecordingOnPad3(session)
        XCTAssertEqual(session.state, .recording(pad: 3))

        // A press on an invalid pad index is ignored and does not stop the recording.
        XCTAssertNil(session.padDown(pad: 99, at: 1.0))
        XCTAssertEqual(session.state, .recording(pad: 3))

        // The valid manual stop still works afterwards.
        let action = session.padDown(pad: 7, at: 2.0)
        XCTAssertEqual(action, .stopped(pad: 3, reason: .manual))
        XCTAssertEqual(session.state, .idle)
    }

    // MARK: - Constants

    func testConstantsMatchPlan() {
        XCTAssertEqual(RecordingSession.longPressThreshold, 0.6)
        XCTAssertEqual(RecordingSession.autoCapSeconds, 8.0)
        XCTAssertEqual(RecordingSession.minimumRecordingDuration, 0.5)
    }

    /// The override buffer cap shares this constant's single definition: if
    /// `VoicePool.maxDurationSeconds` ever regains its own literal and drifts
    /// above the auto-cap, the app backend's capture truncation would silently
    /// cut the tail of a recording the gesture still counted as full-length.
    func testMaxDurationSecondsDerivesFromAutoCap() {
        XCTAssertEqual(VoicePool.maxDurationSeconds, RecordingSession.autoCapSeconds)
    }

    // MARK: - Minimum-duration floor (accidental micro-recording)

    func testPadUpBelowMinimumDurationStopsTooShort() {
        let session = RecordingSession()
        armRecordingOnPad3(session)  // armed at 0.6

        // Release at 1.0: elapsed 0.4 s < 0.5 s floor.
        let stop = session.padUp(at: 1.0)
        XCTAssertEqual(stop, .stopped(pad: 3, reason: .tooShort))
        XCTAssertEqual(session.state, .idle)
    }

    func testSecondPressBelowMinimumDurationStopsTooShort() {
        let session = RecordingSession()
        armRecordingOnPad3(session)  // armed at 0.6

        // A second-finger press at 0.9: elapsed 0.3 s < 0.5 s floor.
        let stop = session.padDown(pad: 5, at: 0.9)
        XCTAssertEqual(stop, .stopped(pad: 3, reason: .tooShort))
        XCTAssertEqual(session.state, .idle)
    }

    func testPadUpExactlyAtMinimumDurationStopsManually() {
        let session = RecordingSession()
        armRecordingOnPad3(session)  // armed at 0.6

        // Release at 1.1: elapsed exactly 0.5 s — the floor is inclusive.
        let stop = session.padUp(at: 1.1)
        XCTAssertEqual(stop, .stopped(pad: 3, reason: .manual))
        XCTAssertEqual(session.state, .idle)
    }

    func testAutoCapIsNeverTooShort() {
        let session = RecordingSession()
        armRecordingOnPad3(session)  // armed at 0.6

        // The 8 s auto-cap runs far past any floor: never `.tooShort`.
        let stop = session.tick(now: 8.6)
        XCTAssertEqual(stop, .stopped(pad: 3, reason: .autoCap))
        XCTAssertEqual(session.state, .idle)
    }
}
