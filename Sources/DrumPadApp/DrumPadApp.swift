// DrumPadApp.swift — App entry point. Builds the session-backed AppState
// through a throwing factory; on failure the window shows a plain text
// error view instead of trapping at launch.

import Foundation
import SwiftUI
import DrumPadCore

@main
struct DrumPadApp: App {
    @StateObject private var launch: AppStateLaunch = AppStateLaunch()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                switch launch.result {
                case .none:
                    // The async launch is in flight (the audio-session
                    // activation awaits the system); brief by design.
                    ProgressView()
                case .success(let appState):
                    RootView(appState: appState)
                case .failure(let error):
                    Text("DrumPad could not start: \(error.localizedDescription)")
                        .padding()
                }
            }
            .modifier(RecordAbort(launch: launch, scenePhase: scenePhase, phase: .background))
            .modifier(RecordAbort(launch: launch, scenePhase: scenePhase, phase: .active))
            .modifier(ScreenAwakeRearm(launch: launch, scenePhase: scenePhase))
            .modifier(SweepStop(launch: launch, scenePhase: scenePhase))
        }
    }
}

/// Aborts an in-flight record gesture on one scene-phase transition,
/// parameterized by the phase that triggers it. The app attaches it twice:
///
/// - `.background` — a recording that started and then keeps running
///   unattended contradicts the pre-prompt's "Nothing is saved or shared."
///   promise even though nothing is persisted.
/// - `.active` — the transition to `.background` is the app's last moment
///   to end a gesture before the child is back, but a gesture can outlive
///   the transition that ended it (the app suspended or was reinstalled
///   while `captureArmed` was still true, so the `.background` handler
///   never ran). `.active` is the last moment the app controls before the
///   child is back, so any in-flight gesture ends there, unconditionally.
///   `abortRecordGesture()` on an idle session is a pinned no-op, so the
///   common `.active` transition (no gesture in flight) changes nothing
///   observable.
///
/// `.inactive` changes nothing, so a control-center pull must not kill a
/// recording.
/// Below the macOS 14 / iOS 17 floor (the shipping app is iOS 17+; the
/// macOS floor is a dev-only convenience) no observer attaches, matching
/// the ticker's availability fallback pattern.
private struct RecordAbort: ViewModifier {
    let launch: AppStateLaunch
    let scenePhase: ScenePhase
    /// The scene phase that aborts an in-flight gesture (`.background` or
    /// `.active`); any other phase is ignored.
    let phase: ScenePhase

    func body(content: Content) -> some View {
        if #available(macOS 14, iOS 17, *) {
            content.onChange(of: scenePhase) { _, newPhase in
                abortIfPhase(newPhase)
            }
        } else {
            content
        }
    }

    private func abortIfPhase(_ newPhase: ScenePhase) {
        guard newPhase == phase else { return }
        guard case .success(let appState) = launch.result else { return }
        Task { @MainActor in
            await appState.abortRecordGesture()
        }
    }
}

/// Ends an in-flight "Test all pads" sweep when the scene backgrounds:
/// the app holds no background-audio entitlement, so iOS suspends the app
/// mid-sweep and interrupts the audio engine — and a suspended sweep would
/// otherwise resume on foreground (the `.active` transition restarts the
/// engine), playing the remaining pads after the grown-up walked away from
/// the iPad. `stopTestSweep()` cancels the sweep's `Task`, so the sweep ends
/// exactly as sheet dismissal ends it (`RootView`'s `onDismiss:`), and
/// `Task.isCancelled` survives suspension — unlike the record gesture's
/// `captureArmed` case, no state can outlive the transition, so no `.active`
/// counterpart is needed. `.inactive` (a Control Center pull) changes
/// nothing, the same reading `RecordAbort`'s doc gives. `stopTestSweep()` is
/// synchronous and a pinned no-op when idle, so no `Task` wrapper is needed.
/// Below the macOS 14 / iOS 17 floor no observer attaches, matching
/// `RecordAbort`.
private struct SweepStop: ViewModifier {
    let launch: AppStateLaunch
    let scenePhase: ScenePhase

    func body(content: Content) -> some View {
        if #available(macOS 14, iOS 17, *) {
            content.onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .background else { return }
                guard case .success(let appState) = launch.result else { return }
                appState.stopTestSweep()
            }
        } else {
            content
        }
    }
}

/// Re-arms everything the OS resets on backgrounding when the scene returns
/// to the foreground: iOS resets `isIdleTimerDisabled` when the app
/// backgrounds, so the launch-time arm does not survive the first
/// backgrounding — after a notification, a swipe-up, or a Control Center
/// pull, Auto-Lock would otherwise dim and lock the screen mid-session, and
/// a child playing with the hardware pad never touches the screen to hold it
/// awake. The same transition (`sceneBecameActive()`) also restarts a stopped
/// audio engine, the other OS-reset state the transition owns. Below the
/// macOS 14 / iOS 17 floor no observer attaches, matching `RecordAbort`.
private struct ScreenAwakeRearm: ViewModifier {
    let launch: AppStateLaunch
    let scenePhase: ScenePhase

    func body(content: Content) -> some View {
        if #available(macOS 14, iOS 17, *) {
            content.onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                launch.sceneBecameActive()
            }
        } else {
            content
        }
    }
}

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
    /// restart.
    func sceneBecameActive() {
        guard case .success(let state) = result else { return }
        screenAwake.setKeptAwake(true)
        state.restartAudioIfStopped()
        if state.audioDegraded {
            Task { await state.retryAudio() }
        }
    }
}
