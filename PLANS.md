# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### App Store privacy manifest: declare the app's required-reason API use in `DrumPad/PrivacyInfo.xcprivacy` (planned 2026-12-09 by the plan role)

**Goal.** The brief requires a privacy-clean App Store presence ("Data Not Collected"; Microphone
the only permission), and Apple rejects App Store submissions that use a *required-reason API*
without declaring it in a privacy manifest. The app uses two of them and the repo has no manifest
(`find . -name "*rivacy*"` matches nothing; `docs/ios-app.md` does not mention one):

- `UserDefaults` — `UserDefaultsRemapStore` (`Sources/DrumPadApp/RemapStore.swift`) and
  `UserDefaultsVolumeStore` (`Sources/DrumPadApp/VolumeStore.swift`) persist remap bindings and
  master volume. Category `NSPrivacyAccessedAPICategoryUserDefaults`, reason `CA92.1` (accessing
  user defaults within the same app).
- `ProcessInfo.processInfo.systemUptime` — `AppState.defaultClock`
  (`Sources/DrumPadApp/AppState.swift`) and the record deadline loop in `MicCapture.swift`.
  Category `NSPrivacyAccessedAPICategorySystemBootTime`, reason `35F9.1` (measuring elapsed time
  within the app).

No other required-reason categories apply: grep shows no file-timestamp, disk-space, or active-keyboard
APIs in `Sources/`. The manifest also declares no tracking domains and no collected data types,
matching the brief's "Data Not Collected" label.

**Approach.**

1. **`DrumPad/PrivacyInfo.xcprivacy`** (new) — a plist with `NSPrivacyTrackingDomains` (empty
   array), `NSPrivacyCollectedDataTypes` (empty array), and `NSPrivacyAccessedAPITypes` listing the
   two categories above with their single reason codes each. Keep it minimal: no speculative
   categories, since a wrong declaration is itself an App Store rejection risk.
2. **Wire into `DrumPad.xcodeproj/project.pbxproj`** — add a `PBXFileReference` + `PBXBuildFile`
   for `DrumPad/PrivacyInfo.xcprivacy` into the resources build phase `AA0000000000000000000D03`
   (currently empty). Note: the waiting App icon plan edits the same phase for `Assets.xcassets`;
   if it lands first, merge both file entries into that phase rather than replacing it.
3. **`docs/ios-app.md`** — one line under "What is where": the app ships a privacy manifest
   declaring its two required-reason API uses, and any new required-reason API (e.g. file
   timestamps) must be added there before submission.

No app-code change; `Package.swift` and `Sources/` untouched.

**Files touched.** `DrumPad/PrivacyInfo.xcprivacy` (new), `DrumPad.xcodeproj/project.pbxproj`
(edit), `docs/ios-app.md` (one line).

**Acceptance criteria.**

- `swift build` and `swift test` succeed unchanged (no SPM diff).
- `plutil -lint DrumPad/PrivacyInfo.xcprivacy` reports OK.
- `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO` succeeds, and the built `.app` contains
  `PrivacyInfo.xcprivacy` at its root; reading it back shows exactly the two accessed-API
  categories (`UserDefaults`/`CA92.1`, `SystemBootTime`/`35F9.1`), empty tracking domains, and
  empty collected-data types.
- `docs/ios-app.md` states that the manifest exists and must gain an entry when a new
  required-reason API is adopted.

### App icon: a generated 4×4-grid AppIcon wired into `DrumPad.xcodeproj` (planned 2026-12-09 by the plan role)

**Goal.** The iPad app ships with Xcode's default blank icon: the repo has no asset catalog
(`git ls-tree main` shows no `*.xcassets`), and the merged iPad-launch plan (06bf5b6) explicitly
deferred icon work — "No app icon yet — leave the default; icon work is a separate future entry
if wanted." The brief prices the app as a one-time App Store sale, which requires a real icon.
Give the app an icon that is the product's own visual identity: a 4×4 grid of rounded pads, each
filled with the per-sound color the grid already renders (`KitPalette` — evenly spread hues at
saturation 0.75 / brightness 0.9).

**Approach.**

1. **`Tools/make_app_icon.swift`** — a standalone CoreGraphics script run with
   `swift Tools/make_app_icon.swift` on this macOS host (no new dependencies; a plain script
   cannot import the DrumPadCore package module, so it mirrors `KitPalette`'s formula —
   hue = `Double(i) / 16`, saturation 0.75, brightness 0.9 for the 16 pads in `KitSound.allCases`
   reading order — with a comment naming `KitPalette` as the source of truth). It draws one
   1024×1024 master (dark background, 4×4 grid of rounded-rect pads with small gutters) and
   writes every PNG the appiconset needs in the same pass by downscaling the master context.
2. **`DrumPad/Assets.xcassets/AppIcon.appiconset/`** — committed output: `Contents.json` plus
   PNGs at the sizes an iPad-only target needs (20/29/40/76/83.5 pt at the @1x/@2x/@3x scales
   that apply, plus the 1024 App Store size). Generation is deterministic: re-running the script
   reproduces the same pixels.
3. **Wire into `DrumPad.xcodeproj/project.pbxproj`** — add a `PBXFileReference` + `PBXBuildFile`
   for `DrumPad/Assets.xcassets` into the (currently empty) resources build phase
   `AA0000000000000000000D03`, and set `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` in both
   build configurations. If the built product still shows no icon, add
   `CFBundleIconName = AppIcon` to `DrumPad/Info.plist` — verify against the built product
   rather than assuming.
4. **`docs/ios-app.md`** — one line: the icon is generated by `Tools/make_app_icon.swift`;
   re-run it after any `KitPalette` change.

No app-code change; `Package.swift` and `Sources/` untouched.

**Files touched.** `Tools/make_app_icon.swift` (new), `DrumPad/Assets.xcassets/**` (new),
`DrumPad.xcodeproj/project.pbxproj` (edit), `DrumPad/Info.plist` (edit only if step 3 requires
it), `docs/ios-app.md` (one line).

**Acceptance criteria.**

- `swift build` and `swift test` succeed unchanged (no SPM diff).
- Running `swift Tools/make_app_icon.swift` twice in a row produces pixel-identical PNGs
  (deterministic generation), and the 1024 master visibly shows a 4×4 grid of colored rounded
  pads whose hues match `KitPalette`'s evenly spread formula.
- `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO` succeeds, and the built `.app` carries the compiled
  icon: inspecting the built `Assets.car` (e.g. `xcrun assetutil --info`) reports `AppIcon`
  entries at the expected pixel sizes (including 120×120, 152×152, 167×167 and 1024×1024).
- `docs/ios-app.md` states how to regenerate the icon.

## Done
