# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### docs/invariants-appstate.md sits at 696 of the 700-line cap, and its four app-service seam sections are not AppState state-bridging: split them into a sibling invariants file so the corpus regains growth room (planned 2026-12-11 by the plan role)

Goal: the invariants corpus stops being one compression away from red. `docs/invariants-appstate.md`
holds 696 of the 700 lines `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap`
admits (the cap is strict-less-than, so the next guarantee bullet added turns `swift test` red);
three cap-failure bug reports were filed and fixed by compression alone on 2026-12-11. But the file
is oversized by content, not just count: its four tail sections — "Audio seam (app-target playback,
plan part 3/5)", "Audio session seam (Sources/DrumPadApp/AudioSessionConfig.swift)", "Screen-awake
seam (Sources/DrumPadApp/ScreenAwake.swift)", and "Record-press tracker
(Sources/DrumPadApp/PadPressTracker.swift)" — document app service seams, not the `## AppState
(app-target state bridge)` state bridge they sit under, and the corpus already has the sibling-file
pattern for exactly this (invariants-padsession.md, invariants-app-layer.md).

Approach — a pure docs relocation, no guarantee text rewritten:

1. New file `docs/invariants-appseams.md`, in the siblings' style: the same HTML preamble-comment
   shape as `docs/invariants-appstate.md`'s first line, then one `## ` section title — "App service
   seams (Sources/DrumPadApp/AudioPlayback.swift, AudioSessionConfig.swift, ScreenAwake.swift,
   PadPressTracker.swift)" — carrying the four `### ` sections verbatim, in their current order
   (today they are the file's tail, from the "Audio seam" heading to end of file; anchor on the
   headings, not line numbers).
2. Delete those four sections from `docs/invariants-appstate.md`, leaving the `## AppState`
   section intact. Nothing inside references them: grep of the file for "see above", "see below",
   "this file", and the four section names finds no cross-references beyond the headings themselves.
3. `docs/invariants.md`: add the Index entry `- [App service seams (…)](invariants-appseams.md)`
   directly after the `- [AppState (app-target state bridge)](invariants-appstate.md)` entry, and
   change the preamble's "the three oversized subsystem clusters live in their own sibling files"
   to "four".
4. Repoint the two comments in `Tests/DrumPadAppTests/AudioPlaybackTests.swift` that name
   "docs/invariants-appstate.md's interruption-recovery section" and "docs/invariants-appstate.md's
   Audio seam section" at the new file (comment-only edits; the guarantees they cite move with the
   sections).

No test or constant changes: `InvariantsIndexTests` enumerates `docs/invariants*.md` from disk, so
the new file is picked up automatically; the partition pin (`testSectionTitlesLiveInExactlyOneFile
AndAreIndexed`) is satisfied by the one new `## ` title plus its Index entry; and
`InvariantCitationTests`/`InvariantMethodCitationTests` scan the same glob with the moved text
unchanged, so every citation still resolves. The 700-line cap stays at 700.

Files touched: `docs/invariants-appstate.md`, `docs/invariants-appseams.md` (new),
`docs/invariants.md`, `Tests/DrumPadAppTests/AudioPlaybackTests.swift` (comments only).

Acceptance criteria:
- `swift test` is green: `InvariantsIndexTests`' three pins (index accounting, title partition,
  line cap), `InvariantCitationTests`, and `InvariantMethodCitationTests` all pass with the split
  corpus. Before this change the cap pin passed with three lines of headroom (696 vs the
  strict-less-than 700); after it, `docs/invariants-appstate.md` is ≤ 460 lines and the new file
  exists under the cap, so appstate-seam guarantees can grow without tripping the suite.
- `grep -n 'invariants-appseams' docs/invariants.md` shows the Index link, and the preamble says
  "four ... sibling files".
- The moved text is unchanged: `git diff` shows the four sections deleted from
  `docs/invariants-appstate.md` and added to `docs/invariants-appseams.md` with no rewording — the
  only added lines are the new file's preamble comment, its `## ` title, and the Index/preamble
  edits in `docs/invariants.md`.
- `grep -rn "invariants-appstate.md's" Tests/` finds no comment naming a moved section; the two
  `AudioPlaybackTests.swift` comments name `docs/invariants-appseams.md`.

### docs/invariants.md's "Coverage index (every source file)" section omits nine source files, and nothing enforces its completeness claim: pin it with a test and name the missing files (planned 2026-12-11 by the plan role)

Goal: the corpus's coverage-index section — `## Coverage index (every source file, 2026-12-09
sweep)` in `docs/invariants.md` — lives up to its "every source file" title, and a new source
file that is not named there turns `swift test` red instead of silently rotting the claim.
Today the section names most files but not nine: `AccessibilityAnnouncer`, `AppStateLaunch`,
`AppVersion`, `GrownUpsSheetWording`, `PadPressTracker`, `RecordPromptGate`, `RootViewWording`,
`KitSound`, `MIDINote` (verified by grepping the section's text at main's tip against every
`Sources/**/*.swift` basename; all nine ARE pinned elsewhere in the corpus — e.g.
`invariants-appstate.md` names `AppVersion.summary()` and `AccessibilityAnnouncer.swift` — the
index section itself is what drifted). No test covers the section: `InvariantsIndexTests` pins
file accounting, `## ` title partition, and the 700-line cap, and `grep 'Coverage index' Tests/`
finds nothing.

Approach — one new test file plus a docs edit, no source change:

1. New `Tests/DrumPadAppTests/CoverageIndexTests.swift`: read `docs/invariants.md` via the
   shared `readRepoText(_:)` (`RepoRootTestSupport.swift`); take the text from the
   `## Coverage index` heading to end of file (it is the last `## ` section); enumerate every
   `.swift` file under `Sources/DrumPadCore/` and `Sources/DrumPadApp/` from `repoRoot` with
   `FileManager.contentsOfDirectory` (same pattern as `InvariantsIndexTests.swift`'s
   `invariantsFileNames()`); assert each file's basename without `.swift` appears verbatim in
   the section text, failing with the full list of missing basenames in the assertion message
   (basename matching accepts the section's existing grouped spellings like
   `SynthKit/SynthKitDrums/SynthKitFun/...`). A scratch deletion of one name proves the test
   fails and names that file; the deletion is never committed.
2. `docs/invariants.md`: extend the section's prose to name the nine missing files alongside
   the ones already listed, and drop the stale sweep date from the heading — rename it to
   `## Coverage index (every source file)` and update the matching `- Coverage index …` bullet
   in the `## Index` section in the same edit, since `InvariantsIndexTests`'
   `testSectionTitlesLiveInExactlyOneFileAndAreIndexed` pins title/index agreement. The file
   sits at 669 lines against the 700-line `InvariantsIndexTests` cap; the additions stay well
   under it and `testEveryInvariantsFileStaysUnderTheLineCap` enforces the bound.

Files touched: `docs/invariants.md`, `Tests/DrumPadAppTests/CoverageIndexTests.swift` (new).
No overlap with the pending invariants-appstate seam-split branch: that plan moves sections
out of `invariants-appstate.md` into a new sibling; this one edits `invariants.md`'s Index and
tail section only.

Acceptance criteria:
- The `## Coverage index (every source file)` section of `docs/invariants.md` names the
  basename of every `.swift` file under `Sources/DrumPadCore/` and `Sources/DrumPadApp/` —
  the nine named above included.
- The new test passes against the updated docs; deleting one file's name from the section
  (scratch, uncommitted) makes it fail with an assertion message listing that basename.
- The renamed `## ` heading and its `## Index` bullet agree, so
  `InvariantsIndexTests.testSectionTitlesLiveInExactlyOneFileAndAreIndexed` still passes.
- `swift test` passes with the suite as green as before the change; no file under `Sources/`
  is touched.

## Done
