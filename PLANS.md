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

### The headless xcodebuild command documented in docs/ios-app.md and the CI gate that runs it are kept in agreement only by prose: pin the two together so a change to either turns `swift test` red (planned 2026-12-11 by the plan role)

`.github/workflows/ci.yml`'s own header comment calls its second gate "the command documented in
docs/ios-app.md", and a human runs that same documented command for the M5 pre-flight
(`docs/m5-release.md` step 2) and for the reviewer-without-hardware path — but no test reads the
docs command against the workflow: `CIWorkflowTests.testXcodeBuildRunsAfterTest` pins the
workflow's `xcodebuild` flags (`-project DrumPad.xcodeproj`, `-scheme DrumPad`,
`CODE_SIGNING_ALLOWED=NO`) and ordering, and nothing compares them to the fenced command block in
`docs/ios-app.md` (verified: `grep 'ios-app' Tests/` finds only failure-message strings in
`AssetGeneratorMirrorTests` and a comment in `XcodeProjectWiringTests`; no plan in PLANS-DONE.md
pins the agreement — the m5-release plan's "matches the run: line … verbatim" was a one-time
manual pre-flight check). The drift class has already bitten once: the documented headless build
failed because four app sources were missing from `project.pbxproj` (found by the qa role,
fixed 2026-12-11), and a docs-vs-CI divergence would ship a runbook that no longer matches the
gate with `swift test` green throughout.

Goal: the command a human copies out of `docs/ios-app.md` stays identical to the command CI
runs, enforced by the suite.

Approach — one test, no docs or workflow edits:

1. Add `testDocumentedHeadlessBuildMatchesCi` to `Tests/DrumPadAppTests/CIWorkflowTests.swift`
   (126 lines today, well under the 700-line `TestTreePolicyTests` cap), reusing the file's
   existing `loadWorkflowText()`/`codeLines()` helpers the way `testXcodeBuildRunsAfterTest`
   does: take the single `run:` line containing `xcodebuild` and strip the `run: ` prefix.
   Read `docs/ios-app.md` via the shared `readRepoText(_:)` (`RepoRootTestSupport.swift`);
   extract the fenced code block that follows the "also builds headlessly:" prose and contains
   `xcodebuild`. Normalize both strings the same way — join shell line continuations (a trailing
   `\` plus newline), collapse whitespace runs to a single space, trim — then assert equality,
   with the assertion message printing both normalized commands and their sources.
2. No other change: the two commands agree today (verified — the docs block wraps at
   `-scheme DrumPad \` with a two-space indent; the workflow's `run:` line carries the same
   text on one line), so the test ships green.

Files touched: `Tests/DrumPadAppTests/CIWorkflowTests.swift` only. Independent of the in-flight
coverage-index entry (which touches `docs/invariants.md` + a new test file) and of the pending
seam-split branch.

Acceptance criteria:
- The new test passes against the repository as it stands.
- Editing the docs fenced block in scratch (e.g. `-scheme DrumPad2`, never committed) makes the
  test fail with an assertion message showing both normalized commands; likewise editing the
  workflow's `xcodebuild` `run:` line in scratch.
- `swift test` stays as green as before the change; no file under `Sources/`, `docs/`, or
  `.github/` is touched.

## Done
