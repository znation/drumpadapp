// DrumPadApp.swift — App entry point. Builds the session-backed AppState
// through a throwing factory; on failure the window shows a plain text
// error view instead of trapping at launch.

import Foundation
import SwiftUI
import DrumPadCore

@main
struct DrumPadApp: App {
    @StateObject private var launch: AppStateLaunch = AppStateLaunch()

    var body: some Scene {
        WindowGroup {
            switch launch.result {
            case .success(let appState):
                RootView(appState: appState)
            case .failure(let error):
                Text("DrumPad could not start: \(error.localizedDescription)")
                    .padding()
            }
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
@MainActor
final class AppStateLaunch: ObservableObject {
    let result: Result<AppState, Error>
    private var midiLink: MIDILink?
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
         screenAwake: ScreenAwake = launchDefaultScreenAwake()) {
        do {
            let state = try AppState.launch(sampleRate: sampleRate, kitAssignment: kitAssignment)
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
                Task { @MainActor in
                    state.tickFlashExpiry()
                    // Async: the tick may await the mic's capture
                    // finalization at the 8 s auto-cap, which suspends
                    // instead of blocking the main thread.
                    await state.tickRecordGesture()
                }
            }
        } catch {
            result = .failure(error)
        }
    }
}
