// RemapStore.swift — The app's persistence seam for remap bindings.
//
// A protocol seam (like `PadAudio`/`MicCapture`) so tests and previews can
// fake or disable storage; `UserDefaultsRemapStore` is the real backend.

import Foundation

// MARK: - RemapStore

/// Stores and loads the remap bindings `Data` (as produced by
/// `PadSession.savedBindings()`), so a grown-up's manual bindings survive
/// relaunch.
///
/// `UserDefaultsRemapStore` is the default conformance; `NoRemapStore` is the
/// test/preview default that loads nothing and saves nothing.
protocol RemapStore {
    /// Returns the persisted binding bytes, or nil when nothing is stored.
    func load() -> Data?
    /// Persists the binding bytes.
    func save(_ data: Data)
}

// MARK: - UserDefaultsRemapStore

/// The real `RemapStore`: one `UserDefaults` suite and key holding the
/// remap bindings JSON. Configuration, not user content — settings-domain
/// storage like this belongs in the standard suite.
struct UserDefaultsRemapStore: RemapStore {
    private let suite: String
    private let key: String

    /// Creates a store. Defaults to the `"drumpadapp"` suite and the
    /// `"remapBindings"` key.
    init(suite: String = "drumpadapp", key: String = "remapBindings") {
        self.suite = suite
        self.key = key
    }

    func load() -> Data? {
        UserDefaults(suiteName: suite)?.data(forKey: key)
    }

    func save(_ data: Data) {
        UserDefaults(suiteName: suite)?.set(data, forKey: key)
    }
}

// MARK: - NoRemapStore

/// A `RemapStore` that loads nothing and saves nothing: the default for
/// tests and previews, where no persistence is wanted.
struct NoRemapStore: RemapStore {
    func load() -> Data? { nil }
    func save(_ data: Data) {}
}
