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

/// Lock-guarded haptics engine flags shared between `trigger()`'s callers
/// and the `@Sendable` completion handlers CoreHaptics invokes on its own
/// threads. `@unchecked Sendable` because the state is guarded by `lock` —
/// the `FirstResolver` precedent in `AudioSessionConfig.swift`. Lives outside
/// the `#if canImport(CoreHaptics)` block so tests can pin it on any host.
final class HapticsEngineFlags: @unchecked Sendable {
    private let lock = NSLock()
    private var started = false
    private var failed = false

    /// Whether the engine has been started (or a start was optimistically
    /// issued and not yet failed).
    var isStarted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return started
    }

    /// Whether the engine failed permanently: the instance degrades to
    /// silence and never retries.
    var isFailed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return failed
    }

    func setStarted(_ value: Bool) {
        lock.lock()
        started = value
        lock.unlock()
    }

    /// Marks the engine permanently failed. Sticky: a later
    /// `setStarted(true)` does not clear it.
    func markFailed() {
        lock.lock()
        failed = true
        lock.unlock()
    }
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
    /// Lock-guarded engine state: CoreHaptics runs the completion and
    /// reset/stopped handlers on its own threads while `trigger()` runs on
    /// the caller's, so the flags live in a shared box instead of plain
    /// vars (see `HapticsEngineFlags`).
    private let flags = HapticsEngineFlags()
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
            // The handlers capture the flags box, never `self`: the engine
            // strongly retains its handlers, so a `self` capture would be a
            // retain cycle (self → engine → handler → self).
            let flags = self.flags
            engine.resetHandler = {
                // The system tore the engine down (audio interruption,
                // hardware change): try to bring it back.
                try? engine.start()
                flags.setStarted(true)
            }
            engine.stoppedHandler = { _ in
                // The engine stopped on its own (app backgrounded): mark it
                // stopped so the next trigger restarts it.
                flags.setStarted(false)
                try? engine.start()
                flags.setStarted(true)
            }
            self.engine = engine
        } catch {
            flags.markFailed()
        }
    }

    func trigger() {
        let flags = self.flags
        guard !flags.isFailed, let engine, let pattern else { return }
        if !flags.isStarted {
            // The completion captures the flags box, never `self`, so it is
            // safely `@Sendable` across CoreHaptics' threads.
            engine.start { error in
                if error != nil {
                    flags.markFailed()
                } else {
                    flags.setStarted(true)
                }
            }
            flags.setStarted(true)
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
