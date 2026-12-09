// RootView.swift — The app's status line and 4×4 pad grid. Part 1/5 of the
// app series: no haptics, per-sound colors, master volume, or grown-ups
// sheet — siblings own those.

import SwiftUI
import DrumPadCore

/// Status text plus a 4×4 grid of pads in reading order (pad index 0–15,
/// row-major). A pad is highlighted while `flashingPads` contains it.
struct RootView: View {
    @ObservedObject var appState: AppState

    private let columns = Array(repeating: GridItem(.flexible()), count: 4)

    var body: some View {
        VStack(spacing: 24) {
            Text(statusText)
                .font(.headline)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(0..<16, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 12)
                        .fill(appState.flashingPads.contains(index) ? Color.accentColor : Color.gray.opacity(0.25))
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .padding(.horizontal)
        }
        .padding()
    }

    /// "Connected"/"Disconnected" from the connection status, and "Ready"
    /// once mapped, "Listening for pads…" during discovery.
    private var statusText: String {
        let connection: String
        switch appState.connectionStatus {
        case .connected: connection = "Connected"
        case .disconnected: connection = "Disconnected"
        }
        let mapping = appState.isMapped ? "Ready" : "Listening for pads…"
        return "\(connection) — \(mapping)"
    }
}
