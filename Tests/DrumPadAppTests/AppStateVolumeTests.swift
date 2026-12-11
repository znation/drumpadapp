// AppStateVolumeTests.swift — Acceptance tests for master-volume persistence
// across relaunch: the VolumeStore seam, restore-at-init, save-on-commit,
// clamping of corrupt values, and mute-survives-relaunch.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateVolumeTests: XCTestCase {
    /// Fake `VolumeStore`: records saved values and serves a seeded `load()`.
    private final class FakeVolumeStore: VolumeStore {
        private(set) var saved: [Double] = []
        private var stored: Double?

        init(loadValue: Double? = nil) {
            stored = loadValue
        }

        func load() -> Double? { stored }

        func save(_ value: Double) {
            saved.append(value)
            stored = value
        }
    }

    // MARK: - Criterion 1: stored volume restores and scales strikes

    /// A store holding 0.25 restores the mirror at 0.25, and a routed
    /// strike's outcome gain equals the mapper gain times 0.25 — the
    /// persisted volume actually scales audio, not just the slider.
    func testStoredVolumeRestoresAndScalesStrikeGain() throws {
        let audio = RecordingAudio()
        let state = try makeState(clock: Clock(), audio: audio,
                                  volumeStore: FakeVolumeStore(loadValue: 0.25))
        XCTAssertEqual(state.masterVolume, 0.25)
        discover(with: state)

        // Velocity 127 on a default kit maps to mapper gain 1.0; with
        // master volume 0.25 the outcome gain is exactly 0.25.
        let outcome = state.feed(note: 5, velocity: 127)
        XCTAssertEqual(outcome?.gain ?? 0, 0.25, accuracy: 1e-9)
        XCTAssertEqual(audio.calls.last?.gain ?? 0, 0.25, accuracy: 1e-9)
    }

    // MARK: - Criterion 2: save-on-commit relaunch round trip

    /// `setMasterVolume(0.7)` persists 0.7; a second AppState built with a
    /// store holding 0.7 comes up at 0.7 — the relaunch round trip.
    func testSetMasterVolumePersistsAndRelaunchRestores() throws {
        let store = FakeVolumeStore()
        let first = try makeState(clock: Clock(), volumeStore: store)
        discover(with: first)
        first.setMasterVolume(0.7)
        XCTAssertEqual(store.saved, [0.7])

        let second = try makeState(clock: Clock(), volumeStore: store)
        XCTAssertEqual(second.masterVolume, 0.7)
    }

    /// `setMasterVolume` persists the CLAMPED value, once per call — not the
    /// raw slider input. The mirror-level clamp test (in AppStateTests) runs
    /// on `NoVolumeStore`, so a regression that persisted the raw value
    /// (e.g. `save(value)` before clamping) would poison the store and the
    /// next launch. Contract: values clamp into 0.0...1.0 and NaN clamps to
    /// 0.0 (AppState's `setMasterVolume` doc).
    func testSetMasterVolumePersistsTheClampedValue() throws {
        let store = FakeVolumeStore()
        let state = try makeState(clock: Clock(), volumeStore: store)

        state.setMasterVolume(1.5)
        XCTAssertEqual(store.saved, [1.0], "an above-range commit persists the clamp, not 1.5")

        state.setMasterVolume(-1)
        XCTAssertEqual(store.saved.last ?? -1, 0.0,
                       "a below-range commit persists the clamp, not -1")

        state.setMasterVolume(.nan)
        XCTAssertEqual(store.saved.last ?? -1, 0.0,
                       "NaN clamps to 0.0 and persists 0.0")

        XCTAssertEqual(store.saved.count, 3,
                       "each commit persists exactly once")

        // The persisted sequence round-trips: a relaunch on the same store
        // restores the last committed (clamped) value.
        let relaunch = try makeState(clock: Clock(), volumeStore: store)
        XCTAssertEqual(relaunch.masterVolume, 0.0)
    }

    // MARK: - Criterion 3: out-of-range and missing values

    /// Out-of-range stored values clamp into 0.0...1.0, and with
    /// `NoVolumeStore` the app comes up at the 1.0 default.
    func testOutOfRangeStoredVolumeClampsAndDefaultApplies() throws {
        let high = try makeState(clock: Clock(), volumeStore: FakeVolumeStore(loadValue: 5.0))
        XCTAssertEqual(high.masterVolume, 1.0)
        let low = try makeState(clock: Clock(), volumeStore: FakeVolumeStore(loadValue: -1.0))
        XCTAssertEqual(low.masterVolume, 0.0)
        // NaN restores the 1.0 default rather than clamping to silence.
        let nan = try makeState(clock: Clock(), volumeStore: FakeVolumeStore(loadValue: .nan))
        XCTAssertEqual(nan.masterVolume, 1.0)
        let none = try makeState(clock: Clock())
        XCTAssertEqual(none.masterVolume, 1.0)
    }

    // MARK: - Criterion 4: deliberate mute survives relaunch

    /// Persisting 0.0 restores 0.0 at launch — no nil-vs-zero confusion:
    /// `load()` returns nil only when nothing was ever stored.
    func testStoredZeroMuteSurvivesRelaunch() throws {
        let store = FakeVolumeStore()
        let first = try makeState(clock: Clock(), volumeStore: store)
        discover(with: first)
        first.setMasterVolume(0)
        XCTAssertEqual(store.saved, [0.0])

        let second = try makeState(clock: Clock(), volumeStore: store)
        XCTAssertEqual(second.masterVolume, 0.0)
        discover(with: second)
        // A strike at restored volume 0 returns a silent outcome.
        let outcome = second.feed(note: 5, velocity: 127)
        XCTAssertEqual(outcome?.gain ?? 0, 0.0)
    }

    // MARK: - Criterion 5: the real UserDefaults backend honors the nil contract

    /// The real backend must honor `VolumeStore`'s contract: `load()` returns
    /// nil when the key was never stored (so a fresh launch comes up at the
    /// 1.0 default, not a silent 0.0), and a stored 0.0 (deliberate mute)
    /// loads as non-nil 0.0. `UserDefaults.double(forKey:)` returns 0.0 for
    /// a missing key, so a backend built on it would mute every fresh launch.
    func testUserDefaultsBackendDistinguishesMissingFromZero() throws {
        let suite = "drumpadapp-volume-tests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = UserDefaultsVolumeStore(suite: suite)
        XCTAssertNil(store.load(), "a never-stored key must load as nil, not 0.0")

        store.save(0.0)
        XCTAssertEqual(store.load() ?? -1, 0.0, accuracy: 1e-9,
                       "a stored 0.0 (deliberate mute) must load as 0.0")
        store.save(0.7)
        XCTAssertEqual(store.load() ?? -1, 0.7, accuracy: 1e-9,
                       "a stored 0.7 must round trip without truncation")

        // And AppState restores the 1.0 default with a fresh (never-saved)
        // UserDefaults-backed store — the exact fresh-launch path.
        let freshSuite = "drumpadapp-volume-tests-fresh-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: freshSuite)?.removePersistentDomain(forName: freshSuite) }
        let fresh = UserDefaultsVolumeStore(suite: freshSuite)
        let state = try AppState(sampleRate: 48_000, volumeStore: fresh)
        XCTAssertEqual(state.masterVolume, 1.0)
    }


    // MARK: - Criterion 5b: the real UserDefaults backend degrades correctly

    /// A unique suite name per test so the real UserDefaults backend is
    /// exercised without cross-test contamination; the suite is removed
    /// afterward so no test state leaks to disk.
    private func withRealSuite(_ body: (UserDefaultsVolumeStore) -> Void) {
        let suite = "drumpadapp-tests-\(UUID().uuidString)"
        let store = UserDefaultsVolumeStore(suite: suite, key: "masterVolume")
        body(store)
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    /// A fresh suite (nothing ever stored) loads nil — not 0.0. `double(forKey:)`
    /// would answer 0.0 for a missing key, which AppState reads as a deliberate
    /// mute: a fresh install would come up silent. This is the fault the
    /// `object(forKey:)`-based load fixes.
    func testRealStoreLoadsNilForMissingKey() {
        withRealSuite { store in
            XCTAssertNil(store.load(), "a key that was never stored must load nil, not 0.0")
        }
    }

    /// Round trip through the real backend: a stored value loads back exactly,
    /// and a stored 0.0 (deliberate mute) stays non-nil.
    func testRealStoreRoundTripsValues() {
        withRealSuite { store in
            store.save(0.25)
            XCTAssertEqual(store.load() ?? -1, 0.25, accuracy: 1e-9)
            store.save(0.0)
            let zero = store.load()
            XCTAssertNotNil(zero, "a stored 0.0 mute must load as non-nil 0.0")
            XCTAssertEqual(zero ?? -1, 0.0, accuracy: 1e-9)
        }
    }

    /// The real backend's `NSNumber` cast accepts whole numbers stored as
    /// `Int`, as VolumeStore's load() doc comment promises: a stored `Int 5`
    /// loads as 5.0, not nil. A `as? Double`-only cast would answer nil here
    /// and silently discard the stored volume.
    func testRealStoreLoadsWholeNumberStoredAsInt() {
        let suite = "drumpadapp-tests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        UserDefaults(suiteName: suite)?.set(5, forKey: "masterVolume")
        let store = UserDefaultsVolumeStore(suite: suite, key: "masterVolume")
        let loaded = store.load()
        XCTAssertNotNil(loaded, "a whole number stored as Int must load, not nil")
        XCTAssertEqual(loaded ?? -1, 5.0, accuracy: 1e-9)
    }

    /// A stored non-number (corrupt storage) loads nil — degrading to the app's
    /// 1.0 default — instead of being read as a silent 0.0 mute.
    func testRealStoreLoadsNilForCorruptValue() {
        let suite = "drumpadapp-tests-\(UUID().uuidString)"
        let store = UserDefaultsVolumeStore(suite: suite, key: "masterVolume")
        UserDefaults(suiteName: suite)?.set("not a number", forKey: "masterVolume")
        XCTAssertNil(store.load(), "corrupt storage must load nil, not mute the app")
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    /// End to end: an AppState built on a real (empty) UserDefaults store comes
    /// up at the 1.0 default, not muted.
    func testAppStateWithRealEmptyStoreStartsAudible() throws {
        let suite = "drumpadapp-tests-\(UUID().uuidString)"
        let store = UserDefaultsVolumeStore(suite: suite, key: "masterVolume")
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let state = try makeState(clock: Clock(), volumeStore: store)
        XCTAssertEqual(state.masterVolume, 1.0)
        discover(with: state)
        let outcome = state.feed(note: 5, velocity: 127)
        XCTAssertEqual(outcome?.gain ?? 0, 1.0, accuracy: 1e-9)
    }

    // MARK: - Criterion 6: no store, no persistence

    /// With `NoVolumeStore` (the default), setting the volume saves nothing
    /// and every launch starts at 1.0 — existing AppStateTests behavior.
    func testNoVolumeStorePersistsNothing() throws {
        let store = NoVolumeStore()
        let state = try makeState(clock: Clock(), volumeStore: store)
        discover(with: state)
        state.setMasterVolume(0.3)
        XCTAssertEqual(state.masterVolume, 0.3)
        // A second state with the same (no-op) store starts at 1.0 again.
        let second = try makeState(clock: Clock(), volumeStore: store)
        XCTAssertEqual(second.masterVolume, 1.0)
    }
}
