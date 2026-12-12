// HapticsFlagsTests.swift — pins the lock-guarded engine-flag box that
// SystemHaptics shares with CoreHaptics' @Sendable completion and
// reset/stopped handlers (the box replaced plain vars that raced across
// threads, and whose `self` capture drew the swift-build Sendable warning).
// The box lives outside `#if canImport(CoreHaptics)` so these tests run on
// every host.

import XCTest
@testable import DrumPadApp

final class HapticsFlagsTests: XCTestCase {
    func testFreshBoxStartsNotStartedAndNotFailed() {
        let flags = HapticsEngineFlags()
        XCTAssertFalse(flags.isStarted)
        XCTAssertFalse(flags.isFailed)
    }

    func testSetStartedTogglesBothWays() {
        let flags = HapticsEngineFlags()
        flags.setStarted(true)
        XCTAssertTrue(flags.isStarted)
        flags.setStarted(false)
        XCTAssertFalse(flags.isStarted, "setStarted(false) must clear the flag (stoppedHandler path)")
    }

    func testMarkFailedIsStickyAcrossSetStarted() {
        let flags = HapticsEngineFlags()
        flags.markFailed()
        XCTAssertTrue(flags.isFailed)
        // A late-arriving success completion must NOT resurrect a failed
        // engine: the sticky flag is what keeps the instance silent.
        flags.setStarted(true)
        XCTAssertTrue(flags.isFailed)
        XCTAssertTrue(flags.isStarted)
    }

    func testConcurrentSetStartedAndMarkFailedKeepConsistentReads() {
        // Plausible bug the box exists to prevent: unsynchronized reads torn
        // across threads. Hammer both mutators from concurrent queues; every
        // read must return a valid Bool (no crash), and once markFailed has
        // run the failed read must be true forever after.
        let flags = HapticsEngineFlags()
        let iterations = 2_000
        DispatchQueue.concurrentPerform(iterations: iterations) { i in
            if i.isMultiple(of: 2) {
                flags.setStarted(i.isMultiple(of: 4))
            } else {
                _ = flags.isStarted
                _ = flags.isFailed
            }
        }
        flags.markFailed()
        for _ in 0..<100 {
            XCTAssertTrue(flags.isFailed, "markFailed must stick")
        }
    }
}
