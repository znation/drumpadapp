// RootViewWording.swift — The main screen's pure static wording and
// formatters: the mic pre-prompt promise, the status-line formatters, the
// status-area note wording, VoiceOver pad labels and action names, the pad
// fill-role decision, the flash-swell amounts, and the connection-help steps.
// Kept apart from the
// view bodies (RootView.swift) so copy edits never touch layout — the same
// pattern as GrownUpsSheetWording.swift. Names are pinned by
// Tests/DrumPadAppTests/RootViewStatusTests.swift and
// PrivacyPromiseWordingTests.

import DrumPadCore

extension RootView {
    /// The mic pre-prompt's title and message — the app's privacy promise in
    /// user-facing wording. Pure statics so
    /// `PrivacyPromiseWordingTests` can pin the promise against a quiet copy
    /// edit; the "Allow"/"Don't Allow" buttons are system chrome, not a
    /// promise, and stay inline.
    static let micPromptTitle = "Record from the microphone?"
    static let micPromptMessage = "Hold a pad down for a moment to record its sound; release keeps the new sound. DrumPad records only to replace a pad's sound. Nothing is saved or shared."

    /// On-screen taps strike at the hardware's full level (the MIDI
    /// velocity upper bound → gain 1.0), matching the SMC-PAD's fixed
    /// velocity so a tap sounds as loud as a physical strike. Derived from
    /// `MIDIVelocity.range` — the single boundary definition, never a fresh
    /// literal.
    static let tapStrikeVelocity = MIDIVelocity.range.upperBound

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
        recorded ? "Pad \(PadDisplay.number(of: index)), recorded" : "Pad \(PadDisplay.number(of: index))"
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

    /// VoiceOver announcement on the status dot — exhaustive switch, no
    /// ternary; wording pinned by `RootViewStatusTests`.
    static func connectionDotLabel(connection: ConnectionStatus) -> String {
        switch connection {
        case .connected: return "Controller connected"
        case .disconnected: return "Controller disconnected"
        }
    }

    /// The pad fill-color decision, as a pure static: recording wins first
    /// (a pre-record strike flash still active turns red the moment the
    /// record gesture arms), flashing second, then the kit sound's hue, then
    /// the no-kit fallback. The role → `Color` mapping stays in
    /// `RootView.padFillColor(_:)`; the precedence is the pinned part
    /// (`RootViewStatusTests`).
    static func padFillRole(recording: Bool, flashing: Bool, hasKitSound: Bool) -> PadFillRole {
        if recording { return .recording }
        if flashing { return .flashing }
        return hasKitSound ? .kitColor : .noKitSound
    }

    /// Whether the main screen offers the "How to connect" button: exactly
    /// while no pads are connected. A grown-up mid-setup needs the pairing and
    /// recovery steps without opening the ⚙️ sheet; once connected, §10's
    /// minimal playing surface returns and the button is absent. Pure static so
    /// `RootViewStatusTests` pins the rule (`ConnectionStatus` has only
    /// `.disconnected` and `.connected`).
    static func showsConnectionHelp(connection: ConnectionStatus) -> Bool {
        connection != .connected
    }
}

/// What a pad's fill color encodes: solid red while the pad records, accent
/// while its strike flash is active, otherwise the kit sound's hue, and dim
/// gray for a pad with no kit sound (defensive).
enum PadFillRole {
    case recording
    case flashing
    case kitColor
    case noKitSound
}

extension HowToConnectView {
    /// The connection-help promise: pair inside the app (Settings-level
    /// pairing breaks the app connection), recover via iOS Settings on a
    /// failed connect, USB-C as the zero-config fallback. Pure statics so
    /// `PrivacyPromiseWordingTests` pins each line's exact wording.
    static let helpTitle = "How to connect"
    static let stepBluetoothPairing = "1. With Bluetooth on, pair your SMC-PAD from inside DrumPad — never pair it in iOS Settings."
    static let stepSettingsRecovery = "2. If a connection fails, forget/unpair the SMC-PAD in iOS Settings first, then pair again inside the app."
    static let stepUSBFallback = "3. No Bluetooth? Plug the SMC-PAD in over USB-C — it works with no setup."
}
