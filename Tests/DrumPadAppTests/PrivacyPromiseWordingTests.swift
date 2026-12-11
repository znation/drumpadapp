// PrivacyPromiseWordingTests.swift — Pins the app's privacy and hardware
// promises in user-facing wording: the mic pre-prompt alert, the
// "How to connect" help lines, and the grown-ups sheet's memory-only
// read-out. Same static-formatter precedent as `RootViewStatusTests` and
// `GrownUpsSheetWordingTests`: the strings live in pure statics on the
// views, so a wording edit that quietly weakens a promise fails here with
// a message naming the promise it protects.

import XCTest
@testable import DrumPadApp

final class PrivacyPromiseWordingTests: XCTestCase {
    /// The mic pre-prompt must keep promising that nothing is saved or
    /// shared — dropping "Nothing is saved or shared." would weaken the
    /// app's privacy promise silently.
    func testMicPromptMessageKeepsNothingSavedOrSharedPromise() {
        XCTAssertEqual(
            RootView.micPromptMessage,
            "Hold a pad down for a moment to record its sound; release keeps the new sound. DrumPad records only to replace a pad's sound. Nothing is saved or shared.",
            "Promise weakened: the mic pre-prompt must state that nothing is saved or shared.")
        XCTAssertEqual(RootView.micPromptTitle, "Record from the microphone?",
            "The mic pre-prompt's title changed; verify the privacy wording is still intact.")
    }

    /// The connection-help sheet must keep the Settings-level-pairing
    /// warning — softening "not in iOS Settings" would send grown-ups down
    /// the pairing path known to break the app connection.
    func testConnectionHelpKeepsSettingsPairingWarning() {
        XCTAssertEqual(HowToConnectView.helpTitle, "How to connect",
            "The connection-help title changed.")
        XCTAssertEqual(
            HowToConnectView.stepBluetoothPairing,
            "1. With Bluetooth on, pair your SMC-PAD from inside DrumPad — never pair it in iOS Settings.",
            "Promise weakened: pairing must say 'from inside DrumPad' and 'never pair it in iOS Settings'.")
        XCTAssertEqual(
            HowToConnectView.stepSettingsRecovery,
            "2. If a connection fails, forget/unpair the SMC-PAD in iOS Settings first, then pair again inside the app.",
            "The recovery step changed; verify the unpair-in-Settings guidance is intact.")
        XCTAssertEqual(
            HowToConnectView.stepUSBFallback,
            "3. No Bluetooth? Plug the SMC-PAD in over USB-C — it works with no setup.",
            "The USB-C fallback promise changed; it must say 'works with no setup'.")
    }

    /// The grown-ups sheet must keep the memory-only read-out — removing it
    /// (or dropping "vanish when the app restarts") would hide the promise
    /// that recordings vanish on relaunch.
    func testMemoryOnlyPromiseStaysInGrownUpsSheet() {
        XCTAssertEqual(
            GrownUpsSheet.memoryOnlyLine,
            "DrumPad — recordings stay in memory and vanish when the app restarts.",
            "Promise weakened: the About section must say recordings stay in memory and vanish on restart.")
        XCTAssertEqual(GrownUpsSheet.emptyActivityRow, "No MIDI events yet.",
            "The empty activity read-out changed.")
    }
}
