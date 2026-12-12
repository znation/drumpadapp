// PadSessionRemapTests.swift — Remap persistence, clear remap, bank-switch re-arm, and the
// stale-remap read-out.

import XCTest
@testable import DrumPadCore

final class PadSessionRemapTests: XCTestCase {
    // MARK: - Remap persistence

    func testRemapRoutesStruckNoteToNewPad() throws {
        let (session, clock) = try makeMappedSession()

        // Remap note 50 to pad 3.
        try session.remap(note: 50, toPad: 3)

        // Strike note 50. The store.observe call inside handle records note 50
        // into the endpoint's note set before the filter check, so the first
        // strike passes the filter and triggers.
        clock.time = 1.0
        let outcome = session.handle(PadEvent(note: 50, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertEqual(outcome?.note, 50)
    }

    func testRemapRejectionsDoNotChangeBindings() throws {
        let (session, _) = try makeMappedSession()

        // Successful remap: note 50 → pad 3.
        try session.remap(note: 50, toPad: 3)

        // Rejections.
        XCTAssertThrowsError(try session.remap(note: 200, toPad: 3)) { error in
            guard case PadMapper.RemapError.noteOutOfRange(200) = error else {
                return XCTFail("Expected noteOutOfRange(200), got \(error)")
            }
        }
        XCTAssertThrowsError(try session.remap(note: 50, toPad: 16)) { error in
            guard case PadMapper.RemapError.padOutOfRange(16) = error else {
                return XCTFail("Expected padOutOfRange(16), got \(error)")
            }
        }

        // Bindings still hold the successful remap.
        let data = try session.savedBindings()
        let decoded = try RemapPersistence.decodeBindingData(data)
        XCTAssertEqual(decoded[50], 3)
    }

    func testSavedBindingsRoundTripsEmptyWhenNeverRemapped() throws {
        let (session, _) = try makeMappedSession()

        let data = try session.savedBindings()
        let decoded = try RemapPersistence.decodeBindingData(data)
        XCTAssertTrue(decoded.isEmpty)
    }

    // MARK: - Clear remap (reset to auto-map)

    func testClearRemapErasesBindingsAndRelaunchComesUpOnAutoMap() throws {
        let (session, _) = try makeMappedSession()
        try session.remap(note: 50, toPad: 3)
        let saved = try session.savedBindings()
        XCTAssertEqual(try RemapPersistence.decodeBindingData(saved), [50: 3])

        session.clearRemap()
        XCTAssertTrue(session.isMapped,
                      "auto-map re-completes on the spot from the collected note store")

        // The saved bindings are now an empty dictionary.
        let cleared = try session.savedBindings()
        XCTAssertEqual(try RemapPersistence.decodeBindingData(cleared), [:])

        // A relaunch built from those bytes routes strikes by auto-map,
        // not the old manual binding: note 5 → pad 4 (fifth ascending).
        let clock = Clock()
        let relaunched = try PadSession(
            sampleRate: 48000,
            kitAssignment: KitAssignment.defaultKit.mapping,
            now: { clock.time },
            savedBindings: cleared
        )
        autoMap(relaunched)
        clock.time = 1.0
        let outcome = relaunched.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertEqual(outcome?.pad, 4)
    }

    func testClearRemapReCompletesAutoMapImmediatelyFromCollectedNotes() throws {
        let (session, clock) = try makeMappedSession()
        // Hijack note 5 (auto-mapped to pad 4) onto pad 0.
        try session.remap(note: 5, toPad: 0)
        clock.time = 1.0
        let before = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertEqual(before?.pad, 0, "the manual binding routes before the clear")

        session.clearRemap()
        XCTAssertTrue(session.isMapped,
                      "no new discovery is needed — the note store still holds the notes")

        // Note 5 strikes its auto-mapped pad immediately after the clear.
        let outcome = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertEqual(outcome?.note, 5)
    }

    func testRelaunchRestoresRemapFromSavedBindings() throws {
        let (session, _) = try makeMappedSession()

        // Remap note 50 → pad 3 and save.
        try session.remap(note: 50, toPad: 3)
        let saved = try session.savedBindings()

        // Fresh session with saved bindings.
        let clock = Clock()
        let restored = try PadSession(
            sampleRate: 48000,
            kitAssignment: KitAssignment.defaultKit.mapping,
            now: { clock.time },
            savedBindings: saved
        )

        // Feed notes 1–16 to trigger auto-map, then strike note 50.
        autoMap(restored)

        // First strike of note 50 records it in the store and triggers.
        clock.time = 1.0
        let outcome = restored.handle(PadEvent(note: 50, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 3)
    }

    func testGarbageSavedBindingsBehavesLikeNil() throws {
        let clock = Clock()
        let session = try PadSession(
            sampleRate: 48000,
            kitAssignment: KitAssignment.defaultKit.mapping,
            now: { clock.time },
            savedBindings: Data("garbage".utf8)
        )

        // Feed 16 notes for auto-map.
        autoMap(session)

        // Strike note 5 (5th ascending → pad 4). No remap applied.
        clock.time = 1.0
        let outcome = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 4)
    }

    func testRestoreSavedBindingsAppliesPersistedBindingsAndRejectsGarbage() throws {
        let (session, clock) = try makeMappedSession()

        // Garbage data: restoreSavedBindings returns false and changes nothing.
        XCTAssertFalse(session.restoreSavedBindings(from: Data("garbage".utf8)))
        clock.time = 1.0
        // Note 5 was auto-mapped (5th ascending note → pad 4); a failed restore
        // leaves the routing exactly as auto-map produced it.
        let before = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(before)
        XCTAssertEqual(before?.pad, 4)

        // Well-formed persisted bindings (note 50 → pad 3), built by hand so the
        // expected value does not come from the code under test.
        let good = try JSONEncoder().encode([50: 3])
        XCTAssertTrue(session.restoreSavedBindings(from: good))
        let decoded = try RemapPersistence.decodeBindingData(try session.savedBindings())
        XCTAssertEqual(decoded[50], 3)

        // The restored binding routes a strike of note 50 to pad 3.
        clock.time = 2.0
        let outcome = session.handle(PadEvent(note: 50, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 3)
    }

    // MARK: - Bank-switch re-arm (evidence-based)

    func testSixteenDistinctUnmappedStrikesRemapWithoutRelaunch() throws {
        let (session, _) = try makeMappedSession()

        // The grid is alive at the start: old note 5 routes to pad 4.
        XCTAssertEqual(session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)?.pad, 4)

        // 15 distinct unmapped strikes (102…116) each return nil — below the
        // threshold they never touch the working map. (A successful trigger
        // clears the endpoint's evidence by design, so "still routes" and
        // "accumulating toward 16" cannot be demonstrated in one sequence;
        // the liveness check happens before the evidence round.)
        assertSilentUnmappedStrikes(session, 102...116, from: endpoint)

        // The 16th distinct unmapped strike (note 101) returns nil and
        // re-maps the session from {101…116}: no relaunch, no grown-up action.
        XCTAssertNil(session.handle(PadEvent(note: 101, velocity: 127), from: endpoint))
        XCTAssertTrue(session.isMapped)

        // The new bank routes: 101 is first ascending → pad 0; 116 last → pad 15.
        XCTAssertEqual(session.handle(PadEvent(note: 101, velocity: 100), from: endpoint)?.pad, 0)
        XCTAssertEqual(session.handle(PadEvent(note: 116, velocity: 100), from: endpoint)?.pad, 15)

        // The old bank's note 5 is no longer bound: it fails the trigger and
        // starts a fresh evidence round (nil, no crash).
        XCTAssertNil(session.handle(PadEvent(note: 5, velocity: 100), from: endpoint))
    }

    func testSuccessfulTriggerClearsBankSwitchEvidence() throws {
        let (session, _) = try makeMappedSession()

        // 15 distinct unmapped strikes accumulate as evidence — below the
        // 16-distinct threshold the working map is untouched.
        assertSilentUnmappedStrikes(session, 102...116, from: endpoint)

        // A successful trigger of an old-bank note is evidence against a
        // switch: it clears the endpoint's evidence set.
        XCTAssertEqual(session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)?.pad, 4)

        // One more unmapped strike would reach 16 only if the evidence set
        // survived the successful trigger; with the clear it is 1, so the
        // working map must not re-map.
        XCTAssertNil(session.handle(PadEvent(note: 101, velocity: 127), from: endpoint))
        XCTAssertTrue(session.isMapped)
        XCTAssertEqual(session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)?.pad, 4)
        // The new-bank note stays unbound: it failed the trigger and now
        // holds a single evidence note of its own.
        XCTAssertNil(session.handle(PadEvent(note: 101, velocity: 100), from: endpoint))
    }

    func testStrayUnmappedStrikesFromTwoEndpointsNeverRemap() throws {
        // Merged fallback: A supplies notes 1…9, B supplies 100…106; neither
        // qualifies alone.
        let (session, _) = try makeSession()
        autoMapMergedFallback(session)

        // Post-map, each endpoint strikes 8 distinct unmapped notes. Below
        // the 16-distinct threshold, a second controller's stray notes must
        // not touch a working map: no re-map, and both banks still route.
        assertSilentUnmappedStrikes(session, 20...27, from: endpoint)
        assertSilentUnmappedStrikes(session, 30...37, from: endpointB)
        XCTAssertTrue(session.isMapped)
        XCTAssertEqual(session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)?.pad, 2)
        XCTAssertEqual(session.handle(PadEvent(note: 100, velocity: 100), from: endpointB)?.pad, 9)
    }

    func testManualBindingsBlockBankSwitchRemap() throws {
        let (session, _) = try makeMappedSession()
        try session.remap(note: 3, toPad: 7)

        // 16 distinct unmapped strikes all return nil and nothing re-maps:
        // silently discarding a saved grown-ups configuration is worse than
        // a silent grid an adult can fix ("Reset remap" recovers).
        assertSilentUnmappedStrikes(session, 101...116, from: endpoint)
        XCTAssertTrue(session.isMapped)
        XCTAssertEqual(session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)?.pad, 7)
        XCTAssertEqual(session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)?.pad, 4)
    }

    // MARK: - Stale-remap read-out (manual bindings held)

    /// With a manual binding held, 16 distinct unmapped in-range strikes from
    /// one endpoint each return nil (the strikes stay silent — the no-re-map
    /// guarantee), `remapLooksStale` reads true, and the manual binding
    /// survives untouched: the flag is a read-out, not a re-map trigger.
    func testSixteenUnmappedStrikesRaiseStaleFlagKeepingManualBindings() throws {
        let (session, _) = try makeMappedSession()
        try session.remap(note: 3, toPad: 7)
        XCTAssertFalse(session.remapLooksStale, "a fresh session is not stale")

        assertSilentUnmappedStrikes(session, 101...116, from: endpoint)
        XCTAssertTrue(session.remapLooksStale)
        XCTAssertTrue(session.isMapped, "the flag never re-maps")

        // The manual binding is still held, byte-for-byte decodable.
        let bindings = try RemapPersistence.decodeBindingData(session.savedBindings())
        XCTAssertEqual(bindings[3], 7)
    }

    /// Fifteen distinct unmapped strikes — one below the threshold — never
    /// raise the flag: a stray note must not nag a grown-up.
    func testFifteenUnmappedStrikesLeaveStaleFlagDown() throws {
        let (session, _) = try makeMappedSession()
        try session.remap(note: 3, toPad: 7)

        assertSilentUnmappedStrikes(session, 102...116, from: endpoint)
        XCTAssertFalse(session.remapLooksStale, "15 distinct notes are below the 16-threshold")
    }

    /// A successful trigger of a bound note clears the endpoint's accumulated
    /// stale evidence (an old-bound note sounding is evidence against a
    /// stale remap), so a later batch below 16 distinct stays unflagged.
    func testSuccessfulTriggerClearsStaleEvidence() throws {
        let (session, _) = try makeMappedSession()
        try session.remap(note: 3, toPad: 7)

        // 10 distinct unmapped strikes: below the threshold, no flag.
        assertSilentUnmappedStrikes(session, 101...110, from: endpoint)
        XCTAssertFalse(session.remapLooksStale)

        // The bound note sounds: the endpoint's stale evidence is cleared.
        XCTAssertEqual(session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)?.pad, 7)

        // 6 more distinct unmapped strikes — 16 total, but the set restarted
        // at the successful trigger, so only 6 remain and the flag stays down.
        assertSilentUnmappedStrikes(session, 111...116, from: endpoint)
        XCTAssertFalse(session.remapLooksStale)
    }

    /// Raising the flag and then resetting the remap clears it: the
    /// recovery gesture the read-out names also retires the read-out.
    func testClearRemapClearsStaleFlag() throws {
        let (session, _) = try makeMappedSession()
        try session.remap(note: 3, toPad: 7)
        for note in 101...116 {
            session.handle(PadEvent(note: note, velocity: 127), from: endpoint)
        }
        XCTAssertTrue(session.remapLooksStale)

        session.clearRemap()
        XCTAssertFalse(session.remapLooksStale, "reset clears the stale evidence")
    }
}
