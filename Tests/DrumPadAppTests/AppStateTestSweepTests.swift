// AppStateTestSweepTests.swift — Pins the grown-ups "Test all pads" sweep:
// the kit plays back once, in reading order, at the master volume (sound
// only); the sweep is ignored while a recording gesture is armed, ends
// early on cancellation, and `stopTestSweep()` is a safe no-op when idle.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

/// Minimal mic that lets the record gesture arm: `start()` succeeds and
/// `stop()` returns a short buffer. The sweep tests only need
/// `recordingPad` to become non-nil — not a real capture — so the record
/// harness stays private to AppStateRecordTests.
private final class ArmedTestMic: MicCapture {
    func start() throws {}
    func stop() async throws -> [Float]? { [0.1] }
}

@MainActor
final class AppStateTestSweepTests: XCTestCase {
    /// A fresh state at master volume 0.5 sweeps exactly the 16 pads,
    /// ascending, every gain exactly the volume the test set (the
    /// strike-equivalent gain: velocity 127 → PadMapper.gain is 1.0, so
    /// masterVolume alone is the strike's gain), and the published flag is
    /// clear afterwards. A reversed order, a dropped pad, or a gain that
    /// ignores the slider would each fail here.
    func testTestSweepPlaysEveryPadOnceInOrderAtMasterVolume() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, testSweepInterval: 0.001)
        let volume = 0.5
        state.setMasterVolume(volume)
        XCTAssertEqual(state.masterVolume, volume)

        await state.runTestSweep()

        XCTAssertEqual(audio.calls.count, PadLayout.padRange.count)
        XCTAssertEqual(audio.calls.map { $0.pad }, Array(PadLayout.padRange),
                       "the sweep must play pads 0…15 in reading order, once each")
        for call in audio.calls {
            XCTAssertEqual(call.gain, volume,
                           "every pad plays at the master volume a strike would use")
        }
        XCTAssertFalse(state.isTestSweeping, "a completed sweep clears the flag")
    }

    /// While a recording gesture is armed, the toggle is ignored: no audio
    /// call and no sweep flag — a sweep must never bleed into a child's
    /// armed recording. (A dropped guard would start the sweep here and
    /// fail on the calls assertion.)
    func testToggleTestSweepIsIgnoredWhileRecordingIsArmed() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: ArmedTestMic(),
                                  testSweepInterval: 0.001)
        clock.time = 0
        await state.recordPress(pad: 3)
        clock.time = RecordingSession.longPressThreshold
        await state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 3, "the long-press threshold arms the recording")

        state.toggleTestSweep()

        XCTAssertTrue(audio.calls.isEmpty, "an armed recording refuses the sweep")
        XCTAssertFalse(state.isTestSweeping)
    }

    /// Cancellation ends the sweep early: with a 1 s interval the sweep
    /// parks in its first inter-pad sleep after playing pad 0; cancelling
    /// there completes the task, clears the flag, and leaves fewer than 16
    /// calls. (A missing cancel-check would keep playing after the sleep —
    /// cancelling `Task.sleep` only interrupts the sleep, not the loop —
    /// and this test's post-cancel count would grow toward 16.)
    func testCancelTestSweepEndsItEarly() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, testSweepInterval: 1.0)

        let task = Task { await state.runTestSweep() }
        // Let the sweep play its first pad, then park in its 1 s sleep.
        var spins = 0
        while audio.calls.isEmpty && spins < 10_000 {
            await Task.yield()
            spins += 1
        }
        XCTAssertFalse(audio.calls.isEmpty, "the sweep never played its first pad")

        task.cancel()
        await task.value

        XCTAssertFalse(state.isTestSweeping, "a cancelled sweep clears the flag")
        XCTAssertLessThan(audio.calls.count, PadLayout.padRange.count,
                          "cancellation ends the sweep between pads, not after all 16")
    }

    /// `stopTestSweep()` on an idle state is a no-op: no audio calls, no
    /// flag, no crash — the sheet's dismissal calls it on every close,
    /// sweep or not.
    func testStopTestSweepIsANoOpWhenIdle() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio)

        state.stopTestSweep()
        state.stopTestSweep()

        XCTAssertTrue(audio.calls.isEmpty)
        XCTAssertFalse(state.isTestSweeping)
    }
}
