// MIDIActivityLogTests.swift — Acceptance tests for the grown-ups
// controller-activity monitor: every decoded event is recorded newest-first
// (endpoint name, note, velocity, routed pad or nil), capped at
// `MIDIActivityLog.capacity`, clearable, in-memory only, and the recording
// changes no routing behavior.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class MIDIActivityLogTests: XCTestCase {
    private func makeState(clock: Clock) throws -> AppState {
        try AppState(sampleRate: 48_000, now: { clock.time })
    }

    // MARK: - MIDIActivityLog value type

    func testAppendKeepsNewestFirstAndClearEmpties() {
        var log = MIDIActivityLog()
        log.append(MIDIActivityEntry(endpointName: "A", note: 1, velocity: 100, pad: 0))
        log.append(MIDIActivityEntry(endpointName: "A", note: 2, velocity: 100, pad: nil))
        XCTAssertEqual(log.entries.map(\.note), [2, 1])
        log.clear()
        XCTAssertTrue(log.entries.isEmpty)
    }

    func testAppendEvictsOldestBeyondCapacity() {
        var log = MIDIActivityLog()
        for note in 1...(MIDIActivityLog.capacity + 8) {
            log.append(MIDIActivityEntry(endpointName: "A", note: note, velocity: 127, pad: nil))
        }
        XCTAssertEqual(log.entries.count, MIDIActivityLog.capacity)
        XCTAssertEqual(log.entries.first?.note, MIDIActivityLog.capacity + 8)
        XCTAssertEqual(log.entries.last?.note, 9, "the earliest 8 of the 40 are evicted")
    }

    // MARK: - AppState recording

    /// Acceptance 1: a mapped note arriving through `midiData` is recorded
    /// with the endpoint name, note, velocity, and the pad it routed to.
    func testMappedStrikeIsRecordedWithEndpointNameNoteVelocityAndPad() throws {
        let state = try makeState(clock: Clock())
        discover(with: state)
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: [0x90, 5, 100])
        let entry = try XCTUnwrap(state.midiActivity.first)
        XCTAssertEqual(entry.endpointName, "SMC-PAD")
        XCTAssertEqual(entry.note, 5)
        XCTAssertEqual(entry.velocity, 100)
        // Discovery fed notes 1…16 in order, so note 5 auto-maps to pad 4;
        // the recorded pad must equal what the strike actually routed to.
        let outcome = try XCTUnwrap(state.feed(note: 5, velocity: 100))
        XCTAssertEqual(entry.pad, outcome.pad)
    }

    /// Acceptance 2: a note that maps to no pad (a discovery feed, or a note
    /// outside the mapped set) is still recorded with `pad == nil`; so are
    /// velocity-0 releases.
    func testDiscoveryUnmappedAndReleaseEventsRecordNilPad() throws {
        let state = try makeState(clock: Clock())
        // A discovery feed still maps to no pad.
        state.feed(note: 1, velocity: 100)
        XCTAssertEqual(state.midiActivity.first?.pad, nil)
        XCTAssertEqual(state.midiActivity.first?.endpointName, "Simulated SMC-PAD")
        discover(with: state)

        // A note outside the mapped set (17 never discovered) records nil.
        XCTAssertNil(state.feed(note: 17, velocity: 127))
        XCTAssertEqual(state.midiActivity.first?.note, 17)
        XCTAssertEqual(state.midiActivity.first?.pad, nil)

        // A velocity-0 release of a mapped note also records, with nil pad.
        XCTAssertNil(state.feed(note: 1, velocity: 0))
        XCTAssertEqual(state.midiActivity.first?.note, 1)
        XCTAssertEqual(state.midiActivity.first?.velocity, 0)
        XCTAssertEqual(state.midiActivity.first?.pad, nil)
    }

    /// Acceptance 3: the log is capped — after `capacity + 8` events the
    /// count holds at capacity, the first entry is the most recent, and the
    /// earliest 8 are gone.
    func testLogIsCappedAtCapacityNewestFirst() throws {
        let state = try makeState(clock: Clock())
        // 40 unmapped velocity-0 releases: cheap events that always record.
        for note in 50...89 {
            state.feed(note: note, velocity: 0)
        }
        XCTAssertEqual(state.midiActivity.count, MIDIActivityLog.capacity)
        XCTAssertEqual(state.midiActivity.first?.note, 89)
        XCTAssertNil(state.midiActivity.first(where: { $0.note == 50 }),
                     "the earliest 8 events (notes 50…57) must be evicted")
        XCTAssertNotNil(state.midiActivity.first(where: { $0.note == 58 }),
                     "note 58 is the 9th event and the oldest still held")
    }

    /// Acceptance 4: `clearMIDIActivity()` empties the log, the next strike
    /// records exactly one fresh entry, and a freshly constructed AppState
    /// starts with an empty log.
    func testClearEmptiesAndFreshStateStartsEmpty() throws {
        let state = try makeState(clock: Clock())
        discover(with: state)
        XCTAssertFalse(state.midiActivity.isEmpty)
        state.clearMIDIActivity()
        XCTAssertTrue(state.midiActivity.isEmpty)
        state.feed(note: 1, velocity: 100)
        XCTAssertEqual(state.midiActivity.count, 1)
        XCTAssertEqual(state.midiActivity.first?.note, 1)

        // A fresh state never reads or writes a store for the log.
        let fresh = try makeState(clock: Clock())
        XCTAssertTrue(fresh.midiActivity.isEmpty)
    }

    /// Acceptance (cont.): a learn-mode-consumed strike is recorded with nil
    /// pad — it bound instead of triggering.
    func testLearnModeConsumedStrikeRecordsNilPad() throws {
        let state = try makeState(clock: Clock())
        discover(with: state)
        state.startLearning(pad: 3)
        XCTAssertNil(state.feed(note: 60, velocity: 127))
        let entry = try XCTUnwrap(state.midiActivity.first)
        XCTAssertEqual(entry.note, 60)
        XCTAssertEqual(entry.velocity, 127)
        XCTAssertEqual(entry.pad, nil, "a learn-mode bind consumes the strike; no pad routed")
    }

    // MARK: - Monitor row formatting

    /// The monitor's row wording, from `activityRow`'s documented contract:
    /// a routed strike reads "Note 60 · vel 100 · pad 6" (the entry's pad
    /// displayed 1-based, matching the grid's 1…16 labels), an event that
    /// mapped to no pad reads "Note 24 · vel 127 · unmapped".
    func testActivityRowFormatsRoutedStrikeAndUnmappedEntry() {
        let routed = MIDIActivityEntry(endpointName: "SMC-PAD", note: 60,
                                       velocity: 100, pad: 5)
        XCTAssertEqual(GrownUpsSheet.activityRow(routed), "Note 60 · vel 100 · pad 6")

        let unmapped = MIDIActivityEntry(endpointName: "SMC-PAD", note: 24,
                                         velocity: 127, pad: nil)
        XCTAssertEqual(GrownUpsSheet.activityRow(unmapped), "Note 24 · vel 127 · unmapped")
    }

    /// Acceptance 5: recording changes no routing behavior — the activity
    /// log has no effect on outcomes, which the discovery/assertion above
    /// already exercise; this pins a full mapped strike end to end with a
    /// monitor full of prior events.
    func testRecordingDoesNotChangeRoutingOutcomes() throws {
        let state = try makeState(clock: Clock())
        discover(with: state)
        // Fill the log with noise first.
        for note in 50...89 {
            state.feed(note: note, velocity: 0)
        }
        let outcome = state.feed(note: 5, velocity: 100)
        XCTAssertNotNil(outcome, "a mapped strike still returns an outcome")
        XCTAssertEqual(outcome?.pad, 4, "note 5 auto-maps to pad 4 after 1…16 discovery")
        XCTAssertTrue(state.flashingPads.contains(4), "the strike still flashes its pad")
        XCTAssertEqual(state.midiActivity.first?.pad, 4)
    }

    /// The Controller activity row wording: a routed strike names the pad
    /// 1-based (matching the grid's 1…16 labels and the Recordings row, so a
    /// grown-up reads the monitor against the grid), and an event that mapped
    /// to no pad reads "unmapped".
    func testActivityRowWordingUsesOneBasedPadNumbers() {
        XCTAssertEqual(
            GrownUpsSheet.activityRow(MIDIActivityEntry(endpointName: "SMC-PAD", note: 60, velocity: 100, pad: 5)),
            "Note 60 · vel 100 · pad 6"
        )
        XCTAssertEqual(
            GrownUpsSheet.activityRow(MIDIActivityEntry(endpointName: "SMC-PAD", note: 60, velocity: 100, pad: 0)),
            "Note 60 · vel 100 · pad 1"
        )
        XCTAssertEqual(
            GrownUpsSheet.activityRow(MIDIActivityEntry(endpointName: "SMC-PAD", note: 24, velocity: 127, pad: nil)),
            "Note 24 · vel 127 · unmapped"
        )
    }
}
