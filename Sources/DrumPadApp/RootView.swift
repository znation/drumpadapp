// RootView.swift — The app's status line, numbered 4×4 pad grid, and the
// master-volume slider the grown-ups long-press gesture reveals.

import SwiftUI
import DrumPadCore

/// Status text plus a 4×4 grid of pads in reading order (pad index 0–15,
/// row-major). A pad is highlighted while `flashingPads` contains it.
struct RootView: View {
    @ObservedObject var appState: AppState
    @State private var showingHelp = false
    /// Grown-ups gate: the master-volume slider is hidden until a long-press
    /// on the status text reveals it — tap gestures on pads never reach it.
    @State private var showingVolume = false

    // The grid's shape comes from `PadLayout` — the single definition of the
    // 4×4 geometry — not a fresh literal here.
    private let columns = Array(repeating: GridItem(.flexible()), count: PadLayout.columns)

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
                    .onLongPressGesture { showingVolume.toggle() }
                Spacer()
                Button(appState.learningPad == nil ? "Remap" : "Stop learning") {
                    if appState.learningPad == nil {
                        appState.startLearning(pad: 0)
                    } else {
                        appState.stopLearning()
                    }
                }
                .font(.subheadline)
                Button("How to connect") { showingHelp = true }
                    .font(.subheadline)
            }
            if showingVolume {
                VStack(spacing: 4) {
                    Text("Master volume")
                        .font(.subheadline)
                    Slider(value: Binding(
                        get: { appState.masterVolume },
                        set: { appState.setMasterVolume($0) }
                    ), in: 0...1)
                        .accessibilityLabel("Master volume")
                }
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(PadLayout.readingOrder(), id: \.self) { index in
                    RoundedRectangle(cornerRadius: 12)
                        .fill(appState.flashingPads.contains(index) ? Color.accentColor : Color.gray.opacity(0.25))
                        .aspectRatio(1, contentMode: .fit)
                        .overlay(
                            // While learning, tapping a pad retargets the
                            // gesture to it, and the waiting pad gets a
                            // distinct border so the grown-up sees which
                            // pad is expecting a strike.
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(appState.learningPad == index ? Color.accentColor : Color.clear,
                                        lineWidth: appState.learningPad == index ? 3 : 0)
                        )
                        .onTapGesture {
                            if appState.learningPad != nil {
                                appState.startLearning(pad: index)
                            }
                        }
                        // Reading-order identity: top-left pad is 1, labels
                        // run 1…16 row-major, matching the hardware grid.
                        .overlay(Text("\(index + 1)")
                            .font(.headline))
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
