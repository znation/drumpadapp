// AppStateTests.swift — Acceptance tests for the app-target state bridge
// (plan part 1/5): discovery feeds, mapped strikes, flash expiry via the
// injected clock, and the throwing initializer's error path.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateTests: XCTestCase {
    /// Controllable clock so flash expiry is deterministic.
    private final class Clock {
        var time: Double = 0
    }

    private func makeState(clock: Clock, sampleRate: Double = 48_000) throws -> AppState {
        try AppState(sampleRate: sampleRate, now: { clock.time })
    }

    /// Feeds notes 1…16 (velocity 100) to complete discovery.
    private func discover(with state: AppState) {
        for note in 1...16 {
            XCTAssertNil(state.feed(note: note, velocity: 100),
                         "note \(note) is a discovery feed and must return nil")
        }
    }

    func testFreshStateReportsDisconnectedAndNotMapped() throws {
        let state = try makeState(clock: Clock())
        XCTAssertFalse(state.isMapped)
        XCTAssertEqual(state.connectionStatus, .disconnected)
        XCTAssertTrue(state.flashingPads.isEmpty)
    }

    func testDiscoveryFeedsReturnNilThenMapAndConnect() throws {
        let state = try makeState(clock: Clock())
        discover(with: state)
        XCTAssertTrue(state.isMapped)
        XCTAssertEqual(state.connectionStatus, .connected)

        // A following strike of an already-mapped note (note 1, the
        // smallest distinct note) lands on pad 0.
        let outcome = state.feed(note: 1, velocity: 100)
        XCTAssertEqual(outcome?.pad, 0)
        XCTAssertEqual(outcome?.note, 1)
    }

    func testStrikeFlashesFifthPadAndExpiryClearsIt() throws {
        let clock = Clock()
        let state = try makeState(clock: clock)
        discover(with: state)

        // Ascending sort: note 5 is the fifth distinct note → pad 4.
        let outcome = state.feed(note: 5, velocity: 100)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertTrue(state.flashingPads.contains(4))

        // Past the 0.2 s default flash duration, expiry clears pad 4.
        clock.time = GridSessionState.defaultFlashDurationSeconds + 0.001
        state.tickFlashExpiry()
        XCTAssertFalse(state.flashingPads.contains(4))
    }

    func testInitThrowsOnOutOfRangeSampleRate() {
        // 0 is below VoicePool.minSampleRate: the throwing initializer
        // surfaces the error instead of trapping.
        XCTAssertThrowsError(try AppState(sampleRate: 0))
    }
}
