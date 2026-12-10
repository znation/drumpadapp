# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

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
