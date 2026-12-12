// AppStateRemapTests.swift — Acceptance tests for the grown-ups remap
// "learn" mode: binding a struck note to a tapped pad, the persistence seam
// (RemapStore), interception of both strike paths, and relaunch restore.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateRemapTests: XCTestCase {

    // MARK: - Criterion 1: bind

    /// A learn-mode strike binds the note to the pad, persists the session's
    /// bindings, consumes the strike (no outcome, no playback, no flash),
    /// clears the mode, and a later strike of the bound note flashes the pad.
    func testLearnStrikeBindsNoteToPadPersistsAndConsumesStrike() throws {
        let (audio, store, _, state) = try makeRemapFixture()

        state.startLearning(pad: 4)
        XCTAssertEqual(state.learningPad, 4)

        // Note 40 auto-maps nowhere (only notes 1–16 were observed); the
        // bind must consume the strike entirely.
        let outcome = state.feed(note: 40, velocity: 100)
        XCTAssertNil(outcome, "the learn strike is consumed — no playback outcome")
        XCTAssertNil(state.learningPad, "a successful bind clears learn mode")
        XCTAssertTrue(audio.calls.isEmpty, "the intercepted strike plays nothing")
        XCTAssertFalse(state.flashingPads.contains(4), "the intercepted strike flashes nothing")

        // The store received the session's bindings, decodable to [40: 4].
        XCTAssertEqual(store.saved.count, 1)
        let bindings = try RemapPersistence.decodeBindingData(store.saved[0])
        XCTAssertEqual(bindings, [40: 4])

        // A later strike of note 40 now triggers pad 4.
        let later = state.feed(note: 40, velocity: 100)
        XCTAssertEqual(later?.pad, 4)
        XCTAssertEqual(later?.note, 40)
        XCTAssertTrue(state.flashingPads.contains(4))
    }

    // MARK: - Criterion 2: non-binding events

    /// While learning, a velocity-0 release and an out-of-range note leave
    /// the mode armed, play nothing, and never touch the store.
    func testReleaseAndOutOfRangeNoteDoNotBind() throws {
        let (audio, store, _, state) = try makeRemapFixture()

        state.startLearning(pad: 4)
        XCTAssertNil(state.feed(note: 40, velocity: 0))
        XCTAssertEqual(state.learningPad, 4, "a release leaves learn mode armed")
        XCTAssertNil(state.feed(note: 200, velocity: 100))
        XCTAssertEqual(state.learningPad, 4, "an out-of-range note leaves learn mode armed")
        XCTAssertTrue(audio.calls.isEmpty)
        XCTAssertTrue(store.saved.isEmpty, "no non-binding event persists anything")
    }

    /// A refused bind — the session's remap throws because the armed pad is
    /// outside the grid (`PadMapper.remap` throws `.padOutOfRange` for pads
    /// outside 0...15) — leaves the mode armed, plays nothing, persists
    /// nothing, and announces nothing: `learnBound` fires only after both
    /// `session.remap` and `remapStore.save` succeed, and the `catch` path
    /// ("refused bind: stay armed, play nothing") stays silent. `startLearning`
    /// guards invalid pads, so the test arms the out-of-range pad directly —
    /// the state the `catch` exists to survive.
    func testRefusedBindStaysArmedPlaysNothingAndAnnouncesNothing() throws {
        let (audio, store, announcer, state) = try makeRemapFixture()

        // An out-of-range armed pad: every learn strike now hits the refused
        // path, because `session.remap(note:toPad:)` rejects pad 99.
        state.learningPad = 99
        let announcementsBefore = announcer.announcements.count

        let outcome = state.feed(note: 40, velocity: 100)
        XCTAssertNil(outcome, "the refused bind consumes the strike — no playback outcome")
        XCTAssertEqual(state.learningPad, 99, "a refused bind leaves learn mode armed")
        XCTAssertTrue(audio.calls.isEmpty, "the refused bind plays nothing")
        XCTAssertFalse(state.flashingPads.contains(99), "the refused bind flashes nothing")
        XCTAssertTrue(store.saved.isEmpty, "a refused bind persists nothing")
        XCTAssertEqual(announcer.announcements.count, announcementsBefore,
                       "a refused bind announces nothing — learnBound fires only after the remap and the save succeed")
    }

    // MARK: - Criterion 3: restore across relaunch

    /// A second `AppState` built with the store's saved bytes maps note 40
    /// to pad 4 — the relaunch reconstructs the remapped session.
    func testRelaunchRestoresSavedBindings() throws {
        let clock = Clock()
        let store = FakeRemapStore()
        let first = try makeState(clock: clock, remapStore: store)
        discover(with: first)
        first.startLearning(pad: 4)
        XCTAssertNil(first.feed(note: 40, velocity: 100))
        XCTAssertEqual(store.saved.count, 1)

        // Relaunch: a fresh state on the same store (load serves the saved
        // bytes) plus a fresh discovery.
        let second = try makeState(clock: clock, remapStore: store)
        discover(with: second)

        // Note 40 still triggers pad 4 — discovery does not re-map it.
        let outcome = second.feed(note: 40, velocity: 100)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertTrue(second.flashingPads.contains(4))
    }

    /// Corrupt persisted bindings are rejected at launch and the garbage
    /// bytes are cleared from the store: the session comes up on pure
    /// auto-map (note 40 auto-maps to pad 3, its natural place among notes
    /// 1–16), and the store serves clean bytes to the next relaunch.
    func testCorruptSavedBindingsAreRejectedAndClearedAtLaunch() throws {
        let clock = Clock()
        // Bytes that decode as JSON but fail validation: pad 99 is outside
        // the grid, so `decodeBindingData` rejects the whole dictionary.
        let garbage = Data("{\"40\": 99}".utf8)
        let store = FakeRemapStore(loadData: garbage)
        let first = try makeState(clock: clock, remapStore: store)
        XCTAssertTrue(first.remapBindingsRejectedAtLaunch,
                      "the corrupt saved bindings were flagged")
        XCTAssertEqual(store.saved.count, 1, "the garbage bytes were cleared")
        XCTAssertEqual(try RemapPersistence.decodeBindingData(store.saved[0]), [:],
                       "the cleared bytes hold no bindings")
        discover(with: first)

        // Note 5 triggers pad 4 — auto-map's assignment (fifth distinct
        // ascending note, 1–5 → pads 0–4), proving the corrupt binding was
        // not applied. (Note 40 is not among the observed notes and never
        // triggers on a pure auto-map.)
        let outcome = first.feed(note: 5, velocity: 100)
        XCTAssertEqual(outcome?.pad, 4)

        // A second relaunch on the same store loads the cleared (empty)
        // bytes: no rejection this time, same auto-map routing.
        let second = try makeState(clock: clock, remapStore: store)
        XCTAssertFalse(second.remapBindingsRejectedAtLaunch)
        discover(with: second)
        XCTAssertEqual(second.feed(note: 5, velocity: 100)?.pad, 4)
    }

    // MARK: - Criterion 4: stopLearning

    /// `stopLearning()` clears the mode; a strike afterwards triggers
    /// normally through the audio seam.
    func testStopLearningRestoresNormalTriggering() throws {
        let (_, audio, state) = try makeClockAudioState()
        discover(with: state)

        state.startLearning(pad: 7)
        state.stopLearning()
        XCTAssertNil(state.learningPad)

        // Note 5 auto-maps to pad 4 (fifth ascending distinct note).
        let outcome = state.feed(note: 5, velocity: 100)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertEqual(audio.calls.map(\.pad), [4], "the strike plays through the audio seam")
    }

    // MARK: - Criterion 5: the persistence seam

    /// `startLearning` ignores pads outside the grid range.
    func testStartLearningIgnoresOutOfRangePad() throws {
        let state = try makeState(clock: Clock())
        state.startLearning(pad: 16)
        XCTAssertNil(state.learningPad)
        state.startLearning(pad: 15)
        XCTAssertEqual(state.learningPad, 15)
    }

    /// `UserDefaultsRemapStore` round-trips bytes through its suite/key
    /// (a dedicated suite name so the real app's defaults stay untouched).
    func testUserDefaultsRemapStoreRoundTrip() throws {
        let suite = "AppStateRemapTests.\(UUID().uuidString)"
        let store = UserDefaultsRemapStore(suite: suite, key: "remapBindings")
        XCTAssertNil(store.load(), "a fresh suite loads nothing")

        let bytes = Data([0x7b, 0x7d]) // "{}"
        store.save(bytes)
        XCTAssertEqual(store.load(), bytes)

        // A second store instance on the same suite sees the saved bytes.
        let reopening = UserDefaultsRemapStore(suite: suite, key: "remapBindings")
        XCTAssertEqual(reopening.load(), bytes)

        // Clean up the dedicated suite so repeated runs stay isolated.
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    /// `NoRemapStore` (the default) never loads and never persists, so a
    /// default-constructed `AppState` starts unmapped-by-remap and a bind
    /// leaves nothing behind.
    func testNoRemapStorePersistsNothing() throws {
        let clock = Clock()
        let state = try makeState(clock: clock) // default remapStore
        discover(with: state)
        state.startLearning(pad: 4)
        XCTAssertNil(state.feed(note: 40, velocity: 100))
        XCTAssertNil(state.learningPad)

        // Relaunch on the default store: nothing was saved, so note 40 is
        // unmapped after discovery and triggers nothing.
        let second = try makeState(clock: clock)
        discover(with: second)
        XCTAssertNil(second.feed(note: 40, velocity: 100))
    }

    // MARK: - Clear remap (reset to auto-map)

    /// `clearRemap()` erases the persisted bindings: the store's last saved
    /// bytes decode to an empty dictionary, and the session re-derives
    /// auto-map from the collected note stream — a struck discovery note
    /// triggers its auto-mapped pad again and the old manual binding is gone.
    func testClearRemapPersistsEmptyBindingsAndRestoresAutoMap() throws {
        let clock = Clock()
        let store = FakeRemapStore()
        let state = try makeState(clock: clock, remapStore: store)
        discover(with: state)
        state.startLearning(pad: 4)
        XCTAssertNil(state.feed(note: 40, velocity: 100), "the bind consumes the strike")
        XCTAssertEqual(store.saved.count, 1)

        state.clearRemap()

        XCTAssertEqual(store.saved.count, 2, "the clear persists through the same save path")
        let decoded = try RemapPersistence.decodeBindingData(store.saved[1])
        XCTAssertEqual(decoded, [:], "the clear saves empty-dictionary bytes")

        // Auto-map re-derived: note 5 (fifth ascending distinct note) triggers
        // pad 4; the erased note-40 binding no longer routes.
        XCTAssertEqual(state.feed(note: 5, velocity: 100)?.pad, 4)
        XCTAssertNil(state.feed(note: 40, velocity: 100),
                     "note 40 is unmapped after the clear")
    }

    /// `clearRemap()` with no prior binding on a fresh state (empty note
    /// store, `NoRemapStore` default) does not throw, leaves the app
    /// unmapped, and routes no strikes until discovery completes again.
    func testClearRemapWithEmptyNoteStoreStaysUnmapped() throws {
        let state = try makeState(clock: Clock())

        state.clearRemap()
        XCTAssertFalse(state.isMapped, "an empty note store cannot re-complete auto-map")
        XCTAssertEqual(state.autoMapObservedCount, 0,
                       "the clear resets discovery progress: the status line reads … 0/16 again")

        // Strikes during discovery return nil; the app is "Listening for
        // pads…" until 16 distinct notes arrive again.
        XCTAssertNil(state.feed(note: 1, velocity: 100))
        XCTAssertFalse(state.isMapped)

        discover(with: state)
        XCTAssertTrue(state.isMapped)
        XCTAssertEqual(state.feed(note: 1, velocity: 100)?.pad, 0)
    }

    // MARK: - Reset cancels an armed learn mode

    /// The app mirror follows the session's stale-remap flag: after binding a
    /// note through learn mode, 16 distinct unmapped strikes from the
    /// controller make `state.remapLooksStale` read true — the grown-ups
    /// sheet's read-out keys off this mirror.
    func testAppStateMirrorsStaleRemapFlag() throws {
        let state = try makeState(clock: Clock(), remapStore: FakeRemapStore())
        discover(with: state)
        XCTAssertFalse(state.remapLooksStale)

        // Bind note 40 to pad 4 through learn mode: the session now holds a
        // manual binding, so failed strikes raise the stale flag instead of
        // re-mapping.
        state.startLearning(pad: 4)
        XCTAssertNil(state.feed(note: 40, velocity: 100))

        for note in 101...116 {
            XCTAssertNil(state.feed(note: note, velocity: 127))
        }
        XCTAssertTrue(state.remapLooksStale)
    }

    /// Resetting the remap disarms an armed learn gesture: `clearRemap()`
    /// clears `learningPad` (the same seam `stopLearning()` uses), so the
    /// abandoned session can't strand the app half-configured.
    func testClearRemapDisarmsArmedLearnMode() throws {
        let state = try makeState(clock: Clock(), remapStore: FakeRemapStore())
        discover(with: state)

        state.startLearning(pad: 4)
        XCTAssertEqual(state.learningPad, 4)

        state.clearRemap()
        XCTAssertNil(state.learningPad, "reset supersedes the armed learn gesture")
    }

    /// After arm-then-reset, a hardware strike triggers its mapped pad's
    /// sound instead of being consumed as a learn bind, and no manual
    /// binding is written — the only persisted save is the reset's own
    /// empty-bindings write.
    func testStrikeAfterResetWhileLearningTriggersMappedSound() throws {
        let (audio, store, _, state) = try makeRemapFixture()

        state.startLearning(pad: 7)
        state.clearRemap()

        // Note 5 auto-maps to pad 4 (fifth ascending distinct note).
        let outcome = state.feed(note: 5, velocity: 100)
        XCTAssertEqual(outcome?.pad, 4, "the strike triggers, not the learn branch")
        XCTAssertEqual(audio.calls.map(\.pad), [4], "the strike plays through the audio seam")

        // No manual binding follows the reset: the only save is the clear's
        // empty-dictionary write.
        XCTAssertEqual(store.saved.count, 1)
        let decoded = try RemapPersistence.decodeBindingData(store.saved[0])
        XCTAssertEqual(decoded, [:], "no learn bind is written after the reset")
    }
}

/// Builds the bind-path fixture: a fresh `Clock`, `RecordingAudio`,
/// `FakeRemapStore`, and `RecordingAnnouncer` with a discovered `AppState`
/// over them — the five-line preamble four of the tests each inlined.
/// Destructure with
/// `let (audio, store, announcer, state) = try makeRemapFixture()` (use `_`
/// for a piece the test never touches again). The remaining tests build
/// their states differently — no audio seam, a seeded or reused store, or a
/// store they assert on across relaunches — and keep their own openings.
@MainActor
private func makeRemapFixture() throws -> (audio: RecordingAudio, store: FakeRemapStore,
                                           announcer: RecordingAnnouncer, state: AppState) {
    let audio = RecordingAudio()
    let store = FakeRemapStore()
    let announcer = RecordingAnnouncer()
    let state = try makeState(clock: Clock(), audio: audio, remapStore: store,
                              announcer: announcer)
    discover(with: state)
    return (audio, store, announcer, state)
}
