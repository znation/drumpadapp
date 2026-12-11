// GridSessionState.swift — The grid's flash state, pure logic, no SwiftUI.

import Foundation

// MARK: - GridSessionState

/// The grid's flash state — pure value semantics, no SwiftUI.
final class GridSessionState {
    /// How long a flash lasts once struck, in seconds — the flash beat the UI adopts.
    static let defaultFlashDurationSeconds: Double = 0.2
    /// The grid's valid pad-index range — an alias for `PadLayout.padRange`,
    /// the single definition every other pad-index API enforces.
    static let padGuard: CountableRange<Int> = PadLayout.padRange

    private var flashingPads: Set<Int> = []
    /// Expiry time per flashing pad (`time + defaultFlashDurationSeconds`).
    private var flashExpiry: [Int: Double] = [:]

    /// Marks the given pad as flashing, expiring `defaultFlashDurationSeconds`
    /// after `time`. Flashing an already-flashing pad restarts its timer.
    /// `index` must be a valid pad index (`padGuard`, an alias for
    /// `PadLayout.padRange`): a programming error otherwise, so it traps here
    /// rather than corrupting the grid state.
    /// (`unflash(pad:)` stays lenient — clearing a pad that was never flashed,
    /// or is not a grid pad, is a harmless no-op.)
    func flash(pad index: Int, at time: Double = 0) {
        precondition(Self.padGuard.contains(index), "pad index \(index) out of range \(Self.padGuard)")
        flashingPads.insert(index)
        flashExpiry[index] = time + GridSessionState.defaultFlashDurationSeconds
    }

    /// Clears the flash on the given pad and any pending expiry; no-op when the
    /// pad is not flashing.
    func unflash(pad index: Int) {
        flashingPads.remove(index)
        flashExpiry.removeValue(forKey: index)
    }

    /// Unflashes every pad and drops every expiry record (the panic surface:
    /// a controller disconnect clears the grid at once). A no-op when no pad
    /// is flashing.
    func unflashAll() {
        for pad in allFlashing() {
            unflash(pad: pad)
        }
    }

    /// Returns the indices of flashing pads whose expiry is `<= now`, ascending.
    /// Pure query: does not mutate state.
    func expiredPads(now: Double) -> [Int] {
        flashExpiry.filter { $0.value <= now }.keys.sorted()
    }

    /// Unflashes every pad whose expiry is `<= now` and drops their expiry
    /// records; a no-op when nothing has expired.
    func advance(to now: Double) {
        for pad in expiredPads(now: now) {
            unflash(pad: pad)
        }
    }

    /// Returns whether the given pad is currently flashing.
    func isFlashing(pad index: Int) -> Bool {
        flashingPads.contains(index)
    }

    /// Returns pad indices currently flashing, in ascending order.
    func allFlashing() -> [Int] {
        flashingPads.sorted()
    }
}
