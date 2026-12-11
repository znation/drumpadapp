// AppStateRecordTests.swift — Acceptance tests for the record lifecycle
// wired into AppState (recording plan parts 1/2 and 2/2): arm via tick and
// commit on manual release, cancel before the threshold, the 8 s auto-cap,
// capture failure, nil-capture, and pool-rejected-buffer paths, the
// non-blocking finalization wait
// (a slow `stop()` suspends instead of holding the caller), the audio seam's
// default `replace`, and the mic-permission gates (denied blocks,
// notDetermined waits for the pre-prompt grant).

import Combine
import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateRecordTests: XCTestCase {
    /// Fake mic: counts start/stop calls, can fail to start, and returns a
    /// canned buffer (or nil) from stop.
    private final class FakeMic: MicCapture {
        private(set) var startCalls = 0
        private(set) var stopCalls = 0
        var startError: Error?
        var stopError: Error?
        var stopResult: [Float]? = [0.5, -0.25]
        func start() throws {
            startCalls += 1
            if let startError { throw startError }
        }
        func stop() async throws -> [Float]? {
            stopCalls += 1
            if let stopError { throw stopError }
            return stopResult
        }
    }

    /// Fake permission provider: fixed status, and `request` flips the status
    /// to the canned grant result and reports it to the completion.
    private final class FakePermission: MicPermissionProvider {
        var status: MicPermission
        private(set) var requestCalls = 0
        var grantResult = true
        init(status: MicPermission) { self.status = status }
        func request(completion: @escaping (Bool) -> Void) {
            requestCalls += 1
            if grantResult { status = .granted }
            completion(grantResult)
        }
    }

    /// A standard record test's harness: the driven clock, the counting fake
    /// mic, the recording audio seam, and a discovered `AppState` wired to
    /// all three. Tests needing a different mic backend (e.g.
    /// `GatedThrowingFakeMic`) build their state with `makeState` directly.
    private struct RecordKit {
        let clock: Clock
        let mic: FakeMic
        let audio: RecordingAudio
        let state: AppState
        let announcer: AccessibilityAnnouncer
    }

    /// Builds a `RecordKit` over `makeState` + `discover`, with the default
    /// (granted) permission backend unless one is given.
    private func makeKit(permission: MicPermissionProvider = GrantedMicPermissionProvider(),
                         remapStore: RemapStore = NoRemapStore(),
                         announcer: AccessibilityAnnouncer = SilentAnnouncer())
            throws -> RecordKit {
        let clock = Clock()
        let mic = FakeMic()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic, permission: permission,
                                  remapStore: remapStore, announcer: announcer)
        discover(with: state)
        return RecordKit(clock: clock, mic: mic, audio: audio, state: state, announcer: announcer)
    }

    /// Performs the record gesture's long-press on pad 3: presses at t=0
    /// and ticks at the 0.6 s long-press threshold
    /// (`RecordingSession.longPressThreshold`). Whether the recording arms
    /// depends on the permission gate — a denied or undetermined press never
    /// reaches the session, so nothing arms.
    private func longPress(_ kit: RecordKit) async {
        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()
    }

    /// Advances the clock past `RecordingSession.minimumRecordingDuration`
    /// (0.5 s; the gesture armed at 0.6 s, so 1.2 s clears the floor with
    /// margin) and ends the gesture with a manual release — the shared
    /// "release that commits" step the record tests each perform once.
    private func releasePastMinimumDuration(_ kit: RecordKit) async {
        kit.clock.time = 1.2
        await kit.state.recordRelease()
    }

    /// Long-presses pad 3 (note 4) until the gesture arms, asserts the mirror
    /// shows pad 3, then advances the clock past the minimum-duration floor —
    /// WITHOUT releasing. The gated-mic tests need the release to suspend
    /// inside the mic's first `stop()`, so the caller controls when the
    /// release runs.
    private func armPad3PastFloor(_ state: AppState, _ clock: Clock) async {
        clock.time = 0
        await state.recordPress(pad: 3)
        clock.time = 0.6
        await state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 3)
        clock.time = 1.2  // release clock past the minimum-duration floor
    }

    /// Runs `recordRelease()` in its own task and spins until the gated mic's
    /// first stop suspends on its gate, then returns the release task so the
    /// caller can observe the stall window while the test's actor keeps
    /// running and decide when to open the gate.
    private func suspendGatedRelease(_ state: AppState,
                                     mic: some GatedMic) async -> Task<Void, Never> {
        let release = Task { @MainActor in await state.recordRelease() }
        while !mic.stopInFlight {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return release
    }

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
        let connected = AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD")
        let mapped = AccessibilityAnnouncement.mappingComplete

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        XCTAssertEqual(announcer.announcements, [connected, mapped],
                       "discovery's feeds flipped the connection once and completed "
                       + "auto-map once; a fresh press is pending, not armed — nothing more announced")

        await longPress(kit)
        XCTAssertEqual(announcer.announcements,
                       [connected, mapped, AccessibilityAnnouncement.recordingArmed(pad: 3)])

        await releasePastMinimumDuration(kit)
        XCTAssertEqual(announcer.announcements,
                       [connected, mapped,
                        AccessibilityAnnouncement.recordingArmed(pad: 3),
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
                       [AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD"),
                        AccessibilityAnnouncement.mappingComplete,
                        AccessibilityAnnouncement.recordingArmed(pad: 3)],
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
        let connected = AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD")
        let mapped = AccessibilityAnnouncement.mappingComplete

        await longPress(kit)
        XCTAssertEqual(announcer.announcements, [connected, mapped,
                                                 AccessibilityAnnouncement.recordingArmed(pad: 3)])

        await kit.state.abortRecordGesture()

        XCTAssertEqual(announcer.announcements,
                       [connected, mapped,
                        AccessibilityAnnouncement.recordingArmed(pad: 3),
                        AccessibilityAnnouncement.recordAborted(pad: 3)],
                       "the abort speaks the discarded pad exactly once, after the discard")
        XCTAssertNil(kit.state.recordingPad)
    }

    /// A pending-candidate abort (below the 0.6 s threshold, `recordingPad`
    /// nil) announces nothing: no real capture was discarded.
    func testPendingCandidateAbortAnnouncesNothing() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)
        let connected = AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD")
        let mapped = AccessibilityAnnouncement.mappingComplete

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.3
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingPad, "0.3 s is below the 0.6 s threshold")

        await kit.state.abortRecordGesture()

        XCTAssertEqual(announcer.announcements, [connected, mapped],
                       "nothing armed, nothing discarded — the abort stays silent")
    }

    /// An idle abort announces nothing.
    func testIdleAbortAnnouncesNothing() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)
        let connected = AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD")
        let mapped = AccessibilityAnnouncement.mappingComplete

        await kit.state.abortRecordGesture()

        XCTAssertEqual(announcer.announcements, [connected, mapped])
    }

    /// The disconnect abort announces `controllerDisconnected` and
    /// `recordAborted` for the armed pad exactly once each (the abort runs
    /// as a task while the connection-flip announcement is synchronous, so
    /// the counts are pinned, not their relative order).
    func testDisconnectAbortAnnouncesDisconnectedAndAbortedPad() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)
        let connected = AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD")
        let mapped = AccessibilityAnnouncement.mappingComplete

        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)

        await kit.state.midiEndpointDisappeared(id: "simulated").value

        XCTAssertEqual(announcer.announcements.filter { $0 == AccessibilityAnnouncement.controllerDisconnected }.count, 1,
                       "the connection drop speaks exactly once")
        XCTAssertEqual(announcer.announcements.filter { $0 == AccessibilityAnnouncement.recordAborted(pad: 3) }.count, 1,
                       "the discarded capture is announced exactly once")
        XCTAssertEqual(announcer.announcements.prefix(3).map { $0 },
                       [connected, mapped, AccessibilityAnnouncement.recordingArmed(pad: 3)])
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
    /// `AppState.launch`) calls the same `abortRecordGesture()` path, so the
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
        kit.clock.time = 1.0
        await kit.state.recordPress(pad: 4)
        kit.clock.time = 1.6
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 4)
        XCTAssertEqual(kit.mic.startCalls, 2)
        kit.clock.time = 2.2  // release clock past the minimum-duration floor
        await kit.state.recordRelease()
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.replaceCalls.first?.pad, 4)
    }

    /// The wiring half of the interruption guarantee, which lives in
    /// `AppState.startEngine`: when the recovery object is a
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
    /// `AppState.startEngine`: the failure hook flips `audioDegraded` like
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
        kit.clock.time = 1.0
        await kit.state.recordPress(pad: 4)
        kit.clock.time = 1.6
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 4)
        XCTAssertEqual(kit.mic.startCalls, 2)
        kit.clock.time = 2.2  // release clock past the minimum-duration floor
        await kit.state.recordRelease()
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.replaceCalls.first?.pad, 4)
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
                       [AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD"),
                        AccessibilityAnnouncement.mappingComplete,
                        AccessibilityAnnouncement.recordingArmed(pad: 3),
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
        XCTAssertNil(kit.state.recordingPad, "the gesture still ends")
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty, "no buffer can commit from a failed stop")
        XCTAssertTrue(kit.audio.calls.isEmpty)
        XCTAssertTrue(kit.state.lastCaptureFailed,
                      "a thrown finalization must be reported, not swallowed")
        XCTAssertEqual(announcer.announcements.last, AccessibilityAnnouncement.recordingFailed(pad: 3),
                       "the thrown stop announces the lost recording, naming the pad 1-based")
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false)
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

    /// A mic whose FIRST `stop()` suspends on a gate the test opens AFTER it
    /// starts, then THROWS once the gate opens: models a finalization that
    /// outlives the release call (the user arms a newer gesture during the
    /// stall) and still fails. Later stops return immediately.
    @MainActor
    private final class GatedThrowingFakeMic: MicCapture, GatedMic {
        private var suspendFirstStop = true
        private var gate: CheckedContinuation<Void, Never>?
        private(set) var stopInFlight = false
        private(set) var stopCalls = 0
        func start() throws {}
        func stop() async throws -> [Float]? {
            stopCalls += 1
            if suspendFirstStop {
                suspendFirstStop = false
                stopInFlight = true
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    gate = cont
                }
                stopInFlight = false
                throw MicCaptureError.unavailable
            }
            return [0.5, -0.25]
        }
        /// Opens the first stop's gate so it can finish (and throw).
        func openFirstStop() {
            gate?.resume()
            gate = nil
        }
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
        let release = await suspendGatedRelease(state, mic: mic)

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
        // thread for the whole stall instead: this poll could never observe the
        // in-flight flag, and the release would complete only after the gate
        // opened — the fault this test's predecessor pinned.
        let release = Task { @MainActor in await state.recordRelease() }
        var observedInFlight = false
        let windowEnd = ProcessInfo.processInfo.systemUptime + 2.0
        while ProcessInfo.processInfo.systemUptime < windowEnd {
            if mic.stopInFlight {
                observedInFlight = true
                break
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(observedInFlight,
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
        let release = await suspendGatedRelease(state, mic: mic)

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

    // MARK: - Audition on commit

    /// A successful commit auditions the recorded pad once at master volume.
    /// With master volume set to 0.5, the audition gain is 0.5 (not 1.0).
    func testCommitAuditionsTheRecordedSoundOnceAtMasterVolume() async throws {
        let kit = try makeKit()
        kit.state.setMasterVolume(0.5)
        XCTAssertEqual(kit.state.masterVolume, 0.5)

        await longPress(kit)
        await releasePastMinimumDuration(kit)

        // Exactly one replace and one play (audition).
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.calls.count, 1)
        XCTAssertEqual(kit.audio.calls.first?.pad, 3)
        XCTAssertEqual(kit.audio.calls.first?.gain, 0.5,
                       "the audition gain tracks the session master volume")
    }

    // MARK: - Audio seam default

    func testSilentAudioNeedsNoReplaceImplementation() {
        // `SilentAudio` conforms without implementing `replace`: the default
        // protocol-extension no-op must keep it compiling and inert.
        let audio = SilentAudio()
        audio.replace(pad: 3, samples: [0.5, -0.25])
    }

    // MARK: - Permission gates

    func testDeniedPermissionBlocksRecordPressEntirely() async throws {
        let permission = FakePermission(status: .denied)
        let kit = try makeKit(permission: permission)
        await longPress(kit)

        // Denied: the press never reaches the session, so nothing arms, no
        // capture starts, and no buffer commits.
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.startCalls, 0)
        XCTAssertEqual(kit.mic.stopCalls, 0)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
        XCTAssertTrue(kit.audio.calls.isEmpty)
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false)
    }

    func testNotDeterminedPressStartsNothingUntilPrePromptGrant() async throws {
        let permission = FakePermission(status: .notDetermined)
        let kit = try makeKit(permission: permission)

        // The first long-press shows the pre-prompt instead of recording:
        // the press is blocked until access is granted.
        await longPress(kit)
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.startCalls, 0)

        // The pre-prompt's confirm button triggers the system request; only
        // a granted result lets the gesture proceed (part-1 lifecycle).
        var granted: Bool? = nil
        kit.state.requestMicPermission { granted = $0 }
        XCTAssertEqual(permission.requestCalls, 1)
        XCTAssertEqual(granted, true)

        // The blocked press never reached the session, so this press starts a
        // fresh pending long-press at 0.6 s; a tick at 1.2 s arms it.
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 1.2
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)
        kit.clock.time = 1.8  // release clock past the minimum-duration floor
        await kit.state.recordRelease()
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.calls.count, 1,
                       "the granted-permission commit auditions once")
    }

    func testNotDeterminedWithDeniedRequestStaysBlocked() async throws {
        let permission = FakePermission(status: .notDetermined)
        permission.grantResult = false
        let kit = try makeKit(permission: permission)

        var granted: Bool? = nil
        kit.state.requestMicPermission { granted = $0 }
        XCTAssertEqual(granted, false)
        XCTAssertEqual(permission.status, .notDetermined, "a denied request never grants")

        await longPress(kit)
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.startCalls, 0)
    }

    func testGrantedProviderRunsThePartOneLifecycleUnchanged() async throws {
        // Sanity anchor: the default (granted) provider is the state the
        // part-1 lifecycle tests run under — press arms at 0.6 s directly.
        let kit = try makeKit()
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)
    }

    /// `AppState.permissionStatus` is the seam RootView's pre-prompt ordering
    /// reads (`beginPress(pad:permission:)`), so it must mirror the injected
    /// provider's status exactly — including the flip a granted system request
    /// produces. A misrouted or frozen mirror would make RootView show the
    /// explanation alert on the wrong presses (or never suppress it).
    func testPermissionStatusMirrorsTheInjectedProvider() throws {
        // Granted: presses proceed, no prompt.
        let grantedKit = try makeKit(permission: FakePermission(status: .granted))
        XCTAssertEqual(grantedKit.state.permissionStatus, .granted)

        // Denied: RootView must not re-prompt.
        let deniedKit = try makeKit(permission: FakePermission(status: .denied))
        XCTAssertEqual(deniedKit.state.permissionStatus, .denied)

        // Not determined: RootView shows the pre-prompt on the first press.
        let undeterminedKit = try makeKit(permission: FakePermission(status: .notDetermined))
        XCTAssertEqual(undeterminedKit.state.permissionStatus, .notDetermined)

        // The mirror tracks the provider live: the pre-prompt's confirm runs
        // requestMicPermission, and a granted result flips the status so the
        // next press proceeds instead of prompting again.
        var granted: Bool? = nil
        undeterminedKit.state.requestMicPermission { granted = $0 }
        XCTAssertEqual(granted, true)
        XCTAssertEqual(undeterminedKit.state.permissionStatus, .granted)

        // The default provider grants without any permission machinery.
        let defaultKit = try makeKit()
        XCTAssertEqual(defaultKit.state.permissionStatus, .granted)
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
        XCTAssertNil(kit.state.recordingPad, "the gesture ends even when the commit is rejected")
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty,
                      "an over-length capture must not reach the audio seam")
        XCTAssertTrue(kit.audio.calls.isEmpty)
        XCTAssertTrue(kit.state.lastCaptureFailed,
                      "a rejected capture is a lost recording: the flag must be raised, not swallowed")
        XCTAssertEqual(announcer.announcements.last, AccessibilityAnnouncement.recordingFailed(pad: 3),
                       "the pool's rejection announces the lost recording")
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertEqual(outcome?.voiceIsOverride, false,
                       "the rejected buffer must not become the pad's override")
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
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty,
                      "a non-finite capture must not reach the audio seam")
        XCTAssertTrue(kit.audio.calls.isEmpty)
        XCTAssertTrue(kit.state.lastCaptureFailed,
                      "a corrupt capture is a lost recording: the flag must be raised, not swallowed")
        XCTAssertEqual(announcer.announcements.last, AccessibilityAnnouncement.recordingFailed(pad: 3),
                       "the corrupt capture announces the lost recording")
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false)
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
        XCTAssertNil(kit.state.recordingPad, "the gesture ends even when the commit is rejected")
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty,
                      "a near-silent capture must not reach the audio seam")
        XCTAssertTrue(kit.audio.calls.isEmpty)
        XCTAssertTrue(kit.state.lastCaptureFailed,
                      "a rejected near-silent capture is a lost recording: the flag must be raised")
        XCTAssertNotNil(GrownUpsSheet.captureFailedRow(captureFailed: kit.state.lastCaptureFailed),
                        "the sheet's Recordings section must show the capture-failed row")
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertEqual(outcome?.voiceIsOverride, false,
                       "the rejected buffer must not become the pad's override")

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
        let release = await suspendGatedRelease(state, mic: mic)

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

    // MARK: - Restore pad sounds

    /// Recording an override on pad 3, restoring, and striking pad 3's mapped
    /// note again returns the kit-default voice path: the outcome stops
    /// reporting the override and the strike's gain matches the gain the same
    /// note produced before the recording existed.
    func testRestorePadSoundsRevertsStrikeToKitDefaultPath() async throws {
        let kit = try makeKit()
        let before = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(before?.pad, 3)
        XCTAssertEqual(before?.voiceIsOverride, false)
        let strikesBeforeCommit = kit.audio.calls.count

        await longPress(kit)
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        // One strike + one audition.
        XCTAssertEqual(kit.audio.calls.count, strikesBeforeCommit + 1,
                       "the commit auditions once on top of the pre-commit strike")
        let overridden = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(overridden?.voiceIsOverride, true)

        kit.state.restorePadSounds()

        let restored = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(restored?.pad, 3)
        XCTAssertEqual(restored?.voiceIsOverride, false)
        XCTAssertEqual(restored?.gain, before?.gain,
                       "the restored strike must render at the kit-default gain path")
    }

    /// A restore on a session with no recordings changes nothing observable:
    /// subsequent strikes behave identically to before the call.
    func testRestorePadSoundsWithoutRecordingsChangesNothing() throws {
        let kit = try makeKit()
        let before = kit.state.feed(note: 4, velocity: 100)

        kit.state.restorePadSounds()

        let after = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(after?.pad, before?.pad)
        XCTAssertEqual(after?.gain, before?.gain)
        XCTAssertEqual(after?.note, before?.note)
        XCTAssertEqual(after?.voiceIsOverride, before?.voiceIsOverride)
        XCTAssertEqual(after?.voiceIsOverride, false)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
    }

    /// A restore leaves remap bindings, master volume, and flash state
    /// intact: a remapped pad still routes to its remapped pad, strikes still
    /// render at the session's volume, and the struck pad is still flashing.
    func testRestorePadSoundsPreservesRemapVolumeAndFlash() throws {
        let kit = try makeKit()
        kit.state.startLearning(pad: 1)
        XCTAssertNil(kit.state.feed(note: 100, velocity: 100),
                     "the learn strike binds and is consumed")
        let unit = kit.state.feed(note: 100, velocity: 100)
        XCTAssertEqual(unit?.pad, 1)
        kit.state.setMasterVolume(0.5)
        let halved = kit.state.feed(note: 100, velocity: 100)
        XCTAssertEqual(halved?.gain, unit!.gain * 0.5)

        kit.state.restorePadSounds()

        XCTAssertTrue(kit.state.flashingPads.contains(1),
                      "the strike's flash must survive the restore")
        let after = kit.state.feed(note: 100, velocity: 100)
        XCTAssertEqual(after?.pad, 1, "the remap binding must survive the restore")
        XCTAssertEqual(after?.voiceIsOverride, false)
        XCTAssertEqual(after?.gain, halved!.gain,
                       "the master volume must survive the restore")
    }

    /// A restore that reverts at least one recording announces
    /// "Pad sounds restored" through the accessibility seam — exactly once,
    /// on top of the gesture's own arm/commit announcements — and empties
    /// the `recordedPads` mirror. A second consecutive restore reverts
    /// nothing and stays silent.
    func testRestorePadSoundsAnnouncesWhenRecordingsRevert() async throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)

        await longPress(kit)
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.state.recordedPads, [3])
        // The gesture already announced arm + commit on top of discovery's
        // connection flip; only the delta from here is the restore's.
        let beforeRestore = announcer.announcements.count

        kit.state.restorePadSounds()

        XCTAssertEqual(Array(announcer.announcements.dropFirst(beforeRestore)),
                       ["Pad sounds restored"],
                       "the restore must announce exactly once")
        XCTAssertEqual(kit.state.recordedPads, [])

        kit.state.restorePadSounds()

        XCTAssertEqual(Array(announcer.announcements.dropFirst(beforeRestore)),
                       ["Pad sounds restored"],
                       "a repeat restore reverts nothing and must stay silent")
    }

    /// A restore on a session with no recordings announces nothing — the
    /// no-op-paths-announce-nothing contract of the seam.
    func testRestorePadSoundsWithoutRecordingsAnnouncesNothing() throws {
        let announcer = RecordingAnnouncer()
        let kit = try makeKit(announcer: announcer)
        // Discovery's feeds already flipped the connection once and
        // completed auto-map once.
        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD"),
                        AccessibilityAnnouncement.mappingComplete])

        kit.state.restorePadSounds()

        XCTAssertEqual(announcer.announcements,
                       [AccessibilityAnnouncement.controllerConnected(name: "Simulated SMC-PAD"),
                        AccessibilityAnnouncement.mappingComplete],
                       "the no-recordings restore must add no announcement")
    }

    // MARK: - Recorded-pads mirror + Recordings-section wording

    /// The override-commit callback refreshes `recordedPads` the moment a
    /// recording lands — no further strike required — and `restorePadSounds()`
    /// empties it again. A freshly constructed state starts empty (nothing is
    /// persisted on this path).
    func testRecordedPadsMirrorFollowsCommitsAndRestore() async throws {
        let fresh = try makeState(clock: Clock())
        XCTAssertEqual(fresh.recordedPads, [], "a fresh state starts with no recordings")

        let kit = try makeKit()
        XCTAssertEqual(kit.state.recordedPads, [])

        await longPress(kit)
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.state.recordedPads, [3],
                       "the commit callback must refresh the mirror without a strike")

        // One more recording on another pad joins the list, still ascending.
        kit.clock.time = 0
        await kit.state.recordPress(pad: 0)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.state.recordedPads, [0, 3])

        kit.state.restorePadSounds()
        XCTAssertEqual(kit.state.recordedPads, [])
    }

    /// The Recordings section's row wording is pinned to its static helper:
    /// recorded pads show as 1-based numbers matching the grid's 1…16 labels,
    /// and an empty list shows the no-recordings wording.
    func testRecordedPadsRowWording() {
        XCTAssertEqual(GrownUpsSheet.recordedPadsRow([2, 6]),
                       "Recorded this session: 3, 7")
        XCTAssertEqual(GrownUpsSheet.recordedPadsRow([0]),
                       "Recorded this session: 1")
        XCTAssertEqual(GrownUpsSheet.recordedPadsRow([]),
                       "No recordings yet — pads play their kit sounds.")
    }

    // MARK: - Countdown read-out mirror

    func testCountdownMirrorTracksRemainingSecondsAndStopsRepublishingWhenIdle() async throws {
        let kit = try makeKit()
        // A freshly constructed AppState reports no countdown.
        XCTAssertNil(kit.state.recordingSecondsRemaining)

        // Count every published value to pin "assign only when changed":
        // idle ticks must not add publications.
        var published: [Double?] = []
        let cancellable = kit.state.$recordingSecondsRemaining.sink { published.append($0) }
        // The sink publishes the current value once: nil.
        XCTAssertEqual(published.count, 1)
        XCTAssertNil(published[0])

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()  // arms at the long-press threshold
        XCTAssertEqual(kit.state.recordingSecondsRemaining, 8.0)

        kit.clock.time = 2.6  // 2.0 s into the 8 s cap
        await kit.state.tickRecordGesture()
        XCTAssertEqual(try XCTUnwrap(kit.state.recordingSecondsRemaining), 6.0, accuracy: 1e-9)

        kit.clock.time = 7.6  // 7.0 s into the cap
        await kit.state.tickRecordGesture()
        XCTAssertEqual(try XCTUnwrap(kit.state.recordingSecondsRemaining), 1.0, accuracy: 1e-9)

        kit.clock.time = 8.6  // exactly 8.0 s of recording: the auto-cap tick
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingSecondsRemaining)

        // Idle ticks after the cap: the mirror stays nil and does not
        // republish — the publication count is unchanged.
        kit.clock.time = 9.0
        await kit.state.tickRecordGesture()
        kit.clock.time = 9.4
        await kit.state.tickRecordGesture()
        XCTAssertEqual(published.count, 5)  // nil, 8, 6, 1, nil
        XCTAssertNil(published[4])
        cancellable.cancel()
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

    // MARK: - Record gesture mutes playback output

    /// "While a record gesture is armed, playback output is silenced … and
    /// output returns the moment the gesture ends": arming past the threshold
    /// mutes exactly once with the mirror showing the pad; the release ends
    /// with a single un-mute, and the commit audition still plays after it
    /// (one `play` call at master volume — the un-mute is the last mute call,
    /// and the commit's audition runs after the gesture ends).
    func testRecordGestureMutesOutputWhileArmedAndUnmutesOnRelease() async throws {
        let kit = try makeKit()

        kit.clock.time = 0
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.audio.muteCalls, [true],
                       "arming past the threshold mutes output exactly once")

        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.audio.muteCalls.first, true,
                       "arming past the threshold mutes output")
        XCTAssert(kit.audio.muteCalls.dropFirst().allSatisfy { !$0 },
                  "after the arm mute, every republished gesture state (release, "
                      + "post-commit nil) un-mutes — never another mute")
        XCTAssertEqual(kit.audio.calls.count, 1,
                       "the commit audition still plays after the un-mute")
        XCTAssertEqual(kit.audio.calls.first?.pad, 3)
        XCTAssertEqual(kit.audio.calls.first?.gain, kit.state.masterVolume)
    }

    /// "Output returns the moment the gesture ends" on the failure path:
    /// a capture that fails to start ends the gesture immediately, the last
    /// mute call is the un-mute, and `lastCaptureFailed` still reports the
    /// loss.
    func testCaptureStartFailureEndsGestureWithOutputUnmuted() async throws {
        let clock = Clock()
        let mic = FakeMic()
        mic.startError = NSError(domain: "drumpadapp-tests", code: 1)
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        clock.time = 0
        await state.recordPress(pad: 3)
        clock.time = 0.6
        await state.tickRecordGesture()

        XCTAssertNil(state.recordingPad, "the failed start ends the gesture")
        XCTAssertEqual(audio.muteCalls, [true, false],
                       "the failed start mutes on arm, then un-mutes as it ends")
        XCTAssertTrue(state.lastCaptureFailed,
                      "the failed start still reports the capture loss")
    }

    /// "Strikes with no recording armed never call `setOutputMuted`": the
    /// mute belongs to the record gesture alone — a plain strike leaves the
    /// output untouched.
    func testPlainStrikesNeverMuteOutput() async throws {
        let kit = try makeKit()
        XCTAssertNotNil(kit.state.feed(note: 4, velocity: 100))
        XCTAssertNotNil(kit.state.feed(note: 8, velocity: 64))
        XCTAssertTrue(kit.audio.muteCalls.isEmpty,
                      "a strike with no recording armed must not touch the mute")
    }
}
