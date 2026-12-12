// AppStateRecordTestSupport.swift — Fixtures shared by the AppStateRecord* test
// files (moved verbatim from AppStateRecordTests.swift's private fixture
// block): the fake mic and permission providers, the RecordKit harness and
// its builder, the gesture steps, the gated-throwing mic, and the shared
// lost-capture / fresh-gesture assertions. GatedThrowingFakeMic subclasses
// AppStateTestSupport.swift's GatedFakeMic: the gating mechanics (gate,
// suspend-first-stop, openFirstStop, stopInFlight/stopCalls) live once in
// the base; only the post-gate throw differs.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

/// Fake mic: counts start/stop calls, can fail to start, and returns a
/// canned buffer (or nil) from stop.
@MainActor
final class FakeMic: MicCapture {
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
/// to the canned grant result and reports it to the completion. `request`
/// is `@MainActor` per the protocol; the mutable counters stay race-free
/// because tests drive the fake from main-actor code.
final class FakePermission: MicPermissionProvider {
    var status: MicPermission
    private(set) var requestCalls = 0
    var grantResult = true
    init(status: MicPermission) { self.status = status }
    @MainActor func request(completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        requestCalls += 1
        if grantResult { status = .granted }
        completion(grantResult)
    }
}

/// A standard record test's harness: the driven clock, the counting fake
/// mic, the recording audio seam, and a discovered `AppState` wired to
/// all three. Tests needing a different mic backend (e.g.
/// `GatedThrowingFakeMic`) use `makeGatedCapture` instead.
@MainActor
struct RecordKit {
    let clock: Clock
    let mic: FakeMic
    let audio: RecordingAudio
    let state: AppState
    let announcer: AccessibilityAnnouncer
}

/// Builds a `RecordKit` over `makeState` + `discover`, with the default
/// (granted) permission backend unless one is given.
@MainActor
func makeKit(permission: MicPermissionProvider = GrantedMicPermissionProvider(),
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

/// Builds a `RecordKit` over a fresh `RecordingAnnouncer` and returns both,
/// collapsing the two-line fixture preamble the record gesture/capture/state
/// tests each inlined:
/// `let (kit, announcer) = try makeAnnouncingKit()`.
@MainActor
func makeAnnouncingKit() throws -> (kit: RecordKit, announcer: RecordingAnnouncer) {
    let announcer = RecordingAnnouncer()
    let kit = try makeKit(announcer: announcer)
    return (kit, announcer)
}

/// Builds the gated-capture tests' fixture: a driven clock, the given gated
/// fake mic (defaults to `GatedFakeMic`; throwing variants subclass it), the
/// recording audio seam, and a discovered `AppState` wired to all three —
/// the five-line `Clock`/`GatedFakeMic`/`RecordingAudio`/`makeState`/`discover`
/// preamble the capture tests each inlined. `RecordKit`'s plain-`FakeMic`
/// builder's counterpart; destructure the tuple (`let (clock, mic, audio,
/// state) = try makeGatedCapture(...)`) so test bodies keep the bare names.
@MainActor
func makeGatedCapture(mic: GatedFakeMic = GatedFakeMic())
        throws -> (Clock, GatedFakeMic, RecordingAudio, AppState) {
    let clock = Clock()
    let audio = RecordingAudio()
    let state = try makeState(clock: clock, audio: audio, mic: mic)
    discover(with: state)
    return (clock, mic, audio, state)
}

/// Performs the record gesture's long-press on pad 3: presses at t=0
/// and ticks at the 0.6 s long-press threshold
/// (`RecordingSession.longPressThreshold`). Whether the recording arms
/// depends on the permission gate — a denied or undetermined press never
/// reaches the session, so nothing arms.
@MainActor
func longPress(_ kit: RecordKit) async {
    await longPressPad3(kit.state, kit.clock)
}

/// The pad-3 long-press core: presses at t=0 and ticks at the 0.6 s
/// long-press threshold (`RecordingSession.longPressThreshold`). The six
/// sites that run this step — `longPress(_:)`, `armPad3PastFloor`, the two
/// failed-start tests that build their state without a `RecordKit`, and the
/// two sweep-guard tests — share it, so the 0.6 s constant lives here once.
@MainActor
func longPressPad3(_ state: AppState, _ clock: Clock) async {
    clock.time = 0
    await state.recordPress(pad: 3)
    clock.time = 0.6
    await state.tickRecordGesture()
}

/// Presses pad 3 at t=0 and ticks 0.3 s in — below the 0.6 s long-press
/// threshold — then pins the pending state: `recordingPad` is still nil and
/// no capture started. The shared precondition the release/abort tests run
/// when their subject acts on a gesture that never armed.
@MainActor
func pendingPressOnPad3(_ kit: RecordKit) async {
    kit.clock.time = 0
    await kit.state.recordPress(pad: 3)
    kit.clock.time = 0.3
    await kit.state.tickRecordGesture()
    XCTAssertNil(kit.state.recordingPad, "0.3 s is below the 0.6 s threshold")
}

/// Long-presses pad 3 until the gesture arms, then pins the armed state:
/// the mirror shows pad 3 and the mic started exactly once. The shared
/// precondition the record gesture/state tests run before their own subject
/// action (release, abort, endpoint loss, the interruption hook); tests that
/// expect the gesture NOT to arm (denied permission, failed start) keep
/// `longPress` plus their own pins.
@MainActor
func armPad3(_ kit: RecordKit) async {
    await longPress(kit)
    XCTAssertEqual(kit.state.recordingPad, 3)
    XCTAssertEqual(kit.mic.startCalls, 1)
}

/// Advances the clock past `RecordingSession.minimumRecordingDuration`
/// (0.5 s; the gesture armed at 0.6 s, so 1.2 s clears the floor with
/// margin) and ends the gesture with a manual release — the shared
/// "release that commits" step the record tests each perform once.
@MainActor
func releasePastMinimumDuration(_ kit: RecordKit) async {
    kit.clock.time = 1.2
    await kit.state.recordRelease()
}

/// Long-presses pad 3 (note 4) until the gesture arms, asserts the mirror
/// shows pad 3, then advances the clock past the minimum-duration floor —
/// WITHOUT releasing. The gated-mic tests need the release to suspend
/// inside the mic's first `stop()`, so the caller controls when the
/// release runs.
@MainActor
func armPad3PastFloor(_ state: AppState, _ clock: Clock) async {
    await longPressPad3(state, clock)
    XCTAssertEqual(state.recordingPad, 3)
    clock.time = 1.2  // release clock past the minimum-duration floor
}

/// Runs `recordRelease()` in its own task and spins until the gated mic's
/// first stop suspends on its gate, then returns the release task so the
/// caller can observe the stall window while the test's actor keeps
/// running and decide when to open the gate. Returns nil (after failing
/// the test) if the spin budget runs out first: the gate would still be
/// unopened, and the caller's `openFirstStop` / `await release.value`
/// pair would then park forever — the suite hang spinUntil's budget
/// exists to prevent.
@MainActor
func suspendGatedRelease(_ state: AppState,
                                 mic: some GatedMic) async -> Task<Void, Never>? {
    let release = Task { @MainActor in await state.recordRelease() }
    await spinUntil({ mic.stopInFlight })
    guard mic.stopInFlight else {
        XCTFail("the gated mic's stop never started within the spin budget")
        return nil
    }
    return release
}

/// Arms a NEW recording on pad 5 while an earlier gesture's mic
/// finalization is still suspended: presses pad 5 at the current clock
/// (the gated tests' 1.2 s position after `armPad3PastFloor`), advances
/// to t=2.0 — comfortably past the 0.6 s long-press threshold from that
/// press — ticks the gesture to arm it, and pins that the mirror now
/// shows pad 5. The shared precondition the three late-finalization /
/// late-commit tests run while a gated stop is in flight; each keeps its
/// own extra pins (the failure flag, the start count) after the call.
@MainActor
func armPad5NewRecording(_ state: AppState, _ clock: Clock) async {
    await state.recordPress(pad: 5)
    clock.time = 2.0
    await state.tickRecordGesture()
    XCTAssertEqual(state.recordingPad, 5)
}

/// Pins the shared "lost capture" contract for a gesture whose commit was
/// rejected or failed: the mirror clears, the mic stopped exactly once,
/// nothing reaches the audio seam, the loss is reported through
/// `lastCaptureFailed` (never swallowed), and the pad keeps its kit voice
/// (one strike, not an override). `rejects`/`reports` carry each test's
/// own wording for the seam and flag pins; the caller keeps its extra pins
/// (the failed-recording announcement, the pad number, any supersede
/// flow) and receives the strike outcome for them.
@discardableResult
@MainActor
func assertLostCaptureEndsWithoutCommit(_ kit: RecordKit,
                                                rejects: String,
                                                reports: String) -> PadSessionOutcome? {
    XCTAssertNil(kit.state.recordingPad, "the gesture ends even when the commit fails")
    XCTAssertEqual(kit.mic.stopCalls, 1)
    XCTAssertTrue(kit.audio.replaceCalls.isEmpty, rejects)
    XCTAssertTrue(kit.audio.calls.isEmpty)
    XCTAssertTrue(kit.state.lastCaptureFailed, reports)
    let outcome = kit.state.feed(note: 4, velocity: 100)
    XCTAssertEqual(outcome?.voiceIsOverride, false)
    return outcome
}

/// The shared "armed capture discarded" assertion block of the abort tests:
/// after a gesture is aborted (disconnect, interruption, or wired hook), the
/// mirror and countdown clear, the mic stops exactly once, and nothing is
/// committed to the audio seam. Callers keep their extra pins (connection
/// status, fresh-gesture commit) around this call.
@MainActor
func assertArmedCaptureDiscarded(_ kit: RecordKit) {
    XCTAssertNil(kit.state.recordingPad, "the mirror clears")
    XCTAssertNil(kit.state.recordingSecondsRemaining, "the countdown clears")
    XCTAssertEqual(kit.mic.stopCalls, 1, "the capture stops exactly once")
    XCTAssertTrue(kit.audio.replaceCalls.isEmpty, "the capture is never committed as an override")
    XCTAssertTrue(kit.audio.calls.isEmpty)
}

/// The "session not poisoned" half of the abort tests: after an aborted
/// gesture, a fresh long-press on pad 4 arms and commits normally — arms
/// on tick, starts the second capture, and the release replaces pad 4's
/// voice exactly once. `testForegroundReentry…` keeps its extra
/// samples/audition pins after this call; the pending-candidate and
/// disconnect abort tests stay inline — they re-arm pad 3, a different
/// contract.
@MainActor
func assertFreshGestureArmsAndCommits(_ kit: RecordKit) async {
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

/// The shared supersede tail of the two late-finalization capture tests
/// (`testThrowingLateFinalization…` and `testRejectedLateCommit…`):
/// after a newer pad-5 recording was armed while the first capture's
/// finalization stalled — and then either threw or handed back a buffer
/// the pool rejected — releasing it commits pad 5's buffer exactly once,
/// clears the stale `lastCaptureFailed` flag, and ends the gesture.
/// Resets the gated mic's `stopResult` to the valid default buffer first:
/// the rejected-late-commit test had set an over-length one for its
/// rejection scenario, while the throwing test's mic already defaults to
/// this buffer (the reset is a no-op there).
@MainActor
func supersedeStaleFailureWithNewerRecording(_ state: AppState,
                                                    _ mic: GatedFakeMic,
                                                    _ audio: RecordingAudio,
                                                    _ clock: Clock) async {
    mic.stopResult = [0.5, -0.25]
    clock.time = 2.6  // release clock past the minimum-duration floor
    await state.recordRelease()
    XCTAssertEqual(audio.replaceCalls.count, 1)
    XCTAssertEqual(audio.replaceCalls.first?.pad, 5)
    XCTAssertFalse(state.lastCaptureFailed,
                   "the newer successful commit supersedes the stale failure")
    XCTAssertNil(state.recordingPad)
}

/// A mic whose FIRST `stop()` suspends on a gate the test opens AFTER it
/// starts, then THROWS once the gate opens: models a finalization that
/// outlives the release call (the user arms a newer gesture during the
/// stall) and still fails. Later stops return immediately. The gating
/// mechanics are `GatedFakeMic`'s (inherited); only the post-gate throw
/// differs.
@MainActor
final class GatedThrowingFakeMic: GatedFakeMic {
    override func firstStopGateOpened() throws {
        throw MicCaptureError.unavailable
    }
}
