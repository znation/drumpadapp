// PadLayout.swift — Pure-logic geometry and ordering for the 4×4 pad grid.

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

/// Errors thrown by pad-grid layout and remap-persistence operations.
enum PadGridError: Error {
    /// A pad index was supplied that lies outside the valid range 0–15.
    case indexOutOfRange(Int)
    /// Decoded persisted bindings are not a valid note→pad mapping: a note
    /// number outside 0–127 (MIDI note range) or a pad outside 0–15.
    case invalidBindings(String)
}
