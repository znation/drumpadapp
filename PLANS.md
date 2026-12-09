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

### Persist the master volume across relaunch, like the remap bindings (planned 2026-12-09 by the plan role)

**Goal.** `PadSession.masterVolume` starts at `1.0` on every launch
(`Sources/DrumPadCore/PadSession.swift`), and `AppState.launch`
(`Sources/DrumPadApp/AppState.swift`) restores only the remap bindings — a
grown-up who dials the master volume down has it silently snap back to full on
the next relaunch. Volume is a grown-up setting (config, not user content), so
it should persist in `UserDefaults` the same way remap bindings do
(`UserDefaultsRemapStore` in `Sources/DrumPadApp/RemapStore.swift` is the
existing precedent). Grep confirms no volume-persistence symbol exists
(no `VolumeStore` in `Sources` or `Tests`).

**Approach.**

1. `Sources/DrumPadApp/VolumeStore.swift` (new) — mirror `RemapStore.swift`'s
   three-part shape: a `protocol VolumeStore` with `load() -> Double?` /
   `save(_ value: Double)`; `UserDefaultsVolumeStore` (suite `"drumpadapp"`,
   key `"masterVolume"`, storing the `Double` directly — UserDefaults supports
   it, no encoding); and `NoVolumeStore` that loads nothing and saves nothing,
   the test/preview default.
2. `Sources/DrumPadApp/AppState.swift` — add a `volumeStore: VolumeStore =
   NoVolumeStore()` init parameter next to `remapStore`. In `init`, after the
   session exists, load the stored value and, when non-nil, clamp it into
   `0.0...1.0` (NaN to `1.0`, i.e. the default) and apply it via the same
   clamp-and-forward path `setMasterVolume(_:)` uses before the first mirror
   refresh, so the published `masterVolume` comes up at the stored value. In
   `setMasterVolume(_:)`, persist the clamped value to `volumeStore` after the
   session accepts it (one `UserDefaults` write per slider commit, never per
   frame — the slider binds through this method). `AppState.launch` passes
   `UserDefaultsVolumeStore()` alongside `UserDefaultsRemapStore()`.
3. `docs/invariants.md` — the master-volume section currently pins "starts at
   `1.0`"; update it: with a volume store, a stored in-range value restores at
   launch; `1.0` remains the default with no stored value or a corrupt one.
   Pin to the new tests.

**Files touched.** `Sources/DrumPadApp/VolumeStore.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateVolumeTests.swift`
(new), `docs/invariants.md`.

**Acceptance criteria.**

1. Given a fake volume store holding `0.25`, an `AppState` built with it comes
   up with `masterVolume == 0.25`, and a routed strike's outcome gain equals
   the mapper gain times `0.25` (the persisted volume actually scales audio,
   not just the slider position). (Test: AppStateVolumeTests.)
2. Given `setMasterVolume(0.7)` on an `AppState` with the fake store, the
   store's saved value is `0.7`; a second `AppState` built with a store
   holding `0.7` comes up at `0.7` — the relaunch round trip. (Test:
   AppStateVolumeTests.)
3. Given a store holding an out-of-range value (`5.0`, `-1.0`) or the default
   `NoVolumeStore`, the app comes up at a valid in-range volume (`1.0` for
   `NoVolumeStore`; clamped for the out-of-range value) and never surfaces a
   rejected value. (Test: AppStateVolumeTests.)
4. Persisting `0.0` restores `0.0` at launch — a deliberate mute survives
   relaunch (no nil-vs-zero confusion: `load()` returns nil only when nothing
   was ever stored). (Test: AppStateVolumeTests.)
5. Existing `AppStateTests` volume behavior is unchanged: with `NoVolumeStore`
   (the test default), `testMasterVolumeStartsAtDefault` and friends pass
   unmodified, and `swift test` is green.

## Done
