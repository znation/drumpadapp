// PadSessionFlashTests.swift — The soundless flash seam and flash expiry.

import XCTest
@testable import DrumPadCore

final class PadSessionFlashTests: XCTestCase {
    // MARK: - The soundless flash seam (used by the test sweep)

    /// `flash(pad:)` marks the pad flashing at the session's current time,
    /// and the flash expires `defaultFlashDurationSeconds` later — the seam
    /// the "Test all pads" sweep uses to give each pad visual feedback
    /// without striking it. A flash that never started, or one that skipped
    /// the duration (never expiring), fails here.
    func testFlashMarksPadFlashingUntilDurationExpires() throws {
        let (session, clock) = try makeMappedSession()
        clock.time = 1.0
        session.flash(pad: 4)
        XCTAssertTrue(session.isFlashing(pad: 4), "flash marks the pad immediately")
        session.advance(now: 1.0 + GridSessionState.defaultFlashDurationSeconds - 0.001)
        XCTAssertTrue(session.isFlashing(pad: 4), "just under the duration, still flashing")
        session.advance(now: 1.0 + GridSessionState.defaultFlashDurationSeconds)
        XCTAssertFalse(session.isFlashing(pad: 4), "the flash expires at the duration")
    }

    /// `flash(pad:)` silently ignores invalid indices — no crash, no throw:
    /// `GridSessionState.flash` traps on out-of-range indices, so the
    /// validation guard is the only thing keeping a bad sweep pad index
    /// from crashing the app.
    func testFlashSilentlyIgnoresInvalidPadIndices() throws {
        let (session, clock) = try makeSession()
        clock.time = 1.0
        session.flash(pad: -1)
        session.flash(pad: PadLayout.padRange.upperBound)
        session.flash(pad: Int.min)
        XCTAssertTrue(session.flashingPads.isEmpty, "no invalid index flashes anything")
    }

    func testUnmappedNoteReturnsNil() throws {
        let (session, _) = try makeMappedSession()

        // Note 99 is not in the mapped set.
        let outcome = session.handle(PadEvent(note: 99, velocity: 100), from: endpoint)
        XCTAssertNil(outcome)
    }

    func testReleaseOfMappedNoteFromNonSelectedEndpointReturnsNil() throws {
        let (session, clock) = try makeMappedSession()

        // B holds 3 distinct notes (50–52): below the 16-note qualification,
        // so A is selected and B's notes are not pad notes.
        for note in 50...52 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }

        // A strike of B's note is not a pad note in the selected endpoint's
        // note set: no trigger.
        clock.time = 1.0
        XCTAssertNil(session.handle(PadEvent(note: 51, velocity: 100), from: endpointB))

        // The release (velocity 0) of the SAME non-pad note is dropped before
        // port selection ever runs — nil, never an accidental trigger through
        // the selection's note set (it holds none of 50–52 either).
        clock.time = 1.05
        XCTAssertNil(session.handle(PadEvent(note: 51, velocity: 0), from: endpointB))

        // Nothing routed: no pad flashed.
        XCTAssertEqual(session.flashingPads, [])

        // A selected endpoint's strike still routes normally afterwards.
        clock.time = 2.0
        let outcome = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 4)
    }

    // MARK: - Flash expiry

    func testFlashExpiry() throws {
        let (session, clock) = try makeMappedSession()

        // Flash at time 1.0 (handle reads the session clock via `now`).
        clock.time = 1.0
        _ = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertTrue(session.isFlashing(pad: 4))

        // Advance to 1.1 — should still be flashing (0.2s expiry → expires at 1.2).
        session.advance(now: 1.1)
        XCTAssertTrue(session.isFlashing(pad: 4))

        // Advance to 1.2 — should clear (inclusive: expiry exactly at 1.2).
        session.advance(now: 1.2)
        XCTAssertFalse(session.isFlashing(pad: 4))
    }
}
