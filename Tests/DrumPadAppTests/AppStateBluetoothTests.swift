// AppStateBluetoothTests.swift — Pins the Bluetooth blocker pass-through:
// `AppState.bluetoothBlocker` reads the injected provider live, unchanged,
// for nil / `.denied` / `.poweredOff`, and the default provider reports no
// blocker so every existing test stays green. The row's wording is pinned in
// `GrownUpsSheetWordingTests`; the render gate (disconnected-only) is pure
// view wiring in `GrownUpsSheet` (no host-side SwiftUI tests exist).

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

/// Fake Bluetooth status: reports whatever the test seeds.
private struct FakeBluetoothStatusProvider: BluetoothStatusProvider {
    let blocker: BluetoothBlocker?
}

@MainActor
final class AppStateBluetoothTests: XCTestCase {
    /// The blocker passes through `AppState.bluetoothBlocker` unchanged for
    /// a fake provider: nil, `.denied`, and `.poweredOff` all read back
    /// exactly as seeded (the read is live at render — no mirror, no sync).
    func testBluetoothBlockerPassesThroughProvider() throws {
        let state = try AppState(sampleRate: 48_000,
                                 bluetooth: FakeBluetoothStatusProvider(blocker: nil))
        XCTAssertNil(state.bluetoothBlocker)

        let denied = try AppState(sampleRate: 48_000,
                                  bluetooth: FakeBluetoothStatusProvider(blocker: .denied))
        XCTAssertEqual(denied.bluetoothBlocker, .denied)

        let poweredOff = try AppState(sampleRate: 48_000,
                                      bluetooth: FakeBluetoothStatusProvider(blocker: .poweredOff))
        XCTAssertEqual(poweredOff.bluetoothBlocker, .poweredOff)
    }

    /// The initializer's default provider keeps the Connection section quiet:
    /// no blocker, so the sheet renders only its existing rows (tests and
    /// previews never touch CoreBluetooth).
    func testDefaultBluetoothProviderReportsNoBlocker() throws {
        let state = try AppState(sampleRate: 48_000)
        XCTAssertNil(state.bluetoothBlocker)
    }
}
