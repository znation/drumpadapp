# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned
### Grown-up state transitions are silent to VoiceOver users: arming/disarming remap learn, arming a record gesture, committing a recording, resetting the remap, and the "Test all pads" sweep are visible only through on-screen color, border, or row title, so a blind grown-up gets no announcement that a gated action took effect — every interactive control now carries a label (pads, status dot, slider, gated rows), but no state transition is ever announced (grep of `Sources/` for `UIAccessibility` finds no hits) (planned 2026-12-11 by the plan role)

**Goal.** VoiceOver announces the four grown-up-facing state transitions that are currently visual-only, so a blind grown-up knows remap learn armed, a recording committed to pad N, the remap reset, and when the kit sweep starts and ends.

**Approach.**
1. New `Sources/DrumPadApp/AccessibilityAnnouncer.swift` — the repo's only file referencing `UIAccessibility`, following the `PadHaptics.swift`/`ScreenAwake.swift` seam pattern: `protocol AccessibilityAnnouncer { func announce(_ text: String) }`, a no-op `SilentAnnouncer` default, and a `SystemAnnouncer` under `#if canImport(UIKit)` that calls `UIAccessibility.post(notification: .announcement, argument: text)` (macOS host stays silent — no availability break on this host's build). Each transition's wording is a pure static string constant so tests pin it.
2. `AppState.init` gains `announcer: AccessibilityAnnouncer = SilentAnnouncer()` (mirroring `hapticsStore: HapticsStore = NoHapticsStore()`), stored private; the production construction site in `Sources/DrumPadApp/DrumPadApp.swift` (the one passing `UserDefaultsHapticsStore()`) passes `SystemAnnouncer()`.
3. Fire announcements only on real state changes:
   - `startLearning(pad:)` after the validity guard passes: armed announcement naming the pad.
   - `stopLearning()` when `learningPad != nil`: stopped announcement (no announcement when already disarmed).
   - The `recording.onRecordingPadChange` closure when the pad is non-nil: recording announcement naming pad N (1-based, matching `padAccessibilityLabel`); the `recording.onOverrideCommit` closure: "pad N sound replaced" announcement.
   - `runTestSweep()`: start announcement at entry; end announcement in the existing `defer` (however the sweep ends).
   - `clearRemap()`: reset announcement.
4. Tests in `Tests/DrumPadAppTests/`: a recording fake announcer (alongside the existing shared fakes in `AppStateTestSupport.swift`) pins which announcement fires for each transition and that no-op paths (invalid pad to `startLearning`, already-nil `stopLearning`, sweep guard refusal) announce nothing; wording tests pin each constant.
5. `docs/invariants.md`: extend the "AppState (app-target state bridge)" section — transitions announce exactly once on a real change, the default announcer is silent, and `UIAccessibility` is referenced only inside the seam file.

**Files touched:** new `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`, `Tests/DrumPadAppTests/` (fake + tests), `docs/invariants.md`.

**Acceptance criteria:**
1. With a fake announcer injected, arming remap learn announces the armed wording once, disarming announces the stopped wording once, and an invalid-pad arm or an already-disarmed stop announces nothing.
2. Arming a record gesture announces the pad being recorded (1-based), and committing a recording announces that pad N's sound was replaced.
3. Starting the "Test all pads" sweep announces its start, and — completion, cancellation, or backgrounding — announces its end exactly once via the existing defer.
4. A default-constructed `AppState` announces nothing; the production app wires `SystemAnnouncer`; grep of `Sources/` for `UIAccessibility` matches only `AccessibilityAnnouncer.swift`.
5. `swift build` succeeds on the macOS host (no UIKit import outside the `#if canImport(UIKit)` guard), and the new tests pin every announcement's wording and firing point.



### A record gesture hears the iPad's speakers in its own capture: while a recording is armed every struck pad still sounds — and the recorded pad itself sounded its kit voice at note-on — so strike audio bleeds into the mic recording; no duck or output mute exists anywhere (grep of `Sources/`, `Tests/`, `docs/` for `setOutputMuted`/`duck` finds only unrelated master-volume and hardware-mute-switch mentions) (planned 2026-12-11 by the plan role)

**Goal.** While a record gesture is armed, playback output is silenced so the capture records only the child's voice; output returns the moment the gesture ends, and the commit audition stays audible.

**Approach.**
1. `Sources/DrumPadApp/AudioPlayback.swift`: extend the `PadAudio` protocol with `func setOutputMuted(_ muted: Bool)` and `var isOutputMuted: Bool { get }`, both with defaults in the existing protocol extension (setter no-op; getter `false`) so `SilentAudio` and every test fake keep compiling untouched. `AudioPlayback` stores `private(set) var isOutputMuted = false`; `setOutputMuted` sets the flag and `engine.mainMixerNode.volume = muted ? 0 : 1` (the mixer is the only place `AudioPlayback` touches output level — `play` sets per-node gain, never the mixer's).
2. `Sources/DrumPadApp/AppState.swift`: in the existing `recording.onRecordingPadChange` closure in `AppState.init` — the single point the `recordingPad` mirror toggles; `RecordingGesture` re-publishes through it on every arm (`recordingStarted`), every end (`.stopped`, `abort()`, capture-start failure via `session.release`, background/interruption end) — add `self?.audio.setOutputMuted(pad != nil)`. Mute on arm; un-mute when the mirror clears. The `onOverrideCommit` audition (`audio.play`) runs after the un-mute, so the committed recording's audible confirmation is preserved.
3. Tests: extend the `RecordingAudio` fake in `Tests/DrumPadAppTests/AppStateTestSupport.swift` to record `setOutputMuted` calls (following its `calls`/`replaceCalls` pattern). New tests in `Tests/DrumPadAppTests/AppStateRecordTests.swift` (mirroring the existing controllable-clock record tests): arming past the threshold sets muted true exactly once and `recordingPad` is the pad; `recordRelease()` ends with muted false; a capture-start failure (the gated fake mic throwing) ends with muted false; plain strikes never call `setOutputMuted`. In `Tests/DrumPadAppTests/AudioPlaybackTests.swift`: `isOutputMuted` flips true then false across `setOutputMuted` on a freshly built (never started) playback — host-safe like `testIsRunningIsFalseBeforeStart`.
4. `docs/invariants.md`: extend the "Audio seam (app-target playback, plan part 3/5)" section — while the record-gesture mirror is armed, output is muted via `PadAudio.setOutputMuted`; every gesture-end path un-mutes; the commit audition follows the un-mute; pinned by the named tests.

**Files touched.** `Sources/DrumPadApp/AudioPlayback.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateTestSupport.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `Tests/DrumPadAppTests/AudioPlaybackTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. With the `RecordingAudio` fake injected, `recordPress(pad:)` past the arming threshold results in exactly one `setOutputMuted(true)` and `recordingPad` equals that pad; after `recordRelease()`, the last mute call is `setOutputMuted(false)`.
2. A capture that fails to start ends the gesture and leaves output un-muted (last mute call `false`), and `lastCaptureFailed` still reports the loss.
3. Strikes with no recording armed never call `setOutputMuted`; a committed recording's audition still calls `play(pad:gain:)` after the last un-mute.
4. `AudioPlayback.isOutputMuted` flips true then false across `setOutputMuted` without the engine started; the protocol defaults keep `SilentAudio` a no-op with `isOutputMuted == false`.
5. `swift build` and `swift test` pass; the invariants bullet names the pinning tests.

## Done
