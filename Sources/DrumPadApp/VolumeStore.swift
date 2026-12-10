// VolumeStore.swift — The app's persistence seam for the master volume.
//
// A protocol seam (like `RemapStore`/`PadAudio`) so tests and previews can
// fake or disable storage; `UserDefaultsVolumeStore` is the real backend.
// The master volume is a grown-up setting (config, not user content), so it
// persists the same way the remap bindings do.

import Foundation

// MARK: - VolumeStore

/// Stores and loads the master volume, so a grown-up's volume dial survives
/// relaunch.
///
/// `UserDefaultsVolumeStore` is the default conformance; `NoVolumeStore` is
/// the test/preview default that loads nothing and saves nothing.
protocol VolumeStore {
    /// Returns the persisted volume, or nil when nothing was ever stored.
    /// A stored `0.0` (deliberate mute) is non-nil: nil means "never set".
    func load() -> Double?
    /// Persists the volume.
    func save(_ value: Double)
}

// MARK: - UserDefaultsVolumeStore

/// The real `VolumeStore`: one `UserDefaults` suite and key holding the
/// master volume. UserDefaults stores `Double` natively — no encoding.
struct UserDefaultsVolumeStore: VolumeStore {
    private let suite: String
    private let key: String

    /// Creates a store. Defaults to the `"drumpadapp"` suite and the
    /// `"masterVolume"` key.
    init(suite: String = "drumpadapp", key: String = "masterVolume") {
        self.suite = suite
        self.key = key
    }

    func load() -> Double? {
        // `double(forKey:)` returns 0.0 for a missing key, which would read a
        // never-set volume as a deliberate mute; `object(forKey:)` is nil
        // until something was stored, preserving the protocol's nil contract.
        guard let value = UserDefaults(suiteName: suite)?.object(forKey: key) else {
            return nil
        }
        return value as? Double
    }

    func save(_ value: Double) {
        UserDefaults(suiteName: suite)?.set(value, forKey: key)
    }
}

// MARK: - NoVolumeStore

/// A `VolumeStore` that loads nothing and saves nothing: the default for
/// tests and previews, where no persistence is wanted.
struct NoVolumeStore: VolumeStore {
    func load() -> Double? { nil }
    func save(_ value: Double) {}
}
