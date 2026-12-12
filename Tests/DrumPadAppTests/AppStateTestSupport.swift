// AppStateTestSupport.swift — Fixtures shared by the AppState test files
// (AppStateTests, AppStateStrikeTests, AppStateRecordGestureTests,
// AppStateRecordCaptureTests, AppStateRecordStateTests,
// AppStateRemapTests, AppStateVolumeTests, AppStateAnnounceTests,
// AppStateLaunchTests, AppStateTestSweepTests, AudioSessionConfigTests): the
// controllable clock, the call-recording audio seam, the haptics spy, the
// fake remap store, the gated fake mic, the isolated UserDefaults suite
// helper, the discovery feed helper, the main-actor spin-until poller, the
// simulated endpoint's fixture name and discovery announcement baseline, the
// makeState initializer wrapper, the fresh clock+audio state builder, and
// the audio+haptics strike fixture, and the injected restart-failure error.
// Each was a private copy inside every
// test class; they live here once so the fixtures cannot drift apart.

import XCTest
@testable import DrumPadApp

/// Controllable clock so flash expiry and gesture thresholds are
/// deterministic. Tests advance `time` by hand.
final class Clock {
    var time: Double = 0
}

/// Records every `play(pad:gain:)` and `replace(pad:samples:)` call so
/// tests can pin the trigger path (strike gain) and the record-override
/// swap. Each array is independent: play tests read `calls`, record tests
/// read `replaceCalls`.
final class RecordingAudio: PadAudio {
    private(set) var calls: [(pad: Int, gain: Double)] = []
    private(set) var replaceCalls: [(pad: Int, samples: [Float])] = []
    private(set) var muteCalls: [Bool] = []

    func play(pad: Int, gain: Double) { calls.append((pad, gain)) }
    func replace(pad: Int, samples: [Float]) { replaceCalls.append((pad, samples)) }
    func setOutputMuted(_ muted: Bool) { muteCalls.append(muted) }
}

/// The error a test injects as an engine-restart failure
/// (`FakeRestartablePlayback.restartError`, `FakePlayback.restartError`): the
/// restart seam only carries the error through — its identity is the
/// injection, never its content — so one shared type stands in for every
/// "the restart threw" case across the test files.
struct InjectedRestartFailure: Error {}

/// Counts every `trigger()` call so tests can pin the haptic path
/// (fires-on-strike, silent-on-discovery). Each test class was a private
/// copy of this spy; it lives here once.
final class HapticsSpy: PadHaptics {
    private(set) var triggerCount = 0
    func trigger() { triggerCount += 1 }
}

/// Counts every `announced` string so tests can pin which state-transition
/// announcements fire (and that no-op paths announce nothing).
final class RecordingAnnouncer: AccessibilityAnnouncer {
    private(set) var announcements: [String] = []
    func announce(_ text: String) { announcements.append(text) }
}

/// Builds an `AppState` over the controllable clock, the launch's 48 kHz
/// sample-rate contract, and the silent default backends. Call sites pass
/// only the seams they vary (haptics for the strike tests, mic/permission/
/// remapStore for the record tests, volumeStore for the volume tests);
/// every other parameter falls back to the initializer's own default.
@MainActor
func makeState(clock: Clock,
               audio: PadAudio = SilentAudio(),
               mic: MicCapture = UnavailableMicCapture(),
               permission: MicPermissionProvider = GrantedMicPermissionProvider(),
               remapStore: RemapStore = NoRemapStore(),
               volumeStore: VolumeStore = NoVolumeStore(),
               hapticsStore: HapticsStore = NoHapticsStore(),
               haptics: PadHaptics = SilentHaptics(),
               announcer: AccessibilityAnnouncer = SilentAnnouncer(),
               midiDiagnostics: MIDIDiagnostics = SilentMIDIDiagnostics(),
               testSweepInterval: Double = AppState.defaultTestSweepInterval) throws -> AppState {
    try AppState(sampleRate: 48_000, now: { clock.time }, audio: audio, mic: mic,
                 permission: permission, remapStore: remapStore, volumeStore: volumeStore,
                 hapticsStore: hapticsStore,
                 haptics: haptics, announcer: announcer, midiDiagnostics: midiDiagnostics,
                 testSweepInterval: testSweepInterval)
}

/// Builds an `AppState` over a fresh `Clock` and `RecordingAudio` and
/// returns all three: the clock+audio+makeState fixture preamble the
/// echo-guard, record-capture, remap, sweep, audio-seam, and
/// MIDI-diagnostics tests each inlined.
/// Destructure with
/// `let (clock, audio, state) = try makeClockAudioState()` (or `_` for a
/// piece the test never touches again).
@MainActor
func makeClockAudioState() throws -> (clock: Clock, audio: RecordingAudio, state: AppState) {
    let clock = Clock()
    let audio = RecordingAudio()
    let state = try makeState(clock: clock, audio: audio)
    return (clock, audio, state)
}

/// Builds an `AppState` over a `RecordingAudio` and a `HapticsSpy` and
/// returns all three: the audio+haptics seam fixture the strike and haptics
/// tests each inlined. Destructure with
/// `let (state, audio, haptics) = try makeAudioHapticsState()`.
@MainActor
func makeAudioHapticsState() throws -> (state: AppState, audio: RecordingAudio, haptics: HapticsSpy) {
    let audio = RecordingAudio()
    let haptics = HapticsSpy()
    let state = try makeState(clock: Clock(), audio: audio, haptics: haptics)
    return (state, audio, haptics)
}

/// Fake `RemapStore`: records every `save(_:)` and serves the most recent
/// saved bytes (or a seeded `loadData:`) from `load()`. Shared by the remap
/// tests (bind persistence, relaunch restore, corrupt-data clearing) and the
/// record tests (learn-mode binds); each test file used to keep its own
/// private copy.
final class FakeRemapStore: RemapStore {
    private(set) var saved: [Data] = []
    private var stored: Data?

    init(loadData: Data? = nil) {
        stored = loadData
    }

    func load() -> Data? { stored }

    func save(_ data: Data) {
        saved.append(data)
        stored = data
    }
}

/// The gating seam shared by the gated fake mics: the FIRST `stop()`
/// suspends on a gate the test opens with `openFirstStop()`, and
/// `stopInFlight` lets the test observe the suspension window while the
/// caller keeps running.
@MainActor
protocol GatedMic: MicCapture {
    var stopInFlight: Bool { get }
    func openFirstStop()
}

/// Gated fake mic: its FIRST `stop()` suspends on a gate the test opens with
/// `openFirstStop()`, modeling a backend finalization that outlives the release
/// call (the user starts another record gesture during the stall, or a
/// finalization whose duration the test controls); later stops return
/// immediately. The committed buffer is programmable via `stopResult`, and
/// `stopInFlight` lets the test observe the suspension window while the caller
/// keeps running. MainActor-isolated so the gate is race-free between the
/// release task and the test's poll.
@MainActor
class GatedFakeMic: MicCapture, GatedMic {
    private(set) var startCalls = 0
    private(set) var stopCalls = 0
    private(set) var stopInFlight = false
    var stopResult: [Float]? = [0.5, -0.25]
    private var suspendFirstStop = true
    private var gate: CheckedContinuation<Void, Never>?

    func start() throws {
        startCalls += 1
    }

    func stop() async throws -> [Float]? {
        stopCalls += 1
        if suspendFirstStop {
            suspendFirstStop = false
            stopInFlight = true
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                gate = cont
            }
            stopInFlight = false
            try firstStopGateOpened()
        }
        return stopResult
    }

    /// Runs after the first stop's gate opens, before `stop()` returns
    /// `stopResult`; subclasses override it to make that finalization throw
    /// (see `GatedThrowingFakeMic`).
    func firstStopGateOpened() throws {}

    /// Opens the first stop's gate so it can finish.
    func openFirstStop() {
        gate?.resume()
        gate = nil
    }
}

/// Runs `body` against a uniquely named `UserDefaults` suite and removes the
/// suite's persistent domain afterward, so real-backend tests never leak state
/// to later tests or to disk. The unique name per call is the isolation
/// guarantee: no two tests (even in parallel runs) share a domain.
@MainActor
func withIsolatedUserDefaultsSuite(_ body: @MainActor (String) throws -> Void) rethrows {
    let suite = "drumpadapp-tests-\(UUID().uuidString)"
    defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
    try body(suite)
}

/// Feeds notes 1…16 (velocity 100) to complete discovery. Every feed must
/// return nil: nothing is mapped until all 16 pads have been struck.
@MainActor
func discover(with state: AppState) {
    for note in 1...16 {
        XCTAssertNil(state.feed(note: note, velocity: 100),
                     "note \(note) is a discovery feed and must return nil")
    }
}

/// The name AppState's own discovery registers for the simulated endpoint
/// (id "simulated"). Announcement assertions pinning the connection-flip
/// wording use this constant so the fixture name lives in one place.
let simulatedEndpointName = "Simulated SMC-PAD"

/// The two announcements the harness's discovery run makes: the simulated
/// endpoint's connection flip, then mapping completion once the 16 distinct
/// notes have been fed. Expected-announcement lists for a session that
/// completed discovery take this as a prefix instead of restating the pair;
/// a session that only registered the endpoint announces the connection
/// flip alone until its discovery completes.
let harnessBaselineAnnouncements: [String] = [
    AccessibilityAnnouncement.controllerConnected(name: simulatedEndpointName),
    AccessibilityAnnouncement.mappingComplete
]

/// Yield until `done()` holds or the spin budget runs out. Waiting for real
/// async settling — the sweep parking in its inter-pad sleep, a stopped
/// sweep's defer clearing its flag, a cancelled configuration task draining —
/// has no expectation to await, so these tests poll; the budget is the flake
/// guard: if the condition never arrives the loop stops and the caller's
/// assertion fails instead of the suite hanging. MainActor-isolated so the
/// poll closure may touch the @MainActor state it captures. Shared by the
/// record, sweep, launch, announce, and audio-session-config tests.
@MainActor
func spinUntil(_ done: () -> Bool, budget: Int = 10_000) async {
    var spins = 0
    while !done() && spins < budget {
        await Task.yield()
        spins += 1
    }
}

/// Builds one note-on message per note: channel 0, given velocity
/// (100 by default). Shared by every test file that feeds raw MIDI bytes
/// into a session; keep call sites on this helper instead of re-declaring
/// a local `flatMap { [0x90, …] }` copy.
func noteOnBytes(_ notes: [Int], velocity: Int = 100) -> [UInt8] {
    notes.flatMap { [0x90, UInt8($0), UInt8(velocity)] }
}
