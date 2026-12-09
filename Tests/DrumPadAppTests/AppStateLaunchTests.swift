// AppStateLaunchTests.swift — Tests for the app entry's launch factory
// (DrumPadApp.swift). Its contract: construction failures (an out-of-range
// sample rate, an invalid kit) are captured as `.failure` values the error
// view can render, never a trap at launch.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateLaunchTests: XCTestCase {

    func testLaunchCapturesOutOfRangeSampleRateAsFailure() {
        // 0 is below VoicePool.minSampleRate. The default kit validates
        // first, so the surfaced error is the pool's — documented as
        // "throws before anything is constructed, never trapping".
        let launch = AppStateLaunch(sampleRate: 0)
        guard case .failure(let error) = launch.result else {
            return XCTFail("expected .failure for sample rate 0, got \(launch.result)")
        }
        XCTAssertEqual(error as? VoicePoolError, .sampleRateOutOfRange(0))
    }

    func testLaunchCapturesInvalidKitAsFailure() {
        // The default kit plus one bad key: a full mapping with one
        // out-of-range key must throw .padOutOfRange(16), not .incomplete
        // (the key check runs before the completeness check).
        let badKit = KitAssignment.defaultKit.mapping.merging([16: .kick]) { _, new in new }
        let launch = AppStateLaunch(kitAssignment: badKit)
        guard case .failure(let error) = launch.result else {
            return XCTFail("expected .failure for a kit with pad key 16, got \(launch.result)")
        }
        guard case KitAssignmentError.padOutOfRange(16) = error else {
            return XCTFail("expected padOutOfRange(16), got \(error)")
        }
    }

    // No success-path test here: `AppState.launch` starts a real
    // AVAudioEngine, and the suite's precedent (AppStateTests'
    // testAudioPlaybackPreloadsAndPlaysWithoutHardware) exercises the
    // audio graph without calling start(). The failure paths above throw
    // before any audio object is constructed, so they are deterministic.
}
