# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

The documented headless `xcodebuild` flow never runs in CI: app-bundle-level breakage passes every check the workflow runs (planned 2026-12-11 by the plan role)

**Goal.** `.github/workflows/ci.yml` runs `swift build` then `swift test` only. Neither compiles the app bundle: `DrumPad/Assets.xcassets` (icon, launch screen), the shared `DrumPad` scheme, the target's file-system-synchronized source group, and the Xcode-side local-package reference to `DrumPadCore` are exercised by nothing in CI — a break there shows up only when someone opens Xcode or ships. `docs/ios-app.md` documents the headless build ("The shared scheme `DrumPad` also builds headlessly"), and the open BUGS.md xcodebuild entry records the repro result: the documented command exits 0 with `** BUILD SUCCEEDED **` on the current tree, so the ci.yml header's reason for omitting it ("a job pinned to it would be red on arrival") no longer holds. Settle that BUGS entry in its own run (bugfix lane); this plan does not touch BUGS.md.

**Approach.**

1. `.github/workflows/ci.yml` — add one step after the existing `Test (the suite)` step, named `Build app target (headless xcodebuild)`, running the exact command `docs/ios-app.md` documents: `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO`. Keep the single `build-and-test` job — `CIWorkflowTests.testRunnerIsMacOS` pins exactly one `runs-on:` key, so a second job would break that pin. Replace the header comment's "deliberately absent until its open BUGS.md entry resolves" sentence with a line stating the step pins the documented headless build from `docs/ios-app.md`.
2. `Tests/DrumPadAppTests/CIWorkflowTests.swift` — add a test in the existing text-pin style (the file already strips YAML comments and reads the workflow at test time): the workflow's non-comment lines contain the `xcodebuild` invocation — scheme `DrumPad`, `-destination 'generic/platform=iOS Simulator'`, `CODE_SIGNING_ALLOWED=NO` — and the xcodebuild step comes after the `swift test` step. The command text is the contract: it must match `docs/ios-app.md` so the documented flow and the CI flow cannot drift.
3. `docs/invariants.md` — in the CI bullet ("CI runs the declared check then the suite …"), state the three ordered steps (`swift build`, `swift test`, headless `xcodebuild` app build) and drop the "deliberately not a CI job until its open BUGS.md entry resolves" sentence; the bullet keeps pinning `CIWorkflowTests`.

**Files touched.** `.github/workflows/ci.yml`, `Tests/DrumPadAppTests/CIWorkflowTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. The non-comment lines of `.github/workflows/ci.yml` contain the `xcodebuild` command exactly as documented in `docs/ios-app.md` (project, scheme, destination, `CODE_SIGNING_ALLOWED=NO`), positioned after the `swift test` step — pinned by the new `CIWorkflowTests` test, which fails when any part of the command line is removed or reordered ahead of `swift test` (demonstrate by deleting the line and re-running the test).
2. The workflow still has exactly one `runs-on:` key: the existing `testRunnerIsMacOS` pin passes unchanged.
3. Running the documented command on the implementer's host exits 0 with `** BUILD SUCCEEDED **` on the tree as it stands when the plan is picked up (the BUGS.md repro already recorded this; re-run to confirm).
4. `docs/invariants.md`'s CI bullet lists the three steps in order and no longer claims the xcodebuild flow is absent from CI.


## Done
