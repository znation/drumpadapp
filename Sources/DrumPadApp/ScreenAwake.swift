// ScreenAwake.swift — the app-layer screen-awake seam: the only file in the
// repo referencing UIApplication. A child plays by striking the hardware pad,
// never touching the screen, so with Auto-Lock enabled the iPad would dim and
// lock mid-session. Disabling the idle timer at launch keeps the display on
// for pad-only play; the default `NoScreenAwake` makes tests, previews, and
// macOS hosts need nothing, following the `SilentHaptics`/`NoRemapStore`
// precedent.

import Foundation

/// Keeps the display awake (or lets it sleep again) via the idle timer.
protocol ScreenAwake {
    /// Sets whether the idle timer is disabled. `true` keeps the screen on
    /// while a session is playing. iOS resets the flag when the app
    /// backgrounds, so callers re-arm it on every foreground return (see
    /// `AppStateLaunch.sceneBecameActive()`).
    func setKeptAwake(_ keptAwake: Bool)
}

/// No-op `ScreenAwake`: the default backend for tests and previews.
struct NoScreenAwake: ScreenAwake {
    func setKeptAwake(_ keptAwake: Bool) {}
}

#if canImport(UIKit)
import UIKit

/// `ScreenAwake` backed by `UIApplication.isIdleTimerDisabled`: the shared
/// app-level flag that suppresses Auto-Lock dimming and lock while set.
struct IOScreenAwake: ScreenAwake {
    func setKeptAwake(_ keptAwake: Bool) {
        UIApplication.shared.isIdleTimerDisabled = keptAwake
    }
}
#endif

/// The launch-time screen-awake factory: `IOScreenAwake` where UIKit is
/// importable (iPadOS/iOS), the no-op everywhere else (macOS dev builds) —
/// the same platform-guard precedent as `launchDefaultAudioSessionConfig()`.
func launchDefaultScreenAwake() -> ScreenAwake {
    #if canImport(UIKit)
    return IOScreenAwake()
    #else
    return NoScreenAwake()
    #endif
}
