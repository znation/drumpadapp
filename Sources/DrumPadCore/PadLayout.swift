// PadLayout.swift — Pure-logic geometry and ordering for the 4×4 pad grid.

import Foundation

// MARK: - PadSlot

/// Grid position of a pad index (0–15) in reading order (top-left = index 0).
public struct PadSlot {
    public let index: Int
    public let row: Int
    public let column: Int

    public init(index: Int, row: Int, column: Int) {
        self.index = index
        self.row = row
        self.column = column
    }
}

// MARK: - PadLayout

/// Pure geometry and ordering for a 4×4 pad grid. Public so the app target
/// (grid view, voice preload loop) derives its shape from these constants
/// instead of fresh literals.
public enum PadLayout {
    public static let rows = 4
    public static let columns = 4

    /// The grid's valid pad-index range, 0..<16 — the single definition every
    /// pad-index check in the core derives from.
    public static let padRange: CountableRange<Int> = 0..<(rows * columns)

    /// Whether `index` is a valid pad index (0–15): the shared predicate the
    /// pad-index guards use to reject out-of-range pads (throwing, returning
    /// nil, or ignoring them per each API's contract). `GridSessionState.flash`
    /// enforces the same range through `padGuard`, an alias of `padRange`.
    public static func isValid(_ index: Int) -> Bool {
        padRange.contains(index)
    }

    /// Returns the grid slot for a pad index (0–15) in reading order.
    /// - Throws if `index` is outside 0–15.
    public static func slot(forPad index: Int) throws -> PadSlot {
        guard Self.isValid(index) else {
            throw PadGridError.indexOutOfRange(index)
        }
        return PadSlot(index: index, row: index / columns, column: index % columns)
    }

    /// Inverse of `slot(forPad:)`: returns the pad index for a row/column pair.
    /// Returns nil if row or column is outside 0–3.
    public static func padIndex(row: Int, column: Int) -> Int? {
        guard (0..<rows).contains(row), (0..<columns).contains(column) else { return nil }
        return row * columns + column
    }

    /// Returns pad indices in reading order: [0, 1, 2, …, 15].
    public static func readingOrder() -> [Int] {
        Array(padRange)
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
