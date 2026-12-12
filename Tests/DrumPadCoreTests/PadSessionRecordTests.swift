// PadSessionRecordTests.swift — Record-gesture integration, late-commit overrides, reset,
// recordedPads, and the countdown read-out.

import XCTest
@testable import DrumPadCore

final class PadSessionRecordTests: XCTestCase {
    // MARK: - Record-gesture integration

    func testRecordGestureArmsAndSuppressesRecordingPadStrikes() throws {
        let (session, clock) = try makeMappedSession()

        // Long-press pad 3: pending.
        let press = session.record(pad: 3, at: 0)
        XCTAssertEqual(press, .pendingLongPress(pad: 3))
        XCTAssertFalse(session.isRecording)

        // Before the threshold, tick does nothing.
        XCTAssertNil(session.recordTick(now: 0.5))
        XCTAssertFalse(session.isRecording)

        // Past the threshold, recording arms.
        let started = session.recordTick(now: 0.7)
        XCTAssertEqual(started, .recordingStarted(pad: 3))
        XCTAssertTrue(session.isRecording)

        // Strikes of pad 3 (note 4) while recording are suppressed.
        clock.time = 1.0
        let strike = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertNil(strike)
        XCTAssertFalse(session.isFlashing(pad: 3))

        // Strikes of another pad (note 5 → pad 4) still route.
        let other = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(other)
        XCTAssertEqual(other?.pad, 4)
    }

    func testPendingLongPressDoesNotSuppressStrikesOfItsPad() throws {
        let (session, clock) = try makeMappedSession()

        // Long-press pad 3 below the 0.6 s threshold: pending, not recording.
        XCTAssertEqual(session.record(pad: 3, at: 0), .pendingLongPress(pad: 3))
        XCTAssertNil(session.recordingPad, "a pending press is not a recording")
        XCTAssertFalse(session.isRecording)

        // The GUI tap seam: a strike of the pending pad plays and flashes —
        // the child's tap sounds its kit voice while the gesture waits to arm.
        let struck = session.strike(pad: 3, velocity: 100)
        XCTAssertNotNil(struck, "a pending long-press must not suppress its pad's strikes")
        XCTAssertEqual(struck?.pad, 3)
        XCTAssertTrue(session.isFlashing(pad: 3))

        // The hardware seam: handle() of the pending pad's note (note 4 →
        // pad 3) routes the same way.
        let handled = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertNotNil(handled)
        XCTAssertEqual(handled?.pad, 3)

        // The contrast the suppression guards rely on: once the gesture arms,
        // the same strikes ARE suppressed — the guard reads recordingPad, which
        // is nil only until the threshold.
        XCTAssertNotNil(session.recordTick(now: 0.7))
        XCTAssertTrue(session.isRecording)
        clock.time = 1.0
        XCTAssertNil(session.strike(pad: 3, velocity: 100))
        XCTAssertNil(session.handle(PadEvent(note: 4, velocity: 100), from: endpoint))
    }

    func testCommitRecordingMakesPadPlayOverride() throws {
        let (session, clock) = try makeArmedRecordingSession()

        // Commit a valid buffer.
        let buffer: [Float] = [0.5, -0.25, 0.125]
        try session.commitRecording(buffer, forPad: 3)
        XCTAssertFalse(session.isRecording)

        // Next strike of pad 3 plays the override.
        clock.time = 2.0
        let outcome = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertTrue(outcome!.voiceIsOverride)

        // Another pad still plays its kit voice.
        let other = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(other)
        XCTAssertEqual(other?.pad, 4)
        XCTAssertFalse(other!.voiceIsOverride)
    }

    func testAutoCapStopsRecordingAndPadPlaysKitVoice() throws {
        let (session, clock) = try makeArmedRecordingSession()

        // Tick at exactly 8 s of recording (8.6 total — same values as
        // RecordingSessionTests.testAutoCapStopsRecording to avoid the
        // 0.7+8.0−0.7 floating-point gap).
        let stopped = session.recordTick(now: 8.6)
        XCTAssertEqual(stopped, .stopped(pad: 3, reason: .autoCap))
        XCTAssertFalse(session.isRecording)

        // The pad plays its kit voice — no override was committed.
        clock.time = 9.0
        let outcome = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertFalse(outcome!.voiceIsOverride)
    }

    func testCommitRecordingWithInvalidBufferThrowsAndKeepsKitVoice() throws {
        let (session, clock) = try makeArmedRecordingSession()

        // An empty buffer is rejected by the pool.
        XCTAssertThrowsError(try session.commitRecording([], forPad: 3)) {
            assertEmptyBuffer($0)
        }

        // The recording ended even though the commit threw.
        XCTAssertFalse(session.isRecording)

        // The pad still plays its kit voice.
        clock.time = 2.0
        let outcome = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertFalse(outcome!.voiceIsOverride)
    }

    func testRecordAndRecordTickWithInvalidPadReturnNil() throws {
        let (session, _) = try makeMappedSession()

        // A press outside 0–15 carries no pad: ignored, no state change.
        XCTAssertNil(session.record(pad: 16, at: 0))
        XCTAssertNil(session.record(pad: -1, at: 0))
        XCTAssertFalse(session.isRecording)

        // With no candidate armed, ticks report no change even for the
        // same invalid indices — the delegating wrappers stay nil.
        XCTAssertNil(session.recordTick(now: 1.0))

        // A valid press still arms after the invalid ones.
        XCTAssertEqual(session.record(pad: 3, at: 2.0), .pendingLongPress(pad: 3))
    }

    func testCommitForDifferentPadEndsGestureAndOverridesNamedPad() throws {
        let (session, clock) = try makeArmedRecordingSession()

        // Commit names a different pad than the one recording: the gesture
        // still ends, but the override lands on the pad the commit named.
        try session.commitRecording([0.5, 0.25], forPad: 5)
        XCTAssertFalse(session.isRecording)

        clock.time = 2.0
        // The named pad (5) now plays its override.
        let named = session.handle(PadEvent(note: 6, velocity: 100), from: endpoint)
        XCTAssertNotNil(named)
        XCTAssertEqual(named?.pad, 5)
        XCTAssertTrue(named!.voiceIsOverride)

        // The recording pad (3) was never committed: it still plays its kit voice.
        let recorded = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertNotNil(recorded)
        XCTAssertEqual(recorded?.pad, 3)
        XCTAssertFalse(recorded!.voiceIsOverride)
    }

    // MARK: - applyRecordingOverride / recordingPad (state-free late-commit path)

    func testRecordingPadReportsTheArmedPadAndNilWhenIdle() throws {
        let (session, _) = try makeMappedSession()

        XCTAssertNil(session.recordingPad, "a fresh session records nothing")

        _ = session.record(pad: 3, at: 0)
        XCTAssertNil(session.recordingPad, "a pending long-press is not a recording")
        _ = session.recordTick(now: 0.6)
        XCTAssertEqual(session.recordingPad, 3, "the armed long-press is the recording pad")

        _ = session.release(at: 1.2)
        XCTAssertNil(session.recordingPad, "the release ends the gesture")
    }

    func testApplyRecordingOverrideDuringRecordingInstallsOverrideWithoutEndingGesture() throws {
        let (session, clock) = try makeArmedRecordingSession()
        XCTAssertEqual(session.recordingPad, 3)

        // A late commit for a DIFFERENT pad (5, note 6) must land the
        // override without touching the record-gesture state: unlike
        // `commitRecording`, the gesture survives the commit.
        try session.applyRecordingOverride([0.5, -0.25, 0.125], forPad: 5)
        XCTAssertEqual(session.recordingPad, 3, "the armed gesture is untouched by the commit")
        XCTAssertTrue(session.isRecording)

        // The named pad (5) now plays its override.
        clock.time = 1.0
        let named = session.handle(PadEvent(note: 6, velocity: 100), from: endpoint)
        XCTAssertNotNil(named)
        XCTAssertEqual(named?.pad, 5)
        XCTAssertTrue(named!.voiceIsOverride)

        // The recording pad (3) is still recording: its strike stays
        // suppressed (a killed gesture would let it play).
        XCTAssertNil(session.handle(PadEvent(note: 4, velocity: 100), from: endpoint))
    }

    func testApplyRecordingOverrideWithInvalidBufferThrowsAndKeepsGestureAlive() throws {
        let (session, clock) = try makeArmedRecordingSession()

        // An empty buffer is rejected by the pool's validation.
        XCTAssertThrowsError(try session.applyRecordingOverride([], forPad: 5)) {
            assertEmptyBuffer($0)
        }

        // The throw leaves the gesture exactly as it was (unlike a throwing
        // `commitRecording`, which ends the gesture even when it throws).
        XCTAssertEqual(session.recordingPad, 3)
        XCTAssertTrue(session.isRecording)

        // Pad 5 still plays its kit voice; pad 3's strike is still suppressed.
        clock.time = 1.0
        let named = session.handle(PadEvent(note: 6, velocity: 100), from: endpoint)
        XCTAssertNotNil(named)
        XCTAssertEqual(named?.pad, 5)
        XCTAssertFalse(named!.voiceIsOverride)
        XCTAssertNil(session.handle(PadEvent(note: 4, velocity: 100), from: endpoint))
    }

    func testApplyRecordingOverrideWithOutOfRangePadThrowsAndChangesNothing() throws {
        let (session, clock) = try makeMappedSession()

        XCTAssertThrowsError(try session.applyRecordingOverride([0.5], forPad: 16)) { error in
            XCTAssertEqual(error as? VoicePoolError, .padOutOfRange(16))
        }
        XCTAssertThrowsError(try session.applyRecordingOverride([0.5], forPad: -1)) { error in
            XCTAssertEqual(error as? VoicePoolError, .padOutOfRange(-1))
        }

        // Nothing installed: every pad still plays its kit voice.
        clock.time = 1.0
        let outcome = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertFalse(outcome!.voiceIsOverride)
    }

    // MARK: - Record gesture release

    func testReleaseCancelsPendingCandidateAndStopsRecording() throws {
        let (session, _) = try makeMappedSession()

        // With no gesture in flight, a release is a no-op.
        XCTAssertNil(session.release(at: 0.0))

        // A release during a pending long-press cancels the candidate.
        XCTAssertEqual(session.record(pad: 3, at: 0), .pendingLongPress(pad: 3))
        XCTAssertEqual(session.release(at: 0.3), .cancelled)
        XCTAssertFalse(session.isRecording)

        // The candidate is gone: a later tick past the threshold does not arm.
        XCTAssertNil(session.recordTick(now: 0.7))
        XCTAssertFalse(session.isRecording)

        // Arm a recording on pad 3; a release stops it manually (elapsed
        // 0.6 s is past the 0.5 s minimum-duration floor).
        _ = session.record(pad: 3, at: 1.0)
        XCTAssertEqual(session.recordTick(now: 1.7), .recordingStarted(pad: 3))
        XCTAssertTrue(session.isRecording)
        XCTAssertEqual(session.release(at: 2.3), .stopped(pad: 3, reason: .manual))
        XCTAssertFalse(session.isRecording)
    }

    func testIsFlashingWithOutOfRangePadIsAlwaysFalse() throws {
        let (session, clock) = try makeMappedSession()
        // Pad 4 flashes for its 0.2 s default duration.
        clock.time = 1.0
        XCTAssertNotNil(session.handle(PadEvent(note: 5, velocity: 100), from: endpoint))
        XCTAssertTrue(session.isFlashing(pad: 4))
        // Queries outside 0–15 never match any pad: the grid holds only real
        // pads, so out-of-range is false during and after a flash — an index
        // that can never flash stays false.
        XCTAssertFalse(session.isFlashing(pad: -1))
        XCTAssertFalse(session.isFlashing(pad: 16))
        clock.time = 1.3 // past the flash expiry
        session.advance(now: 1.3)
        XCTAssertFalse(session.isFlashing(pad: 4))
        XCTAssertFalse(session.isFlashing(pad: -1))
        XCTAssertFalse(session.isFlashing(pad: 16))
    }

    // MARK: - resetOverrides

    func testResetOverridesRestoresKitDefault() throws {
        let (session, clock) = try makeMappedSession()
        // Note 3 maps to pad 2 (notes 1–16 ascending → pads 0–15).
        clock.time = 1.0
        let before = session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)
        XCTAssertEqual(before?.pad, 2)
        XCTAssertFalse(before!.voiceIsOverride)

        // Commit an override on pad 2.
        try session.pool.setOverride([0.5, 0.3, 0.1], forPad: 2)
        clock.time = 1.05
        let afterOverride = session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)
        XCTAssertEqual(afterOverride?.pad, 2)
        XCTAssertTrue(afterOverride!.voiceIsOverride)

        // Reset — kit default returns.
        session.resetOverrides()
        clock.time = 1.1
        let afterReset = session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)
        XCTAssertEqual(afterReset?.pad, 2)
        XCTAssertFalse(afterReset!.voiceIsOverride)
    }

    // MARK: - recordedPads

    func testRecordedPadsListsOverridePadsAscending() throws {
        let (session, _) = try makeMappedSession()
        XCTAssertEqual(session.recordedPads(), [], "a fresh session records nothing")

        // Commits out of order: the result must still be ascending.
        try session.pool.setOverride([0.5, 0.3, 0.1], forPad: 5)
        try session.pool.setOverride([0.5, 0.3, 0.1], forPad: 2)
        XCTAssertEqual(session.recordedPads(), [2, 5])

        // A pad without an override never appears: pad 7 stays clean.
        XCTAssertFalse(session.pool.hasOverride(pad: 7))
        XCTAssertEqual(session.recordedPads(), [2, 5])

        session.resetOverrides()
        XCTAssertEqual(session.recordedPads(), [], "reset clears the list")
    }

    func testResetOverridesOnCleanSessionIsNoOp() throws {
        let (session, clock) = try makeMappedSession()
        // Record the outcomes for all mapped notes (1–16); the re-strikes
        // below use separate clock times, so no flash-expiry interference.
        var outcomesBefore: [Int: PadSessionOutcome?] = [:]
        for note in 1...16 {
            clock.time = Double(note) * 0.01
            let outcome = session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
            outcomesBefore[note] = outcome
        }
        session.resetOverrides()
        // Strikes after reset must return the same outcomes.
        for (note, expected) in outcomesBefore {
            clock.time = 100.0 + Double(note) * 0.01
            let outcome = session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
            // Both should be non-nil (all notes are mapped).
            assertOutcomesEqual(outcome, expected)
        }
        // No pad holds an override.
        for pad in 0..<16 {
            XCTAssertFalse(session.pool.hasOverride(pad: pad))
        }
    }

    func testResetOverridesLeavesUnrelatedStateIntact() throws {
        let (session, _) = try makeMappedSession()
        // Set a non-default master volume.
        try session.setMasterVolume(0.7)
        // Commit an override on pad 2.
        try session.pool.setOverride([0.5, 0.3, 0.1], forPad: 2)

        // Start a pending record gesture on pad 3.
        let press = session.record(pad: 3, at: 0)
        XCTAssertEqual(press, .pendingLongPress(pad: 3))

        // Reset overrides — gesture and volume should survive.
        session.resetOverrides()

        // The pending record gesture still returns .cancelled on release.
        let released = session.release(at: 0.3)
        XCTAssertEqual(released, .cancelled)

        // Master volume is untouched.
        XCTAssertEqual(session.masterVolume, 0.7)
    }

    // MARK: - Record countdown read-out

    func testRecordingRemainingSecondsPublicSurface() throws {
        let (session, _) = try makeSession()
        // Before any gesture: no countdown.
        XCTAssertNil(session.recordingRemainingSeconds(now: 0.0))

        // Arm at 0.6: the full 8 s remains at the arm instant.
        _ = session.record(pad: 3, at: 0.0)
        _ = session.recordTick(now: 0.6)
        XCTAssertEqual(session.recordingRemainingSeconds(now: 0.6), 8.0)
        // Mid-recording the read-out counts down.
        XCTAssertEqual(session.recordingRemainingSeconds(now: 4.6)!, 4.0, accuracy: 1e-9)

        // A manual release ends the gesture: the countdown clears.
        _ = session.release(at: 4.6)
        XCTAssertNil(session.recordingRemainingSeconds(now: 4.6))
    }
}

/// A mapped session with recording already armed on pad 3 — the opening
/// fixture of the six commit/apply-during-recording tests above, which all
/// need an active recording rather than the arm transition itself.
private func makeArmedRecordingSession() throws -> (PadSession, Clock) {
    let (session, clock) = try makeMappedSession()
    armRecordingOnPad3(session)
    return (session, clock)
}
