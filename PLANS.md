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

### Asset-generator mirror guard: a test that pins the `Tools/` scripts' mirrored `KitPalette` constants against the real ones (planned 2026-12-09 by the plan role)

**Goal.** `Tools/make_app_icon.swift` and `Tools/make_launch_screen.swift` cannot import
`DrumPadCore` (plain `swift` scripts), so each mirrors the palette by hand: `let padCount = 16`,
`let saturation = 0.75`, `let brightness = 0.9`, and the hue formula `Double(index) / Double(padCount)`.
Nothing verifies these mirrors against `KitPalette.saturation`, `KitPalette.brightness`, and
`KitSound.allCases.count` — change any of them in the core and the shipped app icon / launch screen
silently render stale colors. The only protection today is prose ("Update both if KitPalette
changes" in each script header; "Regenerate … after any KitPalette change" in `docs/ios-app.md`).
A test makes the mirror a checked contract instead of a remembered one.

**Approach.** One new test file, `Tests/DrumPadAppTests/AssetGeneratorMirrorTests.swift`, that
reads both scripts as text and asserts the mirrored values match the core:

1. Locate the repo root from `#filePath` (walk up from the test file's directory) and read
   `Tools/make_app_icon.swift` and `Tools/make_launch_screen.swift` with `String(contentsOfFile:)`.
   Plain Foundation, no new dependencies.
2. For each script, parse the three mirror declarations (`let padCount = <int>`,
   `let saturation = <double>`, `let brightness = <double>` — a small line-scan for the
   `let <name> = <value>` prefix is enough; no Swift parser needed) and assert:
   - parsed `padCount` equals `KitSound.allCases.count`,
   - parsed `saturation` equals `KitPalette.saturation`,
   - parsed `brightness` equals `KitPalette.brightness`.
3. Assert each script still contains the hue-formula line `Double(index) / Double(padCount)`
   (the mirror of `KitPalette.hue(for:)`'s index/count division) — a substring check, since a
   rewritten formula is the other half of drift.
4. Failure messages name the script and the mismatched constant so a drift report points
   straight at the fix ("make_app_icon.swift: saturation 0.5 != KitPalette.saturation 0.75 —
   update the script and re-run it; see docs/ios-app.md").
5. `docs/invariants.md`: extend the KitAssignment + KitPalette section with one bullet — the
   asset generators' mirrored constants are pinned by `AssetGeneratorMirrorTests` — and name the
   test, matching the section's existing guarantee-names-test shape.

No production code changes; the scripts keep their hand mirrors (a plain script cannot import the
package module), but drift now fails `swift test` instead of shipping.

**Files touched.** `Tests/DrumPadAppTests/AssetGeneratorMirrorTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

- On main's tip, the new tests pass: both scripts' parsed `padCount`/`saturation`/`brightness`
  equal `KitSound.allCases.count`, `KitPalette.saturation`, `KitPalette.brightness`, and each
  script contains the `Double(index) / Double(padCount)` hue-formula line.
- Given a script whose `let saturation` value is edited to differ from `KitPalette.saturation`,
  the test fails with a message naming that script file and the constant (verify by a temporary
  local edit, then revert — do not commit the edit).
- Given a script missing one of the three mirror declarations, the test fails rather than
  silently passing (a missing line is drift too).
- `docs/invariants.md`'s KitPalette section names `AssetGeneratorMirrorTests` as pinning the
  mirror guard.
- `swift build` and `swift test` pass with the new tests green.

## Done
