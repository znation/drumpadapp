// PadHaptics.swift — the app-layer haptics seam: the only file in the repo
// importing CoreHaptics (the seam pattern shared with `ScreenAwake.swift`
// and `AccessibilityAnnouncer.swift`). A mapped strike that plays audio
// fires `trigger()` here; the default `SilentHaptics` makes tests, previews,
// and haptics-less hosts need nothing, following the `SilentAudio`/
// `UnavailableMicCapture` precedent.

import Foundation

/// One brief tactile transient. Fired exactly when a strike maps to a pad and
/// plays — never for discovery or unmapped strikes.
protocol PadHaptics {
    /// Fires the brief transient; a haptics-less host (`SilentHaptics`) or
    /// a failed engine bring-up (`SystemHaptics`) stays silent.
    func trigger()
}

/// No-op `PadHaptics`: the default backend for tests and previews.
struct SilentHaptics: PadHaptics {
    func trigger() {}
}

#if canImport(CoreHaptics)
import CoreHaptics

/// `PadHaptics` backed by a `CHHapticEngine` that starts lazily on the first
/// `trigger()` and restarts from its `resetHandler`/`stoppedHandler`. The
/// engine is never required: construction or start failure leaves the
/// instance permanently silent (the caller's degrade-to-silent contract,
/// honored inside the struct because engine start is asynchronous).
final class SystemHaptics: PadHaptics {
    private var engine: CHHapticEngine?
    private var engineStarted = false
    private var engineFailed = false
    /// The strike's haptic pattern, built once: every strike fires the same
    /// fixed transient (medium intensity, medium sharpness), so rebuilding
    /// the identical immutable pattern per strike would be redundant
    /// recomputation on the per-strike path. `nil` (construction failure) degrades
    /// the instance to permanently silent.
    private let pattern: CHHapticPattern?

    init() {
        pattern = try? CHHapticPattern(
            events: [
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.7),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5),
                    ],
                    relativeTime: 0)
            ],
            parameters: [])
        do {
            let engine = try CHHapticEngine()
            engine.resetHandler = { [weak self] in
                // The system tore the engine down (audio interruption,
                // hardware change): try to bring it back.
                try? engine.start()
                self?.engineStarted = true
            }
            engine.stoppedHandler = { [weak self] _ in
                // The engine stopped on its own (app backgrounded): mark it
                // stopped so the next trigger restarts it.
                self?.engineStarted = false
                try? engine.start()
                self?.engineStarted = true
            }
            self.engine = engine
        } catch {
            engineFailed = true
        }
    }

    func trigger() {
        guard !engineFailed, let engine, let pattern else { return }
        if !engineStarted {
            engine.start { [weak self] error in
                if error != nil {
                    self?.engineFailed = true
                } else {
                    self?.engineStarted = true
                }
            }
            engineStarted = true
        }
        // A fresh player per strike keeps overlapping transients independent;
        // only the immutable pattern is shared.
        guard let player = try? engine.makePlayer(with: pattern) else { return }
        try? player.start(atTime: CHHapticTimeImmediate)
    }
}
#endif

/// The launch-time haptics factory: `SystemHaptics` only where CoreHaptics
/// imports AND the hardware reports haptics support; `SilentHaptics`
/// everywhere else (macOS dev builds, unsupported devices) — the same
/// silent-degrade precedent as `AppState.launch`'s audio. An engine that
/// fails to start later degrades on its own (see `SystemHaptics`).
func launchDefaultHaptics() -> PadHaptics {
    #if canImport(CoreHaptics)
    guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
        return SilentHaptics()
    }
    return SystemHaptics()
    #else
    return SilentHaptics()
    #endif
}
