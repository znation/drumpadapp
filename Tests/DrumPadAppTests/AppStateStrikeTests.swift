// AppStateStrikeTests.swift — Acceptance tests for the app-layer on-screen
// tap seam: `AppState.strike(pad:velocity:)`, the path RootView calls for a
// quick pad tap (c991f007 / 6174685f). Unlike `feed` and `midiData`, a direct
// strike bypasses the hardware pipeline: it plays and flashes without
// discovery, and — because it never routes through `routeStrike` — it leaves
// the MIDI activity log and connection state untouched. The core
// `PadSession.strike` is pinned by PadSessionStrikeTests; these tests pin the
// AppState wrapper's wiring (playStrike + sync) and its bypass contract.

import XCTest
@testable import DrumPadApp

@MainActor
final class AppStateStrikeTests: XCTestCase {

    /// A tap on a fresh state — no controller, no discovery — sounds, flashes,
    /// and fires haptics. This is the feature's whole point: the GUI makes
    /// sound before auto-map completes, which `feed` never does (its stand-in
    /// endpoint returns nil during discovery).
    func testStrikePlaysFlashesAndFiresHapticsWithoutDiscovery() throws {
        let audio = RecordingAudio()
        let haptics = HapticsSpy()
        let state = try makeState(clock: Clock(), audio: audio, haptics: haptics)

        // A tap strikes at the hardware's full level (velocity 127 → gain 1.0).
        XCTAssertEqual(RootView.tapStrikeVelocity, 127,
                       "tap velocity must be the hardware's full level")

        // No discovery has happened: a direct strike must play immediately.
        let outcome = state.strike(pad: 4, velocity: RootView.tapStrikeVelocity)
        XCTAssertNotNil(outcome, "a direct strike sounds before auto-map completes")
        XCTAssertEqual(outcome?.pad, 4)
        // A direct strike implies no hardware note: the outcome reports -1.
        XCTAssertEqual(outcome?.note, -1)

        // Wired through the audio seam at full level.
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(audio.calls.first?.pad, 4)
        // velocity 127 → PadMapper.gain == 1.0 exactly (masterVolume 1.0).
        XCTAssertEqual(audio.calls.first?.gain ?? 0, 1.0, accuracy: 1e-9)

        // Haptics fires exactly once, alongside the audio (playStrike).
        XCTAssertEqual(haptics.triggerCount, 1)

        // The flash is synced into the published mirror.
        XCTAssertTrue(state.flashingPads.contains(4))
    }

    /// A direct strike is not a controller event: it leaves discovery,
    /// connection state, and the MIDI activity log untouched — the behavior
    /// that distinguishes `strike` from `feed`/`midiData`, which register the
    /// stand-in endpoint and append to the activity log via `routeStrike`.
    func testStrikeLeavesActivityLogAndDiscoveryUntouched() throws {
        let state = try makeState(clock: Clock())
        XCTAssertTrue(state.midiActivity.isEmpty)

        XCTAssertNotNil(state.strike(pad: 7, velocity: 100))

        // The tap never routed through routeStrike: no activity entry.
        XCTAssertTrue(state.midiActivity.isEmpty,
                      "a direct strike is not a controller event — the log stays empty")
        // And it did not register the stand-in endpoint or map anything.
        XCTAssertFalse(state.isMapped)
        XCTAssertEqual(state.connectionStatus, .disconnected)
        XCTAssertNil(state.connectedControllerName)
    }

    /// A nil outcome is silent: an out-of-range pad or a release (velocity 0)
    /// returns nil and plays nothing — no audio, no haptics, no flash. The
    /// guard lives in `PadSession.strike`, but the app layer must honor it
    /// (playStrike's nil guard + sync of an unchanged flash set).
    func testNilOutcomeStrikePlaysNoAudioAndNoHaptics() throws {
        let audio = RecordingAudio()
        let haptics = HapticsSpy()
        let state = try makeState(clock: Clock(), audio: audio, haptics: haptics)

        XCTAssertNil(state.strike(pad: 16, velocity: 100), "pad 16 is out of range 0–15")
        XCTAssertNil(state.strike(pad: 4, velocity: 0), "velocity 0 is a release")

        XCTAssertEqual(audio.calls.count, 0, "a nil outcome plays nothing")
        XCTAssertEqual(haptics.triggerCount, 0, "a nil outcome fires no haptics")
        XCTAssertTrue(state.flashingPads.isEmpty, "a nil outcome flashes nothing")
    }
}
