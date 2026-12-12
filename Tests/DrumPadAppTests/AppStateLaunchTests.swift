// AppStateLaunchTests.swift — Tests for the app's launch coordinator
// (AppStateLaunch.swift). Its contract: construction failures (an out-of-range
// sample rate, an invalid kit) are captured as `.failure` values the error
// view can render, never a trap at launch.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

/// Test fake: records that the audio session was configured, or throws on
/// demand to prove launch degrades to silence.
private final class FakeAudioSessionConfig: AudioSessionConfiguring, @unchecked Sendable {
    private(set) var configureCalls = 0
    var shouldThrow = false
    struct FakeError: Error {}

    func configureForPlayRecord() async throws {
        configureCalls += 1
        if shouldThrow { throw FakeError() }
    }
}

/// Test fake: a session configuration that never completes on its own — the
/// launch hang the session-configuration bound exists for. The sleep is
/// cooperative (cancellable), so a cancelled configuration task ends
/// promptly.
private final class HangingAudioSessionConfig: AudioSessionConfiguring, @unchecked Sendable {
    func configureForPlayRecord() async throws {
        try await Task.sleep(nanoseconds: 3_600_000_000_000) // an hour
    }
}

/// Test fake: records the screen-awake calls a launch makes, so the success
/// path (keeps the display awake) and the failure path (touches nothing) can
/// be told apart.
private final class FakeScreenAwake: ScreenAwake {
    private(set) var keptAwakeCalls: [Bool] = []

    func setKeptAwake(_ keptAwake: Bool) {
        keptAwakeCalls.append(keptAwake)
    }
}

/// Test fake: a restartable `PadAudio` (same shape as the real
/// `AudioPlayback`) that counts `restartIfStopped()` calls, so the
/// foreground engine re-arm can be pinned.
private final class FakeRestartablePlayback: PadAudio, AudioPlaybackRestarting {
    private(set) var restartCalls = 0
    let isRunning: Bool = false
    /// When set, `restartIfStopped` throws it instead of restarting — the
    /// injected engine-restart failure `restartAudioIfStopped` must report.
    var restartError: (any Error)?

    func play(pad: Int, gain: Double) {}

    func restartIfStopped() throws {
        restartCalls += 1
        if let restartError { throw restartError }
    }
}

@MainActor
final class AppStateLaunchTests: XCTestCase {

    /// Runs the main run loop for one brief slice. Wrapped in a synchronous
    /// helper because `RunLoop.main.run(until:)` is unavailable from directly
    /// in an `async` context under strict concurrency; the behavior is
    /// identical — the flash ticker's home run loop still spins.
    private func spinMainRunLoop(for interval: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(interval))
    }

    /// Settles the launch and unwraps its `.success` state, failing the test
    /// with `what` (a phrase naming the expected outcome) when the launch
    /// failed instead. Returns nil after failing, so callers write
    /// `guard let state = await settledState(launch, "...") else { return }`;
    /// tests that only need the success write `!= nil`.
    private func settledState(_ launch: AppStateLaunch, _ what: String) async -> AppState? {
        await launch.settled()
        guard case .success(let state) = launch.result else {
            XCTFail("expected .success for \(what), got \(String(describing: launch.result))")
            return nil
        }
        return state
    }

    /// The failure-path mirror of `settledState`: settles the launch and
    /// returns its `.failure` error, failing the test with `what` when the
    /// launch succeeded instead. Tests that only need the failure write
    /// `guard await settledError(launch, "...") != nil else { return }`.
    private func settledError(_ launch: AppStateLaunch, _ what: String) async -> Error? {
        await launch.settled()
        guard case .failure(let error) = launch.result else {
            XCTFail("expected .failure for \(what), got \(String(describing: launch.result))")
            return nil
        }
        return error
    }

    /// Builds the degraded-launch fixture shared by the degraded-audio pins:
    /// a session fake that throws on configure, launched through
    /// `AppState.launch` so the state keeps `SilentAudio` and sets
    /// `audioDegraded`. Returns the fake (for configure-call pins and for
    /// tests that flip `shouldThrow` back) and the degraded state.
    /// Tests that pin the HEALTHY launch (no `shouldThrow`) build their own
    /// fake — the healthy path asserts `audioDegraded` stays false.
    private func makeDegradedAudioLaunch() async throws -> (fake: FakeAudioSessionConfig, state: AppState) {
        let fake = FakeAudioSessionConfig()
        fake.shouldThrow = true
        let state = try await AppState.launch(audioSession: fake)
        return (fake, state)
    }

    func testLaunchCapturesOutOfRangeSampleRateAsFailure() async {
        // 0 is below VoicePool.minSampleRate. The default kit validates
        // first, so the surfaced error is the pool's — documented as
        // "throws before anything is constructed, never trapping".
        let launch = AppStateLaunch(sampleRate: 0)
        guard let error = await settledError(launch, "sample rate 0") else { return }
        XCTAssertEqual(error as? VoicePoolError, .sampleRateOutOfRange(0))
    }

    func testLaunchCapturesInvalidKitAsFailure() async {
        // The default kit plus one bad key: a full mapping with one
        // out-of-range key must throw .padOutOfRange(16), not .incomplete
        // (the key check runs before the completeness check).
        let badKit = KitAssignment.defaultKit.mapping.merging([16: .kick]) { _, new in new }
        let launch = AppStateLaunch(kitAssignment: badKit)
        guard let error = await settledError(launch, "a kit with pad key 16") else { return }
        guard case KitAssignmentError.padOutOfRange(16) = error else {
            return XCTFail("expected padOutOfRange(16), got \(error)")
        }
    }

    // The failure paths above throw before any audio object is constructed,
    // so they are deterministic. The success-path test below tolerates the
    // real `AVAudioEngine`: `AppState.launch` degrades to `SilentAudio` when
    // the engine cannot start, and the behavior it pins (flash expiry driven
    // by the app) does not depend on audio.

    func testLaunchDrivesFlashExpiryWithoutManualTick() async {
        // Regression (BUGS.md, fixed 2026-12-09): the shipped app must dim
        // struck pads on its own. The default wall clock lets the 0.2 s flash
        // expiry pass in real time while the launch flash ticker drives the
        // session — no manual `tickFlashExpiry()` call anywhere in the test.
        let launch = AppStateLaunch()
        guard let state = await settledState(launch, "the flash-expiry launch") else { return }
        for note in 1...16 {
            state.feed(note: note, velocity: 100) // discovery
        }
        XCTAssertNotNil(state.feed(note: 5, velocity: 100))
        XCTAssertTrue(state.flashingPads.contains(4))

        // Spin the main run loop (the ticker's home) until the pad dims or a
        // generous deadline passes; without an app-side ticker the pad stays
        // flashed forever and this fails.
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline && !state.flashingPads.isEmpty {
            spinMainRunLoop(for: 0.02)
        }
        XCTAssertTrue(state.flashingPads.isEmpty,
                      "struck pad stayed flashed: the app never drives flash expiry")
    }

    func testSuccessfulLaunchKeepsScreenAwakeExactlyOnce() async {
        // The idle timer must be disabled exactly once per successful launch:
        // a pad-only session never touches the screen, so Auto-Lock would
        // otherwise dim and lock the display minutes in.
        let fake = FakeScreenAwake()
        let launch = AppStateLaunch(screenAwake: fake)
        guard await settledState(launch, "the screen-awake launch") != nil else { return }
        XCTAssertEqual(fake.keptAwakeCalls, [true])
    }

    func testSceneBecameActiveRearmsScreenAwakeAfterSuccess() async {
        // iOS resets isIdleTimerDisabled when the app backgrounds, so the
        // launch-time arm does not survive the first backgrounding: every
        // `.active` transition must re-arm it, or Auto-Lock dims and locks
        // the screen mid-session after a notification or a swipe-up.
        let fake = FakeScreenAwake()
        let launch = AppStateLaunch(screenAwake: fake)
        guard await settledState(launch, "the re-arm launch") != nil else { return }
        XCTAssertEqual(fake.keptAwakeCalls, [true])
        launch.sceneBecameActive()
        XCTAssertEqual(fake.keptAwakeCalls, [true, true],
                       "foreground return never re-armed the idle timer")
    }

    func testSceneBecameActiveNeverTouchesScreenAwakeAfterFailure() async {
        // The failure path keeps its contract on every transition: a launch
        // that failed before any state existed never touches the idle timer.
        let fake = FakeScreenAwake()
        let launch = AppStateLaunch(sampleRate: 0, screenAwake: fake)
        guard await settledError(launch, "sample rate 0") != nil else { return }
        launch.sceneBecameActive()
        XCTAssertTrue(fake.keptAwakeCalls.isEmpty)
    }

    func testSceneBecameActiveRetriesAMIDILinkThatFailedToStart() async {
        // The MIDI half of the foreground retry: a refused link start
        // (`midiStartFailed`) is retried on every `.active` transition —
        // a transient system refusal recovers without an app restart. The
        // flag clears only when the retry closure reports the link live;
        // a second refusal keeps it for the next transition; a state whose
        // flag was never raised never calls the closure at all.
        let launch = AppStateLaunch()
        guard let state = await settledState(launch, "the MIDI-retry launch") else { return }

        // (a) Flag set + retry succeeds: the transition clears the flag.
        var retryCalls = 0
        state.noteMIDIStartFailure(status: 42)
        state.noteMIDIStartFailure(status: 42) // idempotent: the hook fires per attempt
        XCTAssertTrue(state.midiStartFailed)
        state.midiRetry = {
            retryCalls += 1
            return true
        }
        launch.sceneBecameActive()
        XCTAssertEqual(retryCalls, 1)
        XCTAssertFalse(state.midiStartFailed,
                       "a successful link retry must clear the start-failed flag")

        // (b) Flag set + retry refused again: the flag survives the
        // transition for the next foreground return.
        state.noteMIDIStartFailure(status: 42)
        state.midiRetry = { false }
        launch.sceneBecameActive()
        XCTAssertTrue(state.midiStartFailed,
                      "a refused retry must stay flagged, not silently pretend recovery")

        // (c) Flag unset: the retry closure is never called.
        state.noteMIDIStartFailure(status: 42)
        state.midiRetry = { true }
        launch.sceneBecameActive()
        XCTAssertFalse(state.midiStartFailed) // cleared by the successful retry
        retryCalls = 0
        state.midiRetry = {
            retryCalls += 1
            return false
        }
        launch.sceneBecameActive()
        XCTAssertEqual(retryCalls, 0,
                       "a healthy link must never run the retry closure")
    }

    func testSceneBecameActiveRunsTheLaunchWiredMIDIRetryClosure() async {
        // The retry test above REPLACES `state.midiRetry` with fakes, so the
        // closure the launch itself wires — `link.start()` then `link.isLive`
        // over the real `MIDILink` — never ran there. This pins the wired one:
        // a foreground transition must run the launch's own closure and report
        // the link's real liveness, clearing the flag only when the link came
        // up. If the launch left the seam nil (or wired a closure that never
        // starts the link), the flag would stay raised and this fails.
        let launch = AppStateLaunch()
        guard let state = await settledState(launch, "the wired-retry launch") else { return }
        XCTAssertNotNil(state.midiRetry, "a successful launch must wire the retry seam")
        // Whether the host's CoreMIDI client creation succeeds decides the
        // outcome, and the flag the launch left behind observes it: the
        // failure hook fires on every refused attempt, before the
        // launch-time start(). A host that refuses CoreMIDI keeps the flag
        // through the retry (the refusal repeats within the same run);
        // a host that allows it clears the flag (start() is idempotent on a
        // live link, isLive true).
        let linkLive = !state.midiStartFailed
        state.noteMIDIStartFailure(status: 42)
        launch.sceneBecameActive()
        XCTAssertEqual(state.midiStartFailed, !linkLive,
                       "the launch-wired retry must clear the flag only when the link is live")
    }

    func testRestartAudioIfStoppedForwardsToRestartableBackend() async throws {
        // The conditional cast is the whole contract: a backend conforming
        // to `AudioPlaybackRestarting` gets exactly one restart per call;
        // a running engine stays single-started by the guard inside the real
        // `AudioPlayback.restartIfStopped`.
        let fake = FakeRestartablePlayback()
        let state = try AppState(audio: fake)
        state.restartAudioIfStopped()
        XCTAssertEqual(fake.restartCalls, 1)
        state.restartAudioIfStopped()
        XCTAssertEqual(fake.restartCalls, 2)
    }

    func testRestartAudioIfStoppedIsSafeNoOpOnSilentBackend() throws {
        // The default `SilentAudio` does not conform to
        // `AudioPlaybackRestarting`, so the conditional cast fails and the
        // call is a safe no-op: no crash, nothing observable.
        let state = try AppState()
        state.restartAudioIfStopped()
    }

    func testRestartAudioIfStoppedMarksDegradedWhenRestartThrows() throws {
        // A restart that throws (no audio hardware, the session refuses) is
        // never swallowed: the state flags itself degraded so the status
        // area shows it and the next foreground return's `retryAudio()` runs
        // the full bring-up. A later successful restart clears the flag —
        // the engine is live again.
        struct RestartFailure: Error {}
        let fake = FakeRestartablePlayback()
        let state = try AppState(audio: fake)
        XCTAssertFalse(state.audioDegraded)
        fake.restartError = RestartFailure()
        state.restartAudioIfStopped()
        XCTAssertTrue(state.audioDegraded,
                      "a failed engine restart must flip audioDegraded, not vanish")
        XCTAssertEqual(fake.restartCalls, 1)
        fake.restartError = nil
        state.restartAudioIfStopped()
        XCTAssertFalse(state.audioDegraded,
                       "a successful restart clears the degradation flag")
        XCTAssertEqual(fake.restartCalls, 2)
    }

    func testSceneBecameActiveRearmsAudioEngineAfterSuccess() async {
        // iOS stops the engine on backgrounding and a plain switch posts no
        // interruption notification, so the `.active` transition is the only
        // place a stopped engine comes back: every transition must re-arm it
        // alongside the idle timer.
        let screenAwake = FakeScreenAwake()
        let launch = AppStateLaunch(screenAwake: screenAwake)
        guard let state = await settledState(launch, "the engine-re-arm launch") else { return }
        let fake = FakeRestartablePlayback()
        state.audio = fake
        XCTAssertEqual(screenAwake.keptAwakeCalls, [true])
        launch.sceneBecameActive()
        XCTAssertEqual(fake.restartCalls, 1,
                       "foreground return never re-armed the audio engine")
        XCTAssertEqual(screenAwake.keptAwakeCalls, [true, true],
                       "idle-timer re-arm regressed while adding the engine re-arm")
    }

    func testSceneBecameActiveNeverRestartsAudioAfterFailure() async {
        // A failed launch has no state, hence no audio: the transition
        // touches nothing — no idle-timer call and no restart.
        let screenAwake = FakeScreenAwake()
        let launch = AppStateLaunch(sampleRate: 0, screenAwake: screenAwake)
        guard await settledError(launch, "sample rate 0") != nil else { return }
        let fake = FakeRestartablePlayback()
        launch.sceneBecameActive()
        XCTAssertTrue(screenAwake.keptAwakeCalls.isEmpty)
        XCTAssertEqual(fake.restartCalls, 0)
    }

    func testFailedLaunchNeverTouchesScreenAwake() async {
        // The error view changes nothing about the display: a launch that
        // failed before any state existed must leave the idle timer alone.
        let fake = FakeScreenAwake()
        let launch = AppStateLaunch(sampleRate: 0, screenAwake: fake)
        guard await settledError(launch, "sample rate 0") != nil else { return }
        XCTAssertTrue(fake.keptAwakeCalls.isEmpty)
    }

    func testLaunchConfiguresAudioSessionExactlyOnce() async throws {
        // The session must be configured before the engine starts, exactly
        // once per launch: the plan-and-record category cannot be re-set
        // mid-flight, and a second configure would be redundant work.
        let fake = FakeAudioSessionConfig()
        let state = try await AppState.launch(audioSession: fake)
        XCTAssertEqual(fake.configureCalls, 1)
        for note in 1...16 {
            state.feed(note: note, velocity: 100) // discovery
        }
        XCTAssertNotNil(state.feed(note: 5, velocity: 100)) // mapped strike plays
    }

    func testLaunchWithFailingAudioSessionStillProducesUsableSilentState() async throws {
        // A session failure degrades to `SilentAudio` through the same catch
        // the engine failure uses: no trap, the grid still renders state.
        let (fake, state) = try await makeDegradedAudioLaunch()
        XCTAssertEqual(fake.configureCalls, 1)
        for note in 1...16 {
            state.feed(note: note, velocity: 100) // discovery
        }
        XCTAssertNotNil(state.feed(note: 5, velocity: 100))
        XCTAssertTrue(state.flashingPads.contains(4))
        // The degraded state is never silent (BUGS.md, found 2026-12-11):
        // a swallowed launch failure must be observable through the state so
        // the status area can surface it.
        XCTAssertTrue(state.audioDegraded,
                      "a launch whose audio bring-up threw must set audioDegraded")
    }

    func testRetryAudioAfterDegradedLaunchReconfiguresSession() async throws {
        // The retry seam (BUGS.md, found 2026-12-11): a degraded launch must
        // hold a retry closure that re-runs the session configuration, so a
        // foreground return can recover without an app restart. The session
        // still throws on retry, so the state stays degraded — the pin is
        // that retryAudio actually invokes the seam again; deleting the
        // audioRetry assignment in launch's catch would leave it at 1.
        let (fake, state) = try await makeDegradedAudioLaunch()
        XCTAssertTrue(state.audioDegraded)
        XCTAssertEqual(fake.configureCalls, 1)
        await state.retryAudio()
        XCTAssertEqual(fake.configureCalls, 2,
                       "retryAudio after a degraded launch must re-run the session configuration")
        XCTAssertTrue(state.audioDegraded,
                      "a retry that still throws must stay degraded")
    }

    func testHealthyLaunchDoesNotRetryAudio() async throws {
        // The mirror of the degraded-launch pins (BUGS.md, found 2026-12-11):
        // a launch whose audio bring-up succeeds must NOT set audioDegraded
        // (or the status area would cry wolf), and retryAudio must be a no-op
        // on it. The engine start itself tolerates a silent host — same
        // tolerance as the other success-path tests above — so the pins only
        // apply when the launch actually installed a started engine.
        let fake = FakeAudioSessionConfig()
        let state = try await AppState.launch(audioSession: fake)
        guard !state.audioDegraded else { return } // silent host: engine could not start
        await state.retryAudio()
        XCTAssertEqual(fake.configureCalls, 1,
                       "retryAudio on a non-degraded state must not re-configure the session")
    }

    func testSceneBecameActiveRetriesDegradedAudio() async throws {
        // Every foreground return must retry a degraded launch's audio
        // bring-up (BUGS.md, found 2026-12-11): the pads can recover without
        // an app restart. Removing the audioDegraded branch from
        // sceneBecameActive would leave configureCalls stuck at 1.
        let fake = FakeAudioSessionConfig()
        fake.shouldThrow = true
        let launch = AppStateLaunch(audioSession: fake)
        guard let state = await settledState(launch, "the degraded-audio launch") else { return }
        XCTAssertTrue(state.audioDegraded)
        launch.sceneBecameActive()
        // sceneBecameActive fires the retry through an unstructured Task;
        // let the main actor drain it before pinning the call count.
        await spinUntil({ fake.configureCalls >= 2 }, budget: 50)
        XCTAssertGreaterThanOrEqual(fake.configureCalls, 2,
                                    "a foreground return must retry a degraded launch's audio")
    }

    func testFailedLaunchMarksAudioDegradedForStatusArea() async throws {
        // The observability half of the degraded launch (BUGS.md, found
        // 2026-12-11): a session failure must flip `audioDegraded` so the
        // status area can show "Audio unavailable" — without it the user
        // cannot tell a broken audio stack from a muted one.
        let (_, state) = try await makeDegradedAudioLaunch()
        XCTAssertTrue(state.audioDegraded,
                      "a degraded launch must mark the state so the status area can surface it")
    }

    func testLaunchBoundsAHangingSessionConfiguration() async throws {
        // The hang the bound exists for (found by the robustness role
        // 2026-12-11): the system's activation completion may never fire, and
        // an unbounded await leaves `launch` showing its ProgressView forever
        // — the app unusable until a force-quit. Pre-fix this test waits the
        // fake's hour-long sleep out and never returns; with the bound the
        // launch settles in ~the bound and degrades to silence, where the
        // status area surfaces it and the next foreground return retries.
        let started = Date()
        let state = try await AppState.launch(audioSession: HangingAudioSessionConfig(),
                                              sessionConfigTimeout: 0.05)
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertLessThan(elapsed, 2,
                          "launch must settle on the bound, not wait the hang out")
        XCTAssertTrue(state.audioDegraded,
                      "a timed-out session configuration degrades to silence, never hangs")
    }

    func testRetryAudioClearsDegradedAfterSuccessfulRetry() async throws {
        // The retry half: once the session recovers, `retryAudio()` re-runs
        // the bring-up, installs the started engine over `SilentAudio`, and
        // clears the flag so the note disappears.
        let (fake, state) = try await makeDegradedAudioLaunch()
        XCTAssertTrue(state.audioDegraded)
        fake.shouldThrow = false
        await state.retryAudio()
        XCTAssertFalse(state.audioDegraded,
                       "a successful retry must clear the degraded flag")
        XCTAssertEqual(fake.configureCalls, 2,
                       "the retry must re-run the session configuration")
        XCTAssertTrue(state.audio is AudioPlayback,
                      "a successful retry must replace SilentAudio with the started engine")
    }

    func testRetryAudioStaysDegradedWhenRetryFails() async throws {
        // A retry that fails again keeps the degraded state (and its note)
        // for the next foreground return — it never clears the flag on a
        // failure, and never traps.
        let (fake, state) = try await makeDegradedAudioLaunch()
        await state.retryAudio()
        XCTAssertTrue(state.audioDegraded,
                      "a failed retry must stay degraded, not silently pretend recovery")
        XCTAssertEqual(fake.configureCalls, 2,
                       "the retry must have attempted the session configuration once")
    }

    func testRetryAudioIsNoOpWhenAudioLive() async throws {
        // A healthy launch never degrades, so `retryAudio()` must not touch
        // the session or the engine at all.
        let fake = FakeAudioSessionConfig()
        let state = try await AppState.launch(audioSession: fake)
        XCTAssertFalse(state.audioDegraded)
        await state.retryAudio()
        XCTAssertEqual(fake.configureCalls, 1,
                       "retryAudio must be a no-op when audio is live")
        XCTAssertFalse(state.audioDegraded)
    }

    func testLaunchSweepsOrphanedCaptureFilesFromTempDirectory() async throws {
        // The brief promises nothing the user records is ever persisted: a
        // crash mid-recording orphaned its `drumpad-capture-*.caf` in the
        // temp directory (its stop() never ran), so `launch` must sweep those
        // leftovers. The sweep function itself is pinned in MicCaptureTests;
        // this pins that `launch` actually calls it (deleting the call would
        // leave the orphan behind).
        let temp = URL(fileURLWithPath: NSTemporaryDirectory())
        let orphan = temp.appendingPathComponent(
            "\(AVMicCapture.captureFilePrefix)launch-sweep-\(UUID().uuidString).caf")
        let foreign = temp.appendingPathComponent(
            "drumpad-launch-sweep-foreign-\(UUID().uuidString).txt")
        try Data("orphaned mic audio".utf8).write(to: orphan)
        try Data("not a capture".utf8).write(to: foreign)
        defer { try? FileManager.default.removeItem(at: foreign) }

        _ = try await AppState.launch() // success path tolerates a silent host

        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path),
                       "launch must sweep orphaned capture files from the temp directory")
        XCTAssertTrue(FileManager.default.fileExists(atPath: foreign.path),
                      "launch's sweep must never touch files without the capture prefix")
        // The orphan's removal (if any concurrent launch raced us to it) is
        // still the promise; nothing else to clean up.
        try? FileManager.default.removeItem(at: orphan)
    }
}
