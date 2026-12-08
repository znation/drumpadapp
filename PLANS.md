# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Scaffold SwiftPM package and implement PadMapper auto-map (planned 2026-12-08 by the plan role)

**Goal.** Create the project's first code: a SwiftPM package skeleton matching PLAN.md §6's
layout, plus the number-agnostic pad mapper (PLAN.md §7) as pure, unit-tested logic — the
foundation every later milestone (audio, UI, MIDI service) builds on.

**Approach.**
- Add a SwiftPM package at the repo root: `Package.swift` (platform iPadOS 17+, Swift tools 5.9),
  a library target `DrumPadCore` under `Sources/DrumPadCore/`, and a test target `DrumPadCoreTests`
  under `Tests/DrumPadCoreTests/`. No Xcode project, no app target yet — pure logic first, so the
  package builds and tests with `swift build` / `swift test` on any machine. (The Xcode app shell
  lands with a later milestone plan; this package is imported by it later.)
- Implement `PadMapper` in `Sources/DrumPadCore/PadMapper.swift` per PLAN.md §7:
  - `struct PadEvent { let note: Int; let velocity: Int }` (value type; no CoreMIDI import).
  - `final class PadMapper` holding `padForNote: [Int: Int]` (note → pad index 0–15).
  - `func note(_ event: PadEvent) -> Int?` — returns the pad index for a note event, or `nil` when
    the note is unmapped or the event is a release (velocity 0, per PLAN.md §4: SMC-PAD sends
    note-on velocity 0 as "release"; one-shots must not retrigger).
  - `func observe(_ event: PadEvent)` — auto-map: collect distinct note numbers as they arrive;
    once 16 distinct notes have been seen, sort ascending and assign pads 0–15 in that order
    (reading order). Notes arriving after mapping is complete are ignored for mapping purposes.
    Fewer than 16 distinct notes → nothing is mapped yet (`note` returns nil for all).
  - `func gain(for velocity: Int) -> Double` — map velocity 1–127 linearly onto 0.3–1.0;
    velocity 0 returns 0.3 (never used for triggering, but must not crash or return negative).
  - `func remap(note: Int, toPad pad: Int) throws` — manual override for one note; throws when
    `pad` is out of 0–15 or when `pad` is already bound to a different note (caller resolves the
    conflict). Remapped bindings survive later auto-map observations.
- Tests in `Tests/DrumPadCoreTests/PadMapperTests.swift` (XCTest, run via `swift test`).

**Files touched.**
- `Package.swift` (new)
- `Sources/DrumPadCore/PadMapper.swift` (new)
- `Tests/DrumPadCoreTests/PadMapperTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` both succeed from a clean checkout with no Xcode project present.
- Feeding `observe` the 16 notes 1–16 in any arrival order maps them so `note(PadEvent(note: n,
  velocity: 127))` returns pad index `n - 1` for each n in 1…16.
- Feeding the 16 notes 101–116 (the other documented preset) maps identically: note 101 → pad 0,
  note 116 → pad 15 — proving the mapper is number-agnostic.
- A `PadEvent` with velocity 0 returns `nil` from `note` even after that note is mapped.
- Before 16 distinct notes have been observed, every `note` call returns `nil`.
- `gain(for:)` returns 1.0 for velocity 127, 0.3 for velocity 1, and a value in [0.3, 1.0] for
  every velocity in 1…127.
- `remap(note: 5, toPad: 3)` makes note 5 resolve to pad 3, and `remap` throws for pad 16 and for
  a pad already bound to another note.

## Done

_None yet._
