# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### iPad launch: a checked-in `DrumPad.xcodeproj` wrapping the existing app target (planned 2026-12-09 by the director role)

**Goal.** Make the app launchable on an iPad. Today `DrumPadApp` is a SwiftPM `executableTarget`
(`Package.swift`) that only produces a macOS binary — there is no `.xcodeproj`, so nothing can be
installed on iPadOS. Add a minimal, checked-in Xcode project that wraps the *existing* sources
without touching `Package.swift`, so `swift build` / `swift test` stay exactly as they are and the
user can open the project in Xcode and Run on an iPad.

**Approach.**

1. **`DrumPad.xcodeproj` at the repo root**, one app target `DrumPad`:
   - Platform iPadOS, deployment target 17.0 (matches `Package.swift`'s `.iOS(.v17)`),
     `TARGETED_DEVICE_FAMILY = 2` (iPad only — the brief says no iPhone layout yet), landscape-only.
   - The target compiles `Sources/DrumPadApp/*.swift` **directly** (file references, not copies), so
     the `@main struct DrumPadApp: App` in `Sources/DrumPadApp/DrumPadApp.swift` is the app's entry
     point — no new entry-point file, no duplicated code.
   - It links the **`DrumPadCore` library product** through a local Swift package reference to the
     repo's `Package.swift`. `Package.swift` itself is not modified (the `DrumPadApp`
     executableTarget stays for macOS `swift build`; the Xcode target simply compiles the same
     sources itself).
   - A shared scheme `DrumPad.xcodeproj/xcshareddata/xcschemes/DrumPad.xcscheme` so `xcodebuild
     -scheme DrumPad` works from a clean checkout. Do not commit `xcuserdata/` (add it to
     `.gitignore` if not already ignored).
2. **`Info.plist`** (checked in, referenced by the target) with exactly:
   - `CFBundleIdentifier` = `com.drumpad.app` (the user changes it with their signing team in Xcode),
   - `NSMicrophoneUsageDescription` — required, mic is the app's only permission: e.g. "DrumPad uses
     the microphone only while you hold a pad to record a replacement sound.",
   - `UISupportedInterfaceOrientations~ipad` = landscape left + right only,
   - empty `UILaunchScreen` dictionary (no launch storyboard),
   - no entitlements file: CoreMIDI client and mic need none on iOS (the Bluetooth MIDI permission
     prompt is system-driven; confirm on real hardware when the user first connects the SMC-PAD).
   - No app icon yet — leave the default; icon work is a separate future entry if wanted.
3. **`docs/ios-app.md`** — short run guide: open `DrumPad.xcodeproj` in Xcode, set the signing team
   and bundle id for the `DrumPad` target, pick a connected iPad (or simulator), Run; note that
   first Bluetooth MIDI scan shows the system permission prompt and that Settings-level pairing of
   the SMC-PAD breaks the app connection (pair/connect inside the app, per the brief).
4. **No behavior change to app code.** If the iOS build surfaces a compile error in
   `Sources/DrumPadApp` (e.g. a macOS-only API — grep found only `#if canImport(CoreHaptics)` in
   `PadHaptics.swift`, which CoreHaptics satisfies on iOS), fix it minimally with a platform guard
   and a test if the fix changes logic; otherwise keep the diff to project/plist/docs files.

**Files touched.** `DrumPad.xcodeproj/**` (new), `Info.plist` (new, under e.g. `DrumPad/` or repo
root — implementer's choice, keep it next to the project), `docs/ios-app.md` (new), `.gitignore`
(one line if needed), plus at most a minimal platform guard in `Sources/DrumPadApp` if step 4 bites.
`Package.swift` untouched.

**Acceptance criteria.**

- `swift build` and `swift test` succeed unchanged (no SPM diff).
- `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO` succeeds on this host (Xcode 27.2, iphonesimulator SDK
  27.2 are installed).
- The built app's `Info.plist` contains the microphone usage string and landscape-only iPad
  orientations; the entry point is the existing `@main DrumPadApp` (no second `@main`).
- `docs/ios-app.md` explains opening the project in Xcode and running on a real iPad (signing team
  and bundle id are the user's to set — device signing cannot be verified on this host).

## Done
