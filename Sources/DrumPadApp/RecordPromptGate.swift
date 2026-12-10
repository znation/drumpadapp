// RecordPromptGate.swift — The first-launch mic pre-prompt's press routing,
// extracted from RootView so the orphaned-press decision is testable without
// a view harness. A press deferred behind the permission alert is discarded
// when the drag that triggered it ends, so answering the alert can never arm
// a recording on a pad the child is no longer touching (the record-gesture
// contract in RecordingSession.padUp's docs).

import Foundation

/// What a fresh drag press should do, given the current permission state.
enum RecordPromptRoute: Equatable {
    /// Press the pad immediately (permission already granted).
    case pressNow(Int)
    /// Show the pre-prompt for this pad; the press is deferred until the
    /// alert is answered.
    case showPrompt(Int)
    /// Do nothing (access denied, or the pre-prompt has already shown).
    case ignore
}

/// Bookkeeping for the mic pre-prompt's deferred press.
///
/// `RootView` holds one as `@State` and routes the pad drag's begin/end and
/// the alert's answer through it. The gate owns two pieces of state: whether
/// the pre-prompt has shown (it never shows twice) and which pad's press is
/// waiting on the alert's answer.
struct RecordPromptGate {
    /// The pad whose deferred press awaits the alert's answer, nil when none.
    private(set) var pendingPad: Int?
    /// True once the pre-prompt has shown: it never shows again (§8's "on
    /// first long-press only").
    private(set) var promptShown = false

    /// Routes a fresh drag press on `pad` given the current permission state.
    ///
    /// - `.granted`: press the pad immediately (`.pressNow`).
    /// - `.notDetermined` and the prompt has not shown: mark it shown, make
    ///   this pad pending, and show the pre-prompt (`.showPrompt`).
    /// - otherwise (denied, or notDetermined after the prompt has shown):
    ///   ignore the press (`.ignore`).
    mutating func beginPress(pad: Int, permission: MicPermission) -> RecordPromptRoute {
        switch permission {
        case .granted:
            return .pressNow(pad)
        case .notDetermined where !promptShown:
            promptShown = true
            pendingPad = pad
            return .showPrompt(pad)
        case .notDetermined, .denied:
            return .ignore
        }
    }

    /// The drag on `pad` ended. If it was the drag that triggered the
    /// pre-prompt, the deferred press is orphaned (the child's finger is
    /// gone) and is discarded, so answering the alert presses nothing — the
    /// child must press again after granting. A drag ending on any other pad
    /// leaves the pending press untouched.
    mutating func dragEnded(pad: Int) {
        if pendingPad == pad {
            pendingPad = nil
        }
    }

    /// The alert's answer arrived: returns the pad to press for real when
    /// access was granted and the press was not orphaned, nil otherwise.
    /// Consumes the pending press either way.
    ///
    /// `@discardableResult`: the "Don't Allow" path discards the result by
    /// design — the call's purpose there is consuming the pending press, not
    /// reading the pad (the answer is `nil` whenever nothing should press).
    @discardableResult
    mutating func answer(granted: Bool) -> Int? {
        defer { pendingPad = nil }
        return granted ? pendingPad : nil
    }
}
