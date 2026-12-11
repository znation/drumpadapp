# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### "Restore pad sounds" is the one grown-up state transition VoiceOver users get no confirmation of: `AppState.restorePadSounds()` is the only grown-up action whose result is never announced through the `AccessibilityAnnouncer` seam — learn arm/stop, record arm/commit, the test sweep, `clearRemap`, and the MIDI connection flip all announce (docs/invariants.md's "VoiceOver announcement seam" bullet), but a restore only reverts audio and clears the `recordedPads` mirror, with no visual or spoken change; the sheet's row is already VoiceOver-operable (gated-row accessibility actions), so a blind grown-up can invoke the reset and hear nothing confirm it (planned 2026-12-11 by the plan role)

**Goal.** Activating the grown-ups sheet's "Restore pad sounds" row announces the result through the existing announcement seam — "Pad sounds restored" — when the session actually held recordings, and stays silent when it held none (the seam's pinned "no-op paths announce nothing" contract).

**Approach.**
1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add one pure static to `AccessibilityAnnouncement` — `static let recordingsRestored = "Pad sounds restored"` (echoes the control's name, matching the wording-statics pattern the other eight constants use).
2. `Sources/DrumPadApp/AppState.swift`, `restorePadSounds()`: capture `let hadRecordings = !session.recordedPads().isEmpty` BEFORE `session.resetOverrides()` (the reset empties it), then `if hadRecordings { announcer.announce(AccessibilityAnnouncement.recordingsRestored) }` before the existing `sync()` — the same announce-then-sync order `clearRemap` uses. Update the method's doc comment to say the restore announces when it reverts at least one recording. No other behavior changes: remap bindings, master volume, haptics, flash state, and an in-flight recording gesture are untouched (the existing pinned contracts).
3. Tests in `Tests/DrumPadAppTests/AppStateRecordTests.swift`'s existing "Restore pad sounds" section, which already owns the private `makeKit(announcer:)`, `longPress(_:)`, and `releasePastMinimumDuration(_:)` helpers and `RecordingAnnouncer` (AppStateTestSupport): (a) record pad 3 through the gesture helpers with `RecordingAnnouncer`, then `restorePadSounds()` — `announcer.announcements == ["Pad sounds restored"]` exactly, and `state.recordedPads` is empty; (b) restore on a session with no recordings — zero announcements (this is the no-op contract; the existing `testRestorePadSoundsWithoutRecordingsChangesNothing` covers the state half); (c) a second consecutive restore after (a)'s restore is silent. Pin the wording in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`'s `testAnnouncementWording`: `AccessibilityAnnouncement.recordingsRestored == "Pad sounds restored"`.
4. `docs/invariants.md`: extend the AppState-section "VoiceOver announcement seam" bullet ("the six grown-up state transitions") to include `restorePadSounds` — it announces `recordingsRestored` exactly once when the reset reverts at least one recording, and a no-recordings restore (and any repeat restore) announces nothing — and name the pinning tests.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. `AccessibilityAnnouncement.recordingsRestored` is `"Pad sounds restored"`, pinned by `testAnnouncementWording`.
2. Given a session where a recording committed on a pad (through the record-gesture test helpers), calling `restorePadSounds()` produces exactly one announcement, `"Pad sounds restored"`, and `appState.recordedPads` becomes empty — pinned by the new `AppStateRecordTests` case.
3. `restorePadSounds()` on a session with no recordings announces nothing, and a second consecutive restore announces nothing — pinned by the new cases; the existing restore behavior tests (`testRestorePadSoundsRevertsStrikeToKitDefaultPath`, `testRestorePadSoundsWithoutRecordingsChangesNothing`, `testRestorePadSoundsPreservesRemapVolumeAndFlash`) pass unchanged.
4. The announcement fires before `sync()` and never when a guard-less call reverts nothing; remap, volume, haptics, flash, and an in-flight recording gesture are unaffected (existing pinned contracts hold).
5. `swift build` and `swift test` pass, and the invariants bullet names the pinning tests.

## Done
