# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### The checked-in app-icon and launch-screen assets are pinned only by prose: nothing fails `swift test` when they drift from the `Tools/` generators' output — `AssetGeneratorMirrorTests` pins the scripts' mirrored *constants* (`padCount`/`saturation`/`brightness`/hue-formula line) against `KitPalette`, but any rendering-code change (margins, gutter, corner radius, background color, the icon `entries` list, launch-screen layout) leaves those constants untouched, the mirror test green, and the committed `DrumPad/Assets.xcassets` PNGs stale until a human remembers the docs/ios-app.md "Regenerate … after any KitPalette change" prose (planned 2026-12-11 by the plan role)

**Goal.** Make the committed assets a checked contract: `swift test` fails when any file under
`DrumPad/Assets.xcassets/AppIcon.appiconset/` or `LaunchScreen.imageset/` differs from what the
generators produce today.

**Approach.**

1. New test file `Tests/DrumPadAppTests/AssetFreshnessTests.swift`:
   - For each of `Tools/make_app_icon.swift` and `Tools/make_launch_screen.swift`: copy the script
     into a fresh subdirectory of a unique temp dir (`NSTemporaryDirectory()` + UUID), then run
     `/usr/bin/env swift <copied-script-path>` through `Foundation.Process`, redirecting
     stdout/stderr to files rather than Pipes (the deadlock-avoidance pattern already used by
     `Tests/DrumPadCoreTests/GridSessionStateTrapProbe.swift`), and assert termination status 0.
     The scripts anchor their output directory to their own `#filePath`, so the copied script
     writes under the temp dir and never touches the repo (verified 2026-12-11: running a temp
     copy produces output byte-identical to the committed files, and two runs are identical).
   - For every file each script wrote — the nine `Icon-*.png` plus `Contents.json` in
     `AppIcon.appiconset`, and `LaunchScreen.png` plus `Contents.json` in
     `LaunchScreen.imageset` — compare against the checked-in file at the same repo-relative path
     (repo root located by walking up from `#filePath`, the same shape as
     `Tests/DrumPadAppTests/RepoRootTestSupport.swift`'s `repoRoot`). `Contents.json` compares
     byte-for-byte. PNGs compare by decoded pixels: load both through `CGImageSource`, assert
     equal pixel dimensions, draw each into an identical-size RGBA8 `CGContext`, and compare the
     buffers — robust to PNG-encoder metadata drift across macOS versions while still catching any
     rendering drift.
   - On mismatch, the failure names the drifted file and the fix: re-run
     `swift Tools/make_app_icon.swift` (or `swift Tools/make_launch_screen.swift`) and commit the
     regenerated files.
2. `docs/invariants.md`: extend the asset-generator bullet in the "KitAssignment + KitPalette"
   section to name `AssetFreshnessTests` as pinning the checked-in assets against generator output
   (if the per-subsystem invariants split has landed by implementation time, edit whichever file
   now holds that section).

**Files touched.** `Tests/DrumPadAppTests/AssetFreshnessTests.swift` (new),
`docs/invariants.md` (one bullet). No `Sources/` changes.

**Acceptance criteria.**

1. On the merged tree `swift test` passes with the new test: both generators exit 0 from their
   temp copies, and every generated file matches its checked-in counterpart (pixel-equal PNGs,
   byte-equal `Contents.json`).
2. The test demonstrably fails on drift: temporarily change one rendering constant in
   `Tools/make_app_icon.swift` (e.g. the `margin` in `drawMaster`), run `swift test`, observe
   `AssetFreshnessTests` fail naming the icon files, then restore the script — the failure text
   must name the regeneration command.
3. The test never writes to the repo: after a full `swift test` run, `git status` is clean.
4. Plausible-bug guard: a helper that compared only pixel dimensions, or that compared a generated
   file against itself, would pass on a stale asset of the same size — criterion 2's constant edit
   exists to prove the comparison is real; the implementer confirms the edited-constant run actually
   flips the test red before restoring.

## Done
