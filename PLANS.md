# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned
_None yet._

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
