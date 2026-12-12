// AudioInterruptionRecoveryTests.swift — Tests for the interruption-recovery
// seam: the playback restart contract (`restartIfStopped` is a no-op while
// running, restarts only when stopped), the iOS observer's parsing of
// interruption userInfo (restart only on an ended interruption carrying
// `.shouldResume`), the macOS no-op factory, and `AppState.launch` wiring the
// recovery observer to the started playback exactly once. The observer's
// handlers are platform-free, so the macOS test host pins the same logic the
// iOS build runs.

import XCTest
@testable import DrumPadApp

// MARK: - Test doubles

/// AVAudioEngine-free test double of the playback seam: records every start
/// and every scheduled play so tests can pin the restart contract.
///
/// Deliberately NOT `@MainActor`: `PadAudio`/`AudioPlaybackRestarting` are
/// nonisolated protocols (the real `AudioPlayback` and the shared
/// `RecordingAudio` double conform nonisolated too), so a main-actor fake's
/// conformances would cross into main-actor-isolated code — a data-race
/// warning that is an error in Swift 6 mode. The tests only call it from
/// their own `@MainActor` context, which nonisolated methods allow.
private final class FakePlayback: PadAudio, AudioPlaybackRestarting {
    private(set) var isRunning = true
    private(set) var startCount = 0
    private(set) var playCalls: [(pad: Int, gain: Double)] = []
    /// When set, `restartIfStopped` throws it instead of restarting — the
    /// injected engine-restart failure the recovery must report.
    var restartError: (any Error)?

    func play(pad: Int, gain: Double) { playCalls.append((pad, gain)) }

    /// The engine's stop after an interruption or route change: only the
    /// running flag is lost, the graph survives.
    func simulateInterruption() { isRunning = false }

    func restartIfStopped() throws {
        guard !isRunning else { return }
        if let restartError { throw restartError }
        startCount += 1
        isRunning = true
    }
}

/// Records the playbacks a launch wires recovery to.
private final class FakeRecoveryObserver: AudioInterruptionRecovering {
    private(set) var observedPlaybacks: [AudioPlaybackRestarting] = []

    func startObserving(on playback: AudioPlaybackRestarting) {
        observedPlaybacks.append(playback)
    }
}

/// Counts hook invocations from the main-actor handler closures.
@MainActor
private final class HandlerCounter {
    var count = 0
}

/// Awaits a recovery hook's first report. The recovery fires its hooks
/// through a `Task { @MainActor in ... }` hop, so a test that fired the
/// trigger and asserted immediately would race the report; the continuation
/// is what makes the assertion see it. `install` assigns the hook (adapting
/// the resume callback to the hook's signature), `trigger` fires the
/// notification path under test, and every invocation counts into
/// `counter` — a test that awaits the report twice counts two.
@MainActor
private func awaitHookReport(
    on recovery: SystemAudioInterruptionRecovery,
    counter: HandlerCounter,
    install: (@escaping @MainActor () -> Void) -> Void,
    trigger: () -> Void
) async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        install {
            counter.count += 1
            continuation.resume()
        }
        trigger()
    }
}

// MARK: - Interruption payload builders

/// The AVAudioSession interruption userInfo payloads `handleInterruption`
/// parses, built from the wire format documented in `AVAudioSessionTypes.h`
/// (the same keys/values `SystemAudioInterruptionRecovery` reads; its parsing
/// constants stay private, and these tests pin the wire format independently
/// of them). The malformed-payload tests deliberately keep inline literals —
/// wrong shapes are their whole point.
private func endedPayload(shouldResume: Bool) -> [String: Any] {
    ["AVAudioSessionInterruptionType": 0,  // AVAudioSessionInterruptionTypeEnded
     "AVAudioSessionInterruptionOption": shouldResume ? 1 : 0] // ...OptionShouldResume
}

private func beganPayload() -> [String: Any] {
    ["AVAudioSessionInterruptionType": 1,  // AVAudioSessionInterruptionTypeBegan
     "AVAudioSessionInterruptionOption": 1]
}

// MARK: - Shared fixture

/// The shared fixture of the observer's notification-path tests: an engine
/// stopped by a simulated interruption, with a fresh
/// `SystemAudioInterruptionRecovery` already observing it. Both come back
/// because the tests pin the playback's restart outcome and the recovery's
/// handler behavior.
///
/// Deliberately inline: the test that pins the playback's restart contract
/// directly, with no recovery involved
/// (`testRestartAfterSimulatedInterruptionFlipsFlagAndPlaysResume`), the test
/// that needs the engine RUNNING
/// (`testRestartIfStoppedWhileRunningIsNoOp`), the test that stops the engine
/// mid-test (`testConfigurationChangeRestartsOnlyWhenStopped`), the test that
/// never stops it (`testMalformedOrMissingPayloadInvokesNothing`), and
/// `testStrikeAfterRecoveryRunsTheRecoveredPlayback`, whose state
/// construction interleaves between the stop and the observation.
private func makeInterruptedObservedPlayback() -> (playback: FakePlayback,
                                                   recovery: SystemAudioInterruptionRecovery) {
    let playback = FakePlayback()
    playback.simulateInterruption()
    let recovery = SystemAudioInterruptionRecovery()
    recovery.startObserving(on: playback)
    return (playback, recovery)
}

// MARK: - Tests

@MainActor
final class AudioInterruptionRecoveryTests: XCTestCase {

    // MARK: Criterion 1 — restart flips the flag back and plays resume

    func testRestartAfterSimulatedInterruptionFlipsFlagAndPlaysResume() throws {
        let playback = FakePlayback()
        playback.simulateInterruption()
        XCTAssertFalse(playback.isRunning)
        try playback.restartIfStopped()
        XCTAssertTrue(playback.isRunning)
        XCTAssertEqual(playback.startCount, 1)
        playback.play(pad: 3, gain: 0.5)
        XCTAssertEqual(playback.playCalls.count, 1)
        XCTAssertEqual(playback.playCalls.first?.pad, 3)
        XCTAssertEqual(playback.playCalls.first?.gain, 0.5)
    }

    /// A strike after recovery is heard: the outcome path
    /// (`AppState.feed` → `audio.play`) runs the recovered playback. The
    /// state is built with the fake as its audio backend; after a simulated
    /// interruption and recovery, a mapped strike still schedules its pad.
    func testStrikeAfterRecoveryRunsTheRecoveredPlayback() throws {
        let playback = FakePlayback()
        let state = try AppState(audio: playback)
        discover(with: state)
        playback.simulateInterruption()
        let recovery = SystemAudioInterruptionRecovery()
        recovery.startObserving(on: playback)
        recovery.handleInterruption(userInfo: endedPayload(shouldResume: true))
        XCTAssertTrue(playback.isRunning)
        let outcome = state.feed(note: 5, velocity: 100)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(playback.playCalls.count, 1, "the recovered strike must play")
        XCTAssertEqual(playback.playCalls.first?.pad, outcome?.pad)
    }

    // MARK: Criterion 2 — restart while running is a no-op

    func testRestartIfStoppedWhileRunningIsNoOp() throws {
        let playback = FakePlayback()
        XCTAssertTrue(playback.isRunning)
        try playback.restartIfStopped()
        XCTAssertEqual(playback.startCount, 0, "a redundant restart must not start again")
        XCTAssertTrue(playback.isRunning)
    }

    // MARK: Criterion 3 — the observer's interruption parsing

    func testInterruptionEndWithShouldResumeRestartsExactlyOnce() {
        let (playback, recovery) = makeInterruptedObservedPlayback()
        recovery.handleInterruption(userInfo: endedPayload(shouldResume: true))
        XCTAssertEqual(playback.startCount, 1)
        XCTAssertTrue(playback.isRunning)
    }

    func testInterruptionEndWithoutShouldResumeDoesNotRestart() {
        let (playback, recovery) = makeInterruptedObservedPlayback()
        // Ended, but no resume recommendation: leave the engine stopped.
        recovery.handleInterruption(userInfo: endedPayload(shouldResume: false))
        // A began interruption must never restart either.
        recovery.handleInterruption(userInfo: beganPayload())
        // A missing payload must not restart.
        recovery.handleInterruption(userInfo: nil)
        XCTAssertEqual(playback.startCount, 0)
        XCTAssertFalse(playback.isRunning)
    }

    /// A route change restarts only when the engine actually stopped.
    func testConfigurationChangeRestartsOnlyWhenStopped() {
        let playback = FakePlayback()
        let recovery = SystemAudioInterruptionRecovery()
        recovery.startObserving(on: playback)
        recovery.handleConfigurationChange() // still running: no-op
        XCTAssertEqual(playback.startCount, 0)
        playback.simulateInterruption()
        recovery.handleConfigurationChange()
        XCTAssertEqual(playback.startCount, 1)
        XCTAssertTrue(playback.isRunning)
    }

    // MARK: The began-interruption handler — ends an in-flight record gesture

    /// A BEGAN interruption (Siri, a call, an alarm) invokes the injected
    /// began handler exactly once and restarts nothing: the handler is the
    /// seam half of "an audio interruption ends the in-flight record
    /// gesture" (the launch wiring routes it to `abortRecordGesture()`).
    func testInterruptionBeganInvokesHandlerOnceAndRestartsNothing() async {
        let (playback, recovery) = makeInterruptedObservedPlayback()
        let counter = HandlerCounter()
        await awaitHookReport(on: recovery, counter: counter,
                              install: { resume in recovery.onInterruptionBegan = { resume() } },
                              trigger: { recovery.handleInterruption(userInfo: beganPayload()) })
        XCTAssertEqual(counter.count, 1, "the began handler must fire exactly once")
        XCTAssertEqual(playback.startCount, 0, "a began interruption never restarts playback")
        XCTAssertFalse(playback.isRunning)
    }

    /// The ended/`.shouldResume` restart path does NOT invoke the began
    /// handler (the inverted expectation must stay unfulfilled).
    func testInterruptionEndWithShouldResumeDoesNotInvokeBeganHandler() async {
        let (playback, recovery) = makeInterruptedObservedPlayback()
        let fired = expectation(description: "began handler must not fire on ENDED")
        fired.isInverted = true
        recovery.onInterruptionBegan = { fired.fulfill() }
        recovery.handleInterruption(userInfo: endedPayload(shouldResume: true))
        XCTAssertEqual(playback.startCount, 1)
        XCTAssertTrue(playback.isRunning)
        await fulfillment(of: [fired], timeout: 0.1)
    }

    /// A malformed or missing payload invokes the handler zero times and
    /// restarts nothing (the default nil-handler BEGAN no-op is additionally
    /// exercised by `testInterruptionEndWithoutShouldResumeDoesNotRestart`,
    /// which feeds a BEGAN payload to a recovery with no handler).
    func testMalformedOrMissingPayloadInvokesNothing() async {
        let playback = FakePlayback()
        let recovery = SystemAudioInterruptionRecovery()
        recovery.startObserving(on: playback)
        let fired = expectation(description: "handler must not fire on a malformed payload")
        fired.isInverted = true
        recovery.onInterruptionBegan = { fired.fulfill() }
        recovery.handleInterruption(userInfo: ["AVAudioSessionInterruptionType": "began"])
        recovery.handleInterruption(userInfo: ["AVAudioSessionInterruptionType": 7])
        recovery.handleInterruption(userInfo: [:])
        recovery.handleInterruption(userInfo: nil)
        XCTAssertEqual(playback.startCount, 0)
        XCTAssertTrue(playback.isRunning, "nothing stopped the engine, and nothing restarts it")
        await fulfillment(of: [fired], timeout: 0.1)
    }

    /// A restart that throws (no audio hardware, the session refuses) is
    /// reported through `onRestartFailure` on both notification paths — the
    /// failure is never swallowed into signal-free silence — and a restart
    /// that succeeds reports nothing.
    func testFailedRestartReportsThroughOnRestartFailureHook() async {
        let (playback, recovery) = makeInterruptedObservedPlayback()
        // Set before any restart trigger fires; `restartIfStopped` is the
        // only reader, and the first trigger is below.
        playback.restartError = InjectedRestartFailure()
        let failures = HandlerCounter()
        await awaitHookReport(on: recovery, counter: failures,
                              install: { resume in recovery.onRestartFailure = { _ in resume() } },
                              trigger: { recovery.handleConfigurationChange() })
        XCTAssertEqual(failures.count, 1, "the failed restart must report once")
        XCTAssertFalse(playback.isRunning, "a failed restart leaves the engine stopped")
        // The ended-interruption path reports too.
        await awaitHookReport(on: recovery, counter: failures,
                              install: { resume in recovery.onRestartFailure = { _ in resume() } },
                              trigger: { recovery.handleInterruption(
                                  userInfo: endedPayload(shouldResume: true)) })
        XCTAssertEqual(failures.count, 2)
        // With no hook set, a failed restart is still survivable (the seam
        // never crashes); the app layer always sets the hook on the system
        // instance.
        let unhooked = SystemAudioInterruptionRecovery()
        unhooked.startObserving(on: playback)
        unhooked.handleConfigurationChange()
    }

    /// A restart that succeeds reports through `onRestartSuccess` — the
    /// counterpart that lets the app layer clear a degrade flag an earlier
    /// failed restart set, the moment audio is live again — and every
    /// stopped-engine restart on either notification path reports it.
    func testSuccessfulRestartReportsThroughOnRestartSuccessHook() async {
        let (playback, recovery) = makeInterruptedObservedPlayback()
        playback.restartError = InjectedRestartFailure()
        let failures = HandlerCounter()
        let successes = HandlerCounter()
        recovery.onRestartFailure = { _ in failures.count += 1 }
        recovery.onRestartSuccess = { successes.count += 1 }
        // The failed restart reports failure only (the hook fires through a
        // main-actor Task, so await its report); the engine stays stopped.
        await awaitHookReport(on: recovery, counter: failures,
                              install: { resume in recovery.onRestartFailure = { _ in resume() } },
                              trigger: { recovery.handleConfigurationChange() })
        XCTAssertEqual(failures.count, 1)
        XCTAssertEqual(successes.count, 0)
        XCTAssertFalse(playback.isRunning)
        // The same restart path succeeding now reports success: audio is
        // live again, so the app layer's degrade flag has its clearing
        // signal without waiting for a foreground return.
        playback.restartError = nil
        await awaitHookReport(on: recovery, counter: successes,
                              install: { resume in recovery.onRestartSuccess = { resume() } },
                              trigger: { recovery.handleConfigurationChange() })
        XCTAssertEqual(successes.count, 1)
        XCTAssertTrue(playback.isRunning, "the successful restart brings the engine back")
        XCTAssertEqual(failures.count, 1, "a successful restart reports no failure")
        // The ended-interruption path reports success too.
        await awaitHookReport(on: recovery, counter: successes,
                              install: { resume in recovery.onRestartSuccess = { resume() } },
                              trigger: { recovery.handleInterruption(
                                  userInfo: endedPayload(shouldResume: true)) })
        XCTAssertEqual(successes.count, 2)
    }

    // MARK: Criterion 4 — the macOS factory is the no-op

    func testLaunchDefaultRecoveryIsNoOpOnNoniOSHosts() {
        #if os(iOS)
        XCTAssertTrue(launchDefaultAudioInterruptionRecovery() is SystemAudioInterruptionRecovery)
        #else
        let recovery = launchDefaultAudioInterruptionRecovery()
        XCTAssertTrue(recovery is NoAudioInterruptionRecovery)
        // A "launch" that simulates an interruption through the no-op changes
        // nothing: no crash, no restart call.
        let playback = FakePlayback()
        recovery.startObserving(on: playback)
        XCTAssertTrue(playback.isRunning)
        XCTAssertEqual(playback.startCount, 0)
        #endif
    }

    // MARK: Criterion 5 — launch wires the observer to the playback once

    func testLaunchWiresRecoveryObserverToPlaybackExactlyOnce() async throws {
        // `launch` constructs the real `AudioPlayback` internally (there is no
        // playback injection seam); the fake observer records what it receives.
        let observer = FakeRecoveryObserver()
        let state = try await AppState.launch(audioInterruptionRecovery: observer)
        XCTAssertEqual(observer.observedPlaybacks.count, 1,
                       "the recovery observer must be wired to the playback exactly once")
        XCTAssertTrue(observer.observedPlaybacks.first is AudioPlayback)
        // The state must retain the observer for the life of the session:
        // its system-notification blocks capture it weakly, so a state that
        // let go would silently kill interruption recovery after launch.
        XCTAssertTrue((state.audioInterruptionRecovery as AnyObject?) === (observer as AnyObject))
        // The wired state is still usable: discovery then a mapped strike.
        discover(with: state)
        XCTAssertNotNil(state.feed(note: 5, velocity: 100))
    }
}
