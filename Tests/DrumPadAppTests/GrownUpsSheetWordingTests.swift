// GrownUpsSheetWordingTests.swift — Pins the grown-ups sheet's inline
// row wordings that live in the view body (unreachable from state-level
// tests): the Remap row's title toggle and the Connection section's
// read-out. Same static-formatter precedent as `GrownUpsSheet.activityRow`
// (MIDIActivityLogTests) and `GrownUpsSheet.recordedPadsRow`
// (AppStateRecordStateTests); the long-press gating itself is device-verified.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class GrownUpsSheetWordingTests: XCTestCase {
    /// The Remap row offers "Start remap" while no pad is armed and
    /// "Stop learning" while one waits for its binding note — a swapped
    /// branch would show the wrong action on the remap toggle (the title
    /// names what the row's long press will do; learning mode itself is
    /// in-memory — nothing about the toggle is persisted).
    func testRemapRowTitleTogglesWithLearningState() {
        XCTAssertEqual(GrownUpsSheet.remapRowTitle(learningPad: nil), "Start remap")
        XCTAssertEqual(GrownUpsSheet.remapRowTitle(learningPad: 0), "Stop learning")
        XCTAssertEqual(GrownUpsSheet.remapRowTitle(learningPad: 15), "Stop learning")
    }

    /// The remap row's named VoiceOver rotor action is "Stop": the
    /// wording is the sheet's contract for what the rotor entry says,
    /// pinnable like the rest of the sheet's wording (the wiring onto
    /// `LongPressRow` is view wiring, verified by reading the view).
    func testStopActionNameWording() {
        XCTAssertEqual(GrownUpsSheet.stopActionName, "Stop")
    }

    /// The Sounds row offers "Test all pads" while no sweep is running and
    /// "Stop test" while one is — a swapped branch would show the wrong
    /// action on the sweep toggle (the title names what the row's tap will
    /// do).
    func testTestSweepRowTitleTogglesWithSweepState() {
        XCTAssertEqual(GrownUpsSheet.testSweepRowTitle(isSweeping: false), "Test all pads")
        XCTAssertEqual(GrownUpsSheet.testSweepRowTitle(isSweeping: true), "Stop test")
    }

    /// The Sounds section's haptics toggle is labeled "Haptic feedback" — the
    /// wording a grown-up reads when deciding whether the pads' taps should
    /// be silent; a renamed label would orphan the setting from its row.
    func testHapticsToggleTitleIsPinned() {
        XCTAssertEqual(GrownUpsSheet.hapticsToggleTitle, "Haptic feedback")
    }

    /// The Connection row names the endpoint the app sees
    /// ("Connected controller: SMC-PAD") and falls back to the exact
    /// "No controller connected" wording when no endpoint is registered —
    /// the nil fallback is what a grown-up reads before pairing.
    func testControllerRowNamesEndpointAndFallsBackWhenNone() {
        XCTAssertEqual(GrownUpsSheet.controllerRow(name: "SMC-PAD"),
                       "Connected controller: SMC-PAD")
        XCTAssertEqual(GrownUpsSheet.controllerRow(name: nil),
                       "No controller connected")
    }

    /// The Recordings section's blocked-state row renders only for a denied
    /// microphone: the exact pinned wording for `.denied` (naming the iOS
    /// Settings fix, with no promise of an in-app re-prompt — iOS never
    /// re-prompts after a denial), and nil for `.granted` and
    /// `.notDetermined` (the pre-prompt flow owns those cases, so no row).
    /// A flipped branch would either hide the only fix from a grown-up
    /// whose child tapped "Don't Allow", or nag one who never blocked it.
    func testRecordingBlockedRowOnlyForDeniedPermission() {
        XCTAssertEqual(
            GrownUpsSheet.recordingBlockedRow(permission: .denied),
            "Recording is off — DrumPad's microphone access is blocked. "
                + "Allow Microphone for DrumPad in iOS Settings, then return to the app.")
        XCTAssertNil(GrownUpsSheet.recordingBlockedRow(permission: .granted))
        XCTAssertNil(GrownUpsSheet.recordingBlockedRow(permission: .notDetermined))
    }

    /// The Remap section's shortfall read-out: nil once the session is
    /// mapped (discovery complete — no nagging), and the exact pinned
    /// wording while unmapped, with the total derived from
    /// `PadLayout.padRange.count` so the row survives a grid-size change
    /// (a pasted literal would silently drift). A swapped branch would hide
    /// the guidance from a grown-up whose controller never completes
    /// auto-map, or keep it up after mapping finished.
    func testRemapShortfallRowOnlyWhileUnmapped() {
        let total = PadLayout.padRange.count
        XCTAssertEqual(
            GrownUpsSheet.remapShortfallRow(isMapped: false, observedCount: 3),
            "Detected 3 of \(total) pads — strike every pad on the controller, "
                + "or hold \"Start remap\" to bind pads manually.")
        XCTAssertEqual(
            GrownUpsSheet.remapShortfallRow(isMapped: false, observedCount: 0),
            "Detected 0 of \(total) pads — strike every pad on the controller, "
                + "or hold \"Start remap\" to bind pads manually.")
        XCTAssertEqual(
            GrownUpsSheet.remapShortfallRow(isMapped: false, observedCount: total - 1),
            "Detected \(total - 1) of \(total) pads — strike every pad on the controller, "
                + "or hold \"Start remap\" to bind pads manually.")
        XCTAssertNil(GrownUpsSheet.remapShortfallRow(isMapped: true, observedCount: total))
    }

    /// The Remap section's stale-remap read-out: nil while the session's
    /// remap is healthy, and the exact pinned wording — naming "Reset remap"
    /// as the recovery — once the session's flag is raised. A flipped branch
    /// would either nag a grown-up whose remap works or hide the only
    /// recovery from one whose controller switched preset or bank.
    func testStaleRemapRowOnlyWhenFlagRaised() {
        XCTAssertEqual(
            GrownUpsSheet.staleRemapRow(remapLooksStale: true),
            "Strikes aren't sounding — the remap may not match the "
                + "controller's current preset or bank. Hold \"Reset remap\" to "
                + "rebuild it, then strike every pad once.")
        XCTAssertNil(GrownUpsSheet.staleRemapRow(remapLooksStale: false))
    }

    /// The Remap section's corrupt-launch read-out: nil when the session's
    /// saved bindings loaded cleanly, and the exact pinned wording — naming
    /// "Start remap" as the recovery — once the launch flag is raised. A
    /// flipped branch would either nag a grown-up whose remap loaded or hide
    /// the only signal that manual bindings were cleared at launch.
    func testCorruptRemapRowOnlyWhenFlagRaised() {
        XCTAssertEqual(
            GrownUpsSheet.corruptRemapRow(rejectedAtLaunch: true),
            "Your saved remap was corrupted and cleared — the pads are "
                + "back on auto-map. Hold \"Start remap\" to bind pads manually.")
        XCTAssertNil(GrownUpsSheet.corruptRemapRow(rejectedAtLaunch: false))
    }

    /// The Recordings section's failed-recording read-out: nil while the
    /// last recording outcome is healthy, and the exact pinned wording once
    /// `lastCaptureFailed` is raised. A flipped branch would either nag a
    /// grown-up whose recordings took or hide the only signal that a
    /// recording silently vanished.
    func testCaptureFailedRowOnlyWhenFlagRaised() {
        XCTAssertEqual(
            GrownUpsSheet.captureFailedRow(captureFailed: true),
            "The last recording didn't take — that pad still plays its "
                + "original sound. Hold the pad again to try once more.")
        XCTAssertNil(GrownUpsSheet.captureFailedRow(captureFailed: false))
    }

    /// The Connection section's MIDI start-failure row renders only while
    /// `midiStartFailed` is raised: the exact pinned wording (naming the
    /// refusal and the automatic foreground retry), and nil otherwise. A
    /// flipped branch would either nag a grown-up whose MIDI link started
    /// or hide the only signal that CoreMIDI refused the link — the state
    /// that otherwise looks identical to "no controller around".
    func testMIDIStartFailedRowOnlyWhenFlagRaised() {
        XCTAssertEqual(
            GrownUpsSheet.midiStartFailedRow(midiStartFailed: true),
            "DrumPad could not start its MIDI system, so no controller "
                + "can connect. DrumPad retries on the next foreground return.")
        XCTAssertNil(GrownUpsSheet.midiStartFailedRow(midiStartFailed: false))
    }

    /// The Connection section's Bluetooth blocker row renders only on the
    /// two definitive negatives: the exact pinned wording for `.denied`
    /// (naming the Settings-app fix) and `.poweredOff` (naming the device
    /// radio), and nil for no blocker. A flipped branch would either nag a
    /// grown-up whose Bluetooth is fine or hide the only fix from one whose
    /// Bluetooth is denied or off.
    func testBluetoothBlockerRowOnlyForDenialOrPowerOff() {
        XCTAssertEqual(
            GrownUpsSheet.bluetoothBlockerRow(.denied),
            "Bluetooth is off for DrumPad. Turn it on in the Settings "
                + "app (Settings → DrumPad), then close and reopen this sheet.")
        XCTAssertEqual(
            GrownUpsSheet.bluetoothBlockerRow(.poweredOff),
            "Bluetooth is off on this iPad. Turn Bluetooth on, then "
                + "close and reopen this sheet.")
        XCTAssertNil(GrownUpsSheet.bluetoothBlockerRow(nil))
    }

    /// The About section's audio latency row renders only for a positive
    /// millisecond value: the exact pinned wording for 12, nil for no
    /// measurement and for 0. The wording is the contract — a units slip
    /// (seconds rendered as milliseconds) or a dropped zero guard would show
    /// a misleading number or a nonsense "Audio latency: 0 ms" row.
    func testLatencyRowOnlyForPositiveMilliseconds() {
        XCTAssertEqual(GrownUpsSheet.latencyRow(12), "Audio latency: 12 ms")
        XCTAssertNil(GrownUpsSheet.latencyRow(nil))
        XCTAssertNil(GrownUpsSheet.latencyRow(0))
    }
}
