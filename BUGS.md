# Bugs

Known bugs, recorded by you or any role and fixed by the bugfix role.
Each bug: symptom, how to reproduce, suspected cause if known. Move fixed bugs to Fixed, with the
required `**Validation gap:** <tag> — <one sentence>` line recording what made the bug hard to
confirm (tag one of: none, no-repro, no-fake, real-run-needed, no-observability, slow-check,
unclear-invariant); tumwater then archives them in BUGS-FIXED.md, so this file holds only open work.

## Open

- PadMapper.remap cannot move a note to a pad already bound by auto-map (found by the coverage role 2026-12-08)
  Symptom: after auto-map completes, `remap(note:toPad:)` throws `padTaken` for every pad whose
  auto-mapped note differs from the note being moved, so a manual remap can only ever target a pad
  that is already free — which after auto-map is never. The documented "manual remap as backup"
  (README brief; PLAN.md M3) is unreachable once auto-map has run.
  Reproduce: observe notes 1...16 (auto-map done), then `try mapper.remap(note: 7, toPad: 10)` —
  throws `padTaken(pad: 10, existingNote: 11, newNote: 7)` even though note 7 is being moved, not
  added.
  Suspected cause: `PadMapper.remap` checks `noteForPad[pad]` before unbinding the note's old pad,
  and nothing ever releases the destination pad's existing binding; the doc comment says "the caller
  resolves conflicts" but no caller-side API exists to free a pad.
  Fix direction (bugfix role's call): either let `remap` displace the destination pad's existing
  note (leaving it unmapped) or add an explicit unbind API; either way the moved note's old pad
  must be freed (the unbind path exists and the coverage tests added 2026-12-08 cover it, but only
  pre-auto-map — post-auto-map the destination check throws before the unbind can run).

## Verified

- 2026-12-08 run (real): build + test flow exercised via `swift:6.0` Docker image (host has no Swift toolchain); fresh `git archive` of main built clean and the full suite passed with 0 failures. Scratch dir removed and verified gone.

## Fixed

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
