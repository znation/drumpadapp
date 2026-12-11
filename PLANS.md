# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A recording that never started says so: a thrown `mic.start()` raises the grown-ups failed-recording row (planned 2026-12-11 by the plan role)

**Goal.** `RecordingGesture.handle`'s `.recordingStarted` case (Sources/DrumPadApp/RecordingGesture.swift)
catches a throwing `mic.start()` and ends the gesture — no commit, but also no
`onCaptureFailure()`: `AppState.lastCaptureFailed` stays false, and the grown-ups sheet's
failed-recording row (`GrownUpsSheet.captureFailedRow(captureFailed:)`) stays hidden. The
child held the pad, spoke, and nothing recorded; the pad silently keeps its kit sound and
the grown-up gets zero signal. The two adjacent recording-loss paths — a thrown `mic.stop()`
and a pool-rejected buffer — were made reportable by the robustness role 2026-12-11
(commit 89d452c); the start path is the last silent one. The done plan "A failed recording
says so" (PLANS-DONE.md) scoped its surfacing to the thrown-finalization flag only, and no
open or archived entry covers the start path.

**Approach.** In the `.recordingStarted` catch, after ending the gesture
(`await handle(session.release(at: now()))`), call `onCaptureFailure()` — the same callback
the two adjacent paths use. No AppState or view change: the flag is `@Published private(set)`,
cleared when a new gesture arms (`onRecordingPadChange` with a non-nil pad, AppState.swift)
or a later recording commits, and the sheet row already reads it — its wording ("The last
recording didn't take — that pad still plays its original sound. Hold the pad again to try
once more.") fits a failed start exactly. Update the `.recordingStarted` line of `handle`'s
doc comment to say the failure is reported, not just ended.

**Files touched.** `Sources/DrumPadApp/RecordingGesture.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a mic backend whose `start()` throws, after a long-press that crosses the threshold:
   the gesture ends with no commit (`recordingPad == nil`, `mic.stop()` never called, pad
   keeps its kit sound — the existing pins in
   `testCaptureStartFailureEndsGestureWithoutCommit` keep passing) AND
   `AppState.lastCaptureFailed` is true, so the grown-ups sheet's Recordings section shows
   the failed-recording row (the row follows the flag exactly as the pinned stop-throw path
   does; no view change).
2. After that failure, arming a new record gesture clears the flag — the existing arm-time
   clearing applies to this path too (new assertion or sibling test in
   `AppStateRecordTests.swift`).
3. The intended-discard and abort paths still raise no flag: the existing pins
   `testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure` and the too-short-discard
   test pass unmodified.
4. `docs/invariants.md`'s RecordingGesture section: the "A failed `mic.start()` ends the
   gesture with no commit" sentence gains the reporting guarantee and names the pinning
   test(s).
5. `swift build` and `swift test` pass.

### A corrupted saved remap says so: the grown-ups sheet reports the cleared bindings and points at auto-map (planned 2026-12-11 by the plan role)

**Goal.** When the app launches with corrupt persisted remap bindings, the
bindings are rejected and cleared silently: `AppState.remapBindingsRejectedAtLaunch`
is set (mirrored from `PadSession.remapBindingsRejectedAtLaunch`) and the
garbage bytes are overwritten at init, but no view ever reads the flag — the
grown-up's manual bindings vanish with zero signal, the only launch-time loss
in the app no read-out names (every other loss path — capture failure, stale
remap, auto-map shortfall, Bluetooth blocker — has one). This plan adds the
missing read-out row to the sheet's Remap section.

**Approach.** One static read-out function plus its `ReadoutRow` wiring, the
exact shape the section already uses (`remapShortfallRow`, `staleRemapRow`):

1. In `Sources/DrumPadApp/GrownUpsSheet.swift`, add
   `static func corruptRemapRow(rejectedAtLaunch: Bool) -> String?` — nil
   when the flag is false, otherwise the exact pinned wording:
   "Your saved remap was corrupted and cleared — the pads are back on
   auto-map. Hold \"Start remap\" to bind pads manually." (names the loss and
   the recovery, matching `staleRemapRow`'s contract; the recovery gesture
   name must match the sheet's own `remapRowTitle` output).
2. In the sheet body's Remap section, beside the existing shortfall and
   stale-remap `ReadoutRow`s, add
   `ReadoutRow(text: Self.corruptRemapRow(rejectedAtLaunch: appState.remapBindingsRejectedAtLaunch))`.
   The flag is a `let` fixed at launch, so the row shows for the whole
   session after a corrupt load — by design: it is a launch-time read-out of
   a fact that stays true (the bindings were cleared; a later rebind does not
   un-corrupt the launch). No AppState change, no new state, no gesture.
3. Tests: add `testCorruptRemapRowOnlyWhenFlagRaised` to
   `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, pinning the exact
   wording and the nil-when-false case (the existing `testStaleRemapRowOnlyWhenFlagRaised`
   is the shape). The flag itself is already pinned by
   `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch` in
   `Tests/DrumPadAppTests/AppStateRemapTests.swift` — leave it unmodified.
4. `docs/invariants.md`: extend the RootView + GrownUpsSheet section's
   read-out list with the new row and its pinning test.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a launch whose `RemapStore` held bytes that fail
   `RemapPersistence.decodeBindingData` validation, opening the grown-ups
   sheet shows the pinned "Your saved remap was corrupted and cleared — …"
   row in the Remap section; given a clean or never-remapped launch, the row
   is absent. Pinned by the new `GrownUpsSheetWordingTests` case (wording is
   the contract) and the existing `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch`
   (flag) unmodified.
2. The row is read-only: no gesture, nothing persisted, and the sheet's
   existing rows and long-press gates behave exactly as before (existing
   `GrownUpsSheetWordingTests` and `AppStateRemapTests` pass unmodified).
3. `docs/invariants.md`'s GrownUpsSheet section names the new row and its
   pinning test.
4. `swift build` and `swift test` pass.

## Done
