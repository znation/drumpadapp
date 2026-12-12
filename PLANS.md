# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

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
