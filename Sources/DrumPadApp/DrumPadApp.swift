// DrumPadApp.swift — App entry point: the window, the launch outcome switch
// (spinner / grid / plain-text error), and the scene-phase modifiers that
// wire foreground/background transitions to `AppStateLaunch` and `AppState`.
// The launch coordinator itself lives in AppStateLaunch.swift.

import Foundation
import SwiftUI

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

/// Attaches a scene-phase change handler with the app's availability floor:
/// below macOS 14 / iOS 17 no observer attaches at all (the shipping app is
/// iOS 17+; the macOS floor is a dev-only convenience) — the same fallback
/// `RecordAbort`, `SweepStop`, and `ScreenAwakeRearm` each document.
private extension View {
    @ViewBuilder
    func observingScenePhase(_ scenePhase: ScenePhase,
                             _ handler: @escaping (ScenePhase) -> Void) -> some View {
        if #available(macOS 14, iOS 17, *) {
            onChange(of: scenePhase) { _, newPhase in handler(newPhase) }
        } else {
            self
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
        content.observingScenePhase(scenePhase) { newPhase in
            abortIfPhase(newPhase)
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
        content.observingScenePhase(scenePhase) { newPhase in
            guard newPhase == .background else { return }
            guard case .success(let appState) = launch.result else { return }
            appState.stopTestSweep()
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
        content.observingScenePhase(scenePhase) { phase in
            guard phase == .active else { return }
            launch.sceneBecameActive()
        }
    }
}
