// DrumPadApp.swift — App entry point. Builds the session-backed AppState
// through a throwing factory; on failure the window shows a plain text
// error view instead of trapping at launch.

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
/// also starts the `MIDILink` so live controller traffic reaches the session.
@MainActor
final class AppStateLaunch: ObservableObject {
    let result: Result<AppState, Error>
    private var midiLink: MIDILink?

    init(sampleRate: Double = 48_000,
         kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping) {
        do {
            let state = try AppState.launch(sampleRate: sampleRate, kitAssignment: kitAssignment)
            result = .success(state)
            let link = MIDILink(appState: state)
            link.start()
            midiLink = link
        } catch {
            result = .failure(error)
        }
    }
}
