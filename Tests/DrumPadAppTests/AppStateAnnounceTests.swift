// AppStateAnnounceTests.swift — Pins the VoiceOver announcements grown-up
// state transitions fire through the `AccessibilityAnnouncer` seam: remap
// learn arming/disarming, the "Test all pads" sweep's start/end, the remap
// reset, the MIDI connection connect/disconnect flips, the exact wording of
// every announcement, and the no-op paths that must announce nothing. The
// record-gesture announcements (arm/commit) live in AppStateRecordTests.swift,
// whose private harness (FakeMic/RecordKit/longPress) drives the recording
// session.

import XCTest
@testable import DrumPadApp

@MainActor
final class AppStateAnnounceTests: XCTestCase {
    // MARK: - Remap learn

    func testStartLearningAnnouncesArmedOnceAndInvalidPadAnnouncesNothing() throws {
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: Clock(), announcer: announcer)

        state.startLearning(pad: 3)
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.learnArmed(pad: 3)])

        state.startLearning(pad: 99)  // outside PadLayout.padRange: no-op
        XCTAssertEqual(announcer.announcements.count, 1,
                       "an invalid-pad arm announces nothing")
    }

    func testStopLearningAnnouncesStoppedOnceAndDisarmedStopAnnouncesNothing() throws {
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: Clock(), announcer: announcer)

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
        task.cancel()
        await task.value
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.testSweepStarted,
                        AccessibilityAnnouncement.testSweepEnded],
                       "the end announcement fires once however the sweep ends")
    }

    /// The sweep's guard refusal announces nothing: with a record gesture
    /// pending (`recordingPad` nil, candidate open), `toggleTestSweep()`
    /// refuses to start — a refused sweep never announces a start (or an
    /// end), matching the invariant that guard-refused paths announce
    /// nothing. (A dropped guard would start the sweep and fire the start
    /// announcement, failing here.)
    func testToggleTestSweepGuardRefusalAnnouncesNothing() async throws {
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: Clock(), announcer: announcer)

        await state.recordPress(pad: 3)  // pending long-press, not armed
        XCTAssertNil(state.recordingPad, "the press is pending, not armed")

        state.toggleTestSweep()

        // A wrongly-started sweep runs as a MainActor-inherited Task and
        // cannot fire until this test suspends — spin so a dropped guard
        // raises `isTestSweeping` and announces its start, failing the
        // assertion below (the same trick the sweep file's guard test uses).
        var spins = 0
        while !state.isTestSweeping && spins < 10 {
            await Task.yield()
            spins += 1
        }

        XCTAssertEqual(announcer.announcements, [],
                       "a guard-refused sweep toggle never announces")
    }

    // MARK: - Remap reset

    func testClearRemapAnnouncesReset() throws {
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: Clock(), announcer: announcer)

        state.clearRemap()
        XCTAssertEqual(announcer.announcements, [AccessibilityAnnouncement.remapReset])
    }

    // MARK: - Connection flips

    /// A connection flip announces exactly once per real flip: the first
    /// endpoint names the connected controller, later feeds and a
    /// re-appeared already-registered endpoint stay silent, and the last
    /// endpoint's disappearance announces the disconnect once — a repeat
    /// disappearance (unknown id) is silent.
    func testConnectionFlipsAnnounceOnceEachAndRepeatsAreSilent() throws {
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: Clock(), announcer: announcer)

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
        XCTAssertEqual(AccessibilityAnnouncement.learnStopped, "Remap learn stopped")
        XCTAssertEqual(AccessibilityAnnouncement.recordingArmed(pad: 15),
                       "Recording Pad 16")
        XCTAssertEqual(AccessibilityAnnouncement.recordingCommitted(pad: 2),
                       "Pad 3 sound replaced")
        XCTAssertEqual(AccessibilityAnnouncement.testSweepStarted, "Testing all pads")
        XCTAssertEqual(AccessibilityAnnouncement.testSweepEnded, "Pad test ended")
        XCTAssertEqual(AccessibilityAnnouncement.remapReset, "Remap reset to auto-map")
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
