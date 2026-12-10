# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Restore pad sounds: a grown-ups control that undoes this session's recordings without relaunch (planned 2026-12-09 by the plan role)

**Goal.** A parent can restore every recorded pad to its kit sound mid-session. Today the only way is restarting the app, even though `PadSession.resetOverrides()` (Sources/DrumPadCore/PadSession.swift) already exists and is core-tested — `grep -rn resetOverrides Sources/DrumPadApp/` shows no app-layer caller.

**Approach.**
1. `Sources/DrumPadApp/AppState.swift` — add `func restorePadSounds()` that calls `session.resetOverrides()` then `sync()`. No persistence, no published-state change beyond the existing mirrors (the reset is per-strike observable via `PadSessionOutcome.voiceIsOverride`).
2. `Sources/DrumPadApp/GrownUpsSheet.swift` — add a long-press-gated (~0.6 s, same `remapLongPressSeconds` idiom) "Restore pad sounds" row calling `appState.restorePadSounds()`. Long-press because it discards the session's recordings, matching the sheet's destructive-action gate; a plain tap must never do it.
3. `docs/invariants.md` — update the AppState and RootView + GrownUpsSheet sections with the new guarantee and its pinning tests.

**Files touched.** `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift` (or a new `AppStateRestoreTests.swift`), `docs/invariants.md`.

**Acceptance criteria.**
1. Using the record test harness (fake mic, driven clock): record an override on pad 3 (strike reports `voiceIsOverride == true`), call `restorePadSounds()`, strike pad 3's mapped note again — the outcome reports `voiceIsOverride == false`, and the strike's gain matches the kit-default voice path.
2. `restorePadSounds()` on a session with no recordings changes nothing observable: subsequent strikes behave identically to before the call.
3. `restorePadSounds()` leaves remap bindings, master volume, and flash state intact: a strike of a remapped pad still routes to the remapped pad after the call.
4. The grown-ups sheet shows a "Restore pad sounds" row gated by a long press; the view code contains no plain-tap path that calls `restorePadSounds()`.


## Done
