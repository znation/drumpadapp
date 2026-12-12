# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### M5 release runbook: `docs/m5-release.md` turns the last milestone's shipping pass into one checklist, with every PLAN.md §12 criterion mapped to how it gets verified (planned 2026-12-11 by the plan role)

**Goal.** M5 (PLAN.md §11: "licenses pass, privacy labels, TestFlight with a real kid + real SMC-PAD"; exit: "§12 acceptance criteria pass") is the last milestone, and its artifacts already ship and are pinned — `docs/licenses.md`, `DrumPad/PrivacyInfo.xcprivacy`, the two Info.plist permission keys (`ShippingManifestTests`), the icon/launch generators in `Tools/` — but no procedure ties them into one release pass, and the seven §12 criteria have no per-criterion map of what is verifiable in-app today versus what needs the real SMC-PAD versus what is the user's call. This plan adds that runbook so one release pass uses every shipped artifact and leaves the user a complete M5 checklist.

**Approach.**
- New `docs/m5-release.md` with four sections:
  1. Versioning: bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in both configurations of `DrumPad.xcodeproj/project.pbxproj` (both currently `1.0` / `1`); `CURRENT_PROJECT_VERSION` must be unique per TestFlight upload; `AppVersion.summary(from:)` reads `CFBundleShortVersionString` then `CFBundleVersion` for the About-section read-out.
  2. Pre-flight (all team-verified today): run the headless build exactly as `.github/workflows/ci.yml` does (`xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO`); `swift test` green; privacy manifest current (`docs/ios-app.md`: any new required-reason API must be added to `DrumPad/PrivacyInfo.xcprivacy` — `ShippingManifestTests.testRequiredReasonSourceUsageIsDeclaredInManifest` enforces it); licenses record current (`docs/licenses.md` re-verify commands); icon/launch assets fresh (`swift Tools/make_app_icon.swift` / `swift Tools/make_launch_screen.swift` after any `KitPalette` change; `AssetFreshnessTests`).
  3. Archive and TestFlight: Xcode product → Archive with the checked-in signing values (`DEVELOPMENT_TEAM`/`PRODUCT_BUNDLE_IDENTIFIER = com.znation.drumpad.app` — the values `docs/ios-app.md` says stay the user's to change), Validate, Upload; App Store Connect privacy report answers "Data Not Collected" (§12 criterion 6) backed by `PrivacyInfo.xcprivacy`'s empty tracking/collected arrays.
  4. §12 criteria board: one row per criterion with its verification path — criteria 3/4/5/6 "in-app today" (first-launch playability; record → replay → relaunch restores defaults; the grown-ups sheet's About latency read-out (`GrownUpsSheetWording.latencyRow`) for criterion 5; privacy report for criterion 6) and criteria 1/2/7 "real SMC-PAD" via the M0 capture session the queued runbook documents — referenced in backticks as `docs/m0-capture.md`, never as a markdown link (that file may not have merged when this one lands; a dangling link fails the criteria below).
- `docs/ios-app.md`: one bullet for `docs/m5-release.md` in the "What is where" list (the queued m0-capture plan adds its pointer to the "Bluetooth MIDI notes" section — a different spot in the same file).

**Files touched.** New `docs/m5-release.md`; one bullet in `docs/ios-app.md`'s "What is where". No source changes.

**Acceptance criteria.**
- `docs/m5-release.md` exists with all four sections above, and every §12 criterion (1–7) appears on the board with a verification path; each "in-app today" path names a location that exists — grepping `Sources/DrumPadApp/` finds `latencyRow`, and `DrumPad/PrivacyInfo.xcprivacy` + both `NSMicrophoneUsageDescription`/`NSBluetoothAlwaysUsageDescription` keys are named.
- The pre-flight xcodebuild command matches the `run:` line in `.github/workflows/ci.yml` verbatim, and the bundle id, version keys (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`), Tools script paths, and `PrivacyInfo.xcprivacy` path each grep to a match in the repo.
- The document contains no markdown link to a file that is not tracked in git (in particular no link to `docs/m0-capture.md` while that plan is still queued); every other relative link resolves.
- `docs/ios-app.md`'s "What is where" section lists `docs/m5-release.md`.
- `swift test` stays green: no test enumerates non-invariants `docs/` files (verified 2026-12-11: `InvariantsIndexTests`/`TestTreePolicyTests` filter `hasPrefix("invariants")`; `PlanTreeSyncTests` scans `Sources/` only).

## Done
