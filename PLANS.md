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

### Strike-to-sound latency is invisible: PLAN.md's M1 exit ("latency measured <25 ms over USB") and §12 criterion 5 ("no perceptible latency") have no in-app measurement path, while `AVAudioEngine.outputLatency` sits unread (planned 2026-12-11 by the plan role)

**Goal.** Surface the audio engine's output latency as a grown-ups-sheet read-out, so the user with the real SMC-PAD and iPad can check the M1/§12 latency criteria on hardware instead of guessing. Measured 2026-12-11 on main's tip: `grep -rn "outputLatency\|inputLatency\|preferredIOBufferDuration" Sources Tests` returns nothing; `grep -in latency PLANS-DONE.md BUGS-FIXED.md` matches nothing; no Planned entry covers it. Scope note: the read-out covers the app-measurable half of strike-to-sound latency (engine output); BLE transport latency (~10–30 ms, hardware-bound per PLAN.md §13) is not measurable in-app and stays out of scope — one theme, the engine read-out.

**Approach.** Follow the sheet's existing read-out pattern exactly (`ReadoutRow` + a pure static wording function pinned by `GrownUpsSheetWordingTests`, like `controllerRow(name:)` / `bluetoothBlockerRow(_:)`):

1. `Sources/DrumPadApp/AudioPlayback.swift`: add `var outputLatencyMilliseconds: Int? { nil }` to the `PadAudio` protocol via the existing `extension PadAudio` default (same shape as the `replace(pad:samples:)` default), so `SilentAudio` and every test fake keep compiling untouched. Override in `AudioPlayback`: read-through to `engine.outputLatency`, returning `nil` unless `isRunning` and the value is > 0 seconds, else `Int((engine.outputLatency * 1000).rounded())`. The `isRunning` guard means a stopped engine (interruption, backgrounding, degraded launch) reports no latency instead of a stale number — the row simply disappears, same read-out contract as the Bluetooth blocker row ("a connected session is working: never second-guess it").
2. `Sources/DrumPadApp/AppState.swift`: one computed passthrough `var audioLatencyMilliseconds: Int? { audio.outputLatencyMilliseconds }` beside the `audio` property. Computed (not a published mirror) because the sheet renders fresh each time it opens and re-renders on any published change; latency drift between renders is acceptable for a diagnostic row, and a mirror would need refresh wiring at four engine-swap sites (`onEngineStarted`, `retryAudio`, `restartAudioIfStopped`, `handleAudioRestartSuccess`) for no user-visible gain.
3. `Sources/DrumPadApp/GrownUpsSheet.swift`: new pure static `static func latencyRow(_ milliseconds: Int?) -> String?` — `"Audio latency: \(milliseconds) ms"` for a positive value, `nil` otherwise — and one `ReadoutRow(text: Self.latencyRow(appState.audioLatencyMilliseconds))` in the **About** section (after `Text(appState.appVersion)`), beside the kit name and version. Read-only and tap-free: the same harmlessness class as the activity log, so a child mashing pads cannot reach it.
4. Tests: `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` pins the wording static (`latencyRow(12) == "Audio latency: 12 ms"`, `latencyRow(nil) == nil`, `latencyRow(0) == nil`); `Tests/DrumPadAppTests/AudioPlaybackTests.swift` pins the seam contract that is host-pinnable — `outputLatencyMilliseconds` is `nil` before `start()` (the `isRunning` guard) and on `SilentAudio`; a new AppState-level test with a fake `PadAudio` reporting a fixed latency asserts the row text flows through `AppState.audioLatencyMilliseconds` (the fake is defined in the test file, following the existing fake-seam precedent). The positive-value path of the real `AVAudioEngine.outputLatency` is render/hardware-bound and not pinnable on the test host — the fix record carries a `real-run-needed` validation gap, like the retrigger-choke pin.
5. `docs/invariants.md`: in the "Audio seam (app-target playback, plan part 3/5)" section, a bullet pinning the guarantee: `PadAudio.outputLatencyMilliseconds` defaults to `nil`; `AudioPlayback` reports the engine's output latency in whole milliseconds only while the engine is running and positive; the grown-ups About section renders it through `GrownUpsSheet.latencyRow` and shows nothing when the value is `nil`.

**Files touched.** Sources/DrumPadApp/AudioPlayback.swift, Sources/DrumPadApp/AppState.swift, Sources/DrumPadApp/GrownUpsSheet.swift, Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift, Tests/DrumPadAppTests/AudioPlaybackTests.swift, Tests/DrumPadAppTests/AppStateTests.swift (or the nearest existing AppState test file), docs/invariants.md.

**Acceptance criteria.**

1. With the audio engine running and reporting positive output latency, opening the grown-ups sheet's About section shows a row "Audio latency: N ms" where N is the engine's output latency in whole milliseconds (rounded); with the engine stopped, degraded, or the backend silent (tests, previews), no such row renders.
2. `GrownUpsSheetWordingTests` pins `latencyRow`: 12 → "Audio latency: 12 ms"; nil and 0 → nil. The wording is the contract; a quiet copy edit that changes it fails the suite.
3. A fake `PadAudio` reporting 7 ms flows through `AppState.audioLatencyMilliseconds` to exactly "Audio latency: 7 ms"; the default `SilentAudio` yields nil and no row.
4. `AudioPlayback.outputLatencyMilliseconds` is nil before `start()`; the existing `swift test` suite stays green with every pre-existing test untouched apart from the additions above.
5. docs/invariants.md's Audio-seam section names the guarantee and its pinning tests.

**Plausible-bug guard.** The realistic failure is a units/scale slip — reporting seconds as milliseconds ("Audio latency: 0 ms" for a 5 ms engine) or forgetting the `isRunning` guard so a stopped engine shows a stale number; criterion 1's whole-milliseconds wording and criterion 3's fake-latency pin (a fake that would expose a ×1000 error only if the passthrough re-scaled) exist for that reason, and the implementer should confirm the fake's value reaches the row verbatim.

## Done
