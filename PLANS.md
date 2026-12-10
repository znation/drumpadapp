# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Invariant coverage sweep: give every subsystem not yet in `docs/invariants.md` a pinned section, each guarantee naming its pinning test (planned 2026-12-09 by the steward role — promotes the recurring `unclear-invariant` gap tag, x3)

**Why (promotion).** The `unclear-invariant` validation-gap tag now appears on three Fixed
entries in `BUGS-FIXED.md`, at the three-fold promotion threshold: "A stray note below a
controller's preset shifts the pad-note window off the pads, costing the pad port its
qualification" (bugfix role 2026-12-09 — pad-note-window anchoring had to be reconstructed
from PLAN.md §7); the "Stale mapped-gate cache survives a port-selection change" settlement
(qa role 2026-12-09 — PortSelector's keep-all-qualifiers contract reconstructed in a debug
build); and "RecordingSession.padDown accepted pad indices outside 0–15" (bugfix role
2026-12-08 — the 0–15 pad-range contract reconstructed). The fix-time protocol already
records each reconstruction in `docs/invariants.md`, but the file still has no section for
several subsystems, so the next bug there reconstructs the invariant a fourth time.

**Goal.** `docs/invariants.md` is the standing answer to "what is this subsystem supposed to
guarantee": every DrumPadCore source file and every DrumPadApp seam named in a section, each
guarantee pinned by the test(s) that hold it. After this sweep, a bug in any subsystem starts
from a written contract instead of a reconstruction.

**Approach.** Docs-only; no source or test changes. Add concise sections (one bullet per
guarantee, existing style: guarantee + "Pinned by:" test names) for the subsystems the
steward's 2026-12-09 grep of `docs/invariants.md` found uncovered:

- DrumPadCore: `SynthKit.swift` / `SynthKitDrums.swift` / `SynthKitFun.swift` /
  `SynthPrimitives.swift` / `SynthSampleRate.swift` (synthesis contracts pinned by
  SynthKitTests, SynthPrimitivesTests, SynthSampleRateTests), `SplitMix64.swift`,
  `MIDINote.swift`, `PadLayout.swift`, `ConnectionTracker.swift` (ConnectionTrackerTests).
- DrumPadApp: `RootView.swift`, `GrownUpsSheet.swift`, `RecordingGesture.swift`,
  `DrumPadApp.swift`, `RemapStore.swift` — record only the guarantees tests or the brief
  actually pin (e.g. RecordingGesture's long-press threshold, the grown-ups gate the brief
  requires: "a child mashing pads cannot break or permanently change anything"), and say
  "no pinned guarantee" where a file is pure wiring.

Guarantees are transcribed from each file's doc comments and the tests that pin them — never
invented; where a doc comment and a test disagree, the entry records the disagreement for the
director instead of picking a side. Keep the file scannable: this is a coverage sweep, not an
expansion — target at most ~2 lines per guarantee.

**Files touched.** `docs/invariants.md` only.

**Acceptance criteria.**

1. Every file under `Sources/DrumPadCore/` and every seam file under `Sources/DrumPadApp/`
   (verified by listing both directories) is named in `docs/invariants.md` — in a section of
   its own or an explicit "no pinned guarantee" mention.
2. Every new guarantee bullet names the test file(s) that hold it, and each named test exists
   in `Tests/` (verified by `ls`/`grep`, not by running).
3. `git diff` touches only `docs/invariants.md`.
4. `swift build` passes (docs-only change; run to confirm nothing else moved).

## Done
