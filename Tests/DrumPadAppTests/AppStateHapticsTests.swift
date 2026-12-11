// AppStateHapticsTests.swift — Acceptance tests for the haptics on/off
// preference: the `HapticsStore` seam's contracts (nil-degrades-to-on,
// persistence, round-trip), `AppState.hapticsEnabled`'s init/restore wiring,
// and the `playStrike` gate — a strike fires the haptic transient only while
// the preference is on, while its audio always plays.

import XCTest
@testable import DrumPadApp

/// Fake `HapticsStore`: records every `save(_:)` and serves a seeded `load`
/// result. `seededValue` nil models "never stored" (or stored garbage); the
/// test can also flip it to simulate a relaunch after a save.
final class FakeHapticsStore: HapticsStore {
    private(set) var saved: [Bool] = []
    var seededValue: Bool?

    init(loadValue: Bool? = nil) {
        seededValue = loadValue
    }

    func load() -> Bool? { seededValue }

    func save(_ value: Bool) {
        saved.append(value)
        seededValue = value
    }
}

@MainActor
final class AppStateHapticsTests: XCTestCase {

    // MARK: - The playStrike gate

    /// With the preference on (the default), a mapped strike fires exactly
    /// one haptic trigger beside its audio.
    func testStrikeFiresHapticsWhenEnabled() throws {
        let audio = RecordingAudio()
        let haptics = HapticsSpy()
        let state = try makeState(clock: Clock(), audio: audio, haptics: haptics)
        XCTAssertTrue(state.hapticsEnabled, "a fresh state comes up haptics on")

        XCTAssertNotNil(state.strike(pad: 4, velocity: 100))

        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(haptics.triggerCount, 1)
    }

    /// With the preference off, a strike still plays its sound but fires no
    /// haptic trigger — the sound contract is untouched by the gate.
    func testStrikeStillPlaysButStaysSilentWhenDisabled() throws {
        let audio = RecordingAudio()
        let haptics = HapticsSpy()
        let state = try makeState(clock: Clock(), audio: audio, haptics: haptics)
        state.setHapticsEnabled(false)

        XCTAssertNotNil(state.strike(pad: 4, velocity: 100))

        XCTAssertEqual(audio.calls.count, 1, "the strike still plays its sound")
        XCTAssertEqual(haptics.triggerCount, 0, "the gate silences only haptics")
    }

    /// The gate sits inside `playStrike`, AFTER the nil-outcome check: a nil
    /// outcome (unmapped note during discovery) is silent even with haptics
    /// enabled — the preference never resurrects a silent strike.
    func testNilOutcomeStaysSilentEvenWithHapticsEnabled() throws {
        let haptics = HapticsSpy()
        let state = try makeState(clock: Clock(), haptics: haptics)

        // Discovery feeds return nil until all 16 pads have been struck.
        for note in 1...16 {
            XCTAssertNil(state.feed(note: note, velocity: 100))
        }
        XCTAssertEqual(haptics.triggerCount, 0,
                       "a nil outcome is silent; the gate never fires for it")
    }

    // MARK: - The preference flag

    /// A store that loads nothing (fresh install) leaves the flag true.
    func testNilLoadLeavesHapticsEnabled() throws {
        let store = FakeHapticsStore(loadValue: nil)
        let state = try makeState(clock: Clock(), hapticsStore: store)
        XCTAssertTrue(state.hapticsEnabled,
                      "nil degrades to on — haptics-on-trigger is core experience")
    }

    /// A store loading false starts the flag false — the grown-up's stored
    /// "off" preference restores on relaunch.
    func testStoreReturningFalseStartsHapticsDisabled() throws {
        let store = FakeHapticsStore(loadValue: false)
        let state = try makeState(clock: Clock(), hapticsStore: store)
        XCTAssertFalse(state.hapticsEnabled)
    }

    /// `setHapticsEnabled` assigns the flag and reaches the store's `save`.
    func testSetHapticsEnabledPersistsThroughTheStore() throws {
        let store = FakeHapticsStore(loadValue: true)
        let state = try makeState(clock: Clock(), hapticsStore: store)

        state.setHapticsEnabled(false)
        XCTAssertFalse(state.hapticsEnabled)
        XCTAssertEqual(store.saved, [false])

        state.setHapticsEnabled(true)
        XCTAssertTrue(state.hapticsEnabled)
        XCTAssertEqual(store.saved, [false, true])
    }

    /// Round-trip: a state built over a store that saved false starts the
    /// next state (the relaunch) with the flag false — `init` reloads the
    /// preference through `HapticsStore.load() ?? true`.
    func testPreferenceRoundTripsAcrossStates() throws {
        let store = FakeHapticsStore(loadValue: true)
        let first = try makeState(clock: Clock(), hapticsStore: store)
        first.setHapticsEnabled(false)

        let relaunched = try makeState(clock: Clock(), hapticsStore: store)
        XCTAssertFalse(relaunched.hapticsEnabled,
                       "the relaunch restores the persisted off preference")

        relaunched.setHapticsEnabled(true)
        let again = try makeState(clock: Clock(), hapticsStore: store)
        XCTAssertTrue(again.hapticsEnabled)
    }

    // MARK: - The real UserDefaults backend

    /// The real store: a missing key loads nil (never "off"), a stored bool
    /// round-trips, and a stored non-boolean degrades to nil — so a fresh
    /// install and corrupt storage both come up haptics on.
    func testUserDefaultsBackendNilForMissingAndGarbageAndRoundTrips() throws {
        try withIsolatedUserDefaultsSuite { suite in
            let store = UserDefaultsHapticsStore(suite: suite, key: "hapticsEnabled")
            XCTAssertNil(store.load(), "a missing key is nil, never off")

            store.save(false)
            XCTAssertEqual(store.load(), false)

            store.save(true)
            XCTAssertEqual(store.load(), true)

            UserDefaults(suiteName: suite)?.set("not a bool", forKey: "hapticsEnabled")
            XCTAssertNil(store.load(), "stored garbage degrades to nil (on)")
        }
    }
}
