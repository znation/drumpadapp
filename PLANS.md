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


### The documented headless xcodebuild flow never runs in CI: ci.yml's header says it is "deliberately absent until its open BUGS.md entry resolves", but the BUGS entry's own repro re-run (2026-12-11) recorded that the command now exits 0 with `** BUILD SUCCEEDED **` — the omission's premise is disproven, and nothing in CI ever compiles the Xcode project, its scheme, or its Info.plist (planned 2026-12-11 by the plan role)

**Goal.** Run the documented headless Xcode build in CI, so a change that breaks the Xcode project (scheme, synchronized group, Info.plist, signing config) turns GitHub red instead of only being caught when someone opens Xcode. Verified against main's tip: the command documented in `docs/ios-app.md` ("The shared scheme `DrumPad` also builds headlessly") succeeds — the open BUGS.md entry's own re-run note (2026-12-11) records exit 0 and `** BUILD SUCCEEDED **` on main f8970b2 with Xcode 27.2, and the synchronized-group commit c39704eb closed the build half. This plan does NOT touch the blocked BUGS.md entry — settling it to Fixed is the bugfix lane's call on that evidence.

**Approach.** Add one step to the existing `build-and-test` job in `.github/workflows/ci.yml`, after the `swift test` step:

```yaml
      - name: Xcode project build (headless)
        run: xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

No second job: `Tests/DrumPadAppTests/CIWorkflowTests.swift`'s `testRunnerIsMacOS` pins exactly one `runs-on:` key, and the Xcode build needs the same macOS runner anyway — a step in the one job keeps that pin true and runs the app-project build after the package check. Also update the ci.yml header comment (its "deliberately absent" sentence is now false) and the `docs/invariants.md` CI bullet ("The headless `xcodebuild` flow is deliberately not a CI job until its open BUGS.md entry resolves" — replace with the new guarantee: CI runs the headless xcodebuild build after the suite, pinned by `CIWorkflowTests`).

Tests: extend `Tests/DrumPadAppTests/CIWorkflowTests.swift` with a pin following the existing `testBuildThenTestRunSteps` pattern — a `run:` code line contains `xcodebuild`, `-project DrumPad.xcodeproj`, `-scheme DrumPad`, and `CODE_SIGNING_ALLOWED=NO`, and appears AFTER the `swift test` `run:` line (the app-project build is a second gate, not a replacement for the declared check). Keep the existing pins untouched.

**Files touched.** `.github/workflows/ci.yml`, `Tests/DrumPadAppTests/CIWorkflowTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Pushing to `main` or opening a pull request runs `swift build`, then `swift test`, then the headless `xcodebuild` build, in that order, on the single macOS job; a change that breaks the Xcode project (e.g. removing the shared scheme or a synchronized-group source) marks the commit red on GitHub, while the in-repo artifact is only the workflow file.
2. `swift test` stays green and `CIWorkflowTests` gains a pin that fails if the `xcodebuild` step is deleted, if any of `-project DrumPad.xcodeproj`, `-scheme DrumPad`, or `CODE_SIGNING_ALLOWED=NO` is removed from it, or if it is moved before the `swift test` step; deleting the workflow file or moving the runner off macOS still fails the existing pins.
3. The workflow's step command is exactly the command documented in `docs/ios-app.md` (same project, scheme, destination, and `CODE_SIGNING_ALLOWED=NO` flag), so the docs and CI cannot drift; the ci.yml header comment and the docs/invariants.md CI bullet no longer claim the flow is absent from CI.
4. Nothing else changes: `Package.swift`, `Sources/`, the Xcode project, and every pre-existing test are untouched apart from the `CIWorkflowTests` addition.

**Plausible-bug guard.** The realistic failures are a pin that matches `xcodebuild` inside a comment (the existing `codeLines` filter excludes `#` lines — reuse it, do not reinvent) and an ordering pin that passes when the step is merely present somewhere (assert the index is strictly greater than the `swift test` run-line index, as `testBuildThenTestRunSteps` does for build-before-test).

## Done
