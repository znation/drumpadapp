// AppStateLaunch.swift — the async launch coordinator: builds the AppState
// once, captures a construction failure as a renderable value, and on success
// attaches the keep-awake idle timer, the MIDILink, and the flash/record ticker.
// DrumPadApp.swift (the App entry and scene-phase modifiers) owns it.

import Foundation
import SwiftUI
import DrumPadCore

/// Builds the `AppState` once at launch, capturing a construction failure
/// (an out-of-range sample rate, an invalid kit) as a value the error view
/// can render. Audio is attached via `AppState.launch`: a started
/// `AudioPlayback` when the engine can start, silent otherwise. On success it
/// also keeps the display awake via `ScreenAwake` (Auto-Lock would otherwise
/// dim and lock the screen during pad-only play), starts the `MIDILink` so
/// live controller traffic reaches the session,
/// and a low-rate ticker so struck pads dim when their flash expiry passes
/// and the record gesture's 0.6 s arm threshold / 8 s auto-cap advance —
/// without it nothing ever calls `tickFlashExpiry()` or `tickRecordGesture()`.
///
/// The launch is async (the audio-session activation awaits the system):
/// `result` is nil until it settles; `settled()` suspends until then.
@MainActor
final class AppStateLaunch: ObservableObject {
    /// The launch outcome; nil while the async launch is in flight.
    @Published private(set) var result: Result<AppState, Error>?
    /// Suspended `settled()` callers, resumed once the launch settles.
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var midiLink: MIDILink?
    /// The keep-awake seam the launch arms once; the `.active` scene
    /// transition re-arms it (`sceneBecameActive()`), because iOS resets the
    /// idle timer when the app backgrounds.
    private let screenAwake: ScreenAwake
    /// Drives flash expiry on the main run loop; kept so the schedule is
    /// owned by the launch (the closure self-invalidates if the state goes
    /// away, so a released launch does not leak a ticking timer).
    private var flashTimer: Timer?

    /// How often the ticker advances the session. A flash lasts
    /// `GridSessionState.defaultFlashDurationSeconds` (0.2 s), so a 0.1 s
    /// tick clears a struck pad within 0.1 s of its expiry and arms/stops the
    /// record gesture within 0.1 s of its 0.6 s threshold / 8 s auto-cap.
    private static let flashTickInterval: TimeInterval = 0.1

    init(sampleRate: Double = AppState.defaultSampleRate,
         kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping,
         audioSession: AudioSessionConfiguring = launchDefaultAudioSessionConfig(),
         screenAwake: ScreenAwake = launchDefaultScreenAwake()) {
        self.screenAwake = screenAwake
        Task { @MainActor in
            do {
                let state = try await AppState.launch(sampleRate: sampleRate, kitAssignment: kitAssignment,
                                                      audioSession: audioSession)
                result = .success(state)
                // Keep the display awake for pad-only play (Auto-Lock would
                // otherwise dim and lock the screen minutes into a session);
                // the failure branch below never touches the idle timer.
                screenAwake.setKeptAwake(true)
                let link = MIDILink(appState: state)
                // Wire the failure report and the retry seam BEFORE the
                // first start(): a launch-time refusal must reach
                // `midiStartFailed` (the sheet names it, the next
                // foreground return retries it) rather than vanish into
                // the same zero-signal state as every connection problem.
                link.onStartFailure = { status in state.noteMIDIStartFailure(status: status) }
                state.midiRetry = { [weak link] in
                    guard let link else { return false }
                    link.start()
                    return link.isLive
                }
                link.start()
                midiLink = link
                flashTimer = Timer.scheduledTimer(withTimeInterval: Self.flashTickInterval,
                                                  repeats: true) { [weak state] timer in
                    guard let state else {
                        timer.invalidate()
                        return
                    }
                    // The timer callback already runs on the main thread;
                    // `assumeIsolated` keeps the flash-expiry tick synchronous
                    // there (a Task hop is not observable to tests that spin
                    // the run loop). The macOS 13 package floor is a dev-only
                    // convenience — the shipping app is iOS 17+ — so below
                    // that floor the tick falls back to a main-actor hop. At
                    // the 8 s auto-cap the gesture tick may await the mic,
                    // which suspends instead of blocking the main thread.
                    if #available(macOS 14, iOS 17, *) {
                        MainActor.assumeIsolated { state.tickFlashExpiry() }
                    } else {
                        Task { @MainActor in state.tickFlashExpiry() }
                    }
                    Task { @MainActor in
                        await state.tickRecordGesture()
                    }
                }
            } catch {
                result = .failure(error)
            }
            for waiter in waiters { waiter.resume() }
            waiters.removeAll()
        }
    }

    /// Suspends until the launch settles (success or failure); returns at
    /// once when it already has. The tests await this before reading `result`.
    func settled() async {
        guard result == nil else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// Re-arms the keep-awake idle timer and restarts a stopped audio engine
    /// when the scene returns to the foreground: iOS resets
    /// `isIdleTimerDisabled` when the app backgrounds, so the launch-time arm
    /// alone leaves Auto-Lock to dim and lock the screen after the first
    /// backgrounding, and a backgrounding that was not an interruption posts
    /// no notification for the interruption recovery to act on — so the
    /// engine needs this transition's restart. Idempotent — every `.active`
    /// transition may call it; `restartAudioIfStopped()` is a guarded no-op
    /// while the engine runs. A failed launch keeps its contract and never
    /// touches the idle timer or the engine. A degraded launch (audio
    /// configuration or engine start threw at launch) also retries the audio
    /// bring-up on every transition, so the pads can recover without an app
    /// restart. A refused MIDI link start (`midiStartFailed`) is retried on
    /// the same transition.
    func sceneBecameActive() {
        guard case .success(let state) = result else { return }
        screenAwake.setKeptAwake(true)
        state.restartAudioIfStopped()
        if state.audioDegraded {
            Task { await state.retryAudio() }
        }
        // A refused MIDI link start is retryable here too: a transient
        // system refusal recovers without an app restart (the flag clears
        // only when the link is live again).
        if state.midiStartFailed {
            state.retryMIDILink()
        }
    }
}
