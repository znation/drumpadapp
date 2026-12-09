// AppStateTests.swift — Acceptance tests for the app-target state bridge
// (plan part 1/5): discovery feeds, mapped strikes, flash expiry via the
// injected clock, the throwing initializer's error path, and the audio seam
// (plan part 3/5): strikes play through the injected `PadAudio`.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateTests: XCTestCase {
    /// Controllable clock so flash expiry is deterministic.
    private final class Clock {
        var time: Double = 0
    }

    /// Records every `play(pad:gain:)` call so tests can pin the trigger path.
    private final class RecordingAudio: PadAudio {
        private(set) var calls: [(pad: Int, gain: Double)] = []
        func play(pad: Int, gain: Double) { calls.append((pad, gain)) }
    }

    private func makeState(clock: Clock,
                           audio: PadAudio = SilentAudio(),
                           sampleRate: Double = 48_000) throws -> AppState {
        try AppState(sampleRate: sampleRate, now: { clock.time }, audio: audio)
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

    // MARK: - Audio seam (plan part 3/5)

    func testMappedStrikePlaysPadAtVelocityMappedGain() throws {
        let audio = RecordingAudio()
        let state = try makeState(clock: Clock(), audio: audio)
        discover(with: state)
        XCTAssertEqual(audio.calls.count, 0, "discovery feeds record no playback")

        // Note 5 → pad 4 (ascending sort). Velocity 127 maps to gain 1.0:
        // 0.3 + 0.7·(127−1)/126, masterVolume 1.0.
        let outcome = state.feed(note: 5, velocity: 127)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(audio.calls.first?.pad, 4)
        XCTAssertEqual(audio.calls.first?.gain ?? 0, 1.0, accuracy: 1e-9)

        // Velocity 1 maps to gain 0.3: 0.3 + 0.7·0/126.
        state.feed(note: 5, velocity: 1)
        XCTAssertEqual(audio.calls.count, 2)
        XCTAssertEqual(audio.calls.last?.pad, 4)
        XCTAssertEqual(audio.calls.last?.gain ?? 0, 0.3, accuracy: 1e-9)
    }

    func testUnmappedNoteAndReleaseRecordNoPlayback() throws {
        let audio = RecordingAudio()
        let state = try makeState(clock: Clock(), audio: audio)
        discover(with: state)

        // Note 50 was never observed: unmapped, no outcome, no playback.
        XCTAssertNil(state.feed(note: 50, velocity: 100))
        // A velocity-0 release of a mapped note is dropped before triggering.
        XCTAssertNil(state.feed(note: 5, velocity: 0))
        XCTAssertEqual(audio.calls.count, 0)
    }

    func testAudioPlaybackPreloadsAndPlaysWithoutHardware() {
        // Smoke test: constructing the graph with fake buffers and playing
        // (started or not) must not trap; an unknown pad plays nothing.
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [0: [0.5, -0.5, 0.25]])
        playback.play(pad: 0, gain: 0.8)
        playback.play(pad: 7, gain: 1.0)
    }
}
