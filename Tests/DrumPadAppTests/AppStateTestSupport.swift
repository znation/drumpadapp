// AppStateTestSupport.swift — Fixtures shared by the AppState test files
// (AppStateTests, AppStateStrikeTests, AppStateRecordTests,
// AppStateRemapTests, AppStateVolumeTests): the controllable clock, the
// call-recording audio seam, the haptics spy, the fake remap store, the discovery feed
// helper, and the makeState initializer wrapper. Each was a private copy inside every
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

/// Counts every `trigger()` call so tests can pin the haptic path
/// (fires-on-strike, silent-on-discovery). Each test class was a private
/// copy of this spy; it lives here once.
final class HapticsSpy: PadHaptics {
    private(set) var triggerCount = 0
    func trigger() { triggerCount += 1 }
}

/// Builds an `AppState` over the controllable clock, the launch's 48 kHz
/// sample-rate contract, and the silent default backends. Call sites pass
/// only the seams they vary (haptics for the strike tests, mic/permission/
/// remapStore for the record tests, volumeStore for the volume tests);
/// every other parameter falls back to the initializer's own default.
@MainActor
func makeState(clock: Clock,
               audio: PadAudio = SilentAudio(),
               mic: MicCapture = UnavailableMicCapture(),
               permission: MicPermissionProvider = GrantedMicPermissionProvider(),
               remapStore: RemapStore = NoRemapStore(),
               volumeStore: VolumeStore = NoVolumeStore(),
               haptics: PadHaptics = SilentHaptics()) throws -> AppState {
    try AppState(sampleRate: 48_000, now: { clock.time }, audio: audio, mic: mic,
                 permission: permission, remapStore: remapStore, volumeStore: volumeStore,
                 haptics: haptics)
}

/// Fake `RemapStore`: records every `save(_:)` and serves the most recent
/// saved bytes (or a seeded `loadData:`) from `load()`. Shared by the remap
/// tests (bind persistence, relaunch restore, corrupt-data clearing) and the
/// record tests (learn-mode binds); each test file used to keep its own
/// private copy.
final class FakeRemapStore: RemapStore {
    private(set) var saved: [Data] = []
    private var stored: Data?

    init(loadData: Data? = nil) {
        stored = loadData
    }

    func load() -> Data? { stored }

    func save(_ data: Data) {
        saved.append(data)
        stored = data
    }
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
