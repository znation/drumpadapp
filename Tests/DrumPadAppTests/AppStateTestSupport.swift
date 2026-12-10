// AppStateTestSupport.swift — Fixtures shared by the AppState test files
// (AppStateTests, AppStateRecordTests, AppStateRemapTests,
// AppStateVolumeTests): the controllable clock, the call-recording audio
// seam, and the discovery feed helper. Each was a private copy inside every
// test class; they live here once so the fixtures cannot drift apart.

import XCTest
@testable import DrumPadApp

/// Controllable clock so flash expiry and gesture thresholds are
/// deterministic. Tests advance `time` by hand.
final class Clock {
    var time: Double = 0
}

/// Records every `play(pad:gain:)` and `replace(pad:samples:)` call so
/// tests can pin the trigger path (strike gain) and the record-override
/// swap. Each array is independent: play tests read `calls`, record tests
/// read `replaceCalls`.
final class RecordingAudio: PadAudio {
    private(set) var calls: [(pad: Int, gain: Double)] = []
    private(set) var replaceCalls: [(pad: Int, samples: [Float])] = []

    func play(pad: Int, gain: Double) { calls.append((pad, gain)) }
    func replace(pad: Int, samples: [Float]) { replaceCalls.append((pad, samples)) }
}

/// Feeds notes 1…16 (velocity 100) to complete discovery. Every feed must
/// return nil: nothing is mapped until all 16 pads have been struck.
@MainActor
func discover(with state: AppState) {
    for note in 1...16 {
        XCTAssertNil(state.feed(note: note, velocity: 100),
                     "note \(note) is a discovery feed and must return nil")
    }
}
