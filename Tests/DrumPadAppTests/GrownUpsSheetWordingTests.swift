// GrownUpsSheetWordingTests.swift — Pins the grown-ups sheet's inline
// row wordings that live in the view body (unreachable from state-level
// tests): the Remap row's title toggle and the Connection section's
// read-out. Same static-formatter precedent as `GrownUpsSheet.activityRow`
// (MIDIActivityLogTests) and `GrownUpsSheet.recordedPadsRow`
// (AppStateRecordTests); the long-press gating itself is device-verified.

import XCTest
@testable import DrumPadApp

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
}
