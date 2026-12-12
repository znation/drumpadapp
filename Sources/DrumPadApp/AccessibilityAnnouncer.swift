// AccessibilityAnnouncer.swift — the app's VoiceOver announcement seam: the
// only file in the repo referencing `UIAccessibility` (mirroring the
// `PadHaptics.swift`/`ScreenAwake.swift` seam pattern). Grown-up state
// transitions (remap learn, record gestures including capture failure, remap
// reset, the auto-map completion, the "Test all pads" sweep, the
// restore-pad-sounds reset, and the MIDI connection flip) are visual-only on
// screen; this seam announces them so a VoiceOver user knows the gated
// action took effect.

import Foundation

// MARK: - AccessibilityAnnouncer

/// Speaks a state-transition announcement to the system's accessibility
/// services. `SystemAnnouncer` is the real backend (iOS); `SilentAnnouncer`
/// is the default that keeps tests, previews, and non-UIKit hosts silent.
protocol AccessibilityAnnouncer {
    /// Announces `text` as a transient accessibility event (fires once; the
    /// caller decides when a transition is real — guards and no-op paths
    /// never announce).
    func announce(_ text: String)
}

// MARK: - AccessibilityAnnouncement

/// The wording of every grown-up state-transition announcement, as pure
/// static strings so tests pin them. Pad names are 1-based, matching
/// `RootView.padAccessibilityLabel`.
enum AccessibilityAnnouncement {
    /// Remap learn armed on a 0-based pad index.
    static func learnArmed(pad: Int) -> String { "Remap learn armed for Pad \(PadDisplay.number(of: pad))" }
    /// A remap learn bind landed: the hardware note now maps to the 0-based
    /// pad index.
    static func learnBound(pad: Int) -> String { "Pad \(PadDisplay.number(of: pad)) remapped" }
    /// Remap learn disarmed.
    static let learnStopped = "Remap learn stopped"
    /// A record gesture armed on a 0-based pad index.
    static func recordingArmed(pad: Int) -> String { "Recording Pad \(PadDisplay.number(of: pad))" }
    /// A recording committed over a 0-based pad index's sound.
    static func recordingCommitted(pad: Int) -> String { "Pad \(PadDisplay.number(of: pad)) sound replaced" }
    /// An armed recording's capture discarded by an abort (backgrounding, an
    /// audio interruption, or the MIDI link dropping).
    static func recordAborted(pad: Int) -> String { "Recording Pad \(PadDisplay.number(of: pad)) stopped — not saved" }
    /// A record gesture's capture failed (a thrown `mic.start()`, a thrown
    /// `mic.stop()`, or a pool-rejected buffer): the recording is lost and
    /// the pad keeps its kit sound.
    static func recordingFailed(pad: Int) -> String {
        "Recording Pad \(PadDisplay.number(of: pad)) failed — that pad still plays its original sound"
    }
    /// The "Test all pads" sweep started.
    static let testSweepStarted = "Testing all pads"
    /// The "Test all pads" sweep ended (completion, cancellation, or
    /// backgrounding — however the sweep's defer runs).
    static let testSweepEnded = "Pad test ended"
    /// The remap reset to auto-map.
    static let remapReset = "Remap reset to auto-map"
    /// Auto-map completed: the controller's first 16 distinct notes have
    /// mapped every pad and the grid is live.
    static let mappingComplete = "All 16 pads mapped"
    /// The "Restore pad sounds" reset reverted at least one recording.
    static let recordingsRestored = "Pad sounds restored"
    /// A MIDI controller connected; `name` is the controller's endpoint name
    /// when known, nil otherwise (bare "Controller connected").
    static func controllerConnected(name: String?) -> String {
        guard let name else { return "Controller connected" }
        return "Controller connected: \(name)"
    }
    /// The MIDI controller disconnected.
    static let controllerDisconnected = "Controller disconnected"
}

// MARK: - SilentAnnouncer

/// An `AccessibilityAnnouncer` that discards every announcement: the default
/// for tests and previews, where no system speech is wanted.
struct SilentAnnouncer: AccessibilityAnnouncer {
    func announce(_ text: String) {}
}

#if canImport(UIKit)
import UIKit

/// The real `AccessibilityAnnouncer`: posts each announcement as a
/// `UIAccessibility` `.announcement` notification, which VoiceOver speaks
/// without moving the accessibility focus.
struct SystemAnnouncer: AccessibilityAnnouncer {
    func announce(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}
#else

/// The macOS-host stand-in for `SystemAnnouncer`: announcements go nowhere
/// (no UIKit, no accessibility service to speak them), so `launch` can wire
/// the same production construction on every host without an availability
/// break.
struct SystemAnnouncer: AccessibilityAnnouncer {
    func announce(_ text: String) {}
}
#endif
