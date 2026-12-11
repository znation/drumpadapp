// AppStateTestSweepTests.swift — Pins the grown-ups "Test all pads" sweep:
// the kit plays back once, in reading order, at the master volume (sound
// plus a pad flash); the sweep is ignored while a record gesture is armed or pending,
// ends
// early on cancellation, `stopTestSweep()` is a safe no-op when idle and
// ends an in-flight sweep — the call the `.background` scene transition
// makes — a second `toggleTestSweep()` ends the sweep it started, and a
// record press ends an in-flight sweep.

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

        // Visual feedback: each pad flashed as it played. The injected clock
        // never advanced during the sweep, so no flash expired and every pad
        // is still flashing; a sweep that skipped the flash call would leave
        // this empty.
        state.tickFlashExpiry()
        XCTAssertEqual(state.flashingPads, Array(PadLayout.padRange),
                       "every pad flashed as the sweep played it")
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

    /// Toggling while a sweep is in flight ends it: this is the grown-ups
    /// "Stop test" tap — the same method whose first tap starts the sweep.
    /// With a 1 s interval the sweep parks in its first inter-pad sleep after
    /// playing pad 0; the second `toggleTestSweep()` cancels the registered
    /// task, the flag clears, and the call count stays under 16. (A missing
    /// `isTestSweeping` cancel branch would fall through to the armed-
    /// recording guard and register a SECOND sweep task over the first: the
    /// first keeps running to all 16 pads, the flag stays set past the spin
    /// budget, and this test fails.)
    func testToggleTestSweepCancelsAnInFlightSweep() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, testSweepInterval: 1.0)

        state.toggleTestSweep()
        // Let the sweep play its first pad, then park in its 1 s sleep.
        await spinUntil { !audio.calls.isEmpty }
        XCTAssertFalse(audio.calls.isEmpty, "the sweep never played its first pad")

        state.toggleTestSweep()

        // The cancelled sweep finishes on its own; its defer clears the flag.
        await spinUntil { !state.isTestSweeping }
        XCTAssertFalse(state.isTestSweeping, "the second toggle stops the in-flight sweep")
        XCTAssertLessThan(audio.calls.count, PadLayout.padRange.count,
                          "the stopped sweep never sounds the remaining pads")
    }

    /// A pending long-press — held below the 0.6 s threshold, `recordingPad`
    /// still nil — also refuses the sweep: the next tick arms the gesture, and
    /// a sweep started inside the candidate window would keep playing pads
    /// into the open mic. (A guard that checked only `recordingPad` would
    /// start the sweep here: the spin lets the wrongly-started task raise its
    /// flag, failing the assertion.)
    func testToggleTestSweepIsIgnoredWhileLongPressIsPending() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: ArmedTestMic(),
                                  testSweepInterval: 0.001)
        clock.time = 0
        await state.recordPress(pad: 3)
        XCTAssertNil(state.recordingPad, "the press is pending, not yet armed")

        state.toggleTestSweep()

        // Give a wrongly-started sweep task a chance to raise its flag.
        await spinUntil { state.isTestSweeping }
        XCTAssertFalse(state.isTestSweeping, "a pending long-press refuses the sweep")
        XCTAssertTrue(audio.calls.isEmpty, "the refused sweep never sounds a pad")

        // The gesture still arms normally on the threshold tick.
        clock.time = RecordingSession.longPressThreshold
        await state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 3, "the long-press threshold arms the recording")
        XCTAssertFalse(state.isTestSweeping, "the refused sweep never started")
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
        await spinUntil { !audio.calls.isEmpty }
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

    /// `stopTestSweep()` on a running sweep ends it: this is the exact
    /// method the `.background` scene transition calls (the `SweepStop`
    /// modifier in DrumPadApp.swift), so the test pins that wiring's effect.
    /// With a 1 s interval the sweep parks in its first inter-pad sleep after
    /// playing pad 0; `stopTestSweep()` there completes the sweep, clears the
    /// flag, and leaves fewer than 16 calls. (A `stopTestSweep()` that failed
    /// to cancel the registered task would leave the flag set and the count
    /// growing toward 16; a sweep started via `runTestSweep()` directly
    /// would never register `testSweepTask`, so this goes through
    /// `toggleTestSweep()`.)
    func testStopTestSweepEndsAnInFlightSweep() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, testSweepInterval: 1.0)

        state.toggleTestSweep()
        // Let the sweep play its first pad, then park in its 1 s sleep.
        await spinUntil { !audio.calls.isEmpty }
        XCTAssertFalse(audio.calls.isEmpty, "the sweep never played its first pad")

        state.stopTestSweep()

        // The cancelled sweep finishes on its own; its defer clears the flag.
        await spinUntil { !state.isTestSweeping }
        XCTAssertFalse(state.isTestSweeping, "a stopped sweep clears the flag")
        XCTAssertLessThan(audio.calls.count, PadLayout.padRange.count,
                          "the stop ends the sweep between pads, not after all 16")
    }

    /// A record press ends an in-flight sweep: with a 1 s interval the sweep
    /// parks in its first inter-pad sleep after playing pad 0; `recordPress`
    /// cancels it through `stopTestSweep()` before arming the gesture (the
    /// `ArmedTestMic` pattern), so the gesture arms, the flag clears, and the
    /// remaining pads never sound. (A missing `stopTestSweep()` call would
    /// leave the flag set with the call count growing toward 16; a
    /// `stopTestSweep()` placed before the `learningPad` guard would also
    /// end the sweep from a press refused in learn mode.)
    func testRecordPressEndsAnInFlightSweep() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: ArmedTestMic(),
                                  testSweepInterval: 1.0)

        state.toggleTestSweep()
        await spinUntil { !audio.calls.isEmpty }
        XCTAssertFalse(audio.calls.isEmpty, "the sweep never played its first pad")

        clock.time = 0
        await state.recordPress(pad: 3)
        clock.time = RecordingSession.longPressThreshold
        await state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 3, "the record press arms the gesture")

        await spinUntil { !state.isTestSweeping }
        XCTAssertFalse(state.isTestSweeping, "the record press ends the in-flight sweep")
        XCTAssertLessThan(audio.calls.count, PadLayout.padRange.count,
                          "the ended sweep never sounds the remaining pads")
    }

    /// Yield until `done()` holds or the spin budget runs out. Waiting for
    /// real async settling — the sweep parking in its inter-pad sleep, a
    /// stopped sweep's defer clearing its flag — has no expectation to await,
    /// so these tests poll; the budget is the flake guard: if the condition
    /// never arrives the loop stops and the caller's assertion fails instead
    /// of the suite hanging. Used by every in-flight-sweep test in this file.
    private func spinUntil(_ done: () -> Bool, budget: Int = 10_000) async {
        var spins = 0
        while !done() && spins < budget {
            await Task.yield()
            spins += 1
        }
    }
}
