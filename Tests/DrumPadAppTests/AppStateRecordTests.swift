// AppStateRecordTests.swift — Acceptance tests for the record lifecycle
// wired into AppState (recording plan part 1/2): arm via tick and commit on
// manual release, cancel before the threshold, the 8 s auto-cap, capture
// failure and nil-capture paths, and the audio seam's default `replace`.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateRecordTests: XCTestCase {
    /// Controllable clock so the gesture's arm threshold and auto-cap are
    /// deterministic.
    private final class Clock {
        var time: Double = 0
    }

    /// Fake mic: counts start/stop calls, can fail to start, and returns a
    /// canned buffer (or nil) from stop.
    private final class FakeMic: MicCapture {
        private(set) var startCalls = 0
        private(set) var stopCalls = 0
        var startError: Error?
        var stopResult: [Float]? = [0.5, -0.25]
        func start() throws {
            startCalls += 1
            if let startError { throw startError }
        }
        func stop() throws -> [Float]? {
            stopCalls += 1
            return stopResult
        }
    }

    /// Records `play` and `replace` calls so tests can pin both paths.
    private final class RecordingAudio: PadAudio {
        private(set) var replaceCalls: [(pad: Int, samples: [Float])] = []
        func play(pad: Int, gain: Double) {}
        func replace(pad: Int, samples: [Float]) {
            replaceCalls.append((pad, samples))
        }
    }

    private func makeState(clock: Clock,
                           audio: PadAudio = SilentAudio(),
                           mic: MicCapture = UnavailableMicCapture()) throws -> AppState {
        try AppState(sampleRate: 48_000, now: { clock.time }, audio: audio, mic: mic)
    }

    /// Feeds notes 1…16 (velocity 100) to complete discovery: ascending note
    /// order maps note N to pad N−1, so pad 3's mapped note is 4.
    private func discover(with state: AppState) {
        for note in 1...16 {
            XCTAssertNil(state.feed(note: note, velocity: 100))
        }
    }

    // MARK: - Arm + manual stop with commit

    func testArmThenReleaseCommitsNormalizedOverrideAndSwapsAudio() throws {
        let clock = Clock()
        let mic = FakeMic()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)
        XCTAssertNil(state.recordingPad)

        clock.time = 0
        state.recordPress(pad: 3)
        XCTAssertNil(state.recordingPad, "a fresh press is a pending long-press, not armed")
        XCTAssertEqual(mic.startCalls, 0)

        clock.time = 0.6
        state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 3, "the 0.6 s threshold arms the recording")
        XCTAssertEqual(mic.startCalls, 1)

        state.recordRelease()
        XCTAssertNil(state.recordingPad)
        XCTAssertEqual(mic.stopCalls, 1)

        // The fake's raw [0.5, -0.25] peak-normalizes (peak 0.5, scale 2):
        // exact binary values, so pin them exactly.
        XCTAssertEqual(audio.replaceCalls.count, 1)
        XCTAssertEqual(audio.replaceCalls.first?.pad, 3)
        XCTAssertEqual(audio.replaceCalls.first?.samples, [1.0, -0.5])

        // A later strike of pad 3's mapped note reports the override.
        let outcome = state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.pad, 3)
        XCTAssertEqual(outcome?.voiceIsOverride, true)
    }

    // MARK: - Release before the threshold

    func testReleaseBeforeThresholdCancelsWithoutCapture() throws {
        let clock = Clock()
        let mic = FakeMic()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        clock.time = 0
        state.recordPress(pad: 3)
        clock.time = 0.3
        state.tickRecordGesture()
        XCTAssertNil(state.recordingPad, "0.3 s is below the 0.6 s threshold")
        state.recordRelease()

        XCTAssertNil(state.recordingPad)
        XCTAssertEqual(mic.startCalls, 0, "an unarmed gesture never starts capture")
        XCTAssertTrue(audio.replaceCalls.isEmpty)
        let outcome = state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false, "the pad keeps its kit sound")
    }

    // MARK: - Auto-cap

    func testAutoCapStopsAndCommitsWithoutRelease() throws {
        let clock = Clock()
        let mic = FakeMic()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        clock.time = 0
        state.recordPress(pad: 3)
        clock.time = 0.6
        state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 3)

        // Exactly 8.0 s after the arm instant (anchor the clock at 0 so the
        // subtraction is exact in binary floating point): the auto-cap stops
        // the gesture with no release from the finger.
        clock.time = 8.6
        state.tickRecordGesture()
        XCTAssertNil(state.recordingPad)
        XCTAssertEqual(mic.stopCalls, 1)
        XCTAssertEqual(audio.replaceCalls.count, 1)
        let outcome = state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, true)
    }

    // MARK: - Capture-start failure

    func testCaptureStartFailureEndsGestureWithoutCommit() throws {
        let clock = Clock()
        let mic = FakeMic()
        mic.startError = MicCaptureError.unavailable
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        clock.time = 0
        state.recordPress(pad: 3)
        clock.time = 0.6
        state.tickRecordGesture()

        // start() threw: the gesture ended immediately, so the mirror is
        // nil again and the armed-but-unstarted capture never commits — even
        // though stop() would hand back a valid buffer.
        XCTAssertNil(state.recordingPad)
        XCTAssertEqual(mic.stopCalls, 0)
        XCTAssertTrue(audio.replaceCalls.isEmpty)
        let outcome = state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false)
    }

    // MARK: - Nil capture result

    func testNilCaptureResultKeepsKitSound() throws {
        let clock = Clock()
        let mic = FakeMic()
        mic.stopResult = nil
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        clock.time = 0
        state.recordPress(pad: 3)
        clock.time = 0.6
        state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 3)

        state.recordRelease()
        XCTAssertNil(state.recordingPad)
        XCTAssertEqual(mic.stopCalls, 1)
        XCTAssertTrue(audio.replaceCalls.isEmpty, "nothing recorded: no commit, no swap")
        let outcome = state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false)
    }

    // MARK: - Audio seam default

    func testSilentAudioNeedsNoReplaceImplementation() {
        // `SilentAudio` conforms without implementing `replace`: the default
        // protocol-extension no-op must keep it compiling and inert.
        let audio = SilentAudio()
        audio.replace(pad: 3, samples: [0.5, -0.25])
    }
}
