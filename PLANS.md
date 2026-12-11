# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### VoiceOver users are never told when auto-map completes: the `AppState.isMapped` false→true flip changes only the status label ("Listening for pads… n/16" → "Ready", `RootView.statusText`), and `sync()`'s mapping-mirror guard (`if mapped != isMapped` in AppState.swift) makes no `announcer` call — the announcement seam speaks the learn/record/sweep/reset/restore/connection transitions but not mapping completion, and the status label is read only when VoiceOver focus happens to sit on it, so a blind grown-up striking the controller's first 16 distinct notes gets no signal that mapping completed and the pads went live (grep of AppState.swift's `announcer.announce` call sites finds none on the mapping path) (planned 2026-12-11 by the plan role)

**Goal.** Announce the auto-map completion flip through the established `AccessibilityAnnouncer` seam, once per real flip, silent on launch and no-op syncs — same shape as the merged connection-flip announcement.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add `AccessibilityAnnouncement.mappingComplete` — `static let mappingComplete = "All 16 pads mapped"` — matching the seam's short declarative wording style ("Controller connected", "Pad sounds restored").
2. `Sources/DrumPadApp/AppState.swift`: inside the existing `if mapped != isMapped` guard in `sync()`, announce only the false→true direction (`if mapped { announcer.announce(AccessibilityAnnouncement.mappingComplete) }`). Do NOT announce true→false: `clearRemap` already announces "Remap reset to auto-map" in the same action, and the bank-switch re-map path (`PadSession.accumulateBankSwitchEvidence`) clears and re-feeds 16 evidence notes within one event, so `isMapped` never observably flips false there — a false-direction announcement would either double-read with `clearRemap` or fire on no real change. `init` assigns the mirrors directly (bypassing `sync()`), so launch stays silent — same guard pattern as the connection-flip announcement directly below it.
3. Tests in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, following the file's existing recording-announcer harness: use the `discover(with:)` helper (AppStateTestSupport.swift, feeds notes 1…16) to drive real completion.
4. `docs/invariants.md`: update the "VoiceOver announcement seam" bullet ("the seven grown-up state transitions") to include the mapping-completion flip and its one-direction rule.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With a recording announcer installed, driving discovery with the `discover(with:)` helper yields exactly one announcement, `"All 16 pads mapped"`, on the feed that completes the 16th distinct note; the 15 discovery feeds before it announce nothing.
2. Further feeds, strikes, and no-op `sync()` passes while `isMapped` stays true announce nothing — the announcement fires once per real flip, never per sync (a bug that announced on every `mapped == true` sync would fail this).
3. `clearRemap` announces only `"Remap reset to auto-map"` — no mapping announcement in that action; a later re-completion of discovery then announces `"All 16 pads mapped"` once.
4. A default-constructed `AppState` (SilentAnnouncer) completes discovery without speaking, and launch with a saved remap (`isMapped` true from `init`) announces nothing.
5. `testAnnouncementWording` pins `AccessibilityAnnouncement.mappingComplete` to exactly `"All 16 pads mapped"`.
6. `docs/invariants.md`'s announcement-seam bullet names the mapping-completion transition and its false→true-only rule; `swift build` and the suite pass.

## Done
