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

_None yet._
