// GrownUpsSheet.swift — The grown-ups ⚙️ sheet: remap (long-press gated),
// master volume, restore pad sounds (long-press gated), connection help,
// and about — all the app's chrome behind one gate (PLAN.md §10's
// "minimal chrome").

import SwiftUI
import DrumPadCore

/// The grown-ups sheet: Remap, Master volume, Recordings, How to connect,
/// and About.
///
/// The only persisted changes the app makes are a remap binding and the
/// remap reset, so both need a long-press (~0.6 s, matching the record
/// gesture's idiom) — a plain tap never starts, alters, or erases them.
/// "Restore pad sounds" persists nothing, but discarding this session's
/// recordings is destructive too, so it carries the same long-press gate.
/// Stopping learning, moving volume, opening help, and reading about are
/// plain taps: harmless.
struct GrownUpsSheet: View {
    @ObservedObject var appState: AppState
    @State private var showingHelp = false

    /// Long-press threshold for the remap control, matching the record
    /// gesture's arm delay (PLAN.md §8's 0.6 s idiom).
    private static let remapLongPressSeconds = 0.6

    var body: some View {
        NavigationView {
            List {
                Section("Remap") {
                    // Long-press starts learning; while learning, a plain
                    // tap stops it (stopping never persists anything).
                    Text(appState.learningPad == nil ? "Start remap" : "Stop learning")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                        .contentShape(Rectangle())
                        .onLongPressGesture(minimumDuration: Self.remapLongPressSeconds) {
                            if appState.learningPad == nil {
                                appState.startLearning(pad: 0)
                            }
                        }
                        .onTapGesture {
                            if appState.learningPad != nil {
                                appState.stopLearning()
                            }
                        }
                    // Destructive and persisted: same long-press gate as
                    // "Start remap" — a plain tap never erases the bindings.
                    Text("Reset remap")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                        .contentShape(Rectangle())
                        .onLongPressGesture(minimumDuration: Self.remapLongPressSeconds) {
                            appState.clearRemap()
                        }
                }
                Section("Master volume") {
                    Slider(value: Binding(
                        get: { appState.masterVolume },
                        set: { appState.setMasterVolume($0) }
                    ), in: 0...1)
                        .accessibilityLabel("Master volume")
                }
                Section("Recordings") {
                    // Destructive (discards this session's recordings) even
                    // though nothing is persisted: same long-press gate as
                    // "Reset remap" — a plain tap never erases them.
                    Text("Restore pad sounds")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                        .contentShape(Rectangle())
                        .onLongPressGesture(minimumDuration: Self.remapLongPressSeconds) {
                            appState.restorePadSounds()
                        }
                }
                Section("Connection") {
                    Button("How to connect") { showingHelp = true }
                }
                Section("About") {
                    Text(appState.kitName)
                    Text(appState.appVersion)
                    Text("DrumPad — recordings stay in memory and vanish when the app restarts.")
                }
            }
            .navigationTitle("Grown-ups")
        }
        .sheet(isPresented: $showingHelp) {
            HowToConnectView()
        }
    }
}
