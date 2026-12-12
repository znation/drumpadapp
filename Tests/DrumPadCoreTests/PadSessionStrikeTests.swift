// PadSessionStrikeTests.swift — Zero-config flow, unmapped-note strikes, direct pad strikes,
// garbage discovery, and the live-endpoint strike gate.

import XCTest
@testable import DrumPadCore

final class PadSessionStrikeTests: XCTestCase {
    // MARK: - Zero-config flow

    func testZeroConfigFlow() throws {
        let (session, clock) = try makeSession()

        // Feed 16 distinct notes (1–16), interleaved (note 16 first).
        let notes = Array(1...16).shuffled()
        for note in notes {
            let outcome = session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
            // While mapping, handle returns nil.
            XCTAssertNil(outcome)
        }

        // After 16th distinct event, isMapped should be true.
        XCTAssertTrue(session.isMapped)

        // Now strike note 5 at velocity 100 — should trigger pad 4 (fifth ascending: notes 1-16 → pads 0-15).
        clock.time = 1.0
        let outcome = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 4) // note 5 is 5th ascending → pad index 4
        XCTAssertGreaterThan(outcome!.gain, 0.3)
        XCTAssertLessThan(outcome!.gain, 1.0)
        XCTAssertEqual(outcome?.note, 5)
        XCTAssertFalse(outcome!.voiceIsOverride)

        // Pad should be flashing.
        XCTAssertTrue(session.isFlashing(pad: 4))
    }

    /// Discovery progress through the session's public seam: distinct strikes
    /// raise `autoMapObservedCount` one by one, a repeat strike leaves it,
    /// and the count reaches 16 exactly when auto-map completes. The
    /// clear-remap reset is pinned in `AppStateRemapTests`
    /// (an empty note store is the only store state the criterion allows).
    func testAutoMapObservedCountTracksDiscoveryStrikes() throws {
        let (session, _) = try makeSession()
        XCTAssertEqual(session.autoMapObservedCount, 0)

        for note in [4, 2, 7] {
            XCTAssertNil(session.handle(PadEvent(note: note, velocity: 100), from: endpoint))
        }
        XCTAssertEqual(session.autoMapObservedCount, 3)

        // A repeat of an observed note adds no slot.
        XCTAssertNil(session.handle(PadEvent(note: 4, velocity: 100), from: endpoint))
        XCTAssertEqual(session.autoMapObservedCount, 3)

        // Complete discovery: 13 more distinct notes fill the 16 slots.
        for note in [1, 3, 5, 6] + Array(8...16) {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        XCTAssertTrue(session.isMapped)
        XCTAssertEqual(session.autoMapObservedCount, 16)
    }

    // MARK: - Releases and unmapped notes

    func testReleaseReturnsNil() throws {
        let (session, clock) = try makeMappedSession()

        // Flash pad 4 first.
        clock.time = 1.0
        _ = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertTrue(session.isFlashing(pad: 4))

        // Release (velocity 0) returns nil, doesn't change flash state.
        clock.time = 1.05
        let releaseOutcome = session.handle(PadEvent(note: 5, velocity: 0), from: endpoint)
        XCTAssertNil(releaseOutcome)
        XCTAssertTrue(session.isFlashing(pad: 4)) // still flashing
    }

    // MARK: - Direct pad strike (on-screen taps)

    func testStrikePlaysWithoutMappingAndSuppressesRecordingPad() throws {
        // The GUI tap seam: no hardware event ever completes auto-map, yet a
        // direct strike must play and flash immediately.
        let session = try PadSession(
            sampleRate: 48000,
            kitAssignment: KitAssignment.defaultKit.mapping,
            now: { 0 }
        )
        XCTAssertFalse(session.isMapped)
        let outcome = session.strike(pad: 4, velocity: 100)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertGreaterThan(outcome?.gain ?? 0, 0.3)
        XCTAssertTrue(session.flashingPads.contains(4))
        // Releases and out-of-range pads are no-ops.
        XCTAssertNil(session.strike(pad: 4, velocity: 0))
        XCTAssertNil(session.strike(pad: 16, velocity: 100))
        // The pad being recorded is the gesture itself: suppressed, like handle.
        XCTAssertNotNil(session.record(pad: 4, at: 0))
        // The gesture arms at the 0.6 s threshold via the ticker; only then
        // is the pad "recording" and a strike of it suppressed.
        XCTAssertNotNil(session.recordTick(now: 0.7))
        XCTAssertNil(session.strike(pad: 4, velocity: 100))
        XCTAssertNotNil(session.strike(pad: 5, velocity: 100))
    }

    // MARK: - Garbage discovery stream (velocity-0 releases are not strikes)

    func testMappedSessionIgnoresOutOfRangeStrikesWithoutResidue() throws {
        // In a mapped session, an out-of-range strike is not a pad strike:
        // it returns nil, leaves no gate or mapping residue, and a subsequent
        // in-range strike routes exactly as it would have without the junk.
        let (session, _) = try makeMappedSession()
        // Baseline: note 2 routes to pad 1 at this velocity.
        let before = session.handle(PadEvent(note: 2, velocity: 100), from: endpoint)
        XCTAssertNotNil(before)
        XCTAssertEqual(before?.pad, 1)

        // Junk strikes outside 0–127: dropped at the collector, mapper, and
        // gate — no outcome.
        XCTAssertNil(session.handle(PadEvent(note: 200, velocity: 100), from: endpoint))
        XCTAssertNil(session.handle(PadEvent(note: -1, velocity: 100), from: endpoint))
        XCTAssertNil(session.handle(PadEvent(note: 128, velocity: 100), from: endpoint))

        // Boundary strikes 0 and 127 are NOT in the mapped set (1–16), so
        // they return nil here — but for gate membership, not range.
        XCTAssertNil(session.handle(PadEvent(note: 0, velocity: 100), from: endpoint))
        XCTAssertNil(session.handle(PadEvent(note: 127, velocity: 100), from: endpoint))

        // The same in-range strike after the junk routes identically.
        let after = session.handle(PadEvent(note: 2, velocity: 100), from: endpoint)
        XCTAssertEqual(after?.pad, before?.pad)
        XCTAssertEqual(after?.gain ?? -1, before?.gain ?? -1, accuracy: 0.000001)
        XCTAssertEqual(after?.note, before?.note)
    }

    func testDiscoveryIgnoresOutOfRangeStrikesTowardMapping() throws {
        // Junk strikes during discovery never occupy auto-map slots: 15 junk
        // events (outside 0–127) plus the 16 real notes 1–16 complete the map
        // with the same ascending assignment as the pure real stream.
        let (session, _) = try makeSession()
        session.handle(PadEvent(note: 200, velocity: 100), from: endpoint)
        session.handle(PadEvent(note: -1, velocity: 100), from: endpoint)
        session.handle(PadEvent(note: 128, velocity: 100), from: endpoint)
        for note in 1...15 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        XCTAssertFalse(session.isMapped,
                       "out-of-range strikes must not count toward the 16 distinct notes")
        session.handle(PadEvent(note: 16, velocity: 100), from: endpoint)
        XCTAssertTrue(session.isMapped)
        let outcome = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertEqual(outcome?.pad, 0,
                       "note 1 is the lowest real strike → pad 0 despite the junk")
    }

    func testReleaseOnlyStreamDoesNotCompleteMapping() throws {
        // Fault: a garbage stream of 16 distinct velocity-0 events from the
        // endpoint. The collector must ignore them all, so the session stays
        // unmapped — mapping must complete only on real strikes.
        // garbage release-only stream (velocity 0 events) must not complete mapping.
        let (session, _) = try makeSession()
        for note in 1...16 {
            let outcome = session.handle(PadEvent(note: note, velocity: 0), from: endpoint)
            XCTAssertNil(outcome)
        }
        XCTAssertFalse(session.isMapped,
                       "a release-only stream must not complete the auto-map")

        // The real controller then strikes note 1: discovery starts, still nil.
        XCTAssertNil(session.handle(PadEvent(note: 1, velocity: 100), from: endpoint))

        // The controller strikes the remaining 15 notes; the 16th completes
        // the map with the strikes' notes only.
        for note in 2...16 {
            XCTAssertNil(session.handle(PadEvent(note: note, velocity: 100), from: endpoint))
        }
        XCTAssertTrue(session.isMapped)

        // Post-map: a strike of note 1 routes (first note = pad 0); the
        // garbage notes 17+ never do.
        let outcome = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertEqual(outcome?.pad, 0)
        let expectedGain: Double = 0.3 + 0.7 * 99.0 / 126.0
        XCTAssertEqual(outcome?.gain ?? -1, expectedGain, accuracy: 0.000001)
        XCTAssertNil(session.handle(PadEvent(note: 200, velocity: 100), from: endpoint))
    }

    // MARK: - Live-endpoint strike gate

    func testStrikeFromDisappearedEndpointReturnsNil() throws {
        let (session, clock) = try makeSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))
        autoMap(session) // notes 1–16 from A → pads 0–15

        // A vanishes: the flip to disconnected returns true.
        XCTAssertTrue(session.endpointDisappeared(id: endpoint.id))

        // A strike carrying A's first mapped note (note 1 → pad 0) from an
        // endpoint info with the same id returns nil — no outcome, no flash.
        clock.time = 1.0
        let outcome = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNil(outcome)
        XCTAssertFalse(session.isFlashing(pad: 0))
        XCTAssertTrue(session.flashingPads.isEmpty)
    }

    func testReappearedEndpointReArmsTriggeringWithoutRediscovery() throws {
        let (session, clock) = try makeSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))
        autoMap(session)
        XCTAssertTrue(session.endpointDisappeared(id: endpoint.id))

        // Reappearance with a refreshed name, same id.
        let refreshed = MIDIEndpointInfo(
            id: endpoint.id, name: "PadController v2", isSource: true)
        XCTAssertTrue(session.endpointAppeared(refreshed))
        // The reconnect re-arms without re-discovery: the mapping never drops.
        XCTAssertTrue(session.isMapped)

        // The same strike that returned nil while dormant now routes — its
        // stored note set is back in the gate, and the outcome is a trigger
        // (not a nil discovery event): note 1 is the first ascending note.
        clock.time = 1.0
        let outcome = session.handle(PadEvent(note: 1, velocity: 100), from: refreshed)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 0)
        XCTAssertTrue(session.isFlashing(pad: 0))
    }

    func testNeverRegisteredEndpointCannotTriggerGateOutsideNotes() throws {
        let (session, clock) = try makeMappedSession()

        // An endpoint id never registered through the lifecycle strikes a
        // note outside the gate's note set: it returns nil (unchanged
        // unknown-endpoint behavior).
        clock.time = 1.0
        XCTAssertNil(session.handle(PadEvent(note: 99, velocity: 100), from: endpointB))

        // While the mapped endpoint's strikes still route normally.
        let outcome = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 4)
    }
}
