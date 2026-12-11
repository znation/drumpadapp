// PadMapperTests.swift — Tests for PadMapper auto-map and remap logic.

import XCTest
@testable import DrumPadCore

final class PadMapperTests: XCTestCase {
    /// Observes notes `1...through` at full velocity, the standard way to
    /// drive a mapper toward (or just short of) auto-map completion.
    private func observeNotes(_ mapper: PadMapper, through: Int) {
        for n in 1...through {
            mapper.observe(PadEvent(note: n, velocity: 127))
        }
    }

    /// Observes notes `low...high` in descending arrival order (high first),
    /// to also exercise sorting: the number-agnostic auto-map contract.
    private func observeNotesDescending(_ mapper: PadMapper, from high: Int, to low: Int) {
        for n in stride(from: high, through: low, by: -1) {
            mapper.observe(PadEvent(note: n, velocity: 127))
        }
    }

    /// Asserts the number-agnostic auto-map contract over 16 consecutive
    /// notes: note `base + k` maps to pad `k` (the lowest note of the
    /// populated window takes pad 0).
    private func assertAutoMappedAscending(
        _ mapper: PadMapper, base: Int, message: String = ""
    ) {
        for n in base...(base + 15) {
            XCTAssertEqual(mapper.note(PadEvent(note: n, velocity: 127)), n - base,
                           "note \(n) should map to pad \(n - base)\(message)")
        }
    }

    func testAutoMapNotes1To16InAnyOrder() {
        let mapper = PadMapper()
        // A shuffled arrival order, not ascending.
        let arrival = [9, 3, 16, 1, 12, 7, 4, 15, 10, 2, 13, 6, 11, 5, 14, 8]
        for n in arrival {
            mapper.observe(PadEvent(note: n, velocity: 127))
        }
        assertAutoMappedAscending(mapper, base: 1)
        XCTAssertTrue(mapper.isMapped)
    }

    func testAutoMapNotes101To116IsNumberAgnostic() {
        let mapper = PadMapper()
        observeNotesDescending(mapper, from: 116, to: 101)
        XCTAssertEqual(mapper.note(PadEvent(note: 101, velocity: 127)), 0)
        XCTAssertEqual(mapper.note(PadEvent(note: 116, velocity: 127)), 15)
        assertAutoMappedAscending(mapper, base: 101)
    }

    func testReleaseEventReturnsNilEvenWhenMapped() {
        let mapper = PadMapper()
        observeNotes(mapper, through: 16)
        XCTAssertNil(mapper.note(PadEvent(note: 5, velocity: 0)))
        // A release for an unmapped note is also nil.
        XCTAssertNil(mapper.note(PadEvent(note: 99, velocity: 0)))
    }

    func testNothingMappedBefore16DistinctNotes() {
        let mapper = PadMapper()
        observeNotes(mapper, through: 15)
        XCTAssertFalse(mapper.isMapped)
        for n in 1...15 {
            XCTAssertNil(mapper.note(PadEvent(note: n, velocity: 127)))
        }
        // Duplicates do not count toward the 16.
        mapper.observe(PadEvent(note: 3, velocity: 127))
        XCTAssertFalse(mapper.isMapped)
        XCTAssertNil(mapper.note(PadEvent(note: 3, velocity: 127)))
    }

    func testGainMapping() {
        let mapper = PadMapper()
        XCTAssertEqual(mapper.gain(for: 127), 1.0, accuracy: 1e-9)
        XCTAssertEqual(mapper.gain(for: 1), 0.3, accuracy: 1e-9)
        XCTAssertEqual(mapper.gain(for: 0), 0.3, accuracy: 1e-9)
        for v in 1...127 {
            let g = mapper.gain(for: v)
            XCTAssertTrue((0.3...1.0).contains(g), "velocity \(v) gave gain \(g)")
        }
        // Monotonically non-decreasing across the range.
        var previous = -Double.infinity
        for v in 1...127 {
            let g = mapper.gain(for: v)
            XCTAssertGreaterThanOrEqual(g, previous)
            previous = g
        }
    }

    func testGainClampsOutOfRangeVelocities() {
        let mapper = PadMapper()
        // Negative velocities clamp to 0, which returns 0.3.
        XCTAssertEqual(mapper.gain(for: -1), 0.3, accuracy: 1e-9)
        XCTAssertEqual(mapper.gain(for: -5), 0.3, accuracy: 1e-9)
        XCTAssertEqual(mapper.gain(for: -1000), 0.3, accuracy: 1e-9)
        // Velocities above 127 clamp to 127, which returns 1.0.
        XCTAssertEqual(mapper.gain(for: 128), 1.0, accuracy: 1e-9)
        XCTAssertEqual(mapper.gain(for: 200), 1.0, accuracy: 1e-9)
        XCTAssertEqual(mapper.gain(for: 1000), 1.0, accuracy: 1e-9)
    }

    func testNoteAcceptsVelocityAbove127() {
        let mapper = PadMapper()
        observeNotes(mapper, through: 16)
        // note() guards on velocity > 0; any positive value should work.
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 200)), 4)
        XCTAssertEqual(mapper.note(PadEvent(note: 10, velocity: 128)), 9)
    }

    func testRemapOverridesAutoMap() throws {
        let mapper = PadMapper()
        // Only 15 notes so far — auto-map has not completed, so pads are free.
        observeNotes(mapper, through: 15)
        // Manually bind note 5 to pad 3 and note 4 to pad 15.
        try mapper.remap(note: 5, toPad: 3)
        try mapper.remap(note: 4, toPad: 15)
        // Complete the auto-map with the remaining note.
        mapper.observe(PadEvent(note: 16, velocity: 127))
        // Manual bindings survive auto-map completion.
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 127)), 3)
        XCTAssertEqual(mapper.note(PadEvent(note: 4, velocity: 127)), 15)
        // Auto-map assigns sorted notes to pads 0..15, skipping pads taken
        // by manual bindings. Note 16 is the 16th sorted note (index 15),
        // but pad 15 is manually taken by note 4, so note 16 stays unmapped.
        XCTAssertNil(mapper.note(PadEvent(note: 16, velocity: 127)),
                     "note 16 should be unmapped because pad 15 is manually taken")
        // All other notes map correctly.
        for n in 1...15 where n != 4 && n != 5 {
            XCTAssertEqual(mapper.note(PadEvent(note: n, velocity: 127)), n - 1,
                           "note \(n) should map to pad \(n - 1)")
        }
    }

    func testRemapSurvivesLaterObservations() throws {
        let mapper = PadMapper()
        // Only 10 notes so far — not mapped yet.
        observeNotes(mapper, through: 10)
        // Bind note 5 to pad 12. Pad 12 will be free during auto-map because
        // the 13th sorted note (13) would land there, but the manual binding
        // takes precedence.
        try mapper.remap(note: 5, toPad: 12)
        // Complete the auto-map with the remaining notes.
        for n in 11...16 {
            mapper.observe(PadEvent(note: n, velocity: 127))
        }
        // Manual remap survives: note 5 still resolves to pad 12.
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 127)), 12,
                       "manual remap must survive auto-map completion")
        // Note 13 (which would have been pad 12 in pure auto-map) is skipped
        // because pad 12 is manually taken.
        XCTAssertNil(mapper.note(PadEvent(note: 13, velocity: 127)),
                     "note 13 should be unmapped because pad 12 is manually taken")
        // Other notes still auto-map correctly.
        XCTAssertEqual(mapper.note(PadEvent(note: 11, velocity: 127)), 10)
        XCTAssertEqual(mapper.note(PadEvent(note: 16, velocity: 127)), 15)
    }

    func testRemapThrowsForOutOfRangePad() {
        let mapper = PadMapper()
        XCTAssertThrowsError(try mapper.remap(note: 5, toPad: 16))
        XCTAssertThrowsError(try mapper.remap(note: 5, toPad: -1))
    }

    func testRemapThrowsForNoteOutsideMIDIRange() {
        let mapper = PadMapper()
        XCTAssertThrowsError(try mapper.remap(note: 128, toPad: 0),
                             "note 128 is one past the MIDI note range")
        XCTAssertThrowsError(try mapper.remap(note: -1, toPad: 0),
                             "note -1 is below the MIDI note range")
        XCTAssertThrowsError(try mapper.remap(note: 1000, toPad: 3))
    }

    func testRemapAcceptsMIDIRangeEndpoints() throws {
        let mapper = PadMapper()
        // 0 and 127 are the inclusive endpoints of the MIDI note range.
        try mapper.remap(note: 0, toPad: 0)
        try mapper.remap(note: 127, toPad: 15)
        XCTAssertEqual(mapper.note(PadEvent(note: 0, velocity: 127)), 0)
        XCTAssertEqual(mapper.note(PadEvent(note: 127, velocity: 127)), 15)
    }

    func testRejectedRemapLeavesExistingBindingInPlace() {
        let mapper = PadMapper()
        observeNotes(mapper, through: 15)
        // A valid binding, then a rejected note for the same pad.
        XCTAssertNoThrow(try mapper.remap(note: 5, toPad: 2))
        XCTAssertThrowsError(try mapper.remap(note: 200, toPad: 2))
        // The rejection must not have displaced the valid binding.
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 127)), 2,
                       "a rejected remap must leave the existing binding in place")
        // And pad 2 is still recorded as taken by note 5.
        XCTAssertEqual(mapper.padForNote[5], 2)
    }

    func testRemapDisplacesExistingNoteAfterAutoMap() throws {
        let mapper = PadMapper()
        observeNotes(mapper, through: 16)
        // Pad 3 is bound to note 4 by auto-map. Remapping note 5 onto it
        // must succeed (displacement), not throw padTaken.
        XCTAssertNoThrow(try mapper.remap(note: 5, toPad: 3))
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 127)), 3,
                       "note 5 should resolve to the displaced pad")
        XCTAssertNil(mapper.note(PadEvent(note: 4, velocity: 127)),
                     "displaced note 4 must be left unmapped")
        // Re-binding the same note to the same pad is still fine.
        XCTAssertNoThrow(try mapper.remap(note: 5, toPad: 3))
    }

    func testRemapMovesNoteAndUnbindsOldPad() throws {
        let mapper = PadMapper()
        // Only 15 notes observed — auto-map has not completed, so pads are
        // free.
        observeNotes(mapper, through: 15)
        // Bind note 7 to pad 6, then move it to pad 10.
        try mapper.remap(note: 7, toPad: 6)
        try mapper.remap(note: 7, toPad: 10)
        XCTAssertEqual(mapper.note(PadEvent(note: 7, velocity: 127)), 10,
                       "note 7 should resolve to its new pad after remap")
        // The old pad must be free: a different note can now take it.
        XCTAssertNoThrow(try mapper.remap(note: 20, toPad: 6),
                         "pad 6 should be unbound when note 7 moved away")
        XCTAssertEqual(mapper.note(PadEvent(note: 20, velocity: 127)), 6)
        // And note 7 no longer resolves to the old pad.
        XCTAssertNotEqual(mapper.note(PadEvent(note: 7, velocity: 127)), 6)
    }

    func testRemapMovesNoteTwiceUnbindsEachOldPad() throws {
        let mapper = PadMapper()
        // 15 notes observed; auto-map not complete, so pads are free.
        observeNotes(mapper, through: 15)
        // note 3: pad 2 → pad 8 → pad 12, one move at a time.
        try mapper.remap(note: 3, toPad: 2)
        try mapper.remap(note: 3, toPad: 8)
        try mapper.remap(note: 3, toPad: 12)
        XCTAssertEqual(mapper.note(PadEvent(note: 3, velocity: 127)), 12)
        // Both vacated pads are free for other notes.
        XCTAssertNoThrow(try mapper.remap(note: 30, toPad: 2))
        XCTAssertNoThrow(try mapper.remap(note: 31, toPad: 8))
        XCTAssertEqual(mapper.note(PadEvent(note: 30, velocity: 127)), 2)
        XCTAssertEqual(mapper.note(PadEvent(note: 31, velocity: 127)), 8)
    }

    func testRemapBeforeAutoMapThenMovedAgain() throws {
        let mapper = PadMapper()
        // 15 notes observed; auto-map not complete.
        observeNotes(mapper, through: 15)
        // Bind note 5 to pad 1, then move it to pad 2 before auto-map.
        try mapper.remap(note: 5, toPad: 1)
        try mapper.remap(note: 5, toPad: 2)
        // Complete auto-map with note 16.
        mapper.observe(PadEvent(note: 16, velocity: 127))
        // The manual binding survives at the new pad.
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 127)), 2)
        // Pad 1 was vacated by the second remap, so auto-map assigns it
        // to the next sorted note that wants it (note 2, index 1).
        XCTAssertEqual(mapper.note(PadEvent(note: 2, velocity: 127)), 1)
    }

    func testPadForNoteEmptyBeforeAutoMap() {
        let mapper = PadMapper()
        XCTAssertTrue(mapper.padForNote.isEmpty,
                      "padForNote should be empty before any observations")
        observeNotes(mapper, through: 15)
        XCTAssertTrue(mapper.padForNote.isEmpty,
                      "padForNote should remain empty until auto-map completes")
    }

    func testPadForNoteAfterAutoMap() {
        let mapper = PadMapper()
        observeNotes(mapper, through: 16)
        XCTAssertEqual(mapper.padForNote.count, 16,
                       "padForNote should have exactly 16 entries after auto-map")
        for n in 1...16 {
            XCTAssertEqual(mapper.padForNote[n], n - 1,
                           "padForNote[\(n)] should be \(n - 1)")
        }
    }

    func testPadForNoteReflectsRemap() throws {
        let mapper = PadMapper()
        // 15 notes observed — auto-map not complete, pads are free.
        observeNotes(mapper, through: 15)
        // Bind note 7 to pad 6.
        try mapper.remap(note: 7, toPad: 6)
        XCTAssertEqual(mapper.padForNote[7], 6,
                       "padForNote[7] should be 6 after remap")
        // Move note 7 to pad 10.
        try mapper.remap(note: 7, toPad: 10)
        XCTAssertEqual(mapper.padForNote[7], 10,
                       "padForNote[7] should be 10 after moving")
        // The old binding is gone: padForNote no longer maps 7→6.
        XCTAssertNotEqual(mapper.padForNote[7], 6,
                          "padForNote[7] should not still be 6")
        // And note 20 can now take pad 6.
        try mapper.remap(note: 20, toPad: 6)
        XCTAssertEqual(mapper.padForNote[20], 6,
                       "padForNote[20] should be 6 after taking the vacated pad")
    }

    func testReleaseEventsDoNotCountTowardAutoMap() {
        // PLAN.md §7: "Releases: note-on velocity 0 → ignored". A release
        // must not occupy one of the 16 distinct-note slots: 15 strikes plus
        // a release leave the mapper unmapped, and the 16th strike completes
        // it with the strikes' notes only.
        let mapper = PadMapper()
        for n in 1...15 {
            mapper.observe(PadEvent(note: n, velocity: 127))
        }
        mapper.observe(PadEvent(note: 50, velocity: 0))
        XCTAssertFalse(mapper.isMapped,
                       "a velocity-0 release must not count toward the 16 distinct notes")
        XCTAssertNil(mapper.note(PadEvent(note: 50, velocity: 127)))
        mapper.observe(PadEvent(note: 16, velocity: 127))
        XCTAssertTrue(mapper.isMapped)
        // The 16 mapped notes are the strikes 1...16, not 1...15 + 50.
        assertAutoMappedAscending(mapper, base: 1)
        XCTAssertNil(mapper.note(PadEvent(note: 50, velocity: 127)),
                     "note 50 was only ever released, never struck")
    }

    func testObservationsAfterMappingAreIgnoredForMapping() {
        let mapper = PadMapper()
        observeNotes(mapper, through: 16)
        // Note 17 is unused and in range; after mapping it must not alter
        // the mapping even though it is a legitimate strike.
        mapper.observe(PadEvent(note: 17, velocity: 127))
        XCTAssertNil(mapper.note(PadEvent(note: 17, velocity: 127)))
        XCTAssertTrue(mapper.isMapped)
    }

    func testObservationsOutsideMIDIRangeAreIgnoredForMapping() {
        // A malformed or hostile payload (note outside 0–127) is not a pad
        // strike: it must never occupy one of the 16 auto-map slots, so a
        // fresh mapper stays unmapped and the same 16 in-range strikes that
        // follow still complete auto-map with the identical assignment as if
        // the junk strikes never happened.
        let mapper = PadMapper()
        mapper.observe(PadEvent(note: 200, velocity: 127))
        mapper.observe(PadEvent(note: -1, velocity: 127))
        mapper.observe(PadEvent(note: 128, velocity: 127))
        XCTAssertFalse(mapper.isMapped,
                       "out-of-range notes must not count toward the 16 distinct notes")
        XCTAssertNil(mapper.note(PadEvent(note: 200, velocity: 127)))
        XCTAssertNil(mapper.note(PadEvent(note: -1, velocity: 127)))
        XCTAssertNil(mapper.note(PadEvent(note: 128, velocity: 127)))
        observeNotes(mapper, through: 16)
        XCTAssertTrue(mapper.isMapped)
        assertAutoMappedAscending(mapper, base: 1, message: " despite the junk strikes")
    }

    func testBoundaryNotesZeroAnd127AreValidStrikes() {
        // Notes 0 and 127 are the inclusive edges of the MIDI note range:
        // valid strikes that occupy auto-map slots; 128 and -1 are not.
        let mapper = PadMapper()
        mapper.observe(PadEvent(note: 0, velocity: 127))
        mapper.observe(PadEvent(note: 127, velocity: 127))
        mapper.observe(PadEvent(note: 128, velocity: 127))
        mapper.observe(PadEvent(note: -1, velocity: 127))
        observeNotes(mapper, through: 14) // notes 1...14 fill the remaining slots
        XCTAssertTrue(mapper.isMapped)
        // Distinct valid notes: 0, 1...14, 127 → 16 total, sorted ascending.
        XCTAssertEqual(mapper.note(PadEvent(note: 0, velocity: 100)), 0)
        XCTAssertEqual(mapper.note(PadEvent(note: 1, velocity: 100)), 1)
        XCTAssertEqual(mapper.note(PadEvent(note: 14, velocity: 100)), 14)
        XCTAssertEqual(mapper.note(PadEvent(note: 127, velocity: 100)), 15)
        XCTAssertNil(mapper.note(PadEvent(note: 128, velocity: 100)))
        XCTAssertNil(mapper.note(PadEvent(note: -1, velocity: 100)))
    }

    // MARK: - Persisted-remap restore path

    func testBindingsEmptyWhenNothingRemapped() {
        let mapper = PadMapper()
        observeNotes(mapper, through: 16)
        XCTAssertTrue(mapper.isMapped)
        XCTAssertEqual(mapper.bindings(), [:],
                       "auto-mapped bindings must never appear in bindings()")
    }

    func testBindingsSnapshotOnlyManualRemaps() throws {
        let mapper = PadMapper()
        observeNotes(mapper, through: 16)
        try mapper.remap(note: 5, toPad: 3)
        XCTAssertEqual(mapper.bindings(), [5: 3],
                       "only the manual remap, not the 16 auto-mapped bindings")
    }

    func testRestoreAppliesDisplacementLikeLiveRemap() throws {
        let mapper = PadMapper()
        observeNotes(mapper, through: 16)
        let fresh = PadMapper()
        fresh.restore(bindings: [5: 3])
        XCTAssertEqual(fresh.note(PadEvent(note: 5, velocity: 100)), 3)
        // Pad 3 held note 4 under auto-map; the same displacement as live
        // remap leaves note 4 unmapped.
        XCTAssertNil(fresh.note(PadEvent(note: 4, velocity: 100)))
        // Cross-check: live remap answers identically.
        let live = PadMapper()
        observeNotes(live, through: 16)
        try live.remap(note: 5, toPad: 3)
        XCTAssertEqual(live.note(PadEvent(note: 5, velocity: 100)),
                       fresh.note(PadEvent(note: 5, velocity: 100)))
        XCTAssertEqual(live.note(PadEvent(note: 4, velocity: 100)),
                       fresh.note(PadEvent(note: 4, velocity: 100)))
    }

    func testBindingsRoundTripThroughRestore() throws {
        let first = PadMapper()
        observeNotes(first, through: 16)
        try first.remap(note: 5, toPad: 3)
        try first.remap(note: 9, toPad: 1)
        let second = PadMapper()
        observeNotes(second, through: 16)
        second.restore(bindings: first.bindings())
        for (note, _) in first.bindings() {
            XCTAssertEqual(second.note(PadEvent(note: note, velocity: 127)),
                           first.note(PadEvent(note: note, velocity: 127)),
                           "restored mapper must answer like the original for note \(note)")
        }
        XCTAssertEqual(second.bindings(), first.bindings())
    }

    func testRestoreFromEncodedDataSucceeds() throws {
        let data = try RemapPersistence.encode(bindings: [5: 3, 12: 8])
        let mapper = PadMapper()
        XCTAssertTrue(mapper.restore(from: data))
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 100)), 3)
        XCTAssertEqual(mapper.note(PadEvent(note: 12, velocity: 100)), 8)
        XCTAssertEqual(mapper.bindings(), [5: 3, 12: 8])
    }

    func testRestoreFromGarbageDataFailsUntouched() {
        let mapper = PadMapper()
        XCTAssertFalse(mapper.restore(from: Data("garbage".utf8)))
        XCTAssertEqual(mapper.bindings(), [:])
        XCTAssertNil(mapper.note(PadEvent(note: 5, velocity: 100)))
    }

    func testRestoreSkipsOutOfRangePairsWithoutThrowing() {
        let mapper = PadMapper()
        mapper.restore(bindings: [200: 3])
        XCTAssertEqual(mapper.bindings(), [:])
        mapper.restore(bindings: [5: 16])
        XCTAssertEqual(mapper.bindings(), [:])
        mapper.restore(bindings: [5: 3, 200: 3])
        XCTAssertEqual(mapper.bindings(), [5: 3],
                       "the valid pair applies, the bad one is dropped")
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 100)), 3)
    }

    func testRestoreSkipsNegativeNoteAndPadPairsWithoutThrowing() {
        // restore's guards are inclusive-range: a negative note or pad is
        // outside 0–127 / 0–15, so it must be dropped like a too-large one.
        let mapper = PadMapper()
        mapper.restore(bindings: [-1: 3])
        XCTAssertEqual(mapper.bindings(), [:], "a negative note key must not be restored")
        XCTAssertNil(mapper.note(PadEvent(note: -1, velocity: 100)))
        mapper.restore(bindings: [5: -5])
        XCTAssertEqual(mapper.bindings(), [:], "a negative pad value must not be restored")
        // The valid pair still applies next to the bad ones.
        mapper.restore(bindings: [-1: 3, 5: -5, 7: 2])
        XCTAssertEqual(mapper.bindings(), [7: 2],
                       "the valid pair applies, the negative ones are dropped")
        XCTAssertEqual(mapper.note(PadEvent(note: 7, velocity: 100)), 2)
    }

    func testRestoredBindingsSurviveLaterAutoMap() throws {
        // Restore before auto-map completes, like a relaunch-time restore.
        let mapper = PadMapper()
        mapper.restore(bindings: [5: 3])
        observeNotes(mapper, through: 16)
        XCTAssertTrue(mapper.isMapped)
        XCTAssertEqual(mapper.note(PadEvent(note: 5, velocity: 100)), 3,
                       "a restored binding is manual: auto-map must not steal note 5")
    }

    // MARK: - observedNoteCount (discovery progress)

    /// The progress count discovery exposes: 0 fresh, one per distinct
    /// in-range strike, unchanged by repeats/out-of-range notes/releases,
    /// capped at 16 and held there once mapped, and reset by
    /// `clearManualBindings()`.
    func testObservedNoteCountTracksDistinctNotesAndCapsAtPadCount() {
        let mapper = PadMapper()
        XCTAssertEqual(mapper.observedNoteCount, 0, "a fresh mapper has observed nothing")

        mapper.observe(PadEvent(note: 3, velocity: 100))
        mapper.observe(PadEvent(note: 1, velocity: 100))
        mapper.observe(PadEvent(note: 9, velocity: 1))
        XCTAssertEqual(mapper.observedNoteCount, 3, "three distinct strikes, three slots")

        // A repeat of an already-observed note adds nothing.
        mapper.observe(PadEvent(note: 3, velocity: 100))
        XCTAssertEqual(mapper.observedNoteCount, 3)

        // An out-of-MIDI-range note is not a pad strike: skipped, not
        // counted (the 0–127 contract `observe` enforces).
        mapper.observe(PadEvent(note: 128, velocity: 100))
        mapper.observe(PadEvent(note: 200, velocity: 100))
        XCTAssertEqual(mapper.observedNoteCount, 3)

        // A release is not a strike: skipped, not counted.
        mapper.observe(PadEvent(note: 40, velocity: 0))
        XCTAssertEqual(mapper.observedNoteCount, 3)

        // Complete discovery: 13 more distinct notes fill the 16 slots.
        for note in [2] + Array(4...16) {
            mapper.observe(PadEvent(note: note, velocity: 100))
        }
        XCTAssertEqual(mapper.observedNoteCount, PadMapper.padCount)
        XCTAssertTrue(mapper.isMapped)

        // Events after mapping are ignored for mapping: the count holds.
        mapper.observe(PadEvent(note: 60, velocity: 100))
        mapper.observe(PadEvent(note: 61, velocity: 100))
        XCTAssertEqual(mapper.observedNoteCount, PadMapper.padCount,
                       "post-map events must not push the count past 16")

        // Clear returns the mapper to its fresh state, count included.
        mapper.clearManualBindings()
        XCTAssertEqual(mapper.observedNoteCount, 0)
    }
}
