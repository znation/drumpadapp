# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Implement PadGrid pure-logic layout and session state (planned 2026-12-08 by the plan role)

**Goal.** Decide and unit-test the grid's pure decision logic (PLAN.md §10: 4×4 grid in the
hardware's reading order, per-pad flash feedback; PLAN.md §7: remap bindings persisted in
`UserDefaults`) as pure, testable code in the existing `DrumPadCore` package — no SwiftUI, no
UIKit, no UserDefaults import — so it builds and tests with `swift test` on any machine. The
later SwiftUI milestone renders this state; the layout math, ordering, and persistence encoding
are decided and tested here.

**Approach.**
- Add `Sources/DrumPadCore/PadGrid.swift`:
  - `struct PadSlot { let index: Int; let row: Int; let column: Int }` — grid position of pad
    index 0–15 in reading order (top-left = index 0).
  - `enum PadLayout` — pure geometry/ordering:
    - `static let rows = 4`, `static let columns = 4`.
    - `static func slot(forPad index: Int) throws -> PadSlot` — reading-order mapping:
      row = index / 4, column = index % 4; throws for index outside 0–15.
    - `static func padIndex(row: Int, column: Int) -> Int?` — inverse of `slot(forPad:)`;
      returns nil for row or column outside 0–3.
    - `static func readingOrder() -> [Int]` — `[0, 1, …, 15]` (the order auto-map assigns and
      the grid renders in).
  - `struct PadFlashState { let padIndex: Int; let isFlashing: Bool }` — one pad's flash
    feedback state.
  - `final class GridSessionState` — the grid's flash state, pure value semantics, no SwiftUI:
    - `func flash(pad index: Int)` — marks that pad flashing.
    - `func unflash(pad index: Int)` — clears the flash; no-op when the pad is not flashing.
    - `func isFlashing(pad index: Int) -> Bool`.
    - `func allFlashing() -> [Int]` — pad indices currently flashing, ascending.
  - `enum RemapPersistence` — encodes/decodes remap bindings for `UserDefaults` storage
    (PLAN.md §7: bindings persist in `UserDefaults`; the encoding itself is pure):
    - `static func encode(bindings: [Int: Int]) throws -> Data` — JSON-encode a note→pad
      dictionary.
    - `static func decode(_ data: Data) -> [Int: Int]?` — decode; returns nil for malformed data.
- Add `Tests/DrumPadCoreTests/PadGridTests.swift` (XCTest).
- Independent of the waiting series (PadMapper, SynthKit, MIDIService): touches no symbol they
  add, so it can be implemented in parallel.

**Files touched.**
- `Sources/DrumPadCore/PadGrid.swift` (new)
- `Tests/DrumPadCoreTests/PadGridTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` succeed with no Xcode project present.
- `PadLayout.slot(forPad: 0)` gives row 0, column 0; `slot(forPad: 5)` gives row 1, column 1;
  `slot(forPad: 15)` gives row 3, column 3; `slot(forPad: 16)` and `slot(forPad: -1)` throw.
- `PadLayout.padIndex(row: 2, column: 3)` returns 11; `padIndex(row: 4, column: 0)` and
  `padIndex(row: 0, column: 4)` return nil.
- `PadLayout.readingOrder()` returns `[0, 1, 2, …, 15]` in that order.
- `GridSessionState`: after `flash(pad: 3)`, `isFlashing(pad: 3)` is true and `allFlashing()`
  returns `[3]`; after `unflash(pad: 3)`, `isFlashing(pad: 3)` is false and `allFlashing()`
  returns `[]`. Flashing an already-flashing pad leaves `allFlashing()` unchanged; unflashing a
  pad that was never flashed leaves `allFlashing()` unchanged.
- Flashing pads 7 and 2 in that order makes `allFlashing()` return `[2, 7]` (ascending, not
  flash order).
- `RemapPersistence.decode(try encode(bindings: [5: 3, 12: 8]))` returns `[5: 3, 12: 8]`;
  `decode(Data("not json".utf8))` returns nil.

## Done
