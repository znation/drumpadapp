# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Shipping-manifest guard: tests pin the App Store privacy, permission, and orientation promises (planned 2026-12-09 by the plan role)

**Goal.** The brief's headline constraints — App Store label "Data Not Collected",
"Microphone is the only permission", and landscape-first — live in two checked-in files,
`DrumPad/Info.plist` and `DrumPad/PrivacyInfo.xcprivacy`, and nothing reads them at test
time. The privacy-manifest plan (PLANS-DONE.md) verified them once (plutil lint, xcodebuild
read-back) but shipped no standing guard: a later edit that adds a second
`*UsageDescription` permission, adds a portrait orientation, or drops a required-reason API
declaration would pass `swift build` and `swift test` and surface only at App Store review
time — when Apple rejects the submission. The repo already has the precedent for this kind
of drift guard: `Tests/DrumPadAppTests/AssetGeneratorMirrorTests.swift` reads checked-in
`Tools/` scripts by walking up from `#filePath` and fails `swift test` on drift.

**Approach.** One new test file; no source, project, or plist changes:

1. `Tests/DrumPadAppTests/ShippingManifestTests.swift` (new) — locate the repo root by
   walking up from `#filePath` (same helper shape as `AssetGeneratorMirrorTests.repoRoot`),
   parse both plists with `PropertyListSerialization.propertyList(from:options:format:)`
   (Foundation; no new dependency), and pin, each with a distinct failure message naming
   the promise it protects:
   - `DrumPad/Info.plist`: exactly one key ending in `UsageDescription` exists, it is
     `NSMicrophoneUsageDescription`, and its value is a non-empty string — the brief's
     "Microphone is the only permission".
   - `DrumPad/Info.plist`: `UISupportedInterfaceOrientations~ipad` contains exactly
     `UIInterfaceOrientationLandscapeLeft` and `UIInterfaceOrientationLandscapeRight` —
     landscape-only per the brief and `docs/ios-app.md`.
   - `DrumPad/PrivacyInfo.xcprivacy`: `NSPrivacyTrackingDomains` and
     `NSPrivacyCollectedDataTypes` are empty arrays — the "Data Not Collected" label;
     `NSPrivacyAccessedAPITypes` includes a `NSPrivacyAccessedAPICategoryUserDefaults`
     entry whose reasons contain `CA92.1` and a `NSPrivacyAccessedAPICategorySystemBootTime`
     entry whose reasons contain `35F9.1` — the two required-reason APIs the app actually
     uses (`UserDefaultsRemapStore`/`UserDefaultsVolumeStore` in
     `Sources/DrumPadApp/RemapStore.swift`/`VolumeStore.swift`; `AppState.defaultClock` and
     the `MicCapture.swift` deadline loop).
2. `docs/invariants.md` — a short new bullet (app-target section) pinning the guarantee:
   the shipping manifests' privacy/permission/orientation promises are read at test time
   and drift fails `swift test`; name `ShippingManifestTests.swift` as the pinning test.

Deliberately NOT pinned: the microphone usage string's exact wording (copy, not contract),
and the pbxproj resource wiring — the open BUGS.md entry owns pbxproj drift, and this plan
must not overlap it.

**Files touched.** `Tests/DrumPadAppTests/ShippingManifestTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

1. `swift test` passes on this macOS host with `ShippingManifestTests` green — pure
   Foundation plist parsing, no UIKit or iOS-only API (the host builds DrumPadApp for
   macOS, per L5's constraint).
2. Each pinned promise is asserted with its own failure message naming the promise (e.g.
   "Microphone is the only permission"), so a drifted plist fails the suite legibly rather
   than with a raw parse error.
3. The orientation assertion is exact: a plist carrying any orientation beyond the two
   landscape entries fails the test.
4. `docs/invariants.md` names `ShippingManifestTests.swift` as the pinning test for the
   manifests' guarantees.
5. No change to `Sources/`, `Package.swift`, `DrumPad.xcodeproj`, or either plist file;
   every existing test passes unchanged.

## Done
