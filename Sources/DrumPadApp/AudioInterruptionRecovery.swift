// AudioInterruptionRecovery.swift — the app-layer interruption-recovery seam:
// an iOS audio interruption (Siri, a call, an alarm) stops the
// `AVAudioEngine`, and a route change can stop it too; nothing ever restarts
// it, so the pads stay silent for the rest of the session. This seam observes
// the system notifications and calls `restartIfStopped()` on the playback.
// The default `NoAudioInterruptionRecovery` makes tests, previews, and macOS
// hosts need nothing, following the `NoAudioSessionConfig`/`SilentHaptics`
// precedent. The notification-parsing logic is platform-free so macOS tests
// can pin it with simulated userInfo dictionaries.

import Foundation
#if os(iOS)
import AVFoundation
#endif

// MARK: - Playback restart seam

/// The playback-side half of recovery: reports whether the engine is running
/// and can bring it back when an interruption or route change stopped it.
/// `AudioPlayback` is the real conformance; tests swap in a fake.
protocol AudioPlaybackRestarting: AnyObject {
    /// Whether the playback engine is currently running.
    var isRunning: Bool { get }
    /// Restarts the engine only when it is stopped; a no-op while running.
    /// Throws when the restart fails, so the caller can report it instead of
    /// letting the pads go silent with no signal.
    func restartIfStopped() throws
}

// MARK: - Recovery seam

/// Watches for the audio events that stop the playback engine and restarts
/// it when the system says playback should resume.
protocol AudioInterruptionRecovering {
    /// Begins watching for interruption and route-change events for the
    /// given playback. Implementations must keep the playback alive for as
    /// long as they observe it (the caller stores the recovery object).
    func startObserving(on playback: AudioPlaybackRestarting)
}

/// No-op `AudioInterruptionRecovering`: the default backend for tests,
/// previews, and macOS hosts (no `AVAudioSession` interruption events).
struct NoAudioInterruptionRecovery: AudioInterruptionRecovering {
    func startObserving(on playback: AudioPlaybackRestarting) {}
}

// MARK: - System observer

/// `AudioInterruptionRecovering` backed by `NotificationCenter`: on iOS it
/// registers for `AVAudioSession.interruptionNotification` (restarting only
/// when the interruption ended with `.shouldResume`) and
/// `AVAudioEngineConfigurationChangeNotification` (route changes: restart
/// whenever the engine turned out stopped). The parsing handlers are
/// platform-free so they are testable on any host.
final class SystemAudioInterruptionRecovery: AudioInterruptionRecovering {
    /// The interruption userInfo keys and values, as documented by
    /// `AVAudioSessionTypes.h` (the Swift constants are deprecated on iOS 27
    /// but the wire format is unchanged; macOS has no `AVAudioSession`, so
    /// the keys are plain strings here).
    private enum InterruptionKey {
        static let type = "AVAudioSessionInterruptionType"
        static let option = "AVAudioSessionInterruptionOption"
        static let typeBegan = 1   // AVAudioSessionInterruptionTypeBegan
        static let typeEnded = 0   // AVAudioSessionInterruptionTypeEnded
        static let shouldResume = 1 // AVAudioSessionInterruptionOptionShouldResume
    }

    /// A began interruption's abort hook (wired on the system instance by
    /// `AudioBringUp.startEngine`, the bring-up path `AppState.launch` runs):
    /// runs on the main actor when an interruption BEGINS,
    /// so an in-flight record gesture the system interrupted ends through
    /// the pinned abort path instead of committing the truncated capture.
    /// `@Sendable` because the notification path genuinely sends the hook
    /// across isolation into the `Task { @MainActor in ... }` hop below.
    /// Default nil — the no-op seam half for tests, previews, and macOS
    /// hosts; the `AudioInterruptionRecovering` protocol stays unchanged.
    var onInterruptionBegan: (@MainActor @Sendable () async -> Void)?

    /// A failed playback restart's report hook (set by `AudioBringUp.startEngine`
    /// on the system instance, like `onInterruptionBegan`): runs on the main
    /// actor when an ended interruption or a route change stopped the engine
    /// and the restart threw, so the failure is logged and surfaced instead
    /// of vanishing into silence. `@Sendable` for the same main-actor hop.
    /// Default nil — the no-op half for tests, previews, and macOS hosts.
    var onRestartFailure: (@MainActor @Sendable (any Error) -> Void)?

    /// The success counterpart of `onRestartFailure` (set by
    /// `AudioBringUp.startEngine` on the system instance, like its failure
    /// half): runs on the main actor when a notification-path restart brings
    /// the engine back, so the app layer clears `audioDegraded` — the flag a
    /// failed restart set — the moment audio is live again, not only on the
    /// next foreground return. `@Sendable` for the same main-actor hop.
    /// Default nil — the no-op half for tests, previews, and macOS hosts.
    var onRestartSuccess: (@MainActor @Sendable () -> Void)?

    private weak var playback: AudioPlaybackRestarting?
    private var tokens: [NSObjectProtocol] = []

    func startObserving(on playback: AudioPlaybackRestarting) {
        self.playback = playback
        #if os(iOS)
        // AVAudioSession's interruption constants are deprecated on iOS 27
        // (the recommended replacements postdate this plan), but the wire
        // format is unchanged and the notification still fires; the real
        // constant is used so a renamed/typo'd name can never silently stop
        // the observer. The iOS-only build of the app target may surface a
        // deprecation warning here; the macOS check does not compile this.
        let center = NotificationCenter.default
        tokens.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            self?.handleInterruption(userInfo: note.userInfo)
        })
        tokens.append(center.addObserver(
            forName: NSNotification.Name.AVAudioEngineConfigurationChange, object: nil, queue: .main
        ) { [weak self] _ in
            self?.handleConfigurationChange()
        })
        #endif
    }

    /// Handles one interruption notification: a BEGAN interruption (type 1)
    /// invokes the `onInterruptionBegan` handler (when set) and restarts
    /// nothing; the playback restarts only when the interruption ended
    /// (type 0) AND the system recommends resuming (option bit
    /// `.shouldResume`). An ended interruption without `.shouldResume`, or a
    /// missing/ malformed payload, does nothing.
    func handleInterruption(userInfo: [AnyHashable: Any]?) {
        guard let userInfo,
              let type = userInfo[InterruptionKey.type] as? NSNumber else { return }
        switch type.intValue {
        case InterruptionKey.typeBegan:
            guard let handler = onInterruptionBegan else { return }
            // Match the ticker's main-actor hop: the handler ends
            // main-actor-isolated state (the record gesture).
            Task { @MainActor in await handler() }
        case InterruptionKey.typeEnded:
            let options = (userInfo[InterruptionKey.option] as? NSNumber)?.intValue ?? 0
            guard options & InterruptionKey.shouldResume != 0 else { return }
            restartPlayback()
        default:
            break
        }
    }

    /// Handles one engine-configuration-change notification (a route change
    /// can stop the engine): restarts only if the engine actually stopped —
    /// the guard lives in `restartIfStopped`.
    func handleConfigurationChange() {
        restartPlayback()
    }

    /// The shared restart path: a failed restart reports through
    /// `onRestartFailure` (main-actor hop, like the began handler) instead of
    /// being swallowed — the engine stays stopped, and the app layer logs and
    /// surfaces the failure so the pads' silence is never signal-free. A
    /// restart that succeeds reports through `onRestartSuccess`, so a
    /// notification-path restart that undoes an earlier failure clears the
    /// degraded flag the moment audio is live again.
    private func restartPlayback() {
        guard let playback else { return }
        do {
            try playback.restartIfStopped()
            guard let handler = onRestartSuccess else { return }
            Task { @MainActor in handler() }
        } catch {
            guard let handler = onRestartFailure else { return }
            Task { @MainActor in handler(error) }
        }
    }
}

// MARK: - Launch factory

/// The launch-time recovery factory: the system observer on iOS, where
/// `AVAudioSession` interruption events exist; the no-op everywhere else —
/// the same platform-guard shape as `launchDefaultAudioSessionConfig()`.
func launchDefaultAudioInterruptionRecovery() -> AudioInterruptionRecovering {
    #if os(iOS)
    return SystemAudioInterruptionRecovery()
    #else
    return NoAudioInterruptionRecovery()
    #endif
}
