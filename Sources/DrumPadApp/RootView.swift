// RootView.swift — The app's top bar (connection dot, status, kit name, and
// the grown-ups ⚙️ button) and the numbered 4×4 pad grid in reading order.
// All chrome beyond the grid lives in `GrownUpsSheet`, except the pad
// long-press record gesture with its mic-permission pre-prompt.

import SwiftUI
import DrumPadCore

/// Status line plus a 4×4 grid of pads in reading order (pad index 0–15,
/// row-major). A pad is highlighted while `flashingPads` contains it. The
/// top bar's ⚙️ button opens the grown-ups sheet — remap, master volume,
/// test-all-pads sweep, haptics toggle, recorded pads, restore pad sounds,
/// connection help, controller activity, and about are all behind it, so a
/// child mashing pads cannot reach a persisted change.
struct RootView: View {
    @ObservedObject var appState: AppState
    /// The grown-ups sheet (§10's single chrome gate): remap, master volume,
    /// test-all-pads sweep, haptics toggle, recorded pads, restore pad sounds,
    /// connection help, controller activity, and about. Opens only from the ⚙️
    /// button.
    @State private var showingGrownUps = false
    /// Recording pre-prompt (§8): shown on the first long-press while access
    /// is `.notDetermined`; its confirm button triggers the system request.
    @State private var showingMicPrompt = false
    /// The pre-prompt's press bookkeeping (which pad is pending, whether the
    /// prompt has shown). Extracted so the orphaned-press fix is testable:
    /// a press whose drag ends before the alert is answered is discarded.
    @State private var promptGate = RecordPromptGate()
    /// Tracks which pad holds the active record press — repeated `.onChanged`
    /// calls must not re-press, and a release must only end the gesture of the
    /// pad that started it (a shared Bool let any second finger's release end
    /// the first finger's recording).
    @State private var pressTracker = PadPressTracker()
    /// System Reduce Motion (vestibular sensitivity): suppresses the strike
    /// swell/brightness animation; the fill-color flash stays in both modes.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // The grid's shape comes from `PadLayout` — the single definition of the
    // 4×4 geometry — not a fresh literal here.
    private let columns = Array(repeating: GridItem(.flexible()), count: PadLayout.columns)

    var body: some View {
        VStack(spacing: 24) {
            HStack(spacing: 8) {
                Circle()
                    .fill(connectionDotColor)
                    .frame(width: 12, height: 12)
                    .accessibilityLabel(Self.connectionDotLabel(connection: appState.connectionStatus))
                Text(Self.statusText(connection: appState.connectionStatus, isMapped: appState.isMapped,
                                     observedCount: appState.autoMapObservedCount))
                    .font(.headline)
                Text(appState.kitName)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    showingGrownUps = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Grown-ups settings")
            }
            // A degraded launch (the audio session or engine failed at
            // launch) stays visible: the user must be able to tell a broken
            // audio stack from a muted one.
            statusNote(Self.degradedAudioNote(audioDegraded: appState.audioDegraded))
            // A definitive Bluetooth blocker (permission denied or the radio
            // off) explains why no pads are found on the main screen itself,
            // so a grown-up need not open the ⚙️ sheet to learn it; independent
            // of the degraded-audio note — both can render together.
            statusNote(Self.bluetoothBlockerNote(connection: appState.connectionStatus,
                                                 blocker: appState.bluetoothBlocker))
            // A refused MIDI start (onStartFailure) gets the same treatment:
            // the main screen names why no controller can connect. Own slot —
            // a degraded audio stack and a refused MIDI start can show both.
            statusNote(Self.midiStartFailedNote(midiStartFailed: appState.midiStartFailed))
            // Recording is a grown-up gesture with no visible affordance
            // until it happens; the hint keeps it discoverable without
            // putting any control within a child's reach.
            Text("Hold a pad to record a replacement sound")
                .font(.footnote)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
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
                            // A quick tap strikes the pad (sound + flash) —
                            // unless learn mode is armed, in which case the
                            // tap retargets learning instead of triggering.
                            if appState.learningPad != nil {
                                appState.startLearning(pad: index)
                            } else {
                                appState.strike(pad: index, velocity: Self.tapStrikeVelocity)
                            }
                        }
                        // Zero-distance drag: the first change presses the
                        // record gesture (arming at 0.6 s via the app's
                        // ticker) and release stops it. Simultaneous so the
                        // remap tap gesture still works while recording.
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in
                                    guard pressTracker.begin(pad: index) else { return }
                                    beginRecord(onPad: index)
                                }
                                .onEnded { _ in
                                    guard pressTracker.end(pad: index) else { return }
                                    // If this drag triggered the pre-prompt,
                                    // its deferred press is now orphaned (the
                                    // finger is gone) and the gate discards
                                    // it, so answering the alert can never
                                    // arm an unattended recording.
                                    promptGate.dragEnded(pad: index)
                                    // Async: the release awaits the mic's
                                    // finalization, which suspends instead
                                    // of blocking the main thread.
                                    Task { await appState.recordRelease() }
                                }
                        )
                        // Reading-order identity: top-left pad is 1, labels
                        // run 1…16 row-major, matching the hardware grid.
                        .overlay(Text("\(index + 1)")
                            .font(.headline))
                        // VoiceOver identity: "Pad N" matching the visible
                        // number overlay, plus a ", recorded" clause when the
                        // pad holds a session recording, announced as a button.
                        // Additive metadata — no behavior changes.
                        .accessibilityLabel(Self.padAccessibilityLabel(pad: index,
                                                                       recorded: appState.recordedPads.contains(index)))
                        .accessibilityAddTraits(.isButton)
                        // VoiceOver record access: the record gesture is a
                        // zero-distance drag, which VoiceOver cannot perform,
                        // so the named rotor action arms the record gesture
                        // through the same `beginRecord`/`RecordPromptGate`
                        // route the drag's first touch uses. While any
                        // recording is in flight (app-wide single —
                        // `recordingPad` is one mirror) the action's wording
                        // flips to "Stop recording" and activation ends the
                        // in-flight gesture via `recordRelease()`, exactly as
                        // the drag's release does. Additive: the default
                        // double-tap (strike / learning retarget) is unchanged.
                        .accessibilityAction(named: Self.padRecordActionName(recording: appState.recordingPad != nil)) {
                            if appState.recordingPad != nil {
                                Task { await appState.recordRelease() }
                            } else {
                                beginRecord(onPad: index)
                            }
                        }
                        // Recording countdown: the seconds left before the
                        // 8 s auto-cap, shown on the red pad while it records
                        // ("8"…"1" as the recording ages). Pure read-out of
                        // `recordingSecondsRemaining` with ceil — the view
                        // adds no timing logic; nothing shows once the mirror
                        // is nil (gesture not recording).
                        .overlay {
                            if appState.recordingPad == index,
                               let remaining = appState.recordingSecondsRemaining {
                                Text("\(Int(ceil(remaining)))")
                                    .font(.headline)
                                    .fontWeight(.bold)
                                    .foregroundColor(.white)
                            }
                        }
                        // Press response: a flashing pad swells briefly
                        // (scale + brightness) so a strike reads as a hit;
                        // non-flashing pads stay static. Fill colors and the
                        // flash-list semantics are unchanged. Under Reduce
                        // Motion the swell collapses to 1.0/0.0 and the
                        // implicit animation is not attached — the color flash
                        // alone signals the strike.
                        .scaleEffect(appState.flashingPads.contains(index) ? padSwell.scale : 1.0)
                        .brightness(appState.flashingPads.contains(index) ? padSwell.brightness : 0.0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                                   value: appState.flashingPads)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .padding(.horizontal)
        }
        .padding()
        // Dismissing the sheet for any reason cancels an armed remap learn
        // mode, so an abandoned "Start remap" never strands the session:
        // after a close, strikes trigger normally and recording is not
        // blocked. A completed bind already consumed `learningPad` inside
        // `routedOutcome`, so this is a no-op then. The dismissal also
        // cancels an in-flight "Test all pads" sweep: closing the sheet
        // must not leave the kit playing on its own.
        .sheet(isPresented: $showingGrownUps, onDismiss: {
            appState.stopLearning()
            appState.stopTestSweep()
        }) {
            GrownUpsSheet(appState: appState)
        }
        .alert(Self.micPromptTitle, isPresented: $showingMicPrompt) {
            Button("Allow") {
                appState.requestMicPermission { granted in
                    // The gate returns the pad to press for real only if the
                    // originating drag is still live; an orphaned press (the
                    // drag ended before the answer) presses nothing.
                    if let pad = promptGate.answer(granted: granted) {
                        Task { await appState.recordPress(pad: pad) }
                    }
                }
            }
            Button("Don't Allow", role: .cancel) {
                promptGate.answer(granted: false)
            }
        } message: {
            Text(Self.micPromptMessage)
        }
    }

    /// The mic pre-prompt's title and message — the app's privacy promise in
    /// user-facing wording. Pure statics so
    /// `PrivacyPromiseWordingTests` can pin the promise against a quiet copy
    /// edit; the "Allow"/"Don't Allow" buttons are system chrome, not a
    /// promise, and stay inline.
    static let micPromptTitle = "Record from the microphone?"
    static let micPromptMessage = "Hold a pad down for a moment to record its sound; release keeps the new sound. DrumPad records only to replace a pad's sound. Nothing is saved or shared."

    /// On-screen taps strike at the hardware's full level (velocity 127 → gain 1.0),
    /// matching the SMC-PAD's fixed velocity so a tap sounds as loud as a physical strike.
    static let tapStrikeVelocity = 127

    /// Routes the start of a pad long-press: the pre-prompt shows on the
    /// first press while access is `.notDetermined` (its confirm button then
    /// requests access and presses for real); a denied press no-ops (the
    /// gesture's guard also blocks it). Granted presses go straight through.
    private func beginRecord(onPad index: Int) {
        switch promptGate.beginPress(pad: index, permission: appState.permissionStatus) {
        case .pressNow(let pad):
            Task { await appState.recordPress(pad: pad) }
        case .showPrompt:
            showingMicPrompt = true
        case .ignore:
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

    /// The status-area note style, in one place: an orange footnote, rendered
    /// only when the note is non-nil. Each note keeps its own slot — several
    /// can render together.
    private func statusNote(_ note: String?) -> some View {
        Group {
            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundColor(.orange)
            }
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

    /// "Connected"/"Disconnected" from the connection status, "Ready"
    /// once mapped, and "Listening for pads… N/16" during discovery — the
    /// count of distinct notes auto-map has observed so far, over
    /// `PadLayout.padRange.count` (the single 16-pad definition;
    /// `PadMapper.padCount` derives from it but is internal to
    /// DrumPadCore). Pure static formatter so `RootViewStatusTests` can
    /// pin the exact wording. The count is unused once mapped.
    static func statusText(connection: ConnectionStatus, isMapped: Bool, observedCount: Int) -> String {
        let connectionWord: String
        switch connection {
        case .connected: connectionWord = "Connected"
        case .disconnected: connectionWord = "Disconnected"
        }
        let mapping = isMapped ? "Ready"
            : "Listening for pads… \(observedCount)/\(PadLayout.padRange.count)"
        return "\(connectionWord) — \(mapping)"
    }

    /// Status-area note shown when the launch degraded to silence (the audio
    /// session configuration or engine start threw): separates a broken audio
    /// stack from a muted one. Pure static formatter so `RootViewStatusTests`
    /// can pin the exact wording.
    static func degradedAudioNote(audioDegraded: Bool) -> String? {
        audioDegraded
            ? "Audio unavailable — pads are silent; retrying on the next foreground return"
            : nil
    }

    /// Status-area note shown when Bluetooth definitively blocks pad discovery
    /// and no controller is connected: the main-screen analogue of the
    /// grown-ups sheet's blocker row, minus its "close and reopen this sheet"
    /// clause (wrong outside the sheet). nil while connected — a connected
    /// session is never second-guessed — and nil when no blocker is reported.
    /// Pure static formatter so `RootViewStatusTests` can pin the exact wording.
    static func bluetoothBlockerNote(connection: ConnectionStatus, blocker: BluetoothBlocker?) -> String? {
        guard connection != .connected else { return nil }
        switch blocker {
        case .denied:
            return "Bluetooth is off for DrumPad. Turn it on in the Settings "
                + "app (Settings → DrumPad)."
        case .poweredOff:
            return "Bluetooth is off on this iPad. Turn Bluetooth on."
        case nil:
            return nil
        }
    }

    /// Main-screen note shown when CoreMIDI start was refused: names why no
    /// controller can connect and that the retry happens on the next
    /// foreground return (`retryMIDILink()` clears the flag only on success,
    /// so a connected session never shows it). Pure static formatter so
    /// `RootViewStatusTests` can pin the exact wording; the sheet's row owns
    /// its own wording in `GrownUpsSheetWording.midiStartFailedRow`.
    static func midiStartFailedNote(midiStartFailed: Bool) -> String? {
        midiStartFailed
            ? "Could not start MIDI — no controller can connect; retrying on the next foreground return"
            : nil
    }

    /// VoiceOver announcement on a grid pad — 1-based, matching the pad's
    /// visible number overlay and `PadLayout.readingOrder` (top-left pad is
    /// index 0 → "Pad 1"), with a ", recorded" clause when the pad holds a
    /// session recording so a blind grown-up browsing the grid hears which
    /// pads were replaced; wording pinned by `RootViewStatusTests`.
    static func padAccessibilityLabel(pad index: Int, recorded: Bool) -> String {
        recorded ? "Pad \(index + 1), recorded" : "Pad \(index + 1)"
    }

    /// Named VoiceOver rotor action on a pad cell: "Record" while no
    /// recording is in flight (activation arms the record gesture), "Stop
    /// recording" while one is (activation ends it). Pure static so
    /// `RootViewStatusTests` pins the wording; the Start/Stop pattern
    /// follows `GrownUpsSheet.remapRowTitle`.
    static func padRecordActionName(recording: Bool) -> String {
        recording ? "Stop recording" : "Record"
    }

    /// Strike-swell amounts for a pad cell: the default swell (scale 1.05,
    /// brightness 0.12) when motion is allowed, or nothing (1.0 / 0.0) under
    /// the system's Reduce Motion setting. Pinned by `RootViewStatusTests`.
    static func flashSwell(reduceMotion: Bool) -> (scale: Double, brightness: Double) {
        reduceMotion ? (1.0, 0.0) : (1.05, 0.12)
    }

    /// The swell this view applies, from `flashSwell` and the environment's
    /// `accessibilityReduceMotion`.
    private var padSwell: (scale: Double, brightness: Double) {
        Self.flashSwell(reduceMotion: reduceMotion)
    }

    /// VoiceOver announcement on the status dot — exhaustive switch, no
    /// ternary; wording pinned by `RootViewStatusTests`.
    static func connectionDotLabel(connection: ConnectionStatus) -> String {
        switch connection {
        case .connected: return "Controller connected"
        case .disconnected: return "Controller disconnected"
        }
    }
}

/// The "How to connect" ship help: pair the SMC-PAD over Bluetooth MIDI
/// inside this app (Settings-level pairing is known to break the app
/// connection), with USB-C as the zero-config fallback.
struct HowToConnectView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(Self.helpTitle)
                .font(.title2.bold())
            Text(Self.stepBluetoothPairing)
            Text(Self.stepSettingsRecovery)
            Text(Self.stepUSBFallback)
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    /// The connection-help promise: pair inside the app (Settings-level
    /// pairing breaks the app connection), recover via iOS Settings on a
    /// failed connect, USB-C as the zero-config fallback. Pure statics so
    /// `PrivacyPromiseWordingTests` pins each line's exact wording.
    static let helpTitle = "How to connect"
    static let stepBluetoothPairing = "1. With Bluetooth on, pair your SMC-PAD from inside DrumPad — never pair it in iOS Settings."
    static let stepSettingsRecovery = "2. If a connection fails, forget/unpair the SMC-PAD in iOS Settings first, then pair again inside the app."
    static let stepUSBFallback = "3. No Bluetooth? Plug the SMC-PAD in over USB-C — it works with no setup."
}
