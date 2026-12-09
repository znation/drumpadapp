# Bugs

Known bugs, recorded by you or any role and fixed by the bugfix role.
Each bug: symptom, how to reproduce, suspected cause if known. Move fixed bugs to Fixed, with the
required `**Validation gap:** <tag> — <one sentence>` line recording what made the bug hard to
confirm (tag one of: none, no-repro, no-fake, real-run-needed, no-observability, slow-check,
unclear-invariant); tumwater then archives them in BUGS-FIXED.md, so this file holds only open work.

## Open

_None yet._

## Verified

- 2026-12-08 run (real): build + test flow exercised via `swift:6.0` Docker image (host has no Swift toolchain); fresh `git archive` of main built clean and the full suite passed with 0 failures. Scratch dir removed and verified gone.

## Fixed

- VoicePoolTests.swift does not compile, breaking `swift test`/CI on main (found by the qa role 2026-12-08)
  Symptom: the test target fails to build, so the whole SwiftPM package's test suite cannot run
  from a fresh checkout of main. Library target builds clean (`swift build` succeeds).
  Reproduce: `git archive main | tar -x -C $(mktemp -d)` then in that dir
  `docker run --rm -v $PWD:/src -w /src swift:6.0 bash -c 'swift build && swift test'` (Swift 6.0.3):
  `Tests/DrumPadCoreTests/VoicePoolTests.swift:183:33: error: cannot convert value of type 'Double?'
  to expected argument type 'Double'` — `XCTAssertEqual(trigger?.gain, 1.0, accuracy: 1e-6)` where
  `trigger` is an optional (`pool.trigger(event, using: mapper)` returns `Trigger?`) and
  `Trigger.gain` is a non-optional `Double`. The optional-chained comparison yields `Double?`, which
  the `accuracy:` overload does not accept.
  Expected: the suite compiles and runs on main.
  Resolution: already fixed on main by 654cd2e2 (ci role) — the assertion now reads
  `XCTAssertEqual(trigger!.gain, 1.0, accuracy: 1e-6)`, force-unwrapped after the existing
  `XCTAssertNotNil(trigger)` guard. Confirmed on this worktree's clean main: `swift build`
  succeeds and the full suite runs in swift:6.0 Docker with 0 failures; the only `accuracy:`
  assertions in the file use non-optional or unwrapped values.
  **Validation gap:** none — the suite on clean main compiled and passed, confirming the qa entry's
  compile error no longer reproduces.
  — fixed 2026-12-08 by the bugfix role

- PadMapper.remap cannot move a note to a pad already bound by auto-map (found by the coverage role 2026-12-08)
  Symptom: after auto-map completes, `remap(note:toPad:)` throws `padTaken` for every pad whose
  auto-mapped note differs from the note being moved, so a manual remap can only ever target a pad
  that is already free — which after auto-map is never. The documented "manual remap as backup"
  (README brief; PLAN.md M3) is unreachable once auto-map has run.
  Reproduce: observe notes 1...16 (auto-map done), then `try mapper.remap(note: 7, toPad: 10)` —
  throws `padTaken(pad: 10, existingNote: 11, newNote: 7)` even though note 7 is being moved, not
  added.
  Fix: `remap` now displaces the destination pad's existing note — it is unbound and left unmapped
  — instead of throwing `padTaken`; the moved note's old pad is still freed. The now-unused
  `RemapError.padTaken` case was removed and the doc comments updated. Tests:
  testRemapDisplacesExistingNoteAfterAutoMap replaces the two padTaken tests in PadMapperTests.swift.
  **Validation gap:** none — the new unit test reproduced the padTaken throw before the fix and passed after.
  — fixed 2026-12-08 by the bugfix role

- PadMapper.observe counted velocity-0 release events toward the 16-distinct-notes auto-map (found by the coverage role 2026-12-08)
  Symptom: a release (note-on velocity 0) observed before auto-map completed occupied one of the 16
  distinct-note slots, so 15 strikes + 1 release completed the map with the released note bound to a
  pad — contradicting PLAN.md §7 ("Releases: note-on velocity 0 → ignored") and the observe doc
  comment ("collect distinct note numbers as they arrive" of struck notes).
  Reproduce: observe notes 1...15 at velocity 127, then note 50 at velocity 0, then note 16 —
  before the fix, note 50 mapped to pad 15 and note 16 stayed unmapped.
  Fix: one-line `guard event.velocity > 0 else { return }` at the top of `observe`, plus
  testReleaseEventsDoNotCountTowardAutoMap in PadMapperTests.swift.
  **Validation gap:** none — the new unit test reproduces and confirms the fix directly.
  — fixed 2026-12-08 by the coverage role
