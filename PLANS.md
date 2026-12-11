# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Grown-ups "Test all pads" sweep: the sheet plays all 16 pads in order so a grown-up can hear the kit (planned 2026-12-11 by the plan role)

**Goal.** PLAN.md §12 criteria 1 and 3 (all 16 pads trigger the correct sounds; first launch needs zero setup) and the M0/M5 exits (pad ports identified on real hardware; TestFlight with a real kid and real SMC-PAD) all need a grown-up to verify every pad sounds after setup. Today that means striking hardware pads one by one with no read-out of what *should* sound. The grown-ups sheet already answers every other setup question (controller name, remap shortfall, recorded pads, activity log), but nothing plays the kit back in order. Add a plain-tap "Test all pads" button that plays pads 0–15 in reading order, once each, at the session master volume — sound only, no flash, no haptics — so a grown-up hears the whole kit (or this session's recorded overrides, which ride the same loaded buffers) in one gesture.

**Approach.** Sweep state lives in `AppState` (`@MainActor`), following the existing seam pattern:

- New init parameter `testSweepInterval: Double = AppState.defaultTestSweepInterval`, a new static constant `0.3` (16 pads ≈ 4.5 s sweep; tests inject a short interval).
- `@Published private(set) var isTestSweeping: Bool = false`; `private var testSweepTask: Task<Void, Never>?`.
- `func runTestSweep() async`: sets `isTestSweeping = true` (a `defer` clears it); loops `pad` in `0..<16`: `audio.play(pad: pad, gain: masterVolume)` — the same path a strike uses, and since `PadMapper.gain(for: 127)` is 1.0, `masterVolume` alone is the strike-equivalent gain; then `await Task.sleep` for the interval; then `if Task.isCancelled { break }` — sleep first, cancel-check after, so cancellation lands between pads, never mid-sequence. No flash, no haptics: sound only, one theme.
- `func toggleTestSweep()`: when `isTestSweeping`, cancel `testSweepTask`; else when `recordingPad != nil`, return (a sweep must never bleed into a child's armed recording); else `testSweepTask = Task { await runTestSweep() }`.
- `func stopTestSweep()`: cancels any in-flight sweep; idempotent and safe when idle.

Sheet wiring: a new `Section("Sounds")` after "Master volume" in `GrownUpsSheet`, holding a plain-tap `Button(Self.testSweepRowTitle(isSweeping:))` that calls `appState.toggleTestSweep()` — non-destructive, so the same harmlessness class as "How to connect", no `LongPressRow` gate. New static wording formatter `testSweepRowTitle(isSweeping:)` → "Test all pads" / "Stop test", beside `remapRowTitle`. Dismissal cancels: extend RootView's existing `.sheet(isPresented: $showingGrownUps, onDismiss: ...)` (which already calls `appState.stopLearning()`) with `appState.stopTestSweep()`.

**Files touched.**
- `Sources/DrumPadApp/AppState.swift` — sweep state, `runTestSweep` / `toggleTestSweep` / `stopTestSweep`, `testSweepInterval` init parameter, `defaultTestSweepInterval`
- `Sources/DrumPadApp/GrownUpsSheet.swift` — "Sounds" section, `testSweepRowTitle(isSweeping:)`
- `Sources/DrumPadApp/RootView.swift` — `stopTestSweep()` in the sheet's `onDismiss`
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` passes `testSweepInterval` through
- `Tests/DrumPadAppTests/AppStateTestSweepTests.swift` — new
- `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — wording pins
- `docs/invariants.md` — RootView + GrownUpsSheet + DrumPadApp section bullet

**Acceptance criteria.**

1. A fresh state with the recording `PadAudio` fake, master volume 0.5, and an injected interval of 0.001 s: `await runTestSweep()` appends exactly 16 `play` calls — pads 0…15 in ascending order, every gain exactly 0.5 — and `isTestSweeping` is false afterwards. Pinned in AppStateTestSweepTests (e.g. `testTestSweepPlaysEveryPadOnceInOrderAtMasterVolume`), with the expected gain computed from the volume the test set, not pasted.
2. While a record gesture is armed (`recordingPad` non-nil, armed through the existing fake-mic helpers AppStateRecordTests uses), `toggleTestSweep()` leaves the fake audio's `calls` empty and `isTestSweeping` false. Pinned in AppStateTestSweepTests (e.g. `testToggleTestSweepIsIgnoredWhileRecordingIsArmed`).
3. Cancellation ends the sweep early: with interval 1.0 s, start `runTestSweep()` in a Task, wait until the fake records its first `play` call, cancel the Task and await it — the task completes, `isTestSweeping` is false, and `calls.count < 16` (a 1 s interval cannot reach 16 in the test). Pinned in AppStateTestSweepTests (e.g. `testCancelTestSweepEndsItEarly`).
4. `stopTestSweep()` on an idle state is a no-op: no audio calls, `isTestSweeping` stays false, no crash. Pinned in AppStateTestSweepTests.
5. Wording: `GrownUpsSheet.testSweepRowTitle(isSweeping: false)` == "Test all pads" and `(true)` == "Stop test", pinned in GrownUpsSheetWordingTests.
6. Verifiable by reading RootView: the sheet's `onDismiss` calls `appState.stopTestSweep()` next to the existing `stopLearning()`; verifiable by reading GrownUpsSheet: the "Sounds" button is a plain tap (not a `LongPressRow`) whose title comes from `testSweepRowTitle`.
7. `swift build` and `swift test` pass; docs/invariants.md's RootView + GrownUpsSheet + DrumPadApp section states the guarantee — the sweep plays pads 0–15 in order at master volume, sound only, is ignored while a recording is armed, and is cancelled on sheet dismissal — naming the pinning test.

### A failed recording says so: the grown-ups sheet reports when the last recording did not take (planned 2026-12-11 by the plan role)

**Goal.** When a record gesture's mic finalization throws, `AppState.lastCaptureFailed`
is raised (via `RecordingGesture.onCaptureFailure`) and pinned by tests — but no view
reads it: a grown-up opening the sheet sees no signal, and the child's recording has
silently vanished while the pad keeps its kit sound. `RecordingGesture.swift`'s own doc
already promises "the app layer surfaces that instead of letting the child's recording
vanish silently"; this plan delivers the surfacing, the last read-out in the
permission/blocker/stale-flag row series (mic-denied row, Bluetooth blocker row, stale-remap
row). A too-short discard stays silent by design (PLANS-DONE: a discard is intended, not a
failure) — only the thrown-finalization flag renders.

**Approach.** No AppState or RecordingGesture change: the flag is already `@Published
private(set)`, cleared when a new gesture arms or a later recording commits, so the sheet
re-reads it at render like `permissionStatus`.

- `GrownUpsSheet`: add a read-only static `Self.captureFailedRow(captureFailed: Bool) ->
  String?` — `true` → "The last recording didn't take — that pad still plays its original
  sound. Hold the pad again to try once more.", `false` → nil. In the Recordings section,
  after the `recordedPadsRow` text and before the "Restore pad sounds" LongPressRow, render
  the row as tap-free `.secondary` text when non-nil, exactly like `recordingBlockedRow`.
  Plain text, no gesture — same harmlessness class as the other read-only rows.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given `lastCaptureFailed == true`, opening the grown-ups sheet shows the Recordings
   section row with the exact pinned wording above; given `false`, no row appears.
2. The row string is pinned as a static in `GrownUpsSheetWordingTests` (new test, e.g.
   `testCaptureFailedRowOnlyWhenFlagRaised`), mirroring `testStaleRemapRowOnlyWhenFlagRaised`;
   the row's render condition and placement are verifiable by reading `GrownUpsSheet` — no
   host-side SwiftUI tests exist.
3. The flag lifecycle is unchanged: `AppStateRecordTests`' capture-failure tests
   (`testThrowingCaptureStopEndsGestureAndFlagsTheFailure`,
   `testThrowingLateFinalizationRepublishesTheNewerPadAndKeepsTheFlag`,
   `testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure`) pass unmodified — this
   plan adds no state change, only a read-out.
4. A too-short discard still renders no row: `testTooShortReleaseDiscardsCaptureWithoutCommit`
   leaves `lastCaptureFailed` false, so the row's condition never fires for discards.
5. `docs/invariants.md`: the app-layer capture-failure bullet gains a sentence that the
   flag surfaces as the GrownUpsSheet Recordings-section row, and the RootView +
   GrownUpsSheet + DrumPadApp section gains a bullet pinning the row wording to its test.
6. `swift build` and `swift test` pass.

## Done
