// AppStateRecordCaptureTests.swift — Capture-start failure, nil result, finalization failure and
// non-blocking finalization, invalid buffers, and the real backend shape.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateRecordCaptureTests: XCTestCase {
    // MARK: - Capture-start failure

    func testCaptureStartFailureEndsGestureWithoutCommit() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)
        kit.mic.startError = MicCaptureError.unavailable
        await longPress(kit)

        // start() threw: the gesture ended immediately, so the mirror is
        // nil again and the armed-but-unstarted capture never commits — even
        // though stop() would hand back a valid buffer.
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.stopCalls, 0)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
        XCTAssertTrue(kit.audio.calls.isEmpty)
        XCTAssertTrue(kit.state.lastCaptureFailed,
                      "a capture that never started is a lost recording: report it")
        XCTAssertNotNil(GrownUpsSheet.captureFailedRow(captureFailed: kit.state.lastCaptureFailed),
                        "the flag surfaces the grown-ups failed-recording row")
        // The arm AND the failure both announce, naming the pad 1-based:
        // discovery's feeds announce the connection flip and auto-map first.
        XCTAssertEqual(announcer.announcements,
                       harnessBaselineAnnouncements
                           + [AccessibilityAnnouncement.recordingArmed(pad: 3),
                              AccessibilityAnnouncement.recordingFailed(pad: 3)])
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false)

        // Arming a new gesture clears the stale failure flag — the same
        // arm-time clearing the stop-throw path relies on.
        kit.mic.startError = nil
        await longPress(kit)
        XCTAssertEqual(announcer.announcements.last, AccessibilityAnnouncement.recordingArmed(pad: 3),
                       "the successful re-arm announces, and no second failure follows")
        XCTAssertFalse(kit.state.lastCaptureFailed,
                       "arming a new recording clears the failed-start flag")
    }

    // MARK: - Nil capture result

    func testNilCaptureResultKeepsKitSound() async throws {
        let kit = try makeKit()
        kit.mic.stopResult = nil
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)

        await releasePastMinimumDuration(kit)
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty, "nothing recorded: no commit, no swap")
        XCTAssertTrue(kit.audio.calls.isEmpty)
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false)
    }

    // MARK: - Capture finalization failure is reported, not swallowed

    /// A mic whose `stop()` THROWS (finalization failed) is not "nothing
    /// recorded": the recording is lost, and the gesture must end cleanly
    /// AND surface the failure via `lastCaptureFailed` instead of dropping
    /// the error on the floor. A later successful recording clears the flag.
    func testThrowingCaptureStopEndsGestureAndFlagsTheFailure() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)
        kit.mic.stopError = MicCaptureError.unavailable
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertFalse(kit.state.lastCaptureFailed)

        await releasePastMinimumDuration(kit)
        assertLostCaptureEndsWithoutCommit(kit,
                                           rejects: "no buffer can commit from a failed stop",
                                           reports: "a thrown finalization must be reported, not swallowed")
        XCTAssertEqual(announcer.announcements.last, AccessibilityAnnouncement.recordingFailed(pad: 3),
                       "the thrown stop announces the lost recording, naming the pad 1-based")
        // The strike above triggered a kit-voice play (1 call).
        let strikesBeforeRecommit = kit.audio.calls.count

        // A fresh gesture supersedes the failure: arming clears the flag,
        // and a successful commit keeps it clear.
        kit.mic.stopError = nil
        await longPress(kit)
        XCTAssertFalse(kit.state.lastCaptureFailed,
                       "arming a new recording clears the stale failure flag")
        await releasePastMinimumDuration(kit)
        XCTAssertFalse(kit.state.lastCaptureFailed)
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        // One additional audition on top of the strike play.
        XCTAssertEqual(kit.audio.calls.count, strikesBeforeRecommit + 1,
                       "the re-attempted commit auditions once")
    }


    /// A throwing finalization that lands WHILE a newer gesture is armed:
    /// the mirror republishes the pad actually recording (the newer pad —
    /// the gesture that failed already ended), and the failure flag survives
    /// until the newer recording's own outcome supersedes it (a successful
    /// commit clears it).
    func testThrowingLateFinalizationRepublishesTheNewerPadAndKeepsTheFlag() async throws {
        let clock = Clock()
        let mic = GatedThrowingFakeMic()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        // Record pad 3 (note 4); the release suspends inside the gated stop.
        await armPad3PastFloor(state, clock)
        guard let release = await suspendGatedRelease(state, mic: mic) else { return }

        // While the failed finalization is suspended, the user arms a new
        // recording on pad 5 (note 6). The arm clears nothing yet: the flag
        // has not been set — the stop has not returned.
        await state.recordPress(pad: 5)
        clock.time = 2.0
        await state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 5)
        XCTAssertFalse(state.lastCaptureFailed)

        // The old stop now throws. The gesture ends cleanly and the failure
        // is reported; the mirror must show the pad ACTUALLY recording (5),
        // not nil — the failed gesture's pad 3 already ended.
        mic.openFirstStop()
        await release.value
        XCTAssertEqual(mic.stopCalls, 1)
        XCTAssertTrue(state.lastCaptureFailed,
                      "the late-arriving throw still reports its failure")
        XCTAssertEqual(state.recordingPad, 5,
                       "the mirror republishes the newer in-flight gesture's pad")
        XCTAssertTrue(audio.replaceCalls.isEmpty, "the failed finalization commits nothing")

        // The pad-5 recording is untouched by the late throw: releasing it
        // commits its buffer and clears the stale failure flag.
        clock.time = 2.6  // release clock past the minimum-duration floor
        await state.recordRelease()
        XCTAssertEqual(audio.replaceCalls.count, 1)
        XCTAssertEqual(audio.replaceCalls.first?.pad, 5)
        XCTAssertFalse(state.lastCaptureFailed,
                       "the newer successful commit supersedes the stale failure")
        XCTAssertNil(state.recordingPad)
    }

    /// The background abort discards its capture: the finalization is
    /// discarded, not the child's finished recording, so a THROWING stop
    /// during an abort must NOT flag `lastCaptureFailed` — there is no lost
    /// recording to report.
    func testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure() async throws {
        let kit = try makeKit()
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        kit.mic.stopError = MicCaptureError.unavailable

        await kit.state.abortRecordGesture()
        XCTAssertNil(kit.state.recordingPad, "the gesture ends on abort")
        XCTAssertEqual(kit.mic.stopCalls, 1, "the armed capture is stopped once")
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty, "the discarded capture never commits")
        XCTAssertFalse(kit.state.lastCaptureFailed,
                       "a discarded abort capture is not a lost recording")
    }

    // MARK: - Non-blocking capture finalization

    /// A mic whose finalization suspends on a test-controlled gate: the record
    /// lifecycle must suspend around it, not hold the caller — the main actor
    /// in the app — for the whole stall. The shared `GatedFakeMic` (test
    /// support) supplies the gate; its predecessor was a private 0.3 s-sleep
    /// double whose timing window the gate now replaces.
    func testRecordReleaseSuspendsDuringFinalizationWithoutHoldingTheCaller() async throws {
        let clock = Clock()
        let mic = GatedFakeMic()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        await armPad3PastFloor(state, clock)

        // The release runs in its own task; while the fake's finalization is
        // suspended on the gate, this task keeps running on the actor. A
        // blocking stop() (Thread.sleep on the calling thread) would hold the
        // thread for the whole stall instead: the spin poll could never observe
        // the in-flight flag, and the release would complete only after the
        // gate opened — the fault this test's predecessor pinned. spinUntil's
        // budget is the flake guard: if the flag never arrives the assertion
        // below fails instead of the suite hanging.
        let release = Task { @MainActor in await state.recordRelease() }
        await spinUntil({ mic.stopInFlight })
        XCTAssertTrue(mic.stopInFlight,
                      "the caller runs on while capture finalization is in flight")
        mic.openFirstStop()
        await release.value
        XCTAssertNil(state.recordingPad)
        XCTAssertEqual(audio.replaceCalls.count, 1, "the commit lands once finalization completes")
        XCTAssertEqual(audio.calls.count, 1,
                       "the commit auditions once after finalization completes")
    }

    /// A late commit from a finished gesture (its release awaited the mic's
    /// finalization) must not end a newer recording armed on another pad in
    /// the meantime: the old buffer still lands as its pad's override, the
    /// newer recording survives, and releasing it commits its own buffer.
    func testLateCommitAfterNewRecordStartDoesNotEndTheNewRecording() async throws {
        let clock = Clock()
        let mic = GatedFakeMic()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        // Record pad 3 (note 4), then release: the release suspends inside
        // the mic's gated finalization.
        await armPad3PastFloor(state, clock)
        guard let release = await suspendGatedRelease(state, mic: mic) else { return }

        // While the first capture settles, the user arms a new recording on
        // pad 5 (note 6).
        await state.recordPress(pad: 5)
        clock.time = 2.0
        await state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 5)
        XCTAssertEqual(mic.startCalls, 2)

        // The old finalization completes: its buffer commits to pad 3.
        mic.openFirstStop()
        await release.value
        XCTAssertEqual(audio.replaceCalls.count, 1)
        XCTAssertEqual(audio.replaceCalls.first?.pad, 3)
        // The late commit auditions the committed pad (3), not the recording pad (5).
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(audio.calls.first?.pad, 3)

        // The pad-5 recording must still be running: its strike is still
        // suppressed as the record gesture (a killed recording would let it
        // play through), and releasing it stops the mic a second time and
        // commits its buffer.
        XCTAssertNil(state.feed(note: 6, velocity: 100),
                     "pad 5 is still recording: its strike is suppressed")
        clock.time = 2.6  // release clock past the minimum-duration floor
        await state.recordRelease()
        XCTAssertEqual(mic.stopCalls, 2)
        XCTAssertEqual(audio.replaceCalls.count, 2)
        XCTAssertEqual(audio.replaceCalls.last?.pad, 5)
        // Two auditions: one for pad 3's late commit, one for pad 5's release.
        XCTAssertEqual(audio.calls.count, 2)
        XCTAssertEqual(audio.calls.last?.pad, 5)
        XCTAssertNil(state.recordingPad)
    }

    // MARK: - Invalid capture buffer never commits

    /// A mic capture whose samples fail the pool's validation (here: more
    /// than 8 s at the pool's rate) must end the gesture cleanly with NO
    /// commit: the mirror clears, the pad keeps its kit sound, and the audio
    /// seam is never asked to swap — and the loss is REPORTED, not swallowed:
    /// the pool's rejection means the child's recording is gone, so
    /// `lastCaptureFailed` must be raised (the grown-ups sheet's
    /// failed-recording row then says so). `RecordingGesture.handle` routes
    /// the `applyRecordingOverride` throw to `onCaptureFailure`, which is the
    /// guard against a corrupt capture reaching playback AND against the
    /// loss going unreported.
    func testOversizedCaptureBufferEndsGestureWithoutCommit() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)
        // Pool cap: Int(8.0 * 48_000) = 384_000 samples; one more is too long.
        kit.mic.stopResult = [Float](repeating: 0.5, count: 384_001)
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)

        await releasePastMinimumDuration(kit)
        let outcome = assertLostCaptureEndsWithoutCommit(kit,
                                                         rejects: "an over-length capture must not reach the audio seam",
                                                         reports: "a rejected capture is a lost recording: the flag must be raised, not swallowed")
        XCTAssertEqual(announcer.announcements.last, AccessibilityAnnouncement.recordingFailed(pad: 3),
                       "the pool's rejection announces the lost recording")
        XCTAssertEqual(outcome?.pad, 3)
    }

    /// Same contract for the other rejection path: a corrupt capture with a
    /// non-finite sample (what a glitchy mic backend could hand back) is
    /// refused by the pool's finiteness guard, so nothing commits — and the
    /// loss is reported via `lastCaptureFailed`, never silently discarded.
    func testNonFiniteCaptureBufferEndsGestureWithoutCommit() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)
        kit.mic.stopResult = [0.5, Float.nan]
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)

        await releasePastMinimumDuration(kit)
        assertLostCaptureEndsWithoutCommit(kit,
                                           rejects: "a non-finite capture must not reach the audio seam",
                                           reports: "a corrupt capture is a lost recording: the flag must be raised, not swallowed")
        XCTAssertEqual(announcer.announcements.last, AccessibilityAnnouncement.recordingFailed(pad: 3),
                       "the corrupt capture announces the lost recording")
    }

    /// A NEAR-SILENT capture (peak below `VoicePool.quietPeakThreshold`) is
    /// rejected by the pool's quiet-rejection guard: normalizing it to full
    /// scale would blast the room's noise floor out of the pad. The gesture
    /// ends, no override installs, the audio seam is never asked to swap, the
    /// loss is REPORTED via `lastCaptureFailed` — and the grown-ups sheet's
    /// Recordings section then shows its pinned capture-failed row. A later
    /// successful recording on another pad clears the stale flag (the
    /// supersede rule).
    func testQuietCaptureBufferEndsGestureWithoutCommitAndReports() async throws {
        let kit = try makeKit()
        // Peak 0.001: below the 0.01 quiet threshold — room tone, not a voice.
        kit.mic.stopResult = [Float](repeating: 0.001, count: 4_800)
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)

        await releasePastMinimumDuration(kit)
        let outcome = assertLostCaptureEndsWithoutCommit(kit,
                                                         rejects: "a near-silent capture must not reach the audio seam",
                                                         reports: "a rejected near-silent capture is a lost recording: the flag must be raised")
        XCTAssertNotNil(GrownUpsSheet.captureFailedRow(captureFailed: kit.state.lastCaptureFailed),
                        "the sheet's Recordings section must show the capture-failed row")
        XCTAssertEqual(outcome?.pad, 3)

        // The supersede rule: a successful recording on another pad clears
        // the stale failure flag.
        kit.clock.time = 2.0
        await kit.state.recordPress(pad: 5)
        kit.clock.time = 2.6
        await kit.state.tickRecordGesture()
        kit.mic.stopResult = [0.5, -0.25]
        kit.clock.time = 3.2  // release clock past the minimum-duration floor
        await kit.state.recordRelease()
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.replaceCalls.first?.pad, 5)
        XCTAssertFalse(kit.state.lastCaptureFailed,
                       "the newer successful commit supersedes the stale failure")
    }

    /// The same supersede contract the thrown-`mic.stop()` path pins
    /// (`testThrowingLateFinalizationRepublishesTheNewerPadAndKeepsTheFlag`),
    /// for a POOL-REJECTED commit that lands late: the finalization stalls
    /// while the user arms a newer gesture, then hands back an over-length
    /// buffer the pool refuses. The mirror must republish the newer pad — and
    /// the failure flag must SURVIVE the republish (the newer recording's own
    /// outcome, not the republish, is what clears it).
    func testRejectedLateCommitRepublishesTheNewerPadAndKeepsTheFlag() async throws {
        let clock = Clock()
        let mic = GatedFakeMic()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)
        // Pool cap: Int(8.0 * 48_000) = 384_000 samples; one more is too long.
        mic.stopResult = [Float](repeating: 0.5, count: 384_001)

        // Record pad 3 (note 4); the release suspends inside the gated stop.
        await armPad3PastFloor(state, clock)
        guard let release = await suspendGatedRelease(state, mic: mic) else { return }

        // While the finalization stalls, the user arms a new recording on
        // pad 5 (note 6).
        await state.recordPress(pad: 5)
        clock.time = 2.0
        await state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 5)
        XCTAssertFalse(state.lastCaptureFailed)

        // The stalled stop now returns the over-length buffer and the pool
        // rejects it. The mirror must show the pad ACTUALLY recording (5),
        // and the raised flag must survive that republish — the republish's
        // supersede-clear applies to the NEXT recording's outcome, not to a
        // loss reported in the same breath.
        mic.openFirstStop()
        await release.value
        XCTAssertTrue(state.lastCaptureFailed,
                      "the late-arriving rejection still reports its loss")
        XCTAssertEqual(state.recordingPad, 5,
                       "the mirror republishes the newer in-flight gesture's pad")
        XCTAssertTrue(audio.replaceCalls.isEmpty, "the rejected buffer commits nothing")

        // The pad-5 recording supersedes the reported loss: a successful
        // commit clears the stale flag.
        mic.stopResult = [0.5, -0.25]
        clock.time = 2.6  // release clock past the minimum-duration floor
        await state.recordRelease()
        XCTAssertEqual(audio.replaceCalls.count, 1)
        XCTAssertEqual(audio.replaceCalls.first?.pad, 5)
        XCTAssertFalse(state.lastCaptureFailed,
                       "the newer successful commit supersedes the stale failure")
        XCTAssertNil(state.recordingPad)
    }

    // MARK: - Real capture backend shape

    func testAVMicCaptureStopWithoutStartReturnsNil() async throws {
        // `stop()` on a backend that never recorded reports no samples rather
        // than throwing or reading a nonexistent file.
        let capture = AVMicCapture(sampleRate: 48_000)
        let samples = try await capture.stop()
        XCTAssertNil(samples)
    }

    func testUnavailableMicCaptureStartThrowsAndStopReturnsNil() async throws {
        // The default backend's contract (UnavailableMicCapture's doc): `start()`
        // ALWAYS throws `.unavailable` — it never records — and `stop()` reports
        // no samples rather than throwing.
        let mic = UnavailableMicCapture()
        XCTAssertThrowsError(try mic.start()) { error in
            guard error is MicCaptureError else {
                return XCTFail("expected MicCaptureError, got \(error)")
            }
        }
        let samples = try await mic.stop()
        XCTAssertNil(samples)
    }

    func testDefaultMicBackendEndsGestureWithoutCommit() async throws {
        // An AppState built WITHOUT a mic argument gets `UnavailableMicCapture`
        // — a long-press on it arms the session, the failed start ends the
        // gesture immediately, and no buffer can commit: the pad keeps its kit
        // sound. This pins the default-backend path the FakeMic-injected tests
        // never reach.
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio)
        discover(with: state)

        clock.time = 0
        await state.recordPress(pad: 3)
        clock.time = 0.6
        await state.tickRecordGesture()

        XCTAssertNil(state.recordingPad,
                     "the failed start ends the gesture: the mirror clears")
        XCTAssertTrue(audio.replaceCalls.isEmpty,
                      "nothing the default backend could never capture commits")
        let outcome = state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false,
                       "pad 3 keeps its kit sound")
    }
}
