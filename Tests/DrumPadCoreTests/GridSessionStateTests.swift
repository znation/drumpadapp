// GridSessionStateTests.swift — Tests for the grid flash state
// (GridSessionState), including time-injected expiry.

import XCTest
@testable import DrumPadCore

final class GridSessionStateTests: XCTestCase {

    // MARK: - GridSessionState

    func testFlashAndUnflash() {
        let state = GridSessionState()
        state.flash(pad: 3)
        XCTAssertTrue(state.isFlashing(pad: 3))
        XCTAssertEqual(state.allFlashing(), [3])

        state.unflash(pad: 3)
        XCTAssertFalse(state.isFlashing(pad: 3))
        XCTAssertEqual(state.allFlashing(), [])
    }

    func testFlashAlreadyFlashingPad() {
        let state = GridSessionState()
        state.flash(pad: 5)
        state.flash(pad: 5)
        XCTAssertEqual(state.allFlashing(), [5])
    }

    func testUnflashNeverFlashedPad() {
        let state = GridSessionState()
        state.flash(pad: 1)
        state.unflash(pad: 15)
        XCTAssertEqual(state.allFlashing(), [1])
    }

    func testFlashAcceptsBoundaryPadIndices() {
        let state = GridSessionState()
        state.flash(pad: 0)
        state.flash(pad: 15)
        XCTAssertEqual(state.allFlashing(), [0, 15])
    }


    func testAllFlashingAscendingOrder() {
        let state = GridSessionState()
        state.flash(pad: 7)
        state.flash(pad: 2)
        XCTAssertEqual(state.allFlashing(), [2, 7])
    }

    // MARK: - GridSessionState time-injected expiry

    func testFlashAtTimeExpiresAfterDefaultDurationInclusive() {
        let state = GridSessionState()
        state.flash(pad: 3, at: 1.0)
        XCTAssertTrue(state.isFlashing(pad: 3))

        // 1.1 < 1.0 + 0.2: still flashing.
        state.advance(to: 1.1)
        XCTAssertTrue(state.isFlashing(pad: 3))
        XCTAssertEqual(state.allFlashing(), [3])

        // Expiry exactly at 1.2 is inclusive.
        state.advance(to: 1.2)
        XCTAssertFalse(state.isFlashing(pad: 3))
        XCTAssertEqual(state.allFlashing(), [])
    }

    func testReflashRestartsTimer() {
        let state = GridSessionState()
        state.flash(pad: 3, at: 1.0)
        state.flash(pad: 3, at: 2.0)

        // 1.5 is past the first expiry (1.2) but before the restarted one (2.2).
        state.advance(to: 1.5)
        XCTAssertTrue(state.isFlashing(pad: 3))

        state.advance(to: 2.2)
        XCTAssertFalse(state.isFlashing(pad: 3))
    }

    func testExpiredPadsIsPureAscendingQuery() {
        let state = GridSessionState()
        state.flash(pad: 2, at: 1.0)
        state.flash(pad: 7, at: 5.0)

        // Query alone does not mutate: pad 2 still flashing afterwards.
        XCTAssertEqual(state.expiredPads(now: 1.2), [2])
        XCTAssertTrue(state.isFlashing(pad: 2))

        state.advance(to: 1.2)
        XCTAssertFalse(state.isFlashing(pad: 2))
        XCTAssertTrue(state.isFlashing(pad: 7))

        // Ascending regardless of flash order (fresh state, neither advanced away).
        let fresh = GridSessionState()
        fresh.flash(pad: 7, at: 5.0)
        fresh.flash(pad: 2, at: 1.0)
        XCTAssertEqual(fresh.expiredPads(now: 5.2), [2, 7])
    }

    func testParameterlessFlashAndUnflashStillWorkWithExpiry() {
        let state = GridSessionState()
        state.flash(pad: 4)
        XCTAssertTrue(state.isFlashing(pad: 4))

        // unflash clears a pad whose expiry lies in the future, and a later
        // advance leaves it unflashed.
        state.unflash(pad: 4)
        XCTAssertFalse(state.isFlashing(pad: 4))
        state.advance(to: 1_000)
        XCTAssertFalse(state.isFlashing(pad: 4))
    }

    func testAdvanceClearsManyExpiriesAndKeepsUnexpiredPads() {
        let state = GridSessionState()
        state.flash(pad: 1, at: 0.0)
        state.flash(pad: 9, at: 0.5)
        state.flash(pad: 15, at: 10.0)

        state.advance(to: 6.0)
        XCTAssertEqual(state.allFlashing(), [15])

        // Nothing more to clear at 6.0's granularity is a no-op check: an
        // advance that expires nothing leaves state untouched.
        state.advance(to: 7.0)
        XCTAssertEqual(state.allFlashing(), [15])
    }

    // MARK: - GridSessionState unflashAll (disconnect panic)

    func testUnflashAllEmptiesGridAndDropsExpiries() {
        let state = GridSessionState()
        state.flash(pad: 3, at: 1.0)
        state.flash(pad: 8, at: 1.0)
        XCTAssertEqual(state.allFlashing(), [3, 8])

        state.unflashAll()
        XCTAssertEqual(state.allFlashing(), [])
        XCTAssertFalse(state.isFlashing(pad: 3))
        XCTAssertFalse(state.isFlashing(pad: 8))

        // Expiry records were dropped: a far-future advance is a no-op and
        // cannot re-flash or resurrect anything.
        state.advance(to: 1_000)
        XCTAssertEqual(state.allFlashing(), [])
        XCTAssertEqual(state.expiredPads(now: 1_000), [])

        // A no-op when already empty.
        state.unflashAll()
        XCTAssertEqual(state.allFlashing(), [])
    }
}
