// PadSessionTests.swift — Tests for PadSession event-routing spine.

import XCTest
@testable import DrumPadCore

final class PadSessionTests: XCTestCase {
    private let endpoint = MIDIEndpointInfo(id: "A", name: "PadController", isSource: true)
    private let endpointB = MIDIEndpointInfo(id: "B", name: "SecondCtrl", isSource: true)

    // MARK: - Shared session fixtures

    /// Caller-controlled clock: the session reads `time` through the closure.
    private final class Clock {
        var time: Double = 0
    }

    /// Builds a session with a caller-controlled clock; unmapped, nothing fed yet.
    private func makeSession() throws -> (PadSession, Clock) {
        let clock = Clock()
        let session = try PadSession(
            sampleRate: 48000,
            kitAssignment: KitAssignment.defaultKit.mapping,
            now: { clock.time }
        )
        return (session, clock)
    }

    /// Feeds notes 1–16 from `endpoint` so the session auto-maps them
    /// ascending to pads 0–15; asserts the mapping completed.
    private func autoMap(_ session: PadSession) {
        for note in 1...16 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        XCTAssertTrue(session.isMapped)
    }

    /// Builds a session with notes 1–16 auto-mapped ascending to pads 0–15
    /// (all from `endpoint`), with a caller-controlled clock.
    private func makeMappedSession() throws -> (PadSession, Clock) {
        let (session, clock) = try makeSession()
        autoMap(session)
        return (session, clock)
    }

    /// Arms recording on pad 3 (long-press + threshold tick) and asserts
    /// the session is recording. Use in tests that need an active recording
    /// without caring about the arm transition's return value.
    private func armRecordingOnPad3(_ session: PadSession) {
        _ = session.record(pad: 3, at: 0)
        _ = session.recordTick(now: RecordingSession.longPressThreshold)
        XCTAssertTrue(session.isRecording)
    }

    /// Asserts two strike outcomes are identical across every field — a
    /// nil-vs-nil comparison is not equality, so nil outcomes fail.
    private func assertOutcomesEqual(
        _ actual: PadSessionOutcome?, _ expected: PadSessionOutcome?,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let a = try? XCTUnwrap(actual, "outcome should not be nil", file: file, line: line)
        let e = try? XCTUnwrap(expected, "expected outcome should not be nil", file: file, line: line)
        guard let a, let e else { return }
        XCTAssertEqual(a.pad, e.pad, file: file, line: line)
        XCTAssertEqual(a.gain, e.gain, file: file, line: line)
        XCTAssertEqual(a.note, e.note, file: file, line: line)
        XCTAssertEqual(a.voiceIsOverride, e.voiceIsOverride, file: file, line: line)
    }

    /// Strikes each note in `notes` from `source` at velocity 127 — the
    /// evidence velocity the bank-switch/stale detectors count — and asserts
    /// every strike returns nil: an unmapped note stays silent, routing
    /// nothing and re-mapping nothing, until a threshold is crossed.
    private func assertSilentUnmappedStrikes(
        _ session: PadSession, _ notes: ClosedRange<Int>, from source: MIDIEndpointInfo,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        for note in notes {
            XCTAssertNil(session.handle(PadEvent(note: note, velocity: 127), from: source),
                         "note \(note) is unmapped: its strike must stay silent",
                         file: file, line: line)
        }
    }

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

    // MARK: - Multi-port

    func testMultiPortOnlySelectedTrigger() throws {
        let (session, clock) = try makeMappedSession()

        // 3 notes from endpoint B (doesn't qualify, so A is selected).
        session.handle(PadEvent(note: 50, velocity: 100), from: endpointB)
        session.handle(PadEvent(note: 51, velocity: 100), from: endpointB)
        session.handle(PadEvent(note: 52, velocity: 100), from: endpointB)

        // Events from B should NOT trigger (B is not selected).
        clock.time = 1.0
        let outcomeB = session.handle(PadEvent(note: 50, velocity: 100), from: endpointB)
        XCTAssertNil(outcomeB)

        // Events from A should still trigger normally.
        clock.time = 1.0
        let outcomeA = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcomeA)
        XCTAssertEqual(outcomeA?.pad, 4)
    }

    func testMergedFallbackMultiPort() throws {
        let (session, clock) = try makeSession()

        // 5 notes from A, 7 from B — neither qualifies (need 16), so merged fallback.
        for note in 1...5 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        for note in 100...106 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        // Total: 12 distinct notes — still not 16, so not mapped yet.
        XCTAssertFalse(session.isMapped)

        // Add 4 more from A to reach 16 total distinct.
        for note in 6...9 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        // Now 16 distinct notes total — should be mapped.
        XCTAssertTrue(session.isMapped)

        // All notes from both endpoints should now route (merged fallback since
        // no single endpoint has 16). Note 1 is first ascending → pad 0.
        clock.time = 1.0
        let outcomeA = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcomeA)
        XCTAssertEqual(outcomeA?.pad, 0)

        // Note 100 is 6th ascending (after 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16 — wait,
        // notes are 1-9 from A and 100-106 from B. Sorted: 1,2,3,4,5,6,7,8,9,100,101,...,106.
        // Note 100 is index 9 → pad 9.
        let outcomeB = session.handle(PadEvent(note: 100, velocity: 100), from: endpointB)
        XCTAssertNotNil(outcomeB)
        XCTAssertEqual(outcomeB?.pad, 9)
    }

    func testEndpointCrossingQualificationAfterMappingJoinsGate()
    throws {
        // Discovery: 16 distinct notes arrive split across two endpoints —
        // notes 1–9 from A, notes 100–106 from B. Neither endpoint qualifies
        // alone (needs 16 distinct notes), so the mapper auto-maps on the
        // merged fallback and B's collector starts with only 7 notes.
        let (session, _) = try makeSession()
        for note in 1...9 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        for note in 100...106 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        XCTAssertTrue(session.isMapped)

        // A strike from B routes now: with no qualifier, the merged fallback
        // is the gate set. Note 100 is 10th ascending → pad 9.
        let mergedStrike = session.handle(PadEvent(note: 100, velocity: 100), from: endpointB)
        XCTAssertNotNil(mergedStrike)
        XCTAssertEqual(mergedStrike?.pad, 9)

        // After mapping, B keeps collecting until it crosses the 16-distinct
        // qualification threshold (its 16th distinct note arrives in the
        // loop above; the extra junk-range note 99 keeps arrival counts honest
        // while staying in range).
        for note in 107...115 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        session.handle(PadEvent(note: 99, velocity: 100), from: endpointB)

        // Now B qualifies alone, so A is no longer selected: a fresh strike
        // of a mapped A note must NOT trigger (the gate is the current
        // selection's notes, not the pre-crossing set).
        let staleStrike = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNil(staleStrike)

        // B's mapped notes still route through the freshly rebuilt gate set.
        let bStrike = session.handle(PadEvent(note: 100, velocity: 100), from: endpointB)
        XCTAssertNotNil(bStrike)
        XCTAssertEqual(bStrike?.pad, 9)
    }

    func testEndpointWithOutOfRangeNotesNeverQualifies()
    throws {
        // Steady state: notes 1–16 auto-mapped from A; the pad-note range
        // anchors at 1 (1–16) and A qualifies alone.
        let (session, clock) = try makeMappedSession()
        XCTAssertNotNil(session.handle(PadEvent(note: 1, velocity: 100), from: endpoint))

        // Register B first (endpoint registration is lifecycle-driven, not
        // event-driven; without it the tracker still reports disconnected).
        XCTAssertTrue(session.endpointAppeared(endpointB))

        // B accumulates 16 distinct notes post-map (64…79), but none lies
        // inside the derived range 1–16, so B never joins the selection —
        // even though its raw distinct-note count would satisfy the old
        // count-only rule.
        for note in 64...79 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        clock.time = 1.0
        // B's strikes return nil: note 70 is not in the selection's gate
        // set, and neither is any of B's out-of-range notes.
        XCTAssertNil(session.handle(PadEvent(note: 70, velocity: 100), from: endpointB))
        XCTAssertNil(session.handle(PadEvent(note: 64, velocity: 100), from: endpointB))
        XCTAssertTrue(session.isMapped)

        // A keeps serving: its mapped strikes route normally while B
        // accumulates out-of-range notes.
        clock.time = 2.0
        let aOutcome = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(aOutcome)
        XCTAssertEqual(aOutcome?.pad, 0)

        // The session stays connected; B's presence is purely a selection
        // matter, not a lifecycle one.
        XCTAssertEqual(session.connectionStatus, .connected)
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

    // MARK: - VoicePool construction failure propagates

    /// Asserts an error is `VoicePoolError.emptyBuffer` — the pool's rejection
    /// of a corrupt/empty mic capture, pinned by the commit and
    /// apply-override failure tests.
    private func assertEmptyBuffer(_ error: any Error) {
        guard case VoicePoolError.emptyBuffer = error else {
            XCTFail("Expected emptyBuffer, got \(error)")
            return
        }
    }

    /// Asserts `PadSession.init` throws `VoicePoolError.sampleRateOutOfRange`
    /// for the supplied rate and carries that rate back in the error (NaN is
    /// matched with `isNaN`, since NaN != NaN) — the shared shape the three
    /// boundary tests below pin.
    private func assertInitThrowsSampleRateOutOfRange(_ rate: Double) {
        XCTAssertThrowsError(
            try PadSession(
                sampleRate: rate,
                kitAssignment: KitAssignment.defaultKit.mapping,
                now: { 0 }
            )
        ) { error in
            guard case let VoicePoolError.sampleRateOutOfRange(actual) = error else {
                XCTFail("Expected sampleRateOutOfRange, got \(error)")
                return
            }
            XCTAssertTrue(rate.isNaN ? actual.isNaN : actual == rate,
                          "Expected the supplied rate back, got \(actual) for \(rate)")
        }
    }

    func testInvalidSampleRateThrows() {
        assertInitThrowsSampleRateOutOfRange(.nan)
    }

    func testZeroSampleRateThrowsPoolSampleRateError() {
        assertInitThrowsSampleRateOutOfRange(0)
    }

    func testSampleRateAbovePoolMaximumThrows() {
        assertInitThrowsSampleRateOutOfRange(VoicePool.maxSampleRate + 1)
    }

    func testKitMappingWithPadIndex16ThrowsPadOutOfRange() {
        var mapping = KitAssignment.defaultKit.mapping
        mapping[16] = .kick
        XCTAssertThrowsError(
            try PadSession(sampleRate: 48000, kitAssignment: mapping, now: { 0 })
        ) { error in
            guard case let KitAssignmentError.padOutOfRange(pad) = error else {
                XCTFail("Expected padOutOfRange, got \(error)")
                return
            }
            XCTAssertEqual(pad, 16)
        }
    }

    func testKitMappingWithFifteenEntriesThrowsIncomplete() {
        // Drop one pad from the default mapping: 15 entries, no bad keys.
        var mapping = KitAssignment.defaultKit.mapping
        mapping[3] = nil
        XCTAssertEqual(mapping.count, 15)
        XCTAssertThrowsError(
            try PadSession(sampleRate: 48000, kitAssignment: mapping, now: { 0 })
        ) { error in
            guard case let KitAssignmentError.incomplete(count: count) = error else {
                XCTFail("Expected incomplete, got \(error)")
                return
            }
            XCTAssertEqual(count, 15)
        }
    }

    // MARK: - Outcome reflects session override

    func testOutcomeVoiceIsOverrideTrueAfterSetOverride() throws {
        var currentTime: Double = 0
        let session = try PadSession(
            sampleRate: 48000,
            kitAssignment: KitAssignment.defaultKit.mapping,
            now: { currentTime }
        )
        autoMap(session)

        // Note 3 maps to pad 2 (notes 1–16 ascending → pads 0–15).
        currentTime = 1.0
        let before = session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)
        XCTAssertNotNil(before)
        XCTAssertEqual(before?.pad, 2)
        XCTAssertFalse(before!.voiceIsOverride)

        // Pin the true branch: after a session override on that pad, the
        // outcome reports it (accessor behavior is pinned by
        // testHasOverrideAccessor).
        try session.pool.setOverride([0.5, 0.3, 0.1], forPad: 2)
        currentTime = 1.05
        let after = session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)
        XCTAssertNotNil(after)
        XCTAssertEqual(after?.pad, 2)
        XCTAssertTrue(after!.voiceIsOverride)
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

    // MARK: - VoicePool.hasOverride

    func testHasOverrideAccessor() throws {
        let pool = try VoicePool(sampleRate: 48000, kitAssignment: KitAssignment.defaultKit.mapping)

        // Fresh pad has no override.
        XCTAssertFalse(pool.hasOverride(pad: 3))

        // Set an override.
        let buffer: [Float] = [0.5, 0.3, 0.1]
        try pool.setOverride(buffer, forPad: 3)
        XCTAssertTrue(pool.hasOverride(pad: 3))

        // Out-of-range indices return false.
        XCTAssertFalse(pool.hasOverride(pad: -1))
        XCTAssertFalse(pool.hasOverride(pad: 16))

        // After trigger, override stays (notes 1–16 auto-mapped ascending).
        let mapper = PadMapper()
        for note in 1...16 { mapper.observe(PadEvent(note: note, velocity: 100)) }
        _ = pool.trigger(PadEvent(note: 3, velocity: 100), using: mapper)
        XCTAssertTrue(pool.hasOverride(pad: 3))

        // Clear overrides.
        pool.clearOverrides()
        XCTAssertFalse(pool.hasOverride(pad: 3))
    }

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

    func testCommitRecordingMakesPadPlayOverride() throws {
        let (session, clock) = try makeMappedSession()

        armRecordingOnPad3(session)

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
        let (session, clock) = try makeMappedSession()

        armRecordingOnPad3(session)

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
        let (session, clock) = try makeMappedSession()

        armRecordingOnPad3(session)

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
        let (session, clock) = try makeMappedSession()

        armRecordingOnPad3(session)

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
        let (session, clock) = try makeMappedSession()

        armRecordingOnPad3(session)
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
        let (session, clock) = try makeMappedSession()

        armRecordingOnPad3(session)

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

    // MARK: - Endpoint lifecycle

    func testConnectionStatusFlipsOnEndpointLifecycle() throws {
        let (session, _) = try makeSession()

        // A fresh session reports disconnected.
        XCTAssertEqual(session.connectionStatus, .disconnected)

        // The first endpoint flips the status to connected.
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertEqual(session.connectionStatus, .connected)

        // A second endpoint does not change the status.
        XCTAssertFalse(session.endpointAppeared(endpointB))
        XCTAssertEqual(session.connectionStatus, .connected)

        // Removing one of two endpoints leaves it connected.
        XCTAssertFalse(session.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(session.connectionStatus, .connected)

        // Removing the last endpoint flips back to disconnected.
        XCTAssertTrue(session.endpointDisappeared(id: endpointB.id))
        XCTAssertEqual(session.connectionStatus, .disconnected)
    }

    func testUnknownEndpointDisappearanceIsNoOp() throws {
        let (session, _) = try makeSession()

        // An unknown id changes nothing and leaves the status disconnected.
        XCTAssertFalse(session.endpointDisappeared(id: "never-seen"))
        XCTAssertEqual(session.connectionStatus, .disconnected)

        // After a real registration, an unknown-id removal is still a no-op.
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertFalse(session.endpointDisappeared(id: "never-seen"))
        XCTAssertEqual(session.connectionStatus, .connected)

        // A following strike still routes normally (discovery unaffected).
        autoMap(session)
        let outcome = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 0)
    }

    func testDiscoveryHistorySurvivesTransientDisconnect() throws {
        // Never-disconnected session: notes 1–16 from `endpoint`, then struck.
        let (steady, _) = try makeMappedSession()
        let steadyOutcome = steady.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(steadyOutcome)

        // Transient-disconnect session: same discovery, then the endpoint
        // disappears and re-appears before the strike.
        let (reconnect, _) = try makeMappedSession()
        XCTAssertTrue(reconnect.endpointAppeared(endpoint))
        XCTAssertTrue(reconnect.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(reconnect.connectionStatus, .disconnected)
        XCTAssertTrue(reconnect.endpointAppeared(endpoint))
        XCTAssertEqual(reconnect.connectionStatus, .connected)

        // The discovery history survived: the strike still returns an
        // outcome identical to the never-disconnected session's.
        let outcome = reconnect.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        assertOutcomesEqual(outcome, steadyOutcome)
    }

    func testEndpointDisappearanceDropsItsCollectorFromSelection() throws {
        // Endpoint A auto-maps alone (notes 1–16): A qualifies on its own
        // (16 distinct notes inside the derived range 1–16). Endpoint B then
        // appears and strikes a note that is mapped — note 5 — without
        // reaching 16 distinct notes, so B never joins the selection; its
        // note-5 strike routes through A's gate because note 5 is among A's
        // notes.
        let (session, clock) = try makeMappedSession()
        let bInfo = MIDIEndpointInfo(id: "C", name: "GhostSource", isSource: true)
        XCTAssertTrue(session.endpointAppeared(bInfo))
        clock.time = 1.0
        let routed = session.handle(PadEvent(note: 5, velocity: 100), from: bInfo)
        XCTAssertNotNil(routed, "precondition: B's note 5 routes while B is live")
        XCTAssertEqual(routed?.pad, 4)

        // B disappears for good: its notes leave the strike gate (its
        // collector goes dormant), so the gate is rebuilt from A's notes
        // only and B's stale note can no longer route.
        XCTAssertTrue(session.endpointDisappeared(id: bInfo.id))
        clock.time = 2.0
        // A's own strikes still route: B's collector only went dormant.
        let aOutcome = session.handle(PadEvent(note: 6, velocity: 100), from: endpoint)
        XCTAssertNotNil(aOutcome)
        XCTAssertEqual(aOutcome?.pad, 5)
    }

    func testRepeatedEndpointCyclesKeepSelectionBounded() throws {
        // Each disconnect/reconnect cycle of a cycling endpoint would append
        // a live collector if disappearance never marked it dormant, so the
        // gate would keep every stale note. With dormancy, the selection
        // after the cycles holds only the live endpoint plus the mapped one —
        // the last cycle's stale note can no longer pass the gate.
        let (session, clock) = try makeMappedSession()
        for cycle in 0..<5 {
            let cycling = MIDIEndpointInfo(id: "cycle-\(cycle)", name: "Cycling", isSource: true)
            session.endpointAppeared(cycling)
            session.handle(PadEvent(note: 5, velocity: 100), from: cycling)
            session.endpointDisappeared(id: cycling.id)
        }

        // One cycle survives: the cycling endpoint strikes mapped note 5
        // while live, then disappears for good — its notes go dormant, so its
        // stale note no longer passes the gate.
        let last = MIDIEndpointInfo(id: "last", name: "LastCycle", isSource: true)
        session.endpointAppeared(last)
        clock.time = 1.0
        XCTAssertNotNil(session.handle(PadEvent(note: 5, velocity: 100), from: last))
        XCTAssertTrue(session.endpointDisappeared(id: last.id))
        clock.time = 2.0
        // A's own strikes still route: only the vanished endpoints went
        // dormant.
        let aOutcome = session.handle(PadEvent(note: 6, velocity: 100), from: endpoint)
        XCTAssertNotNil(aOutcome)
        XCTAssertEqual(aOutcome?.pad, 5)
    }

    func testDisappearedEndpointStopsTriggeringUntilItReappears() throws {
        // Merged-fallback discovery: A holds notes 1–9, B holds 100–106; the
        // 16-distinct union completes auto-map (mapped on B's last strike).
        // Neither endpoint qualifies alone (16 is the qualification bar).
        let (session, _) = try makeSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertFalse(session.endpointAppeared(endpointB))
        for note in 1...9 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        for note in 100...106 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        XCTAssertTrue(session.isMapped)

        // A strike routed normally just before any lifecycle event.
        let before = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(before)
        XCTAssertEqual(before?.pad, 0)

        // B (a non-last endpoint) disappears: A's strikes still route.
        XCTAssertFalse(session.endpointDisappeared(id: endpointB.id))
        let after = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(after)
        XCTAssertEqual(after?.pad, 0)

        // A (the last endpoint) disappears: the grid panics — flashes are
        // cleared at once — and A's triggering goes off with it: a strike
        // from A returns nil and flashes nothing until A reappears.
        XCTAssertTrue(session.endpointDisappeared(id: endpoint.id))
        XCTAssertTrue(session.flashingPads.isEmpty)
        let afterDisconnect = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNil(afterDisconnect)
        XCTAssertFalse(session.isFlashing(pad: 0))

        // A reappears: its stored notes re-arm the gate without feeding the
        // mapper again — the same strike routes again, mapping intact.
        XCTAssertTrue(session.endpointAppeared(endpoint))
        let rearmed = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(rearmed)
        XCTAssertEqual(rearmed?.pad, 0)
        XCTAssertTrue(session.isMapped)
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

    // MARK: - Disconnect panic

    func testDisconnectPanicsGridImmediately() throws {
        let (session, clock) = try makeMappedSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertFalse(session.endpointAppeared(endpointB))

        // Strike notes 1 and 4 → pads 0 and 3 flash.
        clock.time = 1.0
        _ = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        _ = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertEqual(session.flashingPads, [0, 3])

        // Removing the non-last endpoint keeps the session connected and the
        // flashes untouched; the panic fires only on the flip to disconnected.
        XCTAssertFalse(session.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(session.connectionStatus, .connected)
        XCTAssertEqual(session.flashingPads, [0, 3])

        // Disappearing the last endpoint flips to disconnected and panics the
        // grid at once — no `advance(to:)` needed, even though the flash
        // expiry (1.2) still lies in the future.
        XCTAssertTrue(session.endpointDisappeared(id: endpointB.id))
        XCTAssertEqual(session.connectionStatus, .disconnected)
        XCTAssertEqual(session.flashingPads, [])
        XCTAssertFalse(session.isFlashing(pad: 0))
        XCTAssertFalse(session.isFlashing(pad: 3))
    }

    func testReconnectDoesNotReFlashAfterPanic() throws {
        let (session, clock) = try makeMappedSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))

        clock.time = 1.0
        _ = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        _ = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertTrue(session.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(session.flashingPads, [])

        // A new endpoint appears: status flips to connected, but the grid
        // stays empty — no re-flash on reconnect.
        let newEndpoint = MIDIEndpointInfo(id: "C", name: "ThirdCtrl", isSource: true)
        XCTAssertTrue(session.endpointAppeared(newEndpoint))
        XCTAssertEqual(session.connectionStatus, .connected)
        XCTAssertEqual(session.flashingPads, [])

        // The next struck mapped note flashes only its own pad.
        clock.time = 2.0
        let outcome = session.handle(PadEvent(note: 5, velocity: 100), from: newEndpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertEqual(session.flashingPads, [4])
    }

    func testNonLastEndpointDisappearanceDoesNotPanic() throws {
        let (session, clock) = try makeMappedSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertFalse(session.endpointAppeared(endpointB))

        clock.time = 1.0
        _ = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        _ = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertEqual(session.flashingPads, [0, 3])

        // Disappearing the first of two endpoints does not disconnect, and
        // the flashes survive.
        XCTAssertFalse(session.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(session.connectionStatus, .connected)
        XCTAssertEqual(session.flashingPads, [0, 3])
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
        for note in 1...9 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        for note in 100...106 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        XCTAssertTrue(session.isMapped)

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

    // MARK: - Voice-buffer seam (plan part 3/5)

    func testVoiceBufferReturnsKitBufferForMappedPadsAndNilOutsideRange() throws {
        let (session, _) = try makeMappedSession()

        // Pad 0 is the kick: the seam returns exactly what the pool
        // preloaded — the kit render at the session's sample rate.
        let expected = try SynthKit.render(KitAssignment.defaultKit.mapping[0]!, sampleRate: 48000)
        let buffer = try XCTUnwrap(session.voiceBuffer(forPad: 0))
        XCTAssertEqual(buffer.count, expected.count)
        XCTAssertEqual(buffer, expected)

        // Every assigned pad has a buffer; out-of-range indices are nil.
        for pad in 0..<16 {
            XCTAssertNotNil(session.voiceBuffer(forPad: pad), "pad \(pad) should have a buffer")
        }
        XCTAssertNil(session.voiceBuffer(forPad: -1))
        XCTAssertNil(session.voiceBuffer(forPad: 16))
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
