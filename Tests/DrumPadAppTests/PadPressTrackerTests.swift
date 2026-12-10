// PadPressTrackerTests.swift — pins the record-press tracker's per-pad
// ownership: a second finger's release must never end the first finger's
// still-held gesture (the fault the old shared Bool had).

import XCTest
@testable import DrumPadApp

final class PadPressTrackerTests: XCTestCase {
    func testFirstPressWinsLaterPressesAreIgnored() {
        var tracker = PadPressTracker()
        XCTAssertTrue(tracker.begin(pad: 3))
        XCTAssertEqual(tracker.pressedPad, 3)
        // Repeated change on the same pad must not re-press.
        XCTAssertFalse(tracker.begin(pad: 3))
        // A second finger on another pad must not take over.
        XCTAssertFalse(tracker.begin(pad: 7))
        XCTAssertEqual(tracker.pressedPad, 3)
    }

    func testReleaseFromAnotherPadDoesNotEndTheGesture() {
        var tracker = PadPressTracker()
        XCTAssertTrue(tracker.begin(pad: 3))
        // The fault: pad 7's finger lifts while pad 3 is still held. The old
        // shared Bool let this through, calling recordRelease() and ending
        // pad 3's recording early.
        XCTAssertFalse(tracker.end(pad: 7))
        XCTAssertEqual(tracker.pressedPad, 3,
                       "pad 3's press must survive a release from pad 7")
        // The holding pad's own release ends the gesture.
        XCTAssertTrue(tracker.end(pad: 3))
        XCTAssertNil(tracker.pressedPad)
    }

    func testReleaseWhileIdleIsIgnored() {
        var tracker = PadPressTracker()
        XCTAssertFalse(tracker.end(pad: 3))
        XCTAssertNil(tracker.pressedPad)
    }

    func testAfterReleaseAnotherPadCanPress() {
        var tracker = PadPressTracker()
        XCTAssertTrue(tracker.begin(pad: 3))
        XCTAssertTrue(tracker.end(pad: 3))
        XCTAssertTrue(tracker.begin(pad: 7))
        XCTAssertEqual(tracker.pressedPad, 7)
    }
}
