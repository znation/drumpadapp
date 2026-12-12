// AppStateAnnounceTests.swift — Pins the VoiceOver announcements grown-up
// state transitions fire through the `AccessibilityAnnouncer` seam: remap
// learn arming/binding/disarming, the "Test all pads" sweep's start/end, the remap
// reset, the auto-map completion flip, the MIDI connection connect/disconnect
// flips, the exact wording of
// every announcement, and the no-op paths that must announce nothing. The
// record-gesture announcements (arm/commit) live in AppStateRecordGestureTests.swift,
// driven by the shared recording harness (FakeMic/RecordKit/longPress in
// AppStateRecordTestSupport.swift).

import XCTest
@testable import DrumPadApp

@MainActor
final class AppStateAnnounceTests: XCTestCase {
    // MARK: - Remap learn

    func testStartLearningAnnouncesArmedOnceAndInvalidPadAnnouncesNothing() throws {
        let (state, announcer) = try makeAnnouncingState()

        state.startLearning(pad: 3)
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.learnArmed(pad: 3)])

        state.startLearning(pad: 99)  // outside PadLayout.padRange: no-op
        XCTAssertEqual(announcer.announcements.count, 1,
                       "an invalid-pad arm announces nothing")
    }

    func testStopLearningAnnouncesStoppedOnceAndDisarmedStopAnnouncesNothing() throws {
        let (state, announcer) = try makeAnnouncingState()

        state.stopLearning()  // already disarmed: no announcement
        XCTAssertEqual(announcer.announcements, [])

        state.startLearning(pad: 1)
        state.stopLearning()
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.learnArmed(pad: 1),
                        AccessibilityAnnouncement.learnStopped])

        state.stopLearning()  // second stop: nothing more
        XCTAssertEqual(announcer.announcements.count, 2)
    }

    /// The bind announces exactly once: after arming pad 3, one valid
    /// note-on feed appends `learnBound` after `learnArmed`, and
    /// `learningPad` goes nil — a second `stopLearning` then announces
    /// nothing (the bind already disarmed).
    func testLearnBindAnnouncesOnceAndDisarmsSilently() throws {
        let (state, announcer) = try makeAnnouncingPreconnectedState()

        state.startLearning(pad: 3)
        XCTAssertNil(state.feed(note: 1, velocity: 100),
                     "the bind consumes the strike")
        XCTAssertNil(state.learningPad, "the bind disarms learn mode")
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: simulatedEndpointName),
                        AccessibilityAnnouncement.learnArmed(pad: 3),
                        AccessibilityAnnouncement.learnBound(pad: 3)])

        state.stopLearning()  // already disarmed by the bind: nothing
        XCTAssertEqual(announcer.announcements.count, 3)
    }

    /// A velocity-0 note-on while armed announces nothing: the announce sits
    /// inside the `do` block after the velocity/note guards, so a release
    /// leaves learn mode armed and silent.
    func testLearnVelocityZeroReleaseAnnouncesNothing() throws {
        let (state, announcer) = try makeAnnouncingPreconnectedState()

        state.startLearning(pad: 0)
        XCTAssertNil(state.feed(note: 1, velocity: 0))
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: simulatedEndpointName),
                        AccessibilityAnnouncement.learnArmed(pad: 0)],
                       "a velocity-0 release while armed announces nothing")
        XCTAssertEqual(state.learningPad, 0, "the release leaves learn armed")
    }

    /// An echo copy of the bound note announces nothing: `routeStrike`'s
    /// dual-transport echo guard runs before learn-mode handling, so the
    /// second endpoint's copy within the echo window is dropped before it
    /// could re-bind or re-announce — exactly one `learnBound` per real bind.
    func testLearnBindEchoAnnouncesOnlyOnce() throws {
        let clock = Clock()
        let announcer = RecordingAnnouncer()
        let state = try makePreconnectedState(announcer: announcer, clock: clock)

        state.startLearning(pad: 2)
        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([7]))
        XCTAssertNil(state.learningPad, "the first copy must have bound")

        clock.time += 0.020  // inside DualTransportEchoGuard.windowSeconds (0.05)
        state.midiData(endpointID: "ble", endpointName: "SMC-PAD BLE",
                       bytes: noteOnBytes([7]))
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: simulatedEndpointName),
                        AccessibilityAnnouncement.learnArmed(pad: 2),
                        AccessibilityAnnouncement.learnBound(pad: 2)],
                       "the echo copy must not announce a second bind")
    }

    // MARK: - Test sweep

    func testRunTestSweepAnnouncesStartThenEndExactlyOnce() async throws {
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: Clock(), announcer: announcer,
                                  testSweepInterval: 0.01)

        await state.runTestSweep()
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.testSweepStarted,
                        AccessibilityAnnouncement.testSweepEnded])
    }

    func testCancelledSweepAnnouncesEndExactlyOnceViaDefer() async throws {
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: Clock(), announcer: announcer,
                                  testSweepInterval: 0.05)

        let task = Task { await state.runTestSweep() }
        // Let the sweep actually start — announce its start — before
        // cancelling, so this pins the started-sweep cancellation path: a
        // sweep that began announces its end exactly once. (A sweep
        // cancelled before its body runs announces nothing at all —
        // pinned by the test below.)
        await spinUntil({ !announcer.announcements.isEmpty })
        XCTAssertFalse(announcer.announcements.isEmpty, "the sweep never announced its start")
        task.cancel()
        await task.value
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.testSweepStarted,
                        AccessibilityAnnouncement.testSweepEnded],
                       "the end announcement fires once however the sweep ends")
    }

    /// A sweep Task cancelled before its body runs is a complete no-op:
    /// nothing announces, the flag never goes up, and no pad sounds — a
    /// sweep that a strike or a replacing toggle beat to the draw never
    /// speaks into the play. (Without the cancelled-before-start guard,
    /// the body ran anyway: start and end announced and pad 0 sounded.)
    func testSweepTaskCancelledBeforeStartAnnouncesNothing() async throws {
        let announcer = RecordingAnnouncer()
        let audio = RecordingAudio()
        let state = try makeState(clock: Clock(), audio: audio, announcer: announcer,
                                  testSweepInterval: 0.05)

        let task = Task { await state.runTestSweep() }
        task.cancel()
        await task.value
        XCTAssertEqual(announcer.announcements, [], "a never-started sweep never speaks")
        XCTAssertTrue(audio.calls.isEmpty, "a never-started sweep sounds no pad")
        XCTAssertFalse(state.isTestSweeping, "the flag never went up")
    }

    /// The sweep's guard refusal announces nothing: with a record gesture
    /// pending (`recordingPad` nil, candidate open), `toggleTestSweep()`
    /// refuses to start — a refused sweep never announces a start (or an
    /// end), matching the invariant that guard-refused paths announce
    /// nothing. (A dropped guard would start the sweep and fire the start
    /// announcement, failing here.)
    func testToggleTestSweepGuardRefusalAnnouncesNothing() async throws {
        let (state, announcer) = try makeAnnouncingState()

        await state.recordPress(pad: 3)  // pending long-press, not armed
        XCTAssertNil(state.recordingPad, "the press is pending, not armed")

        state.toggleTestSweep()

        // A wrongly-started sweep runs as a MainActor-inherited Task and
        // cannot fire until this test suspends — spin so a dropped guard
        // raises `isTestSweeping` and announces its start, failing the
        // assertion below (the same trick the sweep file's guard test uses).
        await spinUntil({ state.isTestSweeping }, budget: 10)

        XCTAssertEqual(announcer.announcements, [],
                       "a guard-refused sweep toggle never announces")
    }

    // MARK: - Remap reset

    func testClearRemapAnnouncesReset() throws {
        let (state, announcer) = try makeAnnouncingState()

        state.clearRemap()
        XCTAssertEqual(announcer.announcements, [AccessibilityAnnouncement.remapReset])
    }

    // MARK: - Mapping completion flip

    /// `feed()` registers the simulated endpoint on its first call, which
    /// flips `connectionStatus` and announces the connection (pinned by
    /// `testConnectionFlipsAnnounceOnceEachAndRepeatsAreSilent`). Pre-
    /// registering the same endpoint id spends that flip before discovery so
    /// this test pins only the mapping announcements.
    private func makePreconnectedState(announcer: RecordingAnnouncer,
                                       clock: Clock = Clock()) throws -> AppState {
        let state = try makeState(clock: clock, announcer: announcer)
        state.midiEndpointAppeared(id: "simulated", name: simulatedEndpointName)
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: simulatedEndpointName)])
        return state
    }

    /// A fresh state over a fresh `RecordingAnnouncer`: the announcer-only
    /// preamble the announce tests share, in one place — the state-based
    /// sibling of `makeAnnouncingKit()`. The helper's body is the one
    /// remaining copy of the block.
    private func makeAnnouncingState() throws -> (state: AppState, announcer: RecordingAnnouncer) {
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: Clock(), announcer: announcer)
        return (state, announcer)
    }

    /// `makePreconnectedState` over a fresh `RecordingAnnouncer` — the same
    /// announcer-only preamble deduped for the pre-connected variant.
    private func makeAnnouncingPreconnectedState() throws -> (state: AppState, announcer: RecordingAnnouncer) {
        let announcer = RecordingAnnouncer()
        let state = try makePreconnectedState(announcer: announcer)
        return (state, announcer)
    }

    /// The completion flip announces exactly once: the 15 discovery feeds
    /// before the 16th announce nothing, and the feed completing the 16th
    /// distinct note adds `mappingComplete`.
    func testMappingCompletionAnnouncesOnceOnRealFlip() throws {
        let (state, announcer) = try makeAnnouncingPreconnectedState()

        for note in 1...15 {
            XCTAssertNil(state.feed(note: note, velocity: 100))
            XCTAssertEqual(announcer.announcements.count, 1,
                           "discovery feed \(note) announces nothing")
        }
        XCTAssertNil(state.feed(note: 16, velocity: 100))
        XCTAssertTrue(state.isMapped)
        XCTAssertEqual(announcer.announcements, harnessBaselineAnnouncements)
    }

    /// Once mapped, further strikes and the no-op `sync()` passes they run
    /// announce nothing — the announcement fires once per real flip, never
    /// per sync (a bug announcing on every `mapped == true` sync fails here).
    func testMappedStrikesAndNoOpSyncsAnnounceNothing() throws {
        let (state, announcer) = try makeAnnouncingPreconnectedState()
        discover(with: state)
        XCTAssertEqual(announcer.announcements.count, 2,
                       "connection + one mapping announcement")

        for note in 1...16 {
            XCTAssertNotNil(state.feed(note: note, velocity: 100),
                            "note \(note) is mapped after completion")
        }
        state.strike(pad: 0, velocity: 100)
        XCTAssertEqual(announcer.announcements.count, 2,
                       "mapped strikes and no-op syncs announce nothing")
    }

    /// `clearRemap` on a fresh session announces only the reset — never a
    /// mapping announcement — and a later completion of discovery then
    /// announces `mappingComplete` once.
    func testClearRemapIsSilentOnMappingAndLaterCompletionAnnouncesOnce() throws {
        let (state, announcer) = try makeAnnouncingPreconnectedState()

        state.clearRemap()
        XCTAssertFalse(state.isMapped)
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: simulatedEndpointName),
                        AccessibilityAnnouncement.remapReset],
                       "the reset action never announces a mapping flip")

        discover(with: state)
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: simulatedEndpointName),
                        AccessibilityAnnouncement.remapReset,
                        AccessibilityAnnouncement.mappingComplete],
                       "the completion after the reset announces once")
    }

    /// Clearing a completed session re-derives the auto-map inside
    /// `clearRemap` itself (the note store still holds the 16 notes, so
    /// `feedMapperUntilMapped` re-completes before `sync()` runs): `isMapped`
    /// never observably drops, so no extra mapping announcement fires — the
    /// reset announcement is the only new one.
    func testClearRemapAfterCompletionReMapsSilentlyWithoutExtraAnnouncement() throws {
        let (state, announcer) = try makeAnnouncingPreconnectedState()
        discover(with: state)
        XCTAssertEqual(announcer.announcements.count, 2)

        state.clearRemap()
        XCTAssertTrue(state.isMapped,
                      "the 16 retained notes re-complete auto-map inside clearRemap")
        XCTAssertEqual(announcer.announcements,
                       harnessBaselineAnnouncements + [AccessibilityAnnouncement.remapReset],
                       "the true→false direction never announces, and the re-map flips nothing")
    }

    /// A default-constructed `AppState` (`SilentAnnouncer`) completes
    /// discovery without speaking, and launch with a saved remap announces
    /// nothing: `init` assigns the mirrors directly (bypassing `sync()`), so
    /// no completion flip is ever announced from the launch path itself.
    func testSilentAnnouncerCompletesDiscoveryAndSavedRemapLaunchIsSilent() throws {
        // Default announcer: discovery completes, nothing is spoken.
        let silent = try makeState(clock: Clock())
        discover(with: silent)
        XCTAssertTrue(silent.isMapped)

        // Launch with a saved remap: capture real bindings from a learn
        // bind, then a fresh state on those bytes speaks nothing at launch.
        let store = FakeRemapStore()
        let first = try makeState(clock: Clock(), remapStore: store)
        discover(with: first)
        first.startLearning(pad: 4)
        XCTAssertNil(first.feed(note: 40, velocity: 100))
        XCTAssertEqual(store.saved.count, 1)

        let announcer = RecordingAnnouncer()
        let relaunched = try makeState(clock: Clock(), remapStore: FakeRemapStore(loadData: store.saved[0]),
                                       announcer: announcer)
        XCTAssertEqual(announcer.announcements, [], "launch with a saved remap announces nothing")
        XCTAssertFalse(relaunched.isMapped,
                       "isMapped starts false even with saved bindings — the mapper's own flag, not the store's")
    }

    // MARK: - Connection flips

    /// A connection flip announces exactly once per real flip: the first
    /// endpoint names the connected controller, later feeds and a
    /// re-appeared already-registered endpoint stay silent, and the last
    /// endpoint's disappearance announces the disconnect once — a repeat
    /// disappearance (unknown id) is silent.
    func testConnectionFlipsAnnounceOnceEachAndRepeatsAreSilent() throws {
        let (state, announcer) = try makeAnnouncingState()

        state.midiEndpointAppeared(id: "e1", name: "SMC-PAD")
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: "SMC-PAD")])
        XCTAssertEqual(state.connectionStatus, .connected)

        state.midiData(endpointID: "e1", endpointName: "SMC-PAD", bytes: [0x90, 0x3C, 0x64])
        state.midiEndpointAppeared(id: "e1", name: "SMC-PAD")
        XCTAssertEqual(announcer.announcements.count, 1,
                       "feeds and a re-appeared registered endpoint announce nothing")

        state.midiEndpointDisappeared(id: "e1")
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: "SMC-PAD"),
                        AccessibilityAnnouncement.controllerDisconnected])
        XCTAssertEqual(state.connectionStatus, .disconnected)

        state.midiEndpointDisappeared(id: "e1")  // unknown id: no-op, silent
        XCTAssertEqual(announcer.announcements.count, 2)
    }

    /// The default announcer path never speaks: an `AppState` built with
    /// `makeState`'s default `announcer:` (`SilentAnnouncer`) runs the same
    /// connect/disconnect sequence — the status mirrors flip, and the
    /// announcements the guard fires are discarded by `SilentAnnouncer`
    /// (pinned by `testSilentAnnouncerDiscards`).
    func testDefaultAnnouncerConnectionSequenceIsSilent() throws {
        let state = try makeState(clock: Clock())  // default SilentAnnouncer

        state.midiEndpointAppeared(id: "e1", name: "SMC-PAD")
        XCTAssertEqual(state.connectionStatus, .connected)
        state.midiEndpointDisappeared(id: "e1")
        XCTAssertEqual(state.connectionStatus, .disconnected)
    }

    // MARK: - Wording and the silent default

    /// Pins every announcement's exact wording — 1-based pad names matching
    /// `RootView.padAccessibilityLabel`.
    func testAnnouncementWording() {
        XCTAssertEqual(AccessibilityAnnouncement.learnArmed(pad: 0),
                       "Remap learn armed for Pad 1")
        XCTAssertEqual(AccessibilityAnnouncement.learnBound(pad: 0), "Pad 1 remapped")
        XCTAssertEqual(AccessibilityAnnouncement.learnStopped, "Remap learn stopped")
        XCTAssertEqual(AccessibilityAnnouncement.recordingArmed(pad: 15),
                       "Recording Pad 16")
        XCTAssertEqual(AccessibilityAnnouncement.recordingCommitted(pad: 2),
                       "Pad 3 sound replaced")
        XCTAssertEqual(AccessibilityAnnouncement.recordAborted(pad: 0),
                       "Recording Pad 1 stopped — not saved")
        XCTAssertEqual(AccessibilityAnnouncement.testSweepStarted, "Testing all pads")
        XCTAssertEqual(AccessibilityAnnouncement.testSweepEnded, "Pad test ended")
        XCTAssertEqual(AccessibilityAnnouncement.remapReset, "Remap reset to auto-map")
        XCTAssertEqual(AccessibilityAnnouncement.mappingComplete, "All 16 pads mapped")
        XCTAssertEqual(AccessibilityAnnouncement.recordingsRestored, "Pad sounds restored")
        XCTAssertEqual(AccessibilityAnnouncement.controllerConnected(name: "SMC-PAD"),
                       "Controller connected: SMC-PAD")
        XCTAssertEqual(AccessibilityAnnouncement.controllerConnected(name: nil),
                       "Controller connected")
        XCTAssertEqual(AccessibilityAnnouncement.controllerDisconnected,
                       "Controller disconnected")
    }

    /// The default announcer discards everything: a default-constructed
    /// `AppState` (whose `announcer:` parameter defaults to
    /// `SilentAnnouncer`) never speaks.
    func testSilentAnnouncerDiscards() {
        SilentAnnouncer().announce("anything")  // no crash, nothing recorded
    }
}
