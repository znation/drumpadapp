// RootViewStatusTests.swift — pins the top-bar status wording exposed by
// RootView's pure static formatters: the combined status line and the
// connection dot's accessibility label. A drift (a swapped
// "Ready"/"Listening for pads…" arm, a dropped dot label, a lost progress
// count) would ship silently; these tests are the pin.
import XCTest
@testable import DrumPadApp

@MainActor
final class RootViewStatusTests: XCTestCase {
    func testDegradedAudioNoteOnlyWhenDegraded() {
        // The degraded-launch note (BUGS.md, found 2026-12-11): the exact
        // wording is the user's only signal that a broken audio stack is not
        // a muted one, so it is pinned here like the other status strings.
        XCTAssertEqual(RootView.degradedAudioNote(audioDegraded: true),
                       "Audio unavailable — pads are silent; retrying on the next foreground return")
        XCTAssertNil(RootView.degradedAudioNote(audioDegraded: false))
    }

    func testStatusTextConnectedMapped() {
        // Mapped: "Ready", count unused — even a non-zero count changes nothing.
        XCTAssertEqual(RootView.statusText(connection: .connected, isMapped: true, observedCount: 16),
                       "Connected — Ready")
        XCTAssertEqual(RootView.statusText(connection: .connected, isMapped: true, observedCount: 0),
                       "Connected — Ready")
    }

    func testStatusTextConnectedUnmapped() {
        XCTAssertEqual(RootView.statusText(connection: .connected, isMapped: false, observedCount: 3),
                       "Connected — Listening for pads… 3/16")
        XCTAssertEqual(RootView.statusText(connection: .connected, isMapped: false, observedCount: 0),
                       "Connected — Listening for pads… 0/16")
    }

    func testStatusTextDisconnectedMapped() {
        XCTAssertEqual(RootView.statusText(connection: .disconnected, isMapped: true, observedCount: 5),
                       "Disconnected — Ready")
    }

    func testStatusTextDisconnectedUnmapped() {
        // The disconnected-unmapped arm shows the count too.
        XCTAssertEqual(RootView.statusText(connection: .disconnected, isMapped: false, observedCount: 7),
                       "Disconnected — Listening for pads… 7/16")
        XCTAssertEqual(RootView.statusText(connection: .disconnected, isMapped: false, observedCount: 0),
                       "Disconnected — Listening for pads… 0/16")
    }

    func testBluetoothBlockerNoteDeniedAndPoweredOff() {
        // The main-screen blocker note reuses the sheet row's first sentences
        // verbatim, minus the "close and reopen this sheet" clause.
        XCTAssertEqual(RootView.bluetoothBlockerNote(connection: .disconnected, blocker: .denied),
                       "Bluetooth is off for DrumPad. Turn it on in the Settings "
                       + "app (Settings → DrumPad).")
        XCTAssertEqual(RootView.bluetoothBlockerNote(connection: .disconnected, blocker: .poweredOff),
                       "Bluetooth is off on this iPad. Turn Bluetooth on.")
    }

    func testBluetoothBlockerNoteAbsentWhileConnectedOrNoBlocker() {
        // A connected session is never second-guessed, same contract as the
        // sheet row; no reported blocker renders nothing.
        XCTAssertNil(RootView.bluetoothBlockerNote(connection: .connected, blocker: .denied))
        XCTAssertNil(RootView.bluetoothBlockerNote(connection: .connected, blocker: .poweredOff))
        XCTAssertNil(RootView.bluetoothBlockerNote(connection: .disconnected, blocker: nil))
        XCTAssertNil(RootView.bluetoothBlockerNote(connection: .connected, blocker: nil))
    }

    func testMIDIStartFailedNote() {
        // A refused MIDI start (onStartFailure raises the flag) gets a
        // main-screen explanation: the exact wording names the failure and
        // the automatic retry. A formatter with swapped branches, or one
        // returning the sheet's wording, fails here; a clear flag (retry
        // succeeded) must render nothing.
        XCTAssertEqual(RootView.midiStartFailedNote(midiStartFailed: true),
                       "Could not start MIDI — no controller can connect; retrying on the next foreground return")
        XCTAssertNil(RootView.midiStartFailedNote(midiStartFailed: false))
    }

    func testDotLabelConnected() {
        XCTAssertEqual(RootView.connectionDotLabel(connection: .connected),
                       "Controller connected")
    }

    func testDotLabelDisconnected() {
        XCTAssertEqual(RootView.connectionDotLabel(connection: .disconnected),
                       "Controller disconnected")
    }

    func testPadLabelMatchesVisibleNumberOverlay() {
        // The pad label is 1-based and must match the visible "\(index + 1)"
        // overlay; an off-by-one would desynchronize VoiceOver from the grid.
        // Both ends pinned so a reversal cannot pass either way.
        XCTAssertEqual(RootView.padAccessibilityLabel(pad: 0, recorded: false), "Pad 1")
        XCTAssertEqual(RootView.padAccessibilityLabel(pad: 15, recorded: false), "Pad 16")
        // Recorded-state clause: a pad holding a session recording reads
        // "Pad N, recorded"; a kit-sound pad keeps the identity-only label.
        // The exact wording is the contract — VoiceOver reads it verbatim.
        XCTAssertEqual(RootView.padAccessibilityLabel(pad: 2, recorded: true), "Pad 3, recorded")
        XCTAssertEqual(RootView.padAccessibilityLabel(pad: 2, recorded: false), "Pad 3")
    }

    func testPadRecordActionNameFollowsRecordingState() {
        // The pad's named VoiceOver rotor action arms recording when idle and
        // stops it when a recording is in flight; a swapped branch would make
        // "Record" end a recording or "Stop recording" start a new one.
        XCTAssertEqual(RootView.padRecordActionName(recording: false), "Record")
        XCTAssertEqual(RootView.padRecordActionName(recording: true), "Stop recording")
    }

    func testPadFillRoleRecordingWinsOverFlashing() {
        // A pre-record strike flash still active when the record gesture
        // arms: the pad turns red immediately, not accent. Recording wins
        // over flashing, kit presence, and everything else.
        XCTAssertEqual(RootView.padFillRole(recording: true, flashing: true, hasKitSound: true),
                       .recording)
        XCTAssertEqual(RootView.padFillRole(recording: true, flashing: false, hasKitSound: true),
                       .recording)
        XCTAssertEqual(RootView.padFillRole(recording: true, flashing: false, hasKitSound: false),
                       .recording)
    }

    func testPadFillRoleFlashingWithoutRecording() {
        // Flashing alone shows the accent color, kit presence irrelevant.
        XCTAssertEqual(RootView.padFillRole(recording: false, flashing: true, hasKitSound: true),
                       .flashing)
        XCTAssertEqual(RootView.padFillRole(recording: false, flashing: true, hasKitSound: false),
                       .flashing)
    }

    func testPadFillRoleKitColorVersusNoKitFallback() {
        // Idle pad: the kit sound's hue when a kit sound exists, the dim
        // gray defensive fallback when it does not — a swapped branch here
        // would either swallow a kit pad or light a soundless pad.
        XCTAssertEqual(RootView.padFillRole(recording: false, flashing: false, hasKitSound: true),
                       .kitColor)
        XCTAssertEqual(RootView.padFillRole(recording: false, flashing: false, hasKitSound: false),
                       .noKitSound)
    }

    func testFlashSwellHonorsReduceMotion() {
        // Motion allowed: the default swell. Reduce Motion: no scale or
        // brightness change — a swapped branch here would re-enable the
        // vestibular motion the setting exists to suppress.
        let animated = RootView.flashSwell(reduceMotion: false)
        XCTAssertEqual(animated.scale, 1.05)
        XCTAssertEqual(animated.brightness, 0.12)
        let still = RootView.flashSwell(reduceMotion: true)
        XCTAssertEqual(still.scale, 1.0)
        XCTAssertEqual(still.brightness, 0.0)
    }

    func testConnectionHelpShowsOnlyWhileDisconnected() {
        // The main screen's "How to connect" button exists so a parent
        // mid-setup can reach the pairing steps without the ⚙️ sheet, and
        // must vanish once connected (§10's minimal playing surface).
        // A swapped branch would ship a button that never appears when
        // needed, or one that lingers over the playing surface.
        XCTAssertTrue(RootView.showsConnectionHelp(connection: .disconnected),
                      "the connect help must be offered while no pads are connected")
        XCTAssertFalse(RootView.showsConnectionHelp(connection: .connected),
                       "the connect help must disappear once a pad is connected")
    }
}
