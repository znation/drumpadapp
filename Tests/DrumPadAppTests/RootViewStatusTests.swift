// RootViewStatusTests.swift — pins the top-bar status wording exposed by
// RootView's pure static formatters: the combined status line and the
// connection dot's accessibility label. A drift (a swapped
// "Ready"/"Listening for pads…" arm, a dropped dot label) would ship
// silently; these tests are the pin.
import XCTest
@testable import DrumPadApp

final class RootViewStatusTests: XCTestCase {
    func testStatusTextConnectedMapped() {
        XCTAssertEqual(RootView.statusText(connection: .connected, isMapped: true),
                       "Connected — Ready")
    }

    func testStatusTextConnectedUnmapped() {
        XCTAssertEqual(RootView.statusText(connection: .connected, isMapped: false),
                       "Connected — Listening for pads…")
    }

    func testStatusTextDisconnectedMapped() {
        XCTAssertEqual(RootView.statusText(connection: .disconnected, isMapped: true),
                       "Disconnected — Ready")
    }

    func testStatusTextDisconnectedUnmapped() {
        XCTAssertEqual(RootView.statusText(connection: .disconnected, isMapped: false),
                       "Disconnected — Listening for pads…")
    }

    func testDotLabelConnected() {
        XCTAssertEqual(RootView.connectionDotLabel(connection: .connected),
                       "Controller connected")
    }

    func testDotLabelDisconnected() {
        XCTAssertEqual(RootView.connectionDotLabel(connection: .disconnected),
                       "Controller disconnected")
    }
}
