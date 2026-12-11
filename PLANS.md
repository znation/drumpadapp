# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### docs/invariants.md is one 2074-line / 139 KB file against the project's own "small enough to read in one sitting" principle: split its three oversized section clusters into per-subsystem files behind an index, and pin the split with a test (planned 2026-12-11 by the plan role)

**Goal.** PRINCIPLES.md: "Keep each file focused on one responsibility, and small enough to read
in one sitting." `docs/invariants.md` is the repo's largest file by far (2074 lines, 139 KB) and
every role is told to "read the matching section before changing that code" — today that means
diving into a 671-line AppState section inside a 139 KB file. Split the three oversized section
clusters into their own files so each invariants file is one-sitting sized, with
`docs/invariants.md` becoming a short index plus the sections that already fit. No guarantee,
test pin, or wording changes — this is a pure relocation plus an index plus a drift test.

**Approach.** Move these sections verbatim (title lines and all; content untouched) out of
`docs/invariants.md`:

1. `## AppState (app-target state bridge)` (~671 lines) → new `docs/invariants-appstate.md`.
2. The four PadSession sections — `## PadSession (event-routing core)`,
   `## PadSession record integration`, `## PadSession endpoint lifecycle`,
   `## PadSession remap persistence` (~355 lines together, one subsystem) → new
   `docs/invariants-padsession.md`.
3. `## RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch (Sources/DrumPadApp/…)` (~440
   lines) → new `docs/invariants-app-layer.md`.

Anchor on the section titles above, not line numbers. Each new file gets a one-line header comment
naming the subsystem and pointing back to the index. `docs/invariants.md` keeps its existing
preamble (updated to say the file is an index and lists where each section lives), gains an
`## Index` section listing **every** `##` section title across all `docs/invariants*.md` files —
moved ones as relative links (`[title](invariants-appstate.md)`), the rest as plain titles that
stay below — and keeps every remaining section inline unchanged, including the `## Coverage index`
section. No other section moves: everything else is ≤ ~200 lines. Source and test comments that
say "docs/invariants.md's <section>" are left as they are — the index keeps every title
navigable; nothing reads the file mechanically (the only references in `Tests/` and
`Sources/DrumPadApp/MIDILink.swift` are comments, verified by grep).

New test `Tests/DrumPadAppTests/InvariantsIndexTests.swift`, following the existing repo-text pin
precedent (`ShippingManifestTests.swift`, `CIWorkflowTests.swift`, via `repoRoot` /
`readRepoText` in `RepoRootTestSupport.swift`, plus `FileManager` to enumerate `docs/`):

- every file matching `docs/invariants*.md` is listed in the `## Index` section, and every
  `invariants-*.md` link target in the index exists on disk;
- each `## ` section title appears in exactly one invariants file across the whole set (no
  duplicated or orphaned sections), and every such title is listed in the index;
- every `docs/invariants*.md` file is under 700 lines (the moved AppState cluster lands ~675,
  the remainder of the index file ~650 — the cap leaves room for growth but fails drift).

**Files touched.**

- `docs/invariants.md` — edit: preamble, new `## Index`, remove the three moved clusters.
- `docs/invariants-appstate.md`, `docs/invariants-padsession.md`, `docs/invariants-app-layer.md`
  — new: the moved sections verbatim.
- `Tests/DrumPadAppTests/InvariantsIndexTests.swift` — new: the pins above.
- Nothing else: no Swift source or existing test changes.

**Acceptance criteria.**

1. Given the merged tree, every `docs/invariants*.md` file is under 700 lines (before: the single
   `docs/invariants.md` was 2074).
2. Every guarantee sentence and test-name pin from the three moved sections is present verbatim in
   the new files — e.g. `grep -r 'testManualBindingsBlockBankSwitchRemap' docs/invariants*.md`
   finds it in `docs/invariants-appstate.md`, and no `## ` title from the pre-split file is lost:
   the set of section titles across `docs/invariants*.md` equals the pre-split set (the new test
   pins this going forward).
3. `swift test` passes with the new test in place, and the test demonstrably fails on drift: an
   index entry naming a missing file, an unlisted invariants file, a section title present in two
   files, or a file grown past 700 lines each fails `InvariantsIndexTests` (plausible bug this
   catches: a typo'd link target in the index silently orphaning a subsystem's guarantees).
4. `git diff --stat` for the change touches only `docs/invariants*.md` and the one new test file —
   no Swift source under `Sources/` changes, so no behavior and no existing pin moves.

## Done
