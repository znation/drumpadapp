# Running DrumPad on an iPad

The app is a SwiftPM package (`Package.swift`) for macOS development, plus a checked-in
Xcode project (`DrumPad.xcodeproj`) that wraps the same `Sources/DrumPadApp` sources into
an iPadOS app. `Package.swift` is untouched: `swift build` / `swift test` keep working
exactly as before.

## Run on a simulator or a real iPad

1. Open `DrumPad.xcodeproj` in Xcode.
2. Select the **DrumPad** target → *Signing & Capabilities*: the checked-in project
   file already configures a development team (`DEVELOPMENT_TEAM`) and the bundle id
   is `com.znation.drumpad.app` — pick a different team, or change the identifier,
   if yours has not claimed it yet. These signing values are deliberately not pinned
   by `swift test`; they stay yours to change. The wiring around them is pinned:
   `XcodeProjectWiringTests` (Tests/DrumPadAppTests/) fails `swift test` if the
   Info.plist wiring, device family, deployment floor, synchronized source group,
   or the shared scheme drift in `project.pbxproj`.
3. Pick a connected iPad — or an iPad simulator — in the run-destination menu and press
   **Run**. The target is iPad-only, iPadOS 17+, and supports all four iPad orientations
   (App Store review now requires all-orientation support; `ShippingManifestTests` pins the
   Info.plist entries).

The shared scheme `DrumPad` also builds headlessly:

```
xcodebuild -project DrumPad.xcodeproj -scheme DrumPad \
  -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

## Bluetooth MIDI notes

- The first Bluetooth MIDI scan shows the system's Bluetooth permission prompt; accept it.
- Do **not** pair the SMC-PAD in iOS Settings. Settings-level pairing breaks the app's
  MIDI connection — pair and connect the pad from inside the app (per the project brief).
- CoreMIDI needs no entitlements on iOS; no entitlements file is checked in.
- Running the M0 real-hardware capture session? Follow the runbook in `docs/m0-capture.md`.

## What is where

- `DrumPad.xcodeproj` — one app target `DrumPad`; compiles every .swift under
  `Sources/DrumPadApp` via a file-system-synchronized group (new files are picked up
  automatically, no project.pbxproj edits) and links the `DrumPadCore` library product from
  the repo's `Package.swift` via a local package reference. No duplicated sources, no second `@main` — the entry
  point is the existing `@main struct DrumPadApp` in `Sources/DrumPadApp/DrumPadApp.swift`.
- `DrumPad/Info.plist` — bundle id, the two usage strings (`NSMicrophoneUsageDescription`
  for record-a-replacement-sound and `NSBluetoothAlwaysUsageDescription` for BLE MIDI pad
  discovery — exactly these two, pinned by
  `ShippingManifestTests.testPermissionUsageDescriptionKeysPinned`), iPad orientations
  (all four — App Store review requires full-orientation support; pinned by
  `ShippingManifestTests.testAllOrientations`), the export-compliance declaration
  (`ITSAppUsesNonExemptEncryption` = false — the app uses no encryption, so App Store
  Connect skips the per-submission encryption question; pinned by
  `ShippingManifestTests.testExportComplianceIsDeclaredNoEncryption`), and the launch screen. The icon name
  (`CFBundleIconName`) is injected
  by the asset catalog compiler, not stored here.
- `DrumPad/Assets.xcassets/AppIcon.appiconset` — the app icon: a 4×4 grid of pads in
  the per-sound `KitPalette` colors. Regenerate with `swift Tools/make_app_icon.swift`
  after any `KitPalette` change and commit the PNGs; generation is deterministic.
- `DrumPad/Assets.xcassets/LaunchScreen.imageset` + `LaunchBackground.colorset` —
  the launch screen: the icon's pad grid on the same dark background, wired through
  `UILaunchScreen` in `Info.plist` (`UIImageName`/`UIColorName`, no launch storyboard).
  Regenerate the image with `swift Tools/make_launch_screen.swift`; it is deterministic
  like the icon. Manual iPad check: launch should show the dark pad-grid screen, not a
  white flash, and hand off continuously into the app grid.
- `DrumPad/PrivacyInfo.xcprivacy` — the app's App Store privacy manifest: no tracking,
  no collected data, and the two required-reason API uses (UserDefaults / `CA92.1`,
  system uptime / `35F9.1`). Any new required-reason API (e.g. file timestamps) must be
  added here before submission — `ShippingManifestTests.testRequiredReasonSourceUsageIsDeclaredInManifest`
  now enforces that promise: a `Sources/` file using an undeclared required-reason API
  (UserDefaults, system uptime, file-timestamp keys, disk-space keys) fails `swift test`.
- `docs/privacy-policy.md` — the draft App Store privacy policy for the submission's
  privacy-policy URL field: "Data Not Collected", the microphone/Bluetooth purposes,
  on-device-only settings, and the manifest's two required-reason API uses. The user
  fills in the date/contact placeholders and hosts it; the M5 runbook
  (`docs/m5-release.md`) walks the submission that needs the URL.
- `docs/store-screenshots.md` — the draft App Store screenshot capture runbook: the
  landscape simulator capture path, the recommended screens grounded in shipped UI,
  and how the shots feed the store-listing text fields drafted in
  `docs/store-listing.md`.
- `docs/store-listing.md` — the DRAFT App Store listing metadata: name, subtitle,
  and description field candidates drafted from the shipped posture, which the user
  edits and pastes into App Store Connect during the M5 pass
  (`docs/m5-release.md`).
- `docs/support-page.md` — the DRAFT App Store support-page copy for the Support URL
  field: the user fills in the contact, hosts the page, and pastes the URL into App
  Store Connect during the M5 pass.
- `docs/app-review-notes.md` — the DRAFT App Store Connect "Notes for Review" copy,
  whose claims each name the shipping symbol they ground in, ready for the user to
  edit and paste during the M5 pass.
- `docs/licenses.md` — the app's licensing/provenance record: every shipped
  artifact class and the commands that re-verify it.
- `docs/m5-release.md` — the M5 shipping runbook: versioning, pre-flight, archive/TestFlight,
  and a per-criterion map of the PLAN.md §12 acceptance criteria.
- `xcuserdata/` is git-ignored; only the shared scheme is checked in.
