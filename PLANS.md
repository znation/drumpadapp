# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Implement MIDIService endpoint-discovery core as pure logic (planned 2026-12-08 by the plan role)

**Goal.** Build the MIDI layer's decision logic (PLAN.md §6 `MIDIService.swift`, §7 filtering and
port selection) as pure, unit-tested code in the existing `DrumPadCore` package — no CoreMIDI
import, so it builds and tests with `swift test` on any machine. The later app milestone wraps
CoreMIDI endpoints around this core; the discovery rules themselves are decided and tested here.

**Approach.**
- Add `Sources/DrumPadCore/MIDIService.swift`:
  - `struct MIDIEndpointInfo { let id: String; let name: String; let isSource: Bool }` — a
    value-type snapshot of one discovered endpoint (CoreMIDI object id rendered as String).
  - `struct MIDIConnection { let endpoint: MIDIEndpointInfo; let notes: [Int] }` — note numbers
    observed from one endpoint, deduplicated, ascending.
  - `final class EndpointRegistry` — tracks endpoints as they appear/disappear:
    - `func endpointAppeared(_ info: MIDIEndpointInfo)` / `func endpointDisappeared(id: String)`
      — reappearance of the same id updates in place; disappearing an unknown id is a no-op.
    - `func currentEndpoints() -> [MIDIEndpointInfo]` — stable order: first-seen order.
  - `enum PortSelector` — picks the endpoint(s) that carry pad notes (PLAN.md §7: "prefer the
    port that emits pad notes, else merge all"):
    - `static func select(from connections: [MIDIConnection]) -> [MIDIConnection]` — an
      endpoint qualifies when its deduplicated note set contains at least 16 distinct notes;
      if any qualify, return exactly those (first-seen order); if none qualify, return all
      connections (merged fallback); empty input returns empty.
  - `enum MIDIFilter` — turns raw events into pad-relevant ones (PLAN.md §7 filtering):
    - `static func isPadNote(_ event: PadEvent, mappedNotes: Set<Int>) -> Bool` — true only
      for note-on with velocity > 0 whose note is in `mappedNotes` (encoder CCs and function
      notes never reach here as `PadEvent`, but unmapped notes are dropped).
- Add `Tests/DrumPadCoreTests/MIDIServiceTests.swift` (XCTest).
- Depends on `PadEvent` and `PadMapper` from the scaffold plan; if that plan has not merged
  when this one is claimed, implement it first in the same run (it is small: one struct).

**Files touched.**
- `Sources/DrumPadCore/MIDIService.swift` (new)
- `Tests/DrumPadCoreTests/MIDIServiceTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` succeed with no Xcode project present.
- Registering endpoints A, B, C then removing B: `currentEndpoints()` returns A, C in that
  order; removing an unknown id changes nothing.
- `PortSelector.select` with connections carrying 16 distinct notes (A), 3 notes (B), and 16
  distinct notes (C) returns A and C only, in first-seen order.
- `PortSelector.select` with connections carrying 5 and 7 distinct notes returns both
  connections (merged fallback); empty input returns empty.
- `MIDIFilter.isPadNote` returns false for a velocity-0 event, false for a note not in
  `mappedNotes`, and true for a velocity-127 event whose note is in `mappedNotes`.

**Note (steward 2026-12-08) — queue vs. PLAN.md milestones.** Both planned entries are
milestone-independent pure-logic work: PadMapper (PLAN.md §7, M3) and SynthKit (PLAN.md §9,
part of M2). The queue is consistent with the brief — no drift found. But the queue is now
exhausted: nothing is planned for M0 (Xcode app shell, CoreMIDI discovery, real-hardware note
logging), M1 (AudioEngine), or M4 (recording), and M0's real-SMC-PAD hardware step needs the
user's device and cannot be planned as offline code. The plan role should add the next
milestone plan(s) — M1 AudioEngine is the natural next pure-logic candidate once DrumPadCore
exists — so the feature roles are not left idle after these two merge.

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
