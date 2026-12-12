// GrownUpsSheetWording.swift — The grown-ups sheet's pure static wording:
// every read-out row, row title, and toggle label the sheet renders, kept
// apart from the view body so copy edits never touch layout. The names are
// pinned by Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift and
// PrivacyPromiseWordingTests.

import DrumPadCore

extension GrownUpsSheet {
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
        let pad = entry.pad.map { "pad \(PadDisplay.number(of: $0))" } ?? "unmapped"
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
        return "Recorded this session: " + pads.map { String(PadDisplay.number(of: $0)) }.joined(separator: ", ")
    }
}
