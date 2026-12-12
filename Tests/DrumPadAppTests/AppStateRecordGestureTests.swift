// AppStateRecordGestureTests.swift — Arming, manual-stop commit, discard, abort, refusal, and auto-cap.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateRecordGestureTests: XCTestCase {
    // MARK: - Arm + manual stop with commit

    /// The record gesture's arm and commit announce through the
    /// `AccessibilityAnnouncer` seam: arming names the pad being recorded
    /// (1-based), and the commit announces that pad's sound was replaced —
    /// exactly once each. The harness's `discover()` feeds register the
    /// simulated endpoint, so the connection-flip announcement fires first —
    /// exactly once, because later feeds leave the status unchanged — and
    /// the 16th discovery feed completes auto-map, announcing
    /// `mappingComplete` once.
    func testRecordArmAndCommitAnnouncePads() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        XCTAssertEqual(announcer.announcements, harnessBaselineAnnouncements,
                       "discovery's feeds flipped the connection once and completed "
                       + "auto-map once; a fresh press is pending, not armed — nothing more announced")

        await longPress(kit)
        XCTAssertEqual(announcer.announcements,
                       harnessBaselineAnnouncements + [AccessibilityAnnouncement.recordingArmed(pad: 3)])

        await releasePastMinimumDuration(kit)
        XCTAssertEqual(announcer.announcements,
                       harnessBaselineAnnouncements
                           + [AccessibilityAnnouncement.recordingArmed(pad: 3),
                              AccessibilityAnnouncement.recordingCommitted(pad: 3)])
    }

    /// The capture-failure wording names the pad 1-based at both ends of the
    /// grid: index 0 is "Pad 1", index 15 is "Pad 16" — a 0-based formatter
    /// would say "Pad 0" and "Pad 15".
    func testRecordingFailedAnnouncementNamesPadsOneBased() {
        XCTAssertEqual(AccessibilityAnnouncement.recordingFailed(pad: 0),
                       "Recording Pad 1 failed — that pad still plays its original sound")
        XCTAssertEqual(AccessibilityAnnouncement.recordingFailed(pad: 15),
                       "Recording Pad 16 failed — that pad still plays its original sound")
    }

    func testArmThenReleaseCommitsNormalizedOverrideAndSwapsAudio() async throws {
        let kit = try makeKit()
        XCTAssertNil(kit.state.recordingPad)

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        XCTAssertNil(kit.state.recordingPad, "a fresh press is a pending long-press, not armed")
        XCTAssertEqual(kit.mic.startCalls, 0)

        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 3, "the 0.6 s threshold arms the recording")
        XCTAssertEqual(kit.mic.startCalls, 1)

        await releasePastMinimumDuration(kit)
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.stopCalls, 1)

        // The fake's raw [0.5, -0.25] peak-normalizes (peak 0.5, scale 2):
        // exact binary values, so pin them exactly.
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.replaceCalls.first?.pad, 3)
        XCTAssertEqual(kit.audio.replaceCalls.first?.samples, [1.0, -0.5])

        // The audition plays once at master volume (default 1.0).
        XCTAssertEqual(kit.audio.calls.count, 1)
        XCTAssertEqual(kit.audio.calls.first?.pad, 3)
        XCTAssertEqual(kit.audio.calls.first?.gain, kit.state.masterVolume)

        // A later strike of pad 3's mapped note reports the override.
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertEqual(outcome?.voiceIsOverride, true)
    }

    // MARK: - Accidental micro-recording is discarded

    /// A release less than `RecordingSession.minimumRecordingDuration` (0.5 s)
    /// after arming is an accidental micro-recording: the capture is stopped
    /// and discarded — no commit, no override, no Recorded-pads entry, and no
    /// capture-failure flag (a discard is intended, not a lost recording). The
    /// pad keeps its kit sound.
    func testTooShortReleaseDiscardsCaptureWithoutCommit() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)

        // Release 0.4 s after arming: below the 0.5 s floor.
        kit.clock.time = 1.0
        await kit.state.recordRelease()

        XCTAssertNil(kit.state.recordingPad, "the gesture still ends")
        XCTAssertEqual(kit.mic.stopCalls, 1, "the capture is finalized and its file deleted")
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty, "the micro-recording never commits")
        XCTAssertEqual(kit.state.recordedPads, [], "the Recorded-pads mirror never sees it")
        XCTAssertFalse(kit.state.lastCaptureFailed, "a discard is not a capture failure")
        XCTAssertEqual(announcer.announcements,
                       harnessBaselineAnnouncements + [AccessibilityAnnouncement.recordingArmed(pad: 3)],
                       "the intended micro-recording discard stays silent — only the arm announced")
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertEqual(outcome?.voiceIsOverride, false, "the pad keeps its kit sound")
    }

    /// The same gesture released 0.6 s after arming (past the floor) commits
    /// exactly as the manual-stop pins show.
    func testReleaseAfterMinimumDurationCommits() async throws {
        let kit = try makeKit()

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 3)

        await releasePastMinimumDuration(kit)

        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.replaceCalls.first?.pad, 3)
        XCTAssertEqual(kit.state.recordedPads, [3])
    }

    // MARK: - Release before the threshold

    func testReleaseBeforeThresholdCancelsWithoutCapture() async throws {
        let kit = try makeKit()

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.3
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingPad, "0.3 s is below the 0.6 s threshold")
        await kit.state.recordRelease()

        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.startCalls, 0, "an unarmed gesture never starts capture")
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
        XCTAssertTrue(kit.audio.calls.isEmpty)
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false, "the pad keeps its kit sound")
    }

    // MARK: - Background abort

    func testAbortDiscardsArmedCaptureWithoutCommitting() async throws {
        let kit = try makeKit()
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)

        await kit.state.abortRecordGesture()

        XCTAssertNil(kit.state.recordingPad, "the mirror clears on abort")
        XCTAssertNil(kit.state.recordingSecondsRemaining, "the countdown clears on abort")
        XCTAssertEqual(kit.mic.stopCalls, 1, "the armed capture is stopped exactly once")
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty,
                      "the half-captured buffer is discarded, never committed as an override")
        XCTAssertTrue(kit.audio.calls.isEmpty)
        // The session is not left recording: a later tick must not resurrect
        // the countdown, and the pad keeps its kit sound.
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingSecondsRemaining)
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertEqual(outcome?.voiceIsOverride, false)
    }

    func testAbortClearsPendingCandidateWithoutPoisoningTheSession() async throws {
        let kit = try makeKit()
        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.3
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingPad, "0.3 s is below the 0.6 s threshold")

        await kit.state.abortRecordGesture()

        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.stopCalls, 0, "an unarmed gesture never stops a capture")
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
        XCTAssertTrue(kit.audio.calls.isEmpty)

        // A fresh long-press arms normally afterwards: the abort cleared the
        // candidate without leaving the session poisoned.
        kit.clock.time = 1.0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 1.6
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)
    }

    func testAbortOnIdleSessionIsANoOp() async throws {
        let kit = try makeKit()

        await kit.state.abortRecordGesture()

        XCTAssertNil(kit.state.recordingPad)
        XCTAssertNil(kit.state.recordingSecondsRemaining)
        XCTAssertEqual(kit.mic.stopCalls, 0)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
        XCTAssertTrue(kit.audio.calls.isEmpty)
    }

    // MARK: - Abort announcements

    /// The harness's `discover()` feeds register the simulated endpoint
    /// (connection-flip announcement) and complete auto-map on the 16th
    /// feed (`mappingComplete`), so every expectation here starts from
    /// `[connected, mapped]` — the same baseline
    /// `testRecordArmAndCommitAnnouncePads` pins.

    /// An abort of a real armed capture announces the discarded pad after
    /// the arm announcement, exactly once.
    func testAbortAnnouncesDiscardedPad() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)

        await longPress(kit)
        XCTAssertEqual(announcer.announcements,
                       harnessBaselineAnnouncements + [AccessibilityAnnouncement.recordingArmed(pad: 3)])

        await kit.state.abortRecordGesture()

        XCTAssertEqual(announcer.announcements,
                       harnessBaselineAnnouncements
                           + [AccessibilityAnnouncement.recordingArmed(pad: 3),
                              AccessibilityAnnouncement.recordAborted(pad: 3)],
                       "the abort speaks the discarded pad exactly once, after the discard")
        XCTAssertNil(kit.state.recordingPad)
    }

    /// A pending-candidate abort (below the 0.6 s threshold, `recordingPad`
    /// nil) announces nothing: no real capture was discarded.
    func testPendingCandidateAbortAnnouncesNothing() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.3
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingPad, "0.3 s is below the 0.6 s threshold")

        await kit.state.abortRecordGesture()

        XCTAssertEqual(announcer.announcements, harnessBaselineAnnouncements,
                       "nothing armed, nothing discarded — the abort stays silent")
    }

    /// An idle abort announces nothing.
    func testIdleAbortAnnouncesNothing() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)

        await kit.state.abortRecordGesture()

        XCTAssertEqual(announcer.announcements, harnessBaselineAnnouncements)
    }

    /// The disconnect abort announces `controllerDisconnected` and
    /// `recordAborted` for the armed pad exactly once each (the abort runs
    /// as a task while the connection-flip announcement is synchronous, so
    /// the counts are pinned, not their relative order).
    func testDisconnectAbortAnnouncesDisconnectedAndAbortedPad() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)

        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)

        await kit.state.midiEndpointDisappeared(id: "simulated").value

        XCTAssertEqual(announcer.announcements.filter { $0 == AccessibilityAnnouncement.controllerDisconnected }.count, 1,
                       "the connection drop speaks exactly once")
        XCTAssertEqual(announcer.announcements.filter { $0 == AccessibilityAnnouncement.recordAborted(pad: 3) }.count, 1,
                       "the discarded capture is announced exactly once")
        XCTAssertEqual(announcer.announcements.prefix(3).map { $0 },
                       harnessBaselineAnnouncements + [AccessibilityAnnouncement.recordingArmed(pad: 3)])
        XCTAssertNil(kit.state.recordingPad)
    }

    /// A disconnect with no gesture armed announces only
    /// `controllerDisconnected` — no `recordAborted`.
    func testDisconnectWithNoGestureAnnouncesOnlyDisconnected() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)

        await kit.state.midiEndpointDisappeared(id: "simulated").value

        XCTAssertEqual(announcer.announcements.filter { $0 == AccessibilityAnnouncement.controllerDisconnected }.count, 1)
        XCTAssertTrue(announcer.announcements.allSatisfy { $0 != AccessibilityAnnouncement.recordAborted(pad: 3) },
                      "no gesture was armed — no abort announcement")
    }

    /// Disconnect abort: the last MIDI endpoint disappearing while a record
    /// gesture is armed ends the gesture through the same discard path as the
    /// background abort — the pad's release note never arrives, so the 8 s
    /// auto-cap would otherwise commit the severed stream's last seconds.
    /// A fresh long-press afterwards arms and commits normally: the session
    /// is not poisoned.
    func testDisconnectAbortDiscardsArmedCaptureAndFreshGestureCommits() async throws {
        let kit = try makeKit()  // discover()'s feeds registered the
                                 // "simulated" endpoint: status is connected
        XCTAssertEqual(kit.state.connectionStatus, .connected)
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)

        await kit.state.midiEndpointDisappeared(id: "simulated").value

        XCTAssertNil(kit.state.recordingPad, "the mirror clears on the disconnect abort")
        XCTAssertNil(kit.state.recordingSecondsRemaining, "the countdown clears")
        XCTAssertEqual(kit.state.connectionStatus, .disconnected)
        XCTAssertEqual(kit.mic.stopCalls, 1, "the armed capture is stopped exactly once")
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty,
                      "the half-captured buffer is discarded, never committed as an override")
        XCTAssertTrue(kit.audio.calls.isEmpty)

        // A fresh long-press arms and commits: the session is not poisoned.
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.replaceCalls.first?.pad, 3)
    }

    /// A disconnect with no gesture armed changes nothing observable: the
    /// abort is guarded on an armed pad, so no mic or audio call happens and
    /// the mirrors stay idle.
    func testDisconnectWithNoGestureArmsChangesNothing() async throws {
        let kit = try makeKit()  // discover()'s feeds registered the
                                 // "simulated" endpoint
        await kit.state.midiEndpointDisappeared(id: "simulated").value

        XCTAssertEqual(kit.state.connectionStatus, .disconnected)
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertNil(kit.state.recordingSecondsRemaining)
        XCTAssertEqual(kit.mic.startCalls, 0)
        XCTAssertEqual(kit.mic.stopCalls, 0)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
        XCTAssertTrue(kit.audio.calls.isEmpty)
    }

    /// An endpoint loss that leaves the session still connected (another
    /// endpoint remains) leaves an armed gesture untouched: the abort fires
    /// only on the drop to `.disconnected`.
    func testEndpointLossWithAnotherEndpointKeepsArmedGestureRunning() async throws {
        let kit = try makeKit()  // "simulated" (from discover) plus one more
        kit.state.midiEndpointAppeared(id: "usb", name: "USB MIDI")
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)

        await kit.state.midiEndpointDisappeared(id: "usb").value

        XCTAssertEqual(kit.state.connectionStatus, .connected, "one endpoint remains")
        XCTAssertEqual(kit.state.recordingPad, 3, "the armed gesture is untouched")
        XCTAssertEqual(kit.mic.stopCalls, 0)
        XCTAssertEqual(kit.mic.startCalls, 1)
    }

    /// The audio-interruption abort: a BEGAN interruption handler (wired in
    /// `AudioBringUp.startEngine`, the bring-up path `AppState.launch` runs)
    /// calls the same `abortRecordGesture()` path, so the
    /// armed capture is discarded exactly like the shipped background abort —
    /// and a fresh long-press on another pad arms and commits normally
    /// afterwards. The launch wiring itself stays host-untested like the
    /// scenePhase glue; this pins the abort the handler performs.
    func testInterruptionAbortDiscardsArmedCaptureAndFreshGestureCommits() async throws {
        let kit = try makeKit()
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)

        // The path the interruption handler invokes: discard, never commit.
        await kit.state.abortRecordGesture()

        XCTAssertNil(kit.state.recordingPad, "the mirror clears")
        XCTAssertNil(kit.state.recordingSecondsRemaining, "the countdown clears")
        XCTAssertEqual(kit.mic.stopCalls, 1, "the interrupted capture stops exactly once")
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty,
                      "the truncated capture is never committed as an override")
        XCTAssertTrue(kit.audio.calls.isEmpty)

        // A fresh long-press on another pad arms and commits normally: the
        // interruption abort left the session unpoisoned.
        await assertFreshGestureArmsAndCommits(kit)
    }

    /// The wiring half of the interruption guarantee, which lives in
    /// `AudioBringUp.startEngine` (the body `AppState.startEngine` forwards
    /// to): when the recovery object is a
    /// `SystemAudioInterruptionRecovery`, startEngine must attach its
    /// `onInterruptionBegan` hook to this state's `abortRecordGesture()`.
    /// Firing the wired hook (what an iOS BEGAN interruption does) discards
    /// the armed capture exactly like the direct abort pinned above — the
    /// hook, not the observer, is what this test exercises.
    func testStartEngineWiresInterruptionBeganHookToAbortRecordGesture() async throws {
        let kit = try makeKit()
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)

        let recovery = SystemAudioInterruptionRecovery()
        try await kit.state.startEngine(audioSession: NoAudioSessionConfig(),
                                        sampleRate: 48_000,
                                        interruptionRecovery: recovery)
        let began = try XCTUnwrap(recovery.onInterruptionBegan,
                                  "startEngine must wire the BEGAN hook on a system recovery")

        // The wired hook fires the pinned abort: discard, never commit.
        await began()

        XCTAssertNil(kit.state.recordingPad, "the mirror clears")
        XCTAssertNil(kit.state.recordingSecondsRemaining, "the countdown clears")
        XCTAssertEqual(kit.mic.stopCalls, 1, "the interrupted capture stops exactly once")
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty,
                      "the truncated capture is never committed as an override")
        XCTAssertTrue(kit.audio.calls.isEmpty)
    }

    /// The restart-failure wiring half of the same `startEngine` guarantee:
    /// when the recovery object is a `SystemAudioInterruptionRecovery`,
    /// startEngine must attach its `onRestartFailure` hook to this state's
    /// restart-failure report. Firing the wired hook (what the recovery's
    /// notification handlers do on a failed restart) flips `audioDegraded`
    /// — a restart failure reported through the wired hook must never vanish
    /// into silence.
    func testStartEngineWiresRestartFailureHookToDegradeAudio() async throws {
        struct HookRestartFailure: Error {}
        let kit = try makeKit()
        XCTAssertFalse(kit.state.audioDegraded)

        let recovery = SystemAudioInterruptionRecovery()
        try await kit.state.startEngine(audioSession: NoAudioSessionConfig(),
                                        sampleRate: 48_000,
                                        interruptionRecovery: recovery)
        let restartFailure = try XCTUnwrap(recovery.onRestartFailure,
                                           "startEngine must wire the restart-failure hook on a system recovery")

        restartFailure(HookRestartFailure())

        XCTAssertTrue(kit.state.audioDegraded,
                      "a failed restart reported through the wired hook must flip audioDegraded, not vanish")
    }

    /// The success half of the restart-hook wiring in
    /// `AudioBringUp.startEngine`: the failure hook flips `audioDegraded` like
    /// any other audio failure, and the success hook clears it when a
    /// notification-path restart brings the engine back — so a recovered
    /// restart never leaves a stale "Audio unavailable" note until the next
    /// foreground return. Firing the wired hooks is what the iOS restart
    /// recovery does; the hook, not the observer, is what this test
    /// exercises (same pattern as the BEGAN-hook test above).
    func testStartEngineWiresRestartHooksToFlagAndClearAudioDegraded() async throws {
        struct RestartHookFailure: Error {}
        let kit = try makeKit()
        let recovery = SystemAudioInterruptionRecovery()
        try await kit.state.startEngine(audioSession: NoAudioSessionConfig(),
                                        sampleRate: 48_000,
                                        interruptionRecovery: recovery)
        let failure = try XCTUnwrap(recovery.onRestartFailure,
                                    "startEngine must wire the restart-failure hook on a system recovery")
        let success = try XCTUnwrap(recovery.onRestartSuccess,
                                    "startEngine must wire the restart-success hook on a system recovery")
        XCTAssertFalse(kit.state.audioDegraded)
        // A failed restart flags the state degraded (logged, status-area).
        failure(RestartHookFailure())
        XCTAssertTrue(kit.state.audioDegraded)
        // The successful restart that follows clears the flag: audio is
        // live again.
        success()
        XCTAssertFalse(kit.state.audioDegraded,
                       "a recovered restart must clear the degrade flag without waiting for a foreground return")
    }

    /// The foreground re-entry abort: a gesture can outlive the transition
    /// that ended it (a missed `.background`), so the `.active` transition
    /// calls `abortRecordGesture()` again. The first abort disarms and stops
    /// the capture, so the second call lands on the idle session — the
    /// pinned no-op half: no second mic stop, no commit, mirrors clear —
    /// and a fresh long-press on another pad afterwards arms and commits
    /// normally.
    func testForegroundReentryAbortAfterAbortedGestureIsSafeAndFreshGestureCommits() async throws {
        let kit = try makeKit()
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)

        // The first abort (the background transition's call): the armed
        // capture is discarded.
        await kit.state.abortRecordGesture()
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertNil(kit.state.recordingPad)

        // The second abort: the foreground re-entry call. The session is
        // already idle, so this must change nothing observable — no double
        // mic stop, no commit.
        await kit.state.abortRecordGesture()
        XCTAssertEqual(kit.mic.stopCalls, 1, "the second abort must not stop the mic again")
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertNil(kit.state.recordingSecondsRemaining)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty,
                      "neither abort commits the discarded capture")
        XCTAssertTrue(kit.audio.calls.isEmpty)

        // A fresh long-press on another pad arms and commits normally:
        // the aborted gestures left the session unpoisoned.
        await assertFreshGestureArmsAndCommits(kit)
        XCTAssertEqual(kit.audio.replaceCalls.first?.samples, [1.0, -0.5])
        XCTAssertEqual(kit.audio.calls.count, 1,
                       "the fresh commit after abort auditions once")
        XCTAssertEqual(kit.audio.calls.first?.pad, 4)
    }


    // MARK: - Refusal while learn mode is armed

    /// A long-press while remap learn mode is armed never starts the record
    /// gesture: no mic activity, no captured buffer, and learn mode stays
    /// armed and untouched.
    func testRecordPressWhileLearningIsRefused() async throws {
        let store = FakeRemapStore()
        let kit = try makeKit(remapStore: store)
        kit.state.startLearning(pad: 4)
        XCTAssertEqual(kit.state.learningPad, 4)

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()

        XCTAssertNil(kit.state.recordingPad,
                     "a long-press while learning never arms the gesture")
        XCTAssertEqual(kit.mic.startCalls, 0, "the refused gesture never starts capture")
        XCTAssertEqual(kit.mic.stopCalls, 0)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty, "nothing is ever captured or swapped")
        XCTAssertTrue(kit.audio.calls.isEmpty)
        XCTAssertEqual(kit.state.learningPad, 4, "the refusal leaves learn mode armed")
        XCTAssertTrue(store.saved.isEmpty, "the refusal persists nothing")
    }

    /// After a refused long-press, release and tick are no-ops, and the next
    /// valid strike still binds normally through learn mode.
    func testLearnModeSurvivesRefusedGestureThenBindsNormally() async throws {
        let store = FakeRemapStore()
        let kit = try makeKit(remapStore: store)
        kit.state.startLearning(pad: 4)

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()

        await kit.state.recordRelease()
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.startCalls, 0)
        XCTAssertEqual(kit.mic.stopCalls, 0)
        XCTAssertNil(kit.state.recordingSecondsRemaining,
                     "idle ticks never republish the countdown mirror")

        // Learn mode still armed: the strike binds, is consumed, and saves.
        XCTAssertNil(kit.state.feed(note: 40, velocity: 100),
                     "the learn strike is consumed — no playback outcome")
        XCTAssertNil(kit.state.learningPad, "a successful bind clears learn mode")
        XCTAssertEqual(store.saved.count, 1, "the bind persisted the session's bindings")
    }


    // MARK: - Auto-cap

    func testAutoCapStopsAndCommitsWithoutRelease() async throws {
        let kit = try makeKit()
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)

        // Exactly 8.0 s after the arm instant (anchor the clock at 0 so the
        // subtraction is exact in binary floating point): the auto-cap stops
        // the gesture with no release from the finger.
        kit.clock.time = 8.6
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.calls.count, 1,
                       "the auto-cap commit auditions once")
        XCTAssertEqual(kit.audio.calls.first?.pad, 3)
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, true)
    }
}
