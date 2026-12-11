# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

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
