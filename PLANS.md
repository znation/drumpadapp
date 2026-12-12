# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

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
