// PadPressTracker.swift — App-layer record-press tracker: remembers WHICH
// pad started the active long-press gesture, so a release only ends the
// gesture it belongs to. The old `pressing` Bool was shared by all 16 pads:
// a second finger's release passed the guard and called `recordRelease()`,
// ending the first finger's still-held (or armed) recording early — a child
// mashing two pads lost the first recording.

import Foundation

/// Tracks the single active record press by pad.
///
/// `RootView` holds one tracker as `@State`; each pad's drag gesture asks it
/// whether its change begins the gesture and whether its release ends it.
/// Only one press is active at a time (the record session handles a single
/// gesture), but a release from any OTHER pad is ignored instead of ending
/// the active gesture.
struct PadPressTracker {
    /// The pad whose press is active, or nil when no press is in flight.
    private(set) var pressedPad: Int?

    /// Reports whether a press on `pad` should begin the record gesture:
    /// true only when no press is active yet (the first pad's first change
    /// wins; later changes on the same or another pad are ignored).
    mutating func begin(pad: Int) -> Bool {
        guard pressedPad == nil else { return false }
        pressedPad = pad
        return true
    }

    /// Reports whether a release on `pad` should end the record gesture:
    /// true only when `pad` is the pad whose press is active (a release from
    /// another pad — or any release while idle — is ignored).
    mutating func end(pad: Int) -> Bool {
        guard pressedPad == pad else { return false }
        pressedPad = nil
        return true
    }
}
