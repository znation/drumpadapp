# M5 release runbook

The last-mile shipping pass for milestone M5 (PLAN.md §11: licenses pass, privacy labels,
TestFlight with a real kid + real SMC-PAD; exit: PLAN.md §12 acceptance criteria pass). This
document ties the already-shipped artifacts — `docs/licenses.md`, `DrumPad/PrivacyInfo.xcprivacy`,
the two Info.plist permission keys, the `Tools/` generators — into one checklist and maps every
§12 criterion to how it gets verified. Work the four sections in order.

## 1. Versioning

Bump the version in **both** configurations (Debug and Release) of
`DrumPad.xcodeproj/project.pbxproj`:

- `MARKETING_VERSION` — the user-visible version (both configurations currently `1.0`).
- `CURRENT_PROJECT_VERSION` — the build number (currently `1`). TestFlight requires this to be
  **unique per upload**: bump it for every TestFlight build, even when `MARKETING_VERSION`
  does not change.

The About section reads these back: `AppVersion.summary(from:)`
(`Sources/DrumPadApp/AppVersion.swift`) prefers `CFBundleShortVersionString` (the marketing
version) and falls back to `CFBundleVersion` (the build number) — check the read-out on device
after the bump.

## 2. Pre-flight (all team-verified today)

- Headless Xcode build, exactly as `.github/workflows/ci.yml` runs it:

  ```
  xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
  ```

- `swift test` green.
- Privacy manifest current: any new required-reason API in `Sources/` must be added to
  `DrumPad/PrivacyInfo.xcprivacy` before submission —
  `ShippingManifestTests.testRequiredReasonSourceUsageIsDeclaredInManifest` enforces it.
- Licenses record current: re-run the verify commands in `docs/licenses.md`.
- Icon and launch assets fresh: after any `KitPalette` change, run
  `swift Tools/make_app_icon.swift` and `swift Tools/make_launch_screen.swift` and commit the
  regenerated assets (`AssetFreshnessTests` pins them; generation is deterministic).

## 3. Archive and TestFlight

- In Xcode: product → **Archive**, using the checked-in signing values
  (`DEVELOPMENT_TEAM` and `PRODUCT_BUNDLE_IDENTIFIER = com.znation.drumpad.app` in
  `DrumPad.xcodeproj/project.pbxproj` — `docs/ios-app.md` says these stay the user's to
  change).
- **Validate** the archive, then **Upload** to App Store Connect (bumped
  `CURRENT_PROJECT_VERSION` per §1).
- App Store Connect privacy report: answer **"Data Not Collected"** — this is §12 criterion 6,
  and it is backed by `DrumPad/PrivacyInfo.xcprivacy`'s empty tracking/collected arrays.
- App Store listing text: draft in `docs/store-listing.md` — the App name, Subtitle, Description, Keywords, and What's New to paste into App Store Connect at the text-fields step.
- Support URL: draft in `docs/support-page.md` — fill in its contact, host the page (e.g. GitHub Pages or a gist), and paste the URL into App Store Connect's Support URL field.

## 4. §12 criteria board

One row per PLAN.md §12 acceptance criterion, with its verification path. "In-app today" means
verifiable on a simulator or test iPad without hardware; "real SMC-PAD" means the criterion is
checked during the M0 real-hardware capture session documented in `docs/m0-capture.md`.

| # | Criterion (PLAN.md §12) | Path | How it is verified |
|---|---|---|---|
| 1 | Bluetooth-MIDI-only SMC-PAD: all 16 pads trigger the right sound and light the right on-screen pad, in reading order | real SMC-PAD | M0 capture session (`docs/m0-capture.md`) with the pad connected over Bluetooth MIDI only, no cable |
| 2 | USB-C connection works with zero configuration, same behavior | real SMC-PAD | M0 capture session (`docs/m0-capture.md`) over USB-C |
| 3 | First launch, zero setup: all 16 kit sounds playable immediately | in-app today | Install on simulator/test iPad; first launch with no prior state — every pad triggers its sound at once |
| 4 | Long-press a pad, speak, release → that pad plays the recording for the rest of the session; relaunch restores defaults | in-app today | Record a replacement sound in-app, play it, quit and relaunch, confirm the kit is back to defaults |
| 5 | Master volume + velocity feel natural; no perceptible latency over USB | in-app today | Play over USB; confirm the grown-ups sheet's About latency read-out (`GrownUpsSheetWording.latencyRow`, `Sources/DrumPadApp/GrownUpsSheetWording.swift`) and judge feel by ear |
| 6 | App Store privacy report: "Data Not Collected"; only Microphone and Bluetooth permissions | in-app today | §3's App Store Connect privacy answer ("Data Not Collected"), backed by `DrumPad/PrivacyInfo.xcprivacy`; the only usage keys are `NSMicrophoneUsageDescription` and `NSBluetoothAlwaysUsageDescription` in `DrumPad/Info.plist` |
| 7 | A 4–6-year-old plays independently within a minute of handing over the iPad | real SMC-PAD | Hand the iPad to a child in the M0 capture session (`docs/m0-capture.md`) with the pad connected; time to independent play |
