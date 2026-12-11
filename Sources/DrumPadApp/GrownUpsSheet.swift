// GrownUpsSheet.swift — The grown-ups ⚙️ sheet: remap (long-press gated),
// master volume, recorded-pads row, restore pad sounds (long-press gated),
// connection help, controller activity, and about — all the app's chrome
// behind one gate (PLAN.md §10's "minimal chrome").

import SwiftUI
import DrumPadCore

/// The grown-ups sheet: Remap, Master volume, Recordings, Connection,
/// Controller activity, and About.
///
/// The Connection section's read-only row names the connected controller
/// endpoint (`appState.connectedControllerName`, "No controller connected"
/// when none is) — a plain read-out of connection state, same harmlessness
/// class as reading About, so a tap-free text row.
///
/// The app's persisted changes are a remap binding, the remap reset, and
/// the master volume; the two remap ones need a long-press (~0.6 s,
/// matching the record gesture's idiom) — a plain tap never starts,
/// alters, or erases them.
/// "Restore pad sounds" persists nothing, but discarding this session's
/// recordings is destructive too, so it carries the same long-press gate.
/// The Recordings section's read-only row lists the session's recorded
/// pads (`appState.recordedPads`) — an in-memory read, same harmlessness
/// class as reading About, so a plain tap-free text row. Stopping learning,
/// moving volume, opening help, reading about, and the read-only Controller
/// activity monitor (its Clear button empties an in-memory log that vanishes
/// on relaunch anyway) are plain taps: harmless.
struct GrownUpsSheet: View {
    @ObservedObject var appState: AppState
    @State private var showingHelp = false

    /// Long-press threshold for the remap control, matching the record
    /// gesture's arm delay (PLAN.md §8's 0.6 s idiom).
    private static let remapLongPressSeconds = 0.6

    /// A full-width text row gated behind a ~0.6 s long press — the app's
    /// gate for destructive actions — with an optional plain-tap action for
    /// rows that also toggle. Every long-press row shares this frame, hit
    /// shape, and threshold so a styling or timing change moves all of them.
    private struct LongPressRow: View {
        let title: String
        let seconds: Double
        let onLongPress: () -> Void
        var onTap: (() -> Void)?

        var body: some View {
            Text(title)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: seconds) { onLongPress() }
                .modifier(OptionalTap(onTap: onTap))
                // VoiceOver has no long-press gesture, so the touch gate
                // would lock these rows out for a blind grown-up: announce
                // the row as a button and let VoiceOver's double-tap (magic
                // tap) fire the gated closure — an intentional VoiceOver
                // action is a grown-up act. Touch semantics are untouched.
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onLongPress() }
                .modifier(OptionalNamedAction(name: GrownUpsSheet.stopActionName, action: onTap))
        }
    }

    /// Attaches a named rotor action only for rows that also carry a plain
    /// tap (the remap row's "Stop" action disarms learning); rows without
    /// an `action` expose no named action.
    private struct OptionalNamedAction: ViewModifier {
        let name: String
        let action: (() -> Void)?

        func body(content: Content) -> some View {
            if let action {
                content.accessibilityAction(named: name) { action() }
            } else {
                content
            }
        }
    }

    /// Attaches `onTap` only when a row actually wants a plain-tap action;
    /// an empty `onTapGesture` would swallow taps on rows that don't.
    private struct OptionalTap: ViewModifier {
        let onTap: (() -> Void)?

        func body(content: Content) -> some View {
            if let onTap {
                content.onTapGesture { onTap() }
            } else {
                content
            }
        }
    }

    /// A read-only, tap-free read-out row in secondary style — the sheet's
    /// one styling decision for state read-outs (remap shortfall, stale
    /// remap, blocked mic, failed recording, Bluetooth blocker, empty
    /// activity log), so a
    /// styling change moves all of them, same rationale as `LongPressRow`.
    /// Renders nothing when `text` is nil (the read-out's own condition).
    private struct ReadoutRow: View {
        let text: String?

        var body: some View {
            if let text {
                Text(text)
                    .foregroundStyle(.secondary)
            } else {
                EmptyView()
            }
        }
    }

    var body: some View {
        NavigationView {
            List {
                Section("Remap") {
                    // Launch-time read-out of corrupt persisted bindings:
                    // the flag is fixed at launch, so the row shows for the
                    // whole session after a corrupt load — a read-out of a
                    // fact that stays true (the bindings were cleared).
                    ReadoutRow(text: Self.corruptRemapRow(
                        rejectedAtLaunch: appState.remapBindingsRejectedAtLaunch
                    ))
                    // Read-out of discovery shortfall: while the session is
                    // unmapped, say how many pads auto-map has seen and point
                    // at manual remap — tap-free, nothing persisted, and gone
                    // the moment auto-map completes.
                    ReadoutRow(text: Self.remapShortfallRow(
                        isMapped: appState.isMapped,
                        observedCount: appState.autoMapObservedCount
                    ))
                    // Long-press starts learning; while learning, a plain
                    // tap stops it (stopping never persists anything).
                    LongPressRow(
                        title: Self.remapRowTitle(learningPad: appState.learningPad),
                        seconds: Self.remapLongPressSeconds,
                        onLongPress: {
                            if appState.learningPad == nil {
                                appState.startLearning(pad: 0)
                            }
                        },
                        onTap: {
                            if appState.learningPad != nil {
                                appState.stopLearning()
                            }
                        }
                    )
                    // Stale-remap read-out: when 16 distinct strikes from the
                    // controller have failed while a manual remap is held, say
                    // so and point at "Reset remap" — tap-free, nothing
                    // persisted, gone the moment a bound note sounds again or
                    // the remap is reset.
                    ReadoutRow(text: Self.staleRemapRow(
                        remapLooksStale: appState.remapLooksStale
                    ))
                    // Destructive and persisted: same long-press gate as
                    // "Start remap" — a plain tap never erases the bindings.
                    LongPressRow(
                        title: "Reset remap",
                        seconds: Self.remapLongPressSeconds,
                        onLongPress: { appState.clearRemap() }
                    )
                }
                Section("Master volume") {
                    Slider(value: Binding(
                        get: { appState.masterVolume },
                        set: { appState.setMasterVolume($0) }
                    ), in: PadSession.volumeRange)
                        .accessibilityLabel("Master volume")
                }
                Section("Sounds") {
                    // Non-destructive: the sweep only plays sound — no
                    // binding, recording, or persistence changes — so the
                    // same plain-tap harmlessness class as "How to
                    // connect"; no `LongPressRow` gate. Ignored while a
                    // recording is armed (`AppState.toggleTestSweep`).
                    Button(Self.testSweepRowTitle(isSweeping: appState.isTestSweeping)) {
                        appState.toggleTestSweep()
                    }
                    // Non-destructive config: the toggle stores the haptics
                    // preference (the same plain-tap harmlessness class as the
                    // sweep above — flipping it persists a config bit and
                    // nothing else); no `LongPressRow` gate.
                    Toggle(Self.hapticsToggleTitle, isOn: Binding(
                        get: { appState.hapticsEnabled },
                        set: { appState.setHapticsEnabled($0) }
                    ))
                }
                Section("Recordings") {
                    // When microphone access is denied, recording is a
                    // silent no-op and iOS never re-prompts — say why the
                    // feature is off and where the grown-up can fix it.
                    // Read-only, tap-free text; the row disappears when
                    // access is granted again (the sheet re-reads the
                    // permission seam at render).
                    ReadoutRow(text: Self.recordingBlockedRow(
                        permission: appState.permissionStatus
                    ))
                    // Read-only answer to "did my recording actually take?":
                    // the pads recorded this session, in-memory only. No
                    // gesture — a plain tap-free text row, same harmlessness
                    // class as reading About.
                    Text(Self.recordedPadsRow(appState.recordedPads))
                    // Failed-recording read-out: when the last record gesture's
                    // mic finalization threw, say so — the child's recording
                    // vanished while the pad keeps its kit sound, and this is
                    // the grown-up's only signal. Read-only, tap-free text;
                    // the flag clears when a new gesture arms or a later
                    // recording commits, and the sheet re-reads it at render.
                    ReadoutRow(text: Self.captureFailedRow(
                        captureFailed: appState.lastCaptureFailed
                    ))
                    // Destructive (discards this session's recordings) even
                    // though nothing is persisted: same long-press gate as
                    // "Reset remap" — a plain tap never erases them.
                    LongPressRow(
                        title: "Restore pad sounds",
                        seconds: Self.remapLongPressSeconds,
                        onLongPress: { appState.restorePadSounds() }
                    )
                }
                Section("Connection") {
                    // Read-only read-out: names the endpoint the app sees,
                    // so a grown-up can confirm it is the SMC-PAD rather
                    // than a stale pairing.
                    if let name = appState.connectedControllerName {
                        Text(Self.controllerRow(name: name))
                    } else {
                        Text(Self.controllerRow(name: nil))
                            .foregroundStyle(.secondary)
                    }
                    // MIDI start-failure read-out: when CoreMIDI refused the
                    // client or input port, name the cause above the
                    // Bluetooth blocker row — a refused start is a root cause
                    // the user cannot see from the Bluetooth state, and the
                    // app retries it on the next foreground return.
                    ReadoutRow(text: Self.midiStartFailedRow(midiStartFailed: appState.midiStartFailed))
                    // Bluetooth blocker read-out: when Bluetooth is denied
                    // for DrumPad or off on the device and no endpoint is
                    // connected, say why no pad is found and where to fix
                    // it — tap-free text, same harmlessness class as the
                    // mic-denied row. A connected session is working: never
                    // second-guess it with this row.
                    if appState.connectionStatus != .connected {
                        ReadoutRow(text: Self.bluetoothBlockerRow(appState.bluetoothBlocker))
                    }
                    Button(HowToConnectView.helpTitle) { showingHelp = true }
                }
                Section("Controller activity") {
                    // Read-only diagnostic: every decoded MIDI event, newest
                    // first. The log is in-memory and vanishes on relaunch, so
                    // Clear is a plain tap — same harmlessness class as
                    // reading About.
                    if appState.midiActivity.isEmpty {
                        ReadoutRow(text: Self.emptyActivityRow)
                    } else {
                        ForEach(Array(appState.midiActivity.enumerated()), id: \.offset) { _, entry in
                            Text(Self.activityRow(entry))
                        }
                        Button("Clear") { appState.clearMIDIActivity() }
                    }
                }
                Section("About") {
                    Text(appState.kitName)
                    Text(appState.appVersion)
                    // Engine output-latency read-out (the app-measurable half
                    // of strike-to-sound latency): the exact milliseconds the
                    // running engine reports, and nothing when the backend is
                    // silent or the engine is stopped. Read-only and tap-free,
                    // like the activity log.
                    ReadoutRow(text: Self.latencyRow(appState.audioLatencyMilliseconds))
                    Text(Self.memoryOnlyLine)
                }
            }
            .navigationTitle("Grown-ups")
        }
        .sheet(isPresented: $showingHelp) {
            HowToConnectView()
        }
    }

    /// The Controller activity section's empty-state read-out and the
    /// About-section memory-only promise. Pure statics so
    /// `PrivacyPromiseWordingTests` can pin the "nothing persists" promise
    /// against a quiet copy edit.
    static let emptyActivityRow = "No MIDI events yet."
    /// The Sounds section's haptics toggle label — the wording a grown-up
    /// reads when deciding whether the pads' taps should be silent.
    static let hapticsToggleTitle = "Haptic feedback"
    static let memoryOnlyLine = "DrumPad — recordings stay in memory and vanish when the app restarts."

    /// The Remap section's row title: "Start remap" while no pad is armed
    /// for learning, "Stop learning" while one is — the wording is pure
    /// static read-out; learning mode itself is in-memory and the
    /// long-press gating lives in `LongPressRow`. Pinned by
    /// `GrownUpsSheetWordingTests`.
    static func remapRowTitle(learningPad: Int?) -> String {
        learningPad == nil ? "Start remap" : "Stop learning"
    }

    /// The Sounds section's row title: "Test all pads" while no sweep is
    /// running, "Stop test" while one is — pure static read-out of
    /// `appState.isTestSweeping`; the sweep itself lives in
    /// `AppState.runTestSweep`. Pinned by `GrownUpsSheetWordingTests`.
    static func testSweepRowTitle(isSweeping: Bool) -> String {
        isSweeping ? "Stop test" : "Test all pads"
    }

    /// The named VoiceOver rotor action on long-press rows that also carry
    /// a plain tap (the remap row): disarms learning without a timed press.
    /// Pinned by `GrownUpsSheetWordingTests`.
    static let stopActionName = "Stop"

    /// The Remap section's shortfall read-out: nil once the session is
    /// mapped, otherwise "Detected N of 16 pads — strike every pad on the
    /// controller, or hold \"Start remap\" to bind pads manually." — 16 from
    /// `PadLayout.padRange.count`, never a fresh literal. Read-out only:
    /// no gesture, nothing persisted. Pinned by `GrownUpsSheetWordingTests`.
    static func remapShortfallRow(isMapped: Bool, observedCount: Int) -> String? {
        guard !isMapped else { return nil }
        return "Detected \(observedCount) of \(PadLayout.padRange.count) pads — "
            + "strike every pad on the controller, or hold \"Start remap\" "
            + "to bind pads manually."
    }

    /// The Remap section's stale-remap read-out: nil while the session's
    /// remap is healthy, otherwise the exact pinned wording that names the
    /// recovery ("Reset remap") — a stale manual remap is the only silent-grid
    /// case the sheet can name without guessing. Read-out only: no gesture,
    /// nothing persisted. Pinned by `GrownUpsSheetWordingTests`.
    static func staleRemapRow(remapLooksStale: Bool) -> String? {
        guard remapLooksStale else { return nil }
        return "Strikes aren't sounding — the remap may not match the "
            + "controller's current preset or bank. Hold \"Reset remap\" to "
            + "rebuild it, then strike every pad once."
    }

    /// The Remap section's corrupt-launch read-out: nil when the session's
    /// saved bindings loaded cleanly, otherwise the exact pinned wording that
    /// names the loss and the recovery ("Start remap", matching
    /// `remapRowTitle`'s output). Read-out only: no gesture, nothing
    /// persisted. Pinned by `GrownUpsSheetWordingTests`.
    static func corruptRemapRow(rejectedAtLaunch: Bool) -> String? {
        guard rejectedAtLaunch else { return nil }
        return "Your saved remap was corrupted and cleared — the pads are "
            + "back on auto-map. Hold \"Start remap\" to bind pads manually."
    }

    /// The Connection section's read-only row: names the connected
    /// controller endpoint the app sees, or "No controller connected" when
    /// no endpoint is registered. Pinned by `GrownUpsSheetWordingTests`.
    static func controllerRow(name: String?) -> String {
        guard let name else { return "No controller connected" }
        return "Connected controller: \(name)"
    }

    /// The Connection section's Bluetooth blocker read-out: nil when
    /// Bluetooth is not definitively blocking discovery, otherwise the exact
    /// pinned wording naming the blocker and where to fix it — the
    /// Bluetooth analogue of the mic-denied row. `.denied` is the app's
    /// Bluetooth permission (Settings app); `.poweredOff` is the device's
    /// radio. Pinned by `GrownUpsSheetWordingTests`. The render gate
    /// (disconnected-only, blocker non-nil) lives in the view body.
    static func bluetoothBlockerRow(_ blocker: BluetoothBlocker?) -> String? {
        switch blocker {
        case .denied:
            return "Bluetooth is off for DrumPad. Turn it on in the Settings "
                + "app (Settings → DrumPad), then close and reopen this sheet."
        case .poweredOff:
            return "Bluetooth is off on this iPad. Turn Bluetooth on, then "
                + "close and reopen this sheet."
        case nil:
            return nil
        }
    }

    /// The About section's audio latency read-out: nil for no positive
    /// latency (silent backend, stopped engine, no measurement), otherwise
    /// the exact pinned wording naming the engine's output latency in whole
    /// milliseconds. The row is the hardware-check path for PLAN.md's M1
    /// latency criterion; a units slip (seconds shown as milliseconds) or a
    /// dropped zero guard would render a misleading row, which the wording
    /// pin catches. Pinned by `GrownUpsSheetWordingTests`.
    static func latencyRow(_ milliseconds: Int?) -> String? {
        guard let milliseconds, milliseconds > 0 else { return nil }
        return "Audio latency: \(milliseconds) ms"
    }

    /// The Recordings section's failed-recording read-out: nil while the
    /// last recording outcome is healthy, otherwise the exact pinned wording
    /// reporting that the last recording didn't take and how to retry — a
    /// rejected commit (quiet, over-length, or non-finite) or a thrown mic
    /// finalization is a capture loss the sheet can name (a too-short discard
    /// is intended, not a failure, and never raises the flag). Pinned by `GrownUpsSheetWordingTests`. The flag itself
    /// (`AppState.lastCaptureFailed`) is the mirror this reads.
    static func captureFailedRow(captureFailed: Bool) -> String? {
        guard captureFailed else { return nil }
        return "The last recording didn't take — that pad still plays its "
            + "original sound. Hold the pad again to try once more."
    }

    /// The Connection section's MIDI start-failure read-out: nil while the
    /// link started cleanly, otherwise the exact pinned wording naming the
    /// refusal and the automatic foreground retry. Pinned by
    /// `GrownUpsSheetWordingTests`. The flag itself
    /// (`AppState.midiStartFailed`) is the mirror this reads, raised by
    /// `MIDILink.onStartFailure`.
    static func midiStartFailedRow(midiStartFailed: Bool) -> String? {
        guard midiStartFailed else { return nil }
        return "DrumPad could not start its MIDI system, so no controller "
            + "can connect. DrumPad retries on the next foreground return."
    }

    /// One monitor row: "Note 60 · vel 100 · pad 6" for a routed strike —
    /// the pad number is 1-based, matching the grid's 1…16 labels and the
    /// Recordings row, so a grown-up can read the monitor against the grid —
    /// and "Note 24 · vel 127 · unmapped" when the event mapped to no pad.
    static func activityRow(_ entry: MIDIActivityEntry) -> String {
        let pad = entry.pad.map { "pad \($0 + 1)" } ?? "unmapped"
        return "Note \(entry.note) · vel \(entry.velocity) · \(pad)"
    }

    /// The Recordings section's blocked-state row: when microphone access
    /// is `.denied`, explain that recording is off and name the only fix
    /// (iOS Settings) — the wording deliberately promises no in-app
    /// re-prompt, because iOS never re-prompts after a denial. `.granted`
    /// and `.notDetermined` render no row (nil). Pinned by
    /// `GrownUpsSheetWordingTests`.
    static func recordingBlockedRow(permission: MicPermission) -> String? {
        guard permission == .denied else { return nil }
        return "Recording is off — DrumPad's microphone access is blocked. "
            + "Allow Microphone for DrumPad in iOS Settings, then return to the app."
    }

    /// The Recordings section's read-only row: the session's recorded pads
    /// as 1-based numbers (matching the grid's 1…16 labels) joined with ", ",
    /// or the empty-session wording when none are recorded.
    static func recordedPadsRow(_ pads: [Int]) -> String {
        guard !pads.isEmpty else {
            return "No recordings yet — pads play their kit sounds."
        }
        return "Recorded this session: " + pads.map { String($0 + 1) }.joined(separator: ", ")
    }
}
