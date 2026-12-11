// HapticsStore.swift — The app's persistence seam for the haptics toggle.
//
// A protocol seam (like `VolumeStore`/`RemapStore`) so tests and previews can
// fake or disable storage; `UserDefaultsHapticsStore` is the real backend.
// The haptics preference is a grown-up setting (config, not user content), so
// it persists the same way the master volume does.

import Foundation

// MARK: - HapticsStore

/// Stores and loads the haptics on/off preference, so a grown-up's choice
/// survives relaunch.
///
/// `UserDefaultsHapticsStore` is the default conformance; `NoHapticsStore` is
/// the test/preview default that loads nothing and saves nothing.
protocol HapticsStore {
    /// Returns the persisted preference, or nil when nothing was ever stored.
    /// The caller degrades nil to "on" — haptics-on-trigger is part of the
    /// brief's core experience — so nil must never read as "off".
    func load() -> Bool?
    /// Persists the preference.
    func save(_ value: Bool)
}

// MARK: - UserDefaultsHapticsStore

/// The real `HapticsStore`: one `UserDefaults` suite and key holding the
/// haptics preference.
struct UserDefaultsHapticsStore: HapticsStore {
    private let suite: String
    private let key: String

    /// Creates a store. Defaults to the `"drumpadapp"` suite and the
    /// `"hapticsEnabled"` key.
    init(suite: String = "drumpadapp", key: String = "hapticsEnabled") {
        self.suite = suite
        self.key = key
    }

    func load() -> Bool? {
        // `object(forKey:)` is nil for a missing key and for anything that is
        // not a number, so "never stored" and "stored garbage" both degrade to
        // the caller's "on" default instead of silencing haptics. The
        // `NSNumber` cast also accepts a preference stored as `Int` (0/1).
        guard let object = UserDefaults(suiteName: suite)?.object(forKey: key) else {
            return nil
        }
        return (object as? NSNumber)?.boolValue
    }

    func save(_ value: Bool) {
        UserDefaults(suiteName: suite)?.set(value, forKey: key)
    }
}

// MARK: - NoHapticsStore

/// A `HapticsStore` that loads nothing and saves nothing: the default for
/// tests and previews, where no persistence is wanted.
struct NoHapticsStore: HapticsStore {
    func load() -> Bool? { nil }
    func save(_ value: Bool) {}
}
