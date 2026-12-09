// PadGrid.swift — Pure-logic grid layout, flash state, and remap persistence.

import Foundation

// MARK: - PadSlot

/// Grid position of a pad index (0–15) in reading order (top-left = index 0).
struct PadSlot {
    let index: Int
    let row: Int
    let column: Int
}

// MARK: - PadLayout

/// Pure geometry and ordering for a 4×4 pad grid.
enum PadLayout {
    static let rows = 4
    static let columns = 4

    /// Returns the grid slot for a pad index (0–15) in reading order.
    /// - Throws if `index` is outside 0–15.
    static func slot(forPad index: Int) throws -> PadSlot {
        guard (0..<16).contains(index) else {
            throw PadGridError.indexOutOfRange(index)
        }
        return PadSlot(index: index, row: index / 4, column: index % 4)
    }

    /// Inverse of `slot(forPad:)`: returns the pad index for a row/column pair.
    /// Returns nil if row or column is outside 0–3.
    static func padIndex(row: Int, column: Int) -> Int? {
        guard (0..<4).contains(row), (0..<4).contains(column) else { return nil }
        return row * 4 + column
    }

    /// Returns pad indices in reading order: [0, 1, 2, …, 15].
    static func readingOrder() -> [Int] {
        Array(0..<16)
    }
}

// MARK: - PadGridError

/// Errors thrown by PadGrid operations.
enum PadGridError: Error {
    /// A pad index was supplied that lies outside the valid range 0–15.
    case indexOutOfRange(Int)
    /// Decoded persisted bindings are not a valid note→pad mapping: a note
    /// number outside 0–127 (MIDI note range) or a pad outside 0–15.
    case invalidBindings(String)
}

// MARK: - GridSessionState

/// The grid's flash state — pure value semantics, no SwiftUI.
final class GridSessionState {
    /// How long a flash lasts once struck, in seconds — the flash beat the UI adopts.
    static let defaultFlashDurationSeconds: Double = 0.2

    private var flashingPads: Set<Int> = []
    /// Expiry time per flashing pad (`time + defaultFlashDurationSeconds`).
    private var flashExpiry: [Int: Double] = [:]

    /// Marks the given pad as flashing, expiring `defaultFlashDurationSeconds`
    /// after `time`. Flashing an already-flashing pad restarts its timer.
    func flash(pad index: Int, at time: Double = 0) {
        flashingPads.insert(index)
        flashExpiry[index] = time + GridSessionState.defaultFlashDurationSeconds
    }

    /// Clears the flash on the given pad and any pending expiry; no-op when the
    /// pad is not flashing.
    func unflash(pad index: Int) {
        flashingPads.remove(index)
        flashExpiry.removeValue(forKey: index)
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

// MARK: - RemapPersistence

/// Encodes and decodes remap bindings (note→pad dictionary) for UserDefaults storage.
enum RemapPersistence {
    /// JSON-encodes a note→pad dictionary.
    static func encode(bindings: [Int: Int]) throws -> Data {
        try JSONEncoder().encode(bindings)
    }

    /// Decodes a note→pad dictionary from JSON data. Returns nil for malformed data.
    static func decode(_ data: Data) -> [Int: Int]? {
        try? JSONDecoder().decode([Int: Int].self, from: data)
    }

    /// Decodes persisted bindings and validates them: note numbers must be in
    /// 0–127 (the MIDI note range) and pad indices in 0–15.
    ///
    /// Throws `nil`-returning decode failures as a thrown error (so the caller
    /// can tell "no persisted bindings yet" from "persisted bindings are corrupt");
    /// throws `PadGridError.invalidBindings` when the decoded values are
    /// garbage. `JSONDecoder`'s `[Int: Int]` otherwise accepts any JSON
    /// object — including objects whose values exceed the pad count or whose
    /// keys are negative — and that garbage would silently masquerade as the
    /// user's remaps on relaunch.
    static func decodeBindingData(_ data: Data) throws -> [Int: Int] {
        let decoded = try JSONDecoder().decode([Int: Int].self, from: data)
        for (note, pad) in decoded {
            guard (0...127).contains(note) else {
                throw PadGridError.invalidBindings("note \(note) outside 0–127")
            }
            guard (0..<16).contains(pad) else {
                throw PadGridError.invalidBindings("pad \(pad) outside 0–15")
            }
        }
        return decoded
    }
}
