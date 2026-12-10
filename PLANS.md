# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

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

### Audio session: configure `.playAndRecord` at launch so pads sound with the mute switch off and recording works (planned 2026-12-09 by the plan role)

**Goal.** The app never configures `AVAudioSession` (grep: no `AVAudioSession` anywhere in
`Sources/`, `Tests/`, `docs/`), so on iPad it runs on the system default `.soloAmbient` session.
Two product consequences: the iPad's hardware mute switch silences all 16 pads (a child flips
that switch — acceptance criterion 7 fails), and the microphone path (`AVMicCapture` records
through `AVAudioRecorder` while `AudioPlayback`'s `AVAudioEngine` runs) has no record-capable
session, so committed recordings can come back silent. PLAN.md §12 criterion 4 ("long-press,
speak, release → that pad plays the recording") presupposes a working session.

**Approach.** Follow the established `PadHaptics` seam pattern (protocol + no-op default +
`launchDefault…()` factory guarded per platform, L5):

1. **`Sources/DrumPadApp/AudioSessionConfig.swift`** (new) — protocol
   `AudioSessionConfiguring { func configureForPlayRecord() throws }`; `NoAudioSessionConfig`
   no-op default for tests/previews; `AVAudioSessionConfig` (the real backend) that sets
   `AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default,
   options: [.defaultToSpeaker])` then `setActive(true)`, throwing on failure. `AVAudioSession`
   is iOS-only: define the real backend under `#if os(iOS)` and add
   `launchDefaultAudioSessionConfig() -> AudioSessionConfiguring` that returns it there and
   `NoAudioSessionConfig()` elsewhere — `swift build` on this macOS host must stay green.
2. **`AppState.launch`** (`Sources/DrumPadApp/AppState.swift`) — add an
   `audioSession: AudioSessionConfiguring = launchDefaultAudioSessionConfig()` parameter;
   call `configureForPlayRecord()` inside the existing `do` block **before**
   `playback.start()`, so a session failure degrades to `SilentAudio` through the same
   `catch` the engine failure already uses (app stays usable, silent). No other call sites
   change; `init` keeps its `SilentAudio` default so tests/previews never touch the session.
3. **`Tests/DrumPadAppTests/AppStateLaunchTests.swift`** — inject a fake configurer that
   records calls: (a) `AppState.launch` calls `configureForPlayRecord()` exactly once, and
   (b) when the fake throws, launch still succeeds with silent audio (no trap, grid still
   renders state).
4. **`docs/invariants.md`** — one short section pinning the guarantee: launch configures the
   audio session for play-and-record before starting the engine; failure degrades to silence.

No change to `AudioPlayback`, `MicCapture`, `Package.swift`, or the Xcode project.

**Files touched.** `Sources/DrumPadApp/AudioSessionConfig.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateLaunchTests.swift`,
`docs/invariants.md`.

**Acceptance criteria.**

- `swift build` and `swift test` succeed on this macOS host (the real backend is compiled out
  there; the no-op default keeps every existing launch test green).
- A launch with an injected fake configurer shows the fake was asked to configure exactly once,
  and a launch whose configurer throws still produces a usable `AppState` with `SilentAudio`
  (both pinned by the new tests).
- On an iPad (manual check, documented in the invariant): with the hardware mute switch set,
  striking a pad still produces sound, and a long-press recording plays back from its pad.

## Done
