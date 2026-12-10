# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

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
