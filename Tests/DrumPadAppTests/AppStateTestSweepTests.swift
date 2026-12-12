// AppStateTestSweepTests.swift — Pins the grown-ups "Test all pads" sweep:
// the kit plays back once, in reading order, at the master volume (sound
// plus a pad flash); the sweep is ignored while a record gesture is armed or pending,
// ends
// early on cancellation, `stopTestSweep()` is a safe no-op when idle and
// ends an in-flight sweep — the call the `.background` scene transition
// makes — a second `toggleTestSweep()` ends the sweep it started, a toggle
// that lands before the first sweep task starts replaces it without
// orphaning it, a
// record press ends an in-flight sweep, and a hardware strike (through
// the simulated `feed` seam or the real CoreMIDI `midiData` seam) or an
// on-screen tap ends it too, and garbage MIDI bytes (no decoded event) never
// end it.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

/// Minimal mic that lets the record gesture arm: `start()` succeeds and
/// `stop()` returns a short buffer. The sweep tests only need
/// `recordingPad` to become non-nil — not a real capture — so the record
/// harness (AppStateRecordTestSupport.swift) does not fit here.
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
        let (_, audio, state) = try await startSweepAndPark { $0.toggleTestSweep() }

        state.toggleTestSweep()

        // The cancelled sweep finishes on its own; its defer clears the flag.
        await assertSweepEnded(state, audio,
                               flagMessage: "the second toggle stops the in-flight sweep",
                               countMessage: "the stopped sweep never sounds the remaining pads")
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
        // This test cancels the sweep's own Task, so it starts the sweep
        // through `runTestSweep()` directly and keeps the handle.
        var task: Task<Void, Never>?
        let (_, audio, state) = try await startSweepAndPark { s in
            task = Task { await s.runTestSweep() }
        }

        if let task {
            task.cancel()
            await task.value
        }

        await assertSweepEnded(state, audio,
                               flagMessage: "a cancelled sweep clears the flag",
                               countMessage: "cancellation ends the sweep between pads, not after all 16")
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
        let (_, audio, state) = try await startSweepAndPark { $0.toggleTestSweep() }

        state.stopTestSweep()

        // The cancelled sweep finishes on its own; its defer clears the flag.
        await assertSweepEnded(state, audio,
                               flagMessage: "a stopped sweep clears the flag",
                               countMessage: "the stop ends the sweep between pads, not after all 16")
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
        let (clock, audio, state) = try await startSweepAndPark(mic: ArmedTestMic()) {
            $0.toggleTestSweep()
        }

        clock.time = 0
        await state.recordPress(pad: 3)
        clock.time = RecordingSession.longPressThreshold
        await state.tickRecordGesture()
        XCTAssertEqual(state.recordingPad, 3, "the record press arms the gesture")

        await assertSweepEnded(state, audio,
                               flagMessage: "the record press ends the in-flight sweep",
                               countMessage: "the ended sweep never sounds the remaining pads")
    }

    /// A hardware strike ends an in-flight sweep: live play wins over the
    /// grown-ups diagnostic. The session maps first through 16 discovery
    /// feeds (each silent, and each one's `stopTestSweep()` a no-op while
    /// idle), then the sweep starts and parks after pad 0; the mapped feed
    /// ends the sweep, and the strike itself still sounds and flashes its
    /// own pad. (A missing `stopTestSweep()` at the top of `feed` would
    /// leave the flag set with the count growing toward 16.)
    func testHardwareStrikeEndsAnInFlightSweep() async throws {
        let (_, audio, state) = try await startSweepAndPark { s in
            // Discovery feeds 1…16 complete auto-map before the sweep
            // starts, so the ending strike routes to a real pad.
            for note in 1...16 { s.feed(note: note, velocity: 100) }
            XCTAssertTrue(s.isMapped, "16 discovery feeds complete auto-map")
            s.toggleTestSweep()
        }

        let outcome = state.feed(note: 5, velocity: 127)
        XCTAssertNotNil(outcome, "a mapped strike sounds through the normal path")

        // The ending strike still plays: its audio call is the most recent,
        // and its flash is on the grid (the injected clock never advanced,
        // so nothing expired).
        XCTAssertEqual(audio.calls.last?.pad, outcome?.pad,
                       "the strike that ended the sweep plays its own pad")
        state.tickFlashExpiry()
        XCTAssertTrue(state.flashingPads.contains(outcome?.pad ?? -1),
                      "the strike that ended the sweep flashes its own pad")

        await assertSweepEnded(state, audio,
                               flagMessage: "the hardware strike ends the in-flight sweep",
                               countMessage: "the ended sweep never sounds the remaining pads")
    }

    /// A hardware strike through the real CoreMIDI seam ends an in-flight
    /// sweep: `MIDILink.deliver` feeds decoded bytes to `midiData`, not to
    /// the simulated `feed` stand-in, so `midiData` carries the same
    /// `stopTestSweep()` call. Discovery strikes and the ending strike are
    /// both raw note-on bytes; the ending strike sounds its own pad and the
    /// sweep flag clears. (A missing `stopTestSweep()` in `midiData` would
    /// leave the flag set with the count growing toward 16 — real hardware
    /// play would keep fighting the diagnostic.)
    func testCoreMIDIStrikeEndsAnInFlightSweep() async throws {
        let (_, audio, state) = try await startSweepAndPark { s in
            // Discovery strikes 1…16 complete auto-map before the sweep
            // starts, so the ending strike routes to a real pad.
            for note in 1...16 {
                s.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                           bytes: [0x90, UInt8(note), 100])
            }
            XCTAssertTrue(s.isMapped, "16 discovery strikes complete auto-map")
            s.toggleTestSweep()
        }

        let before = audio.calls.count
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: [0x90, 5, 127])
        XCTAssertGreaterThan(audio.calls.count, before,
                             "the hardware strike sounds through the normal path")

        await assertSweepEnded(state, audio,
                               flagMessage: "the CoreMIDI strike ends the in-flight sweep",
                               countMessage: "the ended sweep never sounds the remaining pads")
    }

    /// Garbage MIDI bytes never end an in-flight sweep: `midiData`'s
    /// `stopTestSweep()` sits inside the decode loop, so only DECODED
    /// events — real strikes — end the diagnostic. A stray undefined status
    /// byte (0xF4, which resets running status and emits nothing) and a
    /// partial note message (status + note, no velocity — the parser buffers
    /// it, emitting nothing) decode to zero events and must not cancel the
    /// sweep: a Bluetooth MIDI dropout mid-message is exactly the garbage this
    /// guards. (Hoisting the call above the parse loop — or calling it once per
    /// `midiData` — would end the sweep on any garbage, the over-reach the
    /// per-event placement exists to prevent.)
    func testGarbageMIDIBytesNeverEndAnInFlightSweep() async throws {
        let (_, audio, state) = try await startSweepAndPark { $0.toggleTestSweep() }

        // Neither byte run decodes to an event: 0xF4 is a stray status byte
        // (resets running status, emits nothing), and [0x90, 5] is an
        // incomplete note message (the parser buffers it, emitting nothing).
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD", bytes: [0xF4])
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD", bytes: [0x90, 5])

        // The sweep survives: give a wrongly-ended sweep the same settle
        // window the ended-sweep tests spin, then assert its flag is still up
        // (the parked sweep's 1 s sleep has not elapsed, so a correct sweep
        // cannot have ended on its own).
        await spinUntil { !state.isTestSweeping }
        XCTAssertTrue(state.isTestSweeping,
                      "garbage bytes are not a strike: the in-flight sweep must survive them")

        // The sweep still ends normally when stopped.
        state.stopTestSweep()
        await assertSweepEnded(state, audio,
                               flagMessage: "the sweep ends normally after surviving garbage bytes",
                               countMessage: "the ended sweep never sounds the remaining pads")
    }

    /// An on-screen tap ends an in-flight sweep the same way: `strike(pad:
    /// velocity:)` — the RootView tap seam — cancels through `stopTestSweep()`
    /// at the top, the tap sounds its own pad even unmapped, and the sweep
    /// flag clears. (A missing `stopTestSweep()` at the top of `strike` would
    /// leave the flag set with the count growing toward 16.)
    func testOnScreenTapEndsAnInFlightSweep() async throws {
        let (_, audio, state) = try await startSweepAndPark { $0.toggleTestSweep() }

        let outcome = state.strike(pad: 7, velocity: 100)
        XCTAssertNotNil(outcome, "an on-screen tap always sounds")

        XCTAssertEqual(audio.calls.last?.pad, 7,
                       "the tap that ended the sweep plays its own pad")
        state.tickFlashExpiry()
        XCTAssertTrue(state.flashingPads.contains(7),
                      "the tap that ended the sweep flashes its own pad")

        await assertSweepEnded(state, audio,
                               flagMessage: "the on-screen tap ends the in-flight sweep",
                               countMessage: "the ended sweep never sounds the remaining pads")
    }

    /// A toggle that arrives before the first sweep Task's body has run
    /// replaces it instead of orphaning it: two `toggleTestSweep()` calls
    /// with no await between them (a fast double-tap, or any programmatic
    /// re-entry) leave `isTestSweeping` still false at the second call, so
    /// the old code overwrote `testSweepTask` without cancelling the Task
    /// it held — two sweeps then ran at once (every pad sounded twice and
    /// "Testing all pads" announced twice), and the orphan's handle was
    /// gone, so no later `stopTestSweep()` could end it. The replacement
    /// cancels the held Task first, and a Task cancelled before its first
    /// line is a complete no-op (the `Task.isCancelled` guard at the top of
    /// `runTestSweep`), so exactly one sweep runs and announces once.
    func testToggleBeforeFirstSweepTaskStartsReplacesItWithoutOrphaningIt() async throws {
        let clock = Clock()
        let audio = RecordingAudio()
        let announcer = RecordingAnnouncer()
        let state = try makeState(clock: clock, audio: audio, announcer: announcer,
                                  testSweepInterval: 0.001)
        // Two toggles back-to-back with no await between: neither Task's
        // body has started yet, so the flag still reads false at the second.
        state.toggleTestSweep()
        state.toggleTestSweep()

        // Let the surviving sweep finish: its defer clears the flag. The
        // spin budget is the flake guard; a wide budget because the sweep
        // sleeps 16 × 0.001 s of real time between pads.
        await spinUntil({ !state.isTestSweeping && !audio.calls.isEmpty }, budget: 500_000)
        XCTAssertFalse(state.isTestSweeping, "the surviving sweep ends")
        XCTAssertEqual(audio.calls.count, PadLayout.padRange.count,
                       "exactly one sweep runs: every pad sounds once, not twice")
        let starts = announcer.announcements.filter { $0 == AccessibilityAnnouncement.testSweepStarted }.count
        XCTAssertEqual(starts, 1, "the orphaned sweep must not announce a second start")
    }

    /// The in-flight-sweep tests' shared skeleton: builds the 1 s-interval
    /// fixture, launches the sweep through `start` (a toggle, or a
    /// `runTestSweep()` Task the test keeps), and waits until the sweep has
    /// played pad 0 and parked in its inter-pad sleep. The first-pad wait
    /// doubles as the flake guard: if the sweep never sounds pad 0, this
    /// fails instead of a later spin budget timing out. Returns the fixture
    /// so the test can end the sweep its own way and pin its own wording.
    private func startSweepAndPark(
        mic: MicCapture = UnavailableMicCapture(),
        _ start: (AppState) -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws -> (Clock, RecordingAudio, AppState) {
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic,
                                  testSweepInterval: 1.0)
        start(state)
        // Let the sweep play its first pad, then park in its 1 s sleep.
        await spinUntil { !audio.calls.isEmpty }
        XCTAssertFalse(audio.calls.isEmpty, "the sweep never played its first pad",
                       file: file, line: line)
        return (clock, audio, state)
    }

    /// The ended-sweep tests' shared tail: the sweep task has finished (its
    /// defer clears the flag) and the ended sweep never sounded the remaining
    /// pads. Each caller passes its own contract wording; the spin is a
    /// no-op when the flag already reads false (a directly-awaited Task).
    private func assertSweepEnded(
        _ state: AppState, _ audio: RecordingAudio,
        flagMessage: String, countMessage: String,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        await spinUntil { !state.isTestSweeping }
        XCTAssertFalse(state.isTestSweeping, flagMessage, file: file, line: line)
        XCTAssertLessThan(audio.calls.count, PadLayout.padRange.count,
                          countMessage, file: file, line: line)
    }

    // spinUntil lives once in AppStateTestSupport.swift (shared with the
    // record, launch, announce, and audio-session-config tests).
}
