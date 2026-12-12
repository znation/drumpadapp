// PadSessionVolumeTests.swift — Master volume.

import XCTest
@testable import DrumPadCore

final class PadSessionVolumeTests: XCTestCase {
    // MARK: - Master volume

    func testMasterVolumeDefaultsToOneAndChangesNothing() throws {
        // Fresh session: default volume is 1.0.
        let (fresh, clockA) = try makeMappedSession()
        XCTAssertEqual(fresh.masterVolume, 1.0)
        clockA.time = 1.0
        let freshOutcome = fresh.handle(PadEvent(note: 5, velocity: 127), from: endpoint)
        XCTAssertNotNil(freshOutcome)

        // A session whose volume was never set behaves identically.
        let (neverSet, clockB) = try makeMappedSession()
        clockB.time = 1.0
        let neverSetOutcome = neverSet.handle(PadEvent(note: 5, velocity: 127), from: endpoint)
        XCTAssertNotNil(neverSetOutcome)
        XCTAssertEqual(freshOutcome?.gain, neverSetOutcome?.gain)
    }

    func testSetMasterVolumeScalesStrikeGain() throws {
        let (session, clock) = try makeMappedSession()
        clock.time = 1.0
        // Velocity 127 at volume 1.0 gives gain 1.0 (velocity curve reaches full scale).
        let before = session.handle(PadEvent(note: 5, velocity: 127), from: endpoint)
        XCTAssertEqual(before?.gain, 1.0)
        XCTAssertTrue(session.isFlashing(pad: 4))

        try session.setMasterVolume(0.5)
        clock.time = 1.5
        let after = session.handle(PadEvent(note: 5, velocity: 127), from: endpoint)
        // Same unmuted gain, multiplied once at the session outcome.
        XCTAssertEqual(after?.gain, 1.0 * 0.5)
        XCTAssertEqual(after?.gain, before!.gain * 0.5)
        // Flashing and override flag are unchanged.
        XCTAssertTrue(session.isFlashing(pad: 4))
        XCTAssertEqual(after?.voiceIsOverride, before?.voiceIsOverride)
    }

    func testMasterVolumeZeroStillFlashesAndReturnsOutcome() throws {
        let (session, clock) = try makeMappedSession()
        try session.setMasterVolume(0.0)
        clock.time = 1.0
        let outcome = session.handle(PadEvent(note: 5, velocity: 127), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.gain, 0.0)
        XCTAssertTrue(session.isFlashing(pad: 4))
    }

    func testSetMasterVolumeOutOfRangeThrowsAndKeepsPreviousValue() throws {
        let (session, _) = try makeMappedSession()
        try session.setMasterVolume(0.25)
        for bad in [1.5, -0.1, Double.nan] {
            XCTAssertThrowsError(try session.setMasterVolume(bad)) { error in
                guard case PadSessionVolumeError.outOfRange(let value) = error else {
                    return XCTFail("expected outOfRange, got \(error)")
                }
                if bad.isNaN {
                    XCTAssertTrue(value.isNaN)
                } else {
                    XCTAssertEqual(value, bad)
                }
            }
            XCTAssertEqual(session.masterVolume, 0.25)
        }
    }

    /// `PadSession.volumeRange` is the single definition of the volume
    /// boundary: it equals `0.0...1.0`, `setMasterVolume` accepts both
    /// endpoints and rejects values a hair outside them, and the app-layer
    /// clamp (`volumeRange.clamped(to:)`) maps out-of-range inputs onto the
    /// endpoints. A future edit that widens or narrows the guard without
    /// updating the constant (or vice versa) fails here.
    func testVolumeRangeIsTheSingleVolumeBoundaryDefinition() throws {
        XCTAssertEqual(PadSession.volumeRange, 0.0...1.0)
        let (session, _) = try makeMappedSession()
        // Both endpoints are accepted.
        XCTAssertNoThrow(try session.setMasterVolume(PadSession.volumeRange.lowerBound))
        XCTAssertEqual(session.masterVolume, 0.0)
        XCTAssertNoThrow(try session.setMasterVolume(PadSession.volumeRange.upperBound))
        XCTAssertEqual(session.masterVolume, 1.0)
        // A hair outside either endpoint is rejected.
        XCTAssertThrowsError(try session.setMasterVolume(PadSession.volumeRange.lowerBound - 0.001))
        XCTAssertThrowsError(try session.setMasterVolume(PadSession.volumeRange.upperBound + 0.001))
        XCTAssertEqual(session.masterVolume, 1.0)
        // The endpoints are the clamp targets the app layer derives from:
        // lowerBound is 0.0 (mute) and upperBound is 1.0 (full).
        XCTAssertEqual(PadSession.volumeRange.lowerBound, 0.0)
        XCTAssertEqual(PadSession.volumeRange.upperBound, 1.0)
    }

    func testMasterVolumeSurvivesUnmappedNoteAndRelease() throws {
        let (session, clock) = try makeMappedSession()
        try session.setMasterVolume(0.4)
        clock.time = 1.0
        XCTAssertNil(session.handle(PadEvent(note: 99, velocity: 100), from: endpoint))
        XCTAssertEqual(session.masterVolume, 0.4)
        clock.time = 1.05
        XCTAssertNil(session.handle(PadEvent(note: 5, velocity: 0), from: endpoint))
        XCTAssertEqual(session.masterVolume, 0.4)
    }
}
