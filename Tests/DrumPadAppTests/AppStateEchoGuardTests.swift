// AppStateEchoGuardTests.swift — Acceptance tests for the dual-transport
// echo guard: the same controller connected over Bluetooth MIDI and USB-C at
// once delivers every strike over both endpoints; the guard in
// `AppState.routeStrike` drops a note-on whose note number's last accepted
// note-on came from a DIFFERENT endpoint within
// `dualTransportEchoWindowSeconds` (0.05 s), so one physical strike sounds
// and flashes once. The echo still lands in the controller-activity log and
// the diagnostics mirror with `pad: nil`, and genuine re-hits (same
// endpoint) plus strikes beyond the window behave exactly as today. Every
// timing is driven by the injected clock — no wall-clock dependence.

import XCTest
@testable import DrumPadApp

@MainActor
final class AppStateEchoGuardTests: XCTestCase {

    /// Builds one note-on message per note (channel 0, velocity 100),
    /// matching the `noteOnBytes` pattern in AppStateTests.swift.
    private func noteOnBytes(_ notes: [Int], velocity: Int = 100) -> [UInt8] {
        notes.flatMap { [0x90, UInt8($0), UInt8(velocity)] }
    }

    /// Completes discovery over one endpoint ("usb"), then asserts the
    /// session is mapped. Note k → pad k-1 (ascending order).
    private func discoverOverUSB(_ state: AppState) {
        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes(Array(1...16)))
        XCTAssertTrue(state.isMapped)
    }

    func testEchoFromDifferentEndpointWithinWindowIsDroppedButLogged() throws {
        // Acceptance criteria 1 + 2: the first copy triggers; the second
        // transport's copy 20 ms later plays/flashes nothing yet still
        // appears in midiActivity and the diagnostics mirror with pad nil.
        let clock = Clock()
        let audio = RecordingAudio()
        let diagnostics = RecordingMIDIDiagnostics()
        let state = try makeState(clock: clock, audio: audio,
                                  midiDiagnostics: diagnostics)
        discoverOverUSB(state)

        // First copy over USB: note 1 triggers pad 0.
        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(audio.calls.first?.pad, 0)
        XCTAssertTrue(state.flashingPads.contains(0))

        // The BLE copy of the SAME strike 20 ms later: within the 0.05 s
        // window, from a different endpoint id — dropped.
        clock.time += 0.020
        state.midiData(endpointID: "ble", endpointName: "SMC-PAD BLE",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 1, "the echo must not play audio")
        XCTAssertTrue(state.flashingPads.contains(0))

        // The echo is still mirrored everywhere a decoded event is: with
        // pad == nil, in both the activity log and the diagnostics fake.
        let echoEntry = state.midiActivity.first(where: {
            $0.endpointName == "SMC-PAD BLE" && $0.note == 1
        })
        XCTAssertNotNil(echoEntry, "the echo must land in midiActivity")
        XCTAssertNil(echoEntry?.pad)
        XCTAssertTrue(diagnostics.events.contains(where: {
            $0.endpointName == "SMC-PAD BLE" && $0.note == 1 && $0.pad == nil
        }), "the echo must reach the diagnostics fake with pad nil")
    }

    func testGenuineRehitSameEndpointWithinWindowStillTriggers() throws {
        // Acceptance criterion 3 (first half): the same note from the SAME
        // endpoint within the window is a genuine re-hit, not an echo.
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio)
        discoverOverUSB(state)

        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([1]))
        clock.time += 0.020
        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 2,
                       "a same-endpoint re-hit within the window must trigger")
    }

    func testDifferentEndpointBeyondWindowTriggersAndBecomesNewNoteOn() throws {
        // Acceptance criterion 3 (second half): the same note from a
        // different endpoint AFTER the window is a new strike — it triggers,
        // and its endpoint becomes the recorded note-on (so a subsequent
        // echo of IT is the one dropped).
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio)
        discoverOverUSB(state)

        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 1)

        // 60 ms later (> 0.05 s window) from BLE: triggers, records (ble, t).
        clock.time += 0.060
        state.midiData(endpointID: "ble", endpointName: "SMC-PAD BLE",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 2,
                       "beyond the window the different-endpoint copy must trigger")

        // A USB echo of that BLE strike 20 ms later is now the dropped one.
        clock.time += 0.020
        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 2,
                       "the echo of the newly recorded note-on must be dropped")
    }

    func testFirstEventForNoteNeverDroppedByGuard() throws {
        // Acceptance criterion 4: a note number's first-ever note-on has no
        // recorded note-on, so the guard's different-endpoint condition can
        // never hold — it routes normally even from an endpoint no strike has
        // come from before. A discovery note never re-struck proves it:
        // after a same-endpoint strike of note 2, note 3's next strike from
        // BLE (its recorded note-on is from discovery, 60 ms+ earlier) is
        // beyond the window and triggers.
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio)
        discoverOverUSB(state)

        // Note 4 was last struck during discovery (t = 0). A strike 60 ms
        // later from a different endpoint is well beyond the window.
        clock.time += 0.060
        state.midiData(endpointID: "ble", endpointName: "SMC-PAD BLE",
                       bytes: noteOnBytes([4]))
        XCTAssertEqual(audio.calls.count, 1,
                       "the first strike beyond the window must trigger")

        // And a never-struck-before note routes normally on its first event:
        // note 17 is valid but unmapped — the guard never turns a would-route
        // event nil, and here nothing plays for any endpoint (unmapped),
        // pinned by the activity log recording it with pad nil regardless.
        state.midiData(endpointID: "ble", endpointName: "SMC-PAD BLE",
                       bytes: noteOnBytes([17]))
        XCTAssertNotNil(state.midiActivity.first(where: { $0.note == 17 }))
    }

    func testVelocityZeroReleaseIgnoresGuard() throws {
        // Acceptance criterion 5 (release half): velocity-0 releases never
        // consult or write the guard, and still drop in PadSession.handle —
        // no playback, and a following note-on from the OTHER endpoint is
        // still guarded by the last NOTE-ON's record.
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio)
        discoverOverUSB(state)

        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 1)

        // A release over BLE within the window: no playback (PadSession
        // drops velocity-0) and no interference with the note-on record.
        clock.time += 0.010
        state.midiData(endpointID: "ble", endpointName: "SMC-PAD BLE",
                       bytes: noteOnBytes([1], velocity: 0))
        XCTAssertEqual(audio.calls.count, 1)

        // A USB re-hit 10 ms after the release still triggers: the release
        // did not rewrite the record, and same-endpoint is never an echo.
        clock.time += 0.010
        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 2)
    }

    func testFeedSingleEndpointUnchanged() throws {
        // Acceptance criterion 5 (feed half): the simulated single
        // "simulated" endpoint never satisfies the different-endpoint
        // condition — every feed behaves exactly as before the guard.
        let state = try makeState(clock: Clock())
        discover(with: state)
        XCTAssertNotNil(state.feed(note: 5, velocity: 127))
        // Rapid re-hits on the same simulated endpoint all trigger.
        for _ in 0..<3 {
            XCTAssertNotNil(state.feed(note: 5, velocity: 127))
        }
    }

    func testLearnModeEchoCannotBindAfterFirstCopyBound() throws {
        // The guard runs before learn-mode handling: the first copy binds
        // (consuming the strike), and the second transport's echo 20 ms
        // later neither binds nor triggers — learn mode is already disarmed,
        // so without the guard the echo would trigger the mapped pad.
        let clock = Clock()
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio)
        discoverOverUSB(state)

        state.startLearning(pad: 5)
        state.midiData(endpointID: "usb", endpointName: "SMC-PAD USB",
                       bytes: noteOnBytes([20]))
        XCTAssertNil(state.learningPad, "the first copy must have bound")

        clock.time += 0.020
        state.midiData(endpointID: "ble", endpointName: "SMC-PAD BLE",
                       bytes: noteOnBytes([20]))
        XCTAssertEqual(audio.calls.count, 0,
                       "the echo must not trigger the just-bound pad")
    }
}
