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
/// can render.
@MainActor
final class AppStateLaunch: ObservableObject {
    let result: Result<AppState, Error>

    init(sampleRate: Double = 48_000,
         kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping) {
        do {
            result = .success(try AppState(sampleRate: sampleRate, kitAssignment: kitAssignment))
        } catch {
            result = .failure(error)
        }
    }
}
