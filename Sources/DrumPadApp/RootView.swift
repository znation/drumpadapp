// RootView.swift — The app's status line, numbered 4×4 pad grid, the
// master-volume slider behind the grown-ups long-press gate, the remap
// button, and the pad long-press record gesture with its mic-permission
// pre-prompt.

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
    /// Recording pre-prompt (§8): shown on the first long-press while access
    /// is `.notDetermined`; its confirm button triggers the system request.
    @State private var showingMicPrompt = false
    /// The pad whose long-press triggered the pre-prompt, pressed for real
    /// once access is granted.
    @State private var promptPad: Int? = nil
    /// True once the pre-prompt has shown: after the first decision it never
    /// shows again (§8's "on first long-press only").
    @State private var micPromptShown = false
    /// True once the pad's drag gesture has pressed for this touch — repeated
    /// `.onChanged` calls must not re-press.
    @State private var pressing = false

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
                        .fill(padFillColor(index))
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
                        // Zero-distance drag: the first change presses the
                        // record gesture (arming at 0.6 s via the app's
                        // ticker) and release stops it. Simultaneous so the
                        // remap tap gesture still works while recording.
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in
                                    guard !pressing else { return }
                                    pressing = true
                                    beginRecord(onPad: index)
                                }
                                .onEnded { _ in
                                    guard pressing else { return }
                                    pressing = false
                                    appState.recordRelease()
                                }
                        )
                        // Reading-order identity: top-left pad is 1, labels
                        // run 1…16 row-major, matching the hardware grid.
                        .overlay(Text("\(index + 1)")
                            .font(.headline))
                        // Press response: a flashing pad swells briefly
                        // (scale + brightness) so a strike reads as a hit;
                        // non-flashing pads stay static. Fill colors and the
                        // flash-list semantics are unchanged.
                        .scaleEffect(appState.flashingPads.contains(index) ? 1.05 : 1.0)
                        .brightness(appState.flashingPads.contains(index) ? 0.12 : 0.0)
                        .animation(.easeOut(duration: 0.12), value: appState.flashingPads)
                }
            }
            .padding(.horizontal)
        }
        .padding()
        .sheet(isPresented: $showingHelp) {
            HowToConnectView()
        }
        .alert("Record from the microphone?", isPresented: $showingMicPrompt) {
            Button("Allow") {
                appState.requestMicPermission { granted in
                    if granted, let pad = promptPad {
                        appState.recordPress(pad: pad)
                    }
                    promptPad = nil
                }
            }
            Button("Don't Allow", role: .cancel) { promptPad = nil }
        } message: {
            Text("DrumPad records from the microphone only to let you replace a pad's sound. Nothing is saved or shared.")
        }
    }

    /// Routes the start of a pad long-press: the pre-prompt shows on the
    /// first press while access is `.notDetermined` (its confirm button then
    /// requests access and presses for real); a denied press no-ops (the
    /// AppState guard also blocks it). Granted presses go straight through.
    private func beginRecord(onPad index: Int) {
        switch appState.permissionStatus {
        case .granted:
            appState.recordPress(pad: index)
        case .notDetermined where !micPromptShown:
            micPromptShown = true
            promptPad = index
            showingMicPrompt = true
        case .notDetermined, .denied:
            break
        }
    }

    /// Solid red while the pad records (§8's "red pulse" indicator), accent
    /// while flashing, and otherwise the pad's kit-sound color from
    /// `KitPalette` — one stable, distinct hue per sound (PLAN.md §10). A pad
    /// with no kit sound (defensive) falls back to dim gray.
    private func padFillColor(_ index: Int) -> Color {
        if appState.recordingPad == index {
            return .red
        }
        if appState.flashingPads.contains(index) {
            return Color.accentColor
        }
        if let sound = appState.kitSound(forPad: index) {
            return Color(hue: KitPalette.hue(for: sound),
                         saturation: KitPalette.saturation,
                         brightness: KitPalette.brightness)
        }
        return Color.gray.opacity(0.25)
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
