# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The test targets carry 55 Swift-6 concurrency warnings a plain build hides: both test targets build warning-free under `-strict-concurrency=complete` and the flag is pinned in Package.swift (planned 2026-12-11 by the plan role)

**Goal.** Measured 2026-12-11 on main's tip: `swift build --build-tests -Xswiftc -strict-concurrency=complete` exits 0 and emits 55 warnings originating in `Tests/DrumPadAppTests` (zero in `Tests/DrumPadCoreTests`; the 3 prod-side warnings belong to the pending sibling plan "…DrumPadCore and DrumPadApp build warning-free…" and are out of scope here). A plain `swift build --build-tests` shows none of them because no target carries the flag, so test-side drift is invisible and every one of these is an error under Swift 6 language mode. Three classes, all in DrumPadAppTests:

- 36 lines — `GrownUpsSheetWordingTests` (23) and `RootViewStatusTests` (13) call `@MainActor` static wording helpers (`statusText(connection:isMapped:observedCount:)`, `connectionDotLabel(connection:)`, `degradedAudioNote(audioDegraded:)`, `staleRemapRow`, `remapShortfallRow`, `controllerRow(name:)`, `captureFailedRow`, …) from synchronous nonisolated test methods (the classes carry no isolation annotation).
- 8 lines — `PrivacyPromiseWordingTests` references `@MainActor` statics (`HowToConnectView.helpTitle`, `stepBluetoothPairing`, `stepSettingsRecovery`, `stepUSBFallback`, `GrownUpsSheet.memoryOnlyLine`, `emptyActivityRow`) inside `XCTAssertEqual` autoclosures, which stay nonisolated across the XCTest module boundary.
- 10 lines — `AppStateLaunchTests` (already `@MainActor`) interpolates the optional `AppStateLaunch.result` (`Result<AppState, Error>?`) into `XCTFail` messages, producing the `Optional(…)` debug description.

**Approach.** Test-only isolation/message fixes plus a manifest pin; no product code changes.

1. Annotate the `GrownUpsSheetWordingTests` and `RootViewStatusTests` classes with `@MainActor` (the shape `AppStateLaunchTests` already uses; XCTest on this macOS toolchain runs MainActor-isolated test methods). Test bodies, assertions and expected strings stay untouched.
2. `PrivacyPromiseWordingTests`: `@MainActor` on the class, and bind each pinned static to a local `let` before the `XCTAssertEqual` (the autoclosure parameter stays nonisolated regardless of caller isolation, so the local binding — not the annotation alone — is what clears those 8).
3. `AppStateLaunchTests`: make the 10 optional interpolations explicit by wrapping each in `String(describing:)` (e.g. `\(String(describing: launch.result))`) — identical emitted failure text, warning cleared.
4. `Package.swift`: add `swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]` to both `.testTarget`s (`DrumPadCoreTests`, `DrumPadAppTests`). The pending prod sibling plan pins the same flag on the two prod targets through the same mechanism; the edits are additive lines in the same `targets` block, so whichever merges second rebases without design change. DrumPadCoreTests measured zero warnings under the flag, so pinning it too is drift protection, not new work.
5. Pin test: new `StrictConcurrencyManifestTests` in `Tests/DrumPadAppTests`, following `ShippingManifestTests`' `#filePath` → `URL(fileURLWithPath:)` repo-file pattern: read `Package.swift` and assert both test targets' declarations carry `-strict-concurrency=complete`.
6. docs/invariants.md: in the `RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch` section, beside the `ShippingManifestTests` / `SourceImportManifestTests` pins, a bullet pinning the test-target flag to `StrictConcurrencyManifestTests`.

**Files touched.** Package.swift, Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift, Tests/DrumPadAppTests/RootViewStatusTests.swift, Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift, Tests/DrumPadAppTests/AppStateLaunchTests.swift, Tests/DrumPadAppTests/StrictConcurrencyManifestTests.swift (new), docs/invariants.md.

**Acceptance criteria.**

1. `swift build --build-tests` emits no warning whose location names a file under `Tests/` (before this change: 55, across the four files listed above).
2. `swift test` passes; every wording assertion and expected string in the four test files is byte-identical to before — only class annotations, local bindings and message construction change.
3. Given a `Package.swift` in which either test target's declaration lacks `-strict-concurrency=complete`, `StrictConcurrencyManifestTests` fails (demonstrated by removing the flag locally, watching the test fail, then restoring).
4. The 10 `XCTFail` message texts in `AppStateLaunchTests` are unchanged (`String(describing:)` reproduces the `Optional(…)` rendering).
5. docs/invariants.md names the new pin and its test.

**Plausible-bug guard.** The realistic failure here is factory drift — `makeLive()`
differing from the old `live` constant by a copied-but-altered closure — which no host
test can catch without invoking CoreMIDI; the verbatim-move requirement in criterion 4
exists for that reason. A wrong default (leaving `= .live`) fails the build, and a flag
leaked onto a test target fails criterion 2's output check.

### The repo has no CI: nothing on GitHub runs the test suite — the remote is github.com/znation/drumpadapp yet no `.github/` directory exists, so a broken build or test regression is caught only on someone's machine (planned 2026-12-11 by the plan role)

**Goal.** Add a GitHub Actions workflow that runs the project's declared checks on every
push to `main` and every pull request, so a red build or failing test shows up on GitHub
instead of only in a local `swift build`, and the team's ci role has a real workflow to run.

**Measured starting point.** The repo root has no `.github/` directory (`ls -a`),
`git log --all -- .github` is empty, and the remote is
`https://github.com/znation/drumpadapp.git`. No Planned entry and no PLANS-DONE.md entry
mentions a workflow (grep "GitHub Actions\|workflow" matches only the ci-role notes about
test fixes).

**Approach.**

1. New `.github/workflows/ci.yml`: one job, runner `macos-latest`, triggered by `push`
   (branch `main`) and `pull_request`; steps: `actions/checkout`, then
   `swift --version`, `swift build`, `swift test` (the declared check plus the suite, in
   that order). No third-party actions beyond checkout. No `xcodebuild` job: the
   documented headless xcodebuild flow carries an open BUGS.md entry ("The documented
   headless Xcode build fails"), so a job pinned to it would be red on arrival — it is
   out of scope until that entry resolves.
2. New `Tests/DrumPadAppTests/CIWorkflowTests.swift`, following the existing manifest-pin
   pattern (`ShippingManifestTests`/`SourceImportManifestTests`: walk up from `#filePath`
   to the repo root, read the file as text — the workflow's commands are the contract, so
   no YAML parser or dependency is needed): pin that `.github/workflows/ci.yml` exists,
   names a macOS runner, contains `swift build` and `swift test` as run steps, and
   triggers on both `push` to `main` and `pull_request`.
3. `docs/invariants.md`: add a bullet beside the `SourceImportManifestTests` pin (the
   RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch section) stating the guarantee:
   CI runs `swift build` then `swift test` on macOS on every push to `main` and every pull
   request; pinned by `CIWorkflowTests`.

**Files touched.** new `.github/workflows/ci.yml`, new
`Tests/DrumPadAppTests/CIWorkflowTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Pushing to `main` or opening a pull request on GitHub runs the workflow; a failing
   `swift build` or `swift test` marks the commit red there (observable on GitHub; the
   workflow file is the only in-repo artifact).
2. `swift test` stays green and includes `CIWorkflowTests`; deleting
   `.github/workflows/ci.yml`, or removing either the `swift build` or `swift test` step,
   or moving the runner off macOS, fails `CIWorkflowTests`.
3. The workflow runs exactly the project's declared check and the suite, in the order the
   local toolchain runs them (`swift build` then `swift test`), and both are green on the
   implementer's machine before the workflow is pushed (the implementer confirms this with
   a local run; the plan role measured neither as a baseline).
4. Nothing else changes: `Package.swift`, `Sources/`, and every existing test are
   untouched — the diff is the workflow file, the pin test, and the invariants bullet.

**Plausible-bug guard.** The realistic failures are a pin test that passes on drift it
should catch (e.g. matching `swift build` inside a comment while the run step is gone) and
a workflow YAML that GitHub rejects only on push — the implementer should eyeball the
YAML's indentation and key names against the Actions schema, and the pin test should
assert against the step command lines specifically, not loose substrings anywhere in the
file.

## Done
