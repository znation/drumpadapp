# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Branded launch screen: replace the blank `UILaunchScreen` with the dark pad-grid identity (planned 2026-12-09 by the plan role)

**Goal.** `DrumPad/Info.plist` carries an empty `UILaunchScreen` dictionary — deliberately
left blank by the merged iPad-launch scaffold plan ("No app icon yet — leave the default;
icon work is a separate future entry"), and the follow-up AppIcon entry shipped the icon but
not the launch screen. Result: every launch shows iOS's default plain-white launch screen
before the app's dark 4×4-grid UI appears — a visible white flash that clashes with the
product identity (the icon is a dark-background pad grid) and reads as broken to a child.
Grep confirms no launch-image/launch-screen asset or key exists anywhere
(`DrumPad/Assets.xcassets` holds only `AppIcon.appiconset`; `docs/ios-app.md` line 38 still
says "empty launch screen").

**Approach.** Mirror the merged AppIcon pattern: a deterministic CoreGraphics generator
script plus committed asset output, wired through `Info.plist`. No Swift source changes.

1. **`Tools/make_launch_screen.swift`** (new) — standalone script run with
   `swift Tools/make_launch_screen.swift` on this macOS host, modeled on
   `Tools/make_app_icon.swift`: same mirrored `KitPalette` hue formula (hue = Double(i)/16,
   saturation 0.75, brightness 0.9 — update both if `KitPalette` changes, as that script's
   header documents), same dark background (sRGB 0.09, 0.09, 0.11), same 4×4 rounded-pad
   grid drawing, same byte-identical-across-runs PNG writing (no metadata). Output: one
   2048×1536 (4:3 iPad landscape) PNG — the grid centered on the dark background, drawn at
   the icon's proportions so the launch art matches the home-screen icon — plus the
   imageset `Contents.json` (single universal 1x image, `LaunchScreen.png`).
2. **`DrumPad/Assets.xcassets/LaunchBackground.colorset`** (new, committed by hand) — one
   color, sRGB 0.09/0.09/0.11, matching the generator's background, so the launch screen's
   backdrop is dark even where the image does not cover. `DrumPad.xcodeproj` references the
   whole `DrumPad/Assets.xcassets` folder (`PBXFileReference ... folder.assetcatalog`), so
   new contentsets compile without pbxproj edits — verify that stays true.
3. **`DrumPad/Info.plist`** — fill the `UILaunchScreen` dictionary with `UIImageName` =
   `LaunchScreen` and `UIColorName` = `LaunchBackground` (the iOS 14+ in-plist launch-screen
   keys; no launch storyboard is introduced). Keep every other key untouched.
4. **`docs/ios-app.md`** — update the Info.plist bullet (line ~38: "empty launch screen") to
   describe the generated launch screen and its regeneration command, alongside the existing
   AppIcon regeneration note.

No change to `Sources/`, `Tests/`, `Package.swift`, or the pbxproj (the asset folder is
already referenced; if the implementer finds it must be touched, that is a finding, not a
silent edit).

**Files touched.** `Tools/make_launch_screen.swift` (new),
`DrumPad/Assets.xcassets/LaunchScreen.imageset/**` (new),
`DrumPad/Assets.xcassets/LaunchBackground.colorset/**` (new), `DrumPad/Info.plist`,
`docs/ios-app.md`.

**Acceptance criteria.**

1. Running `swift Tools/make_launch_screen.swift` twice produces byte-identical PNG output
   (diff the two runs), and the committed `DrumPad/Assets.xcassets/LaunchScreen.imageset/LaunchScreen.png`
   matches a fresh run — the artifact is reproducible, like the AppIcon.
2. The generated PNG shows a 4×4 grid of 16 rounded pads in reading order on the dark
   background, in the per-sound `KitPalette` hues (verified by reading the script's palette
   mirror against `Sources/DrumPadCore/KitPalette.swift` and by opening the PNG).
3. `DrumPad/Info.plist`'s `UILaunchScreen` dictionary contains `UIImageName` = `LaunchScreen`
   and `UIColorName` = `LaunchBackground`; `plutil -lint DrumPad/Info.plist` passes; no other
   plist key changes (`git diff` on the file shows only that dictionary).
4. `swift build` passes (no source changes expected; run to confirm nothing else moved).
5. On an iPad (manual check, noted in `docs/ios-app.md`): launching the app shows the dark
   pad-grid screen instead of a white flash, and the transition into the app grid is
   visually continuous.

## Done
