# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Test sweep plays silent: the "Test all pads" diagnostic has no visual feedback — `AppState.runTestSweep()` calls `audio.play(pad:gain:)` for each pad but never flashes the grid, so a grown-up testing a remap or diagnosing a dead pad hears each sound but cannot see which pad triggered it (the pad numbers are visible on the grid, but without a flash there is no confirmation that the sound came from the expected pad; grep of `runTestSweep` finds no `session.flash` or `grid.flash` call) (planned 2026-12-11 by the plan role)

**Goal.** Add visual feedback (pad flash) to the "Test all pads" sweep so a grown-up can see which pad is being tested, not just hear it. This helps diagnose issues (pad flashes but no sound = audio problem) and confirms remaps work correctly.

**Approach.**

1. `Sources/DrumPadCore/PadSession.swift`: add a public method `flash(pad: Int)` that validates the pad index (via `PadLayout.isValid`) and calls `grid.flash(pad: pad, at: now())`. This exposes the flash mechanism without going through the full `strike` pipeline (which also plays sound and does other checks). The method silently ignores invalid pad indices (no crash, no throw).

2. `Sources/DrumPadApp/AppState.swift`, `runTestSweep()`: after `audio.play(pad: pad, gain: masterVolume)`, call `session.flash(pad: pad)` to flash the pad as its sound plays. The flash duration (0.2s, from `GridSessionState.defaultFlashDurationSeconds`) is shorter than the sweep interval (0.28s default), so flashes won't overlap. Update the doc comment to mention the visual feedback.

3. Tests in `Tests/DrumPadCoreTests/PadSessionTests.swift`: pin that `flash(pad:)` marks the pad as flashing (via `isFlashing(pad:)`), that the flash expires after `defaultFlashDurationSeconds` (via `advance(now:)`), and that an invalid pad index (e.g., -1 or 16) is silently ignored (no crash, `isFlashing` stays false).

4. Tests in `Tests/DrumPadAppTests/AppStateTestSweepTests.swift`: extend the existing sweep tests to verify that each pad flashes as the sweep plays it. The existing `testTestSweepPlaysEveryPadOnceInOrderAtMasterVolume` can be extended to check `state.flashingPads` after each pad plays (or use a clock to verify the flash timing).

5. `docs/invariants.md`: update the test sweep description to mention that each pad flashes as its sound plays, providing visual feedback alongside the audio.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`, `Tests/DrumPadAppTests/AppStateTestSweepTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. When the test sweep runs, each pad flashes as its sound plays — `state.flashingPads` contains the current pad immediately after `audio.play` is called for it.
2. The flash completes before the next pad plays (flash duration 0.2s < sweep interval 0.28s default) — no overlapping flashes under normal settings.
3. The sweep still announces start and end via VoiceOver (`testSweepStarted`, `testSweepEnded`) — announcements unchanged.
4. The sweep can still be cancelled mid-sweep — `Task.isCancelled` check unchanged, flash call is before the sleep so cancellation lands between pads.
5. `PadSession.flash(pad:)` silently ignores invalid pad indices (e.g., -1, 16) — no crash, no throw, `isFlashing` stays false for those indices.
6. Existing sweep tests still pass with the added flash calls.
7. `swift build` and the full test suite pass.

## Done
