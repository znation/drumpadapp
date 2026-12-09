// RootView.swift — The app's status line and 4×4 pad grid. Part 1/5 of the
// app series: no haptics, per-sound colors, master volume, or grown-ups
// sheet — siblings own those.

import SwiftUI
import DrumPadCore

/// Status text plus a 4×4 grid of pads in reading order (pad index 0–15,
/// row-major). A pad is highlighted while `flashingPads` contains it.
struct RootView: View {
    @ObservedObject var appState: AppState
    @State private var showingHelp = false

    private let columns = Array(repeating: GridItem(.flexible()), count: 4)

    var body: some View {
        VStack(spacing: 24) {
            HStack(spacing: 8) {
                Circle()
                    .fill(connectionDotColor)
                    .frame(width: 12, height: 12)
                    .accessibilityLabel(appState.connectionStatus == .connected
                        ? "Controller connected" : "Controller disconnected")
                Text(statusText)
                    .font(.headline)
                Spacer()
                Button("How to connect") { showingHelp = true }
                    .font(.subheadline)
            }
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
        .sheet(isPresented: $showingHelp) {
            HowToConnectView()
        }
    }

    /// Green when connected, gray otherwise — a switch over `ConnectionStatus`
    /// with no default-less gap.
    private var connectionDotColor: Color {
        switch appState.connectionStatus {
        case .connected: return .green
        case .disconnected: return .gray
        }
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

/// The "How to connect" ship help: pair the SMC-PAD over Bluetooth MIDI
/// inside this app (Settings-level pairing is known to break the app
/// connection), with USB-C as the zero-config fallback.
struct HowToConnectView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How to connect")
                .font(.title2.bold())
            Text("1. Open Control in this app's Bluetooth MIDI pairing and pair your SMC-PAD there — not in iOS Settings.")
            Text("2. If a connection fails, forget/unpair the SMC-PAD in iOS Settings first, then pair again inside the app.")
            Text("3. No Bluetooth? Plug the SMC-PAD in over USB-C — it works with no setup.")
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}
