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

### The same controller connected over both Bluetooth MIDI and USB-C at once strikes every pad twice: `MIDILink.start` connects every current MIDI source and the session routes notes from all eligible connections, so the SMC-PAD's Bluetooth and USB-C endpoints — the multi-port confusion PLAN.md §13 lists as a risk — each deliver every strike, double-triggering the voice pool and double-flashing the pad tens of milliseconds apart (BLE transport latency is documented at ~10–30 ms, PLAN.md §13; grep of `Sources/` for any cross-endpoint note guard finds none — the note store dedupes note numbers, not repeated strikes) (planned 2026-12-11 by the plan role)

**Files touched.** `Sources/DrumPadApp/AudioPlayback.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateTestSupport.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `Tests/DrumPadAppTests/AudioPlaybackTests.swift`, `docs/invariants.md`.

**Goal.** One physical strike sounds and flashes once even when the controller is connected over both transports at the same time, while genuine rapid re-hits and single-transport sessions behave exactly as today.

**Approach.**
1. `Sources/DrumPadApp/AppState.swift`: a private `static let dualTransportEchoWindowSeconds: Double = 0.05` (covers the documented ~10–30 ms BLE latency with margin) and a private `lastNoteOnByNote: [Int: (endpointID: String, time: Double)]`, keyed by note number so it stays bounded at ≤128 entries like the note store. `routeStrike(_:from:)` is the single chokepoint every hardware note passes through (`midiData` and `feed` both call it): before calling `routedOutcome`, a note-on with velocity > 0 whose note number's last accepted note-on came from a **different** endpoint id within the window is an echo — skip routing (nil outcome) but still run the existing `midiLog.append` and `midiDiagnostics.logEvent` calls, so the echo is recorded with `pad: nil` and the M0 "every decoded event mirrored" guarantee is untouched. An accepted note-on records `(endpoint.id, now())` for its note; velocity-0 releases need no guard (`PadSession.handle` drops them — `guard event.velocity > 0`). The guard runs before learn-mode handling, so an echo can never bind to `learningPad` after the first copy already did.
2. No change to `MIDILink`, `PortSelector`, or the note store: qualification counts distinct notes, so echoes never affect auto-map; `feed` (the simulated single "simulated" endpoint) is unaffected because the guard's different-endpoint condition never holds there.
3. Timing uses the already-injected clock (`private let now: () -> Double`, monotonic `defaultClock`), so tests are deterministic.
4. Tests in a new `Tests/DrumPadAppTests/AppStateEchoGuardTests.swift`, driving `midiData(endpointID:endpointName:bytes:)` with raw note-on bytes (`[0x90, UInt8(note), velocity]`, the existing `noteOnBytes` pattern in `AppStateTests.swift`) and a fake clock: a first note-on from "usb" triggers the mapped pad; the same note from "ble" 20 ms later returns nil and triggers/flashes nothing yet still lands in `midiActivity` with a nil pad; the same note from "usb" again 20 ms later (genuine re-hit) triggers; the same note from "ble" 60 ms later (beyond the window) triggers and becomes the new recorded note-on; a note never seen from "ble" before routes normally; a single-endpoint session's strikes all trigger.
5. `docs/invariants.md`: one bullet in the "AppState (app-target state bridge)" section pinning the echo guard to the new tests.

**Files touched:** `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateEchoGuardTests.swift` (new), `docs/invariants.md`.

**Acceptance criteria:**
1. With a mapped session and a fake clock, a note-on for note N from endpoint "usb" returns an outcome for the mapped pad, and a second note-on for note N from endpoint "ble" 20 ms later returns nil and plays/flashes nothing — one strike per physical hit.
2. The echoed note-on still appears in `midiActivity` (and reaches the injected diagnostics fake) with `pad == nil`, so the every-decoded-event-logged guarantee holds.
3. A genuine re-hit — the same note from the same endpoint within the window — triggers; the same note from a different endpoint after the window triggers and updates the recorded note-on.
4. A note-on that is the first event for its note number from any endpoint never returns nil because of the guard.
5. A velocity-0 release never reaches routing decisions differently than today, and `feed`-based strikes (single simulated endpoint) behave exactly as before.
6. Single-transport behavior is unchanged: the guard's different-endpoint condition never holds, every existing AppState test passes unmodified, and `swift build` and `swift test` pass.
7. The window is the pinned constant `dualTransportEchoWindowSeconds` (0.05 s) and every timing test drives the injected clock — no wall-clock dependence.

**Acceptance criteria.**
1. With the `RecordingAudio` fake injected, `recordPress(pad:)` past the arming threshold results in exactly one `setOutputMuted(true)` and `recordingPad` equals that pad; after `recordRelease()`, the last mute call is `setOutputMuted(false)`.
2. A capture that fails to start ends the gesture and leaves output un-muted (last mute call `false`), and `lastCaptureFailed` still reports the loss.
3. Strikes with no recording armed never call `setOutputMuted`; a committed recording's audition still calls `play(pad:gain:)` after the last un-mute.
4. `AudioPlayback.isOutputMuted` flips true then false across `setOutputMuted` without the engine started; the protocol defaults keep `SilentAudio` a no-op with `isOutputMuted == false`.
5. `swift build` and `swift test` pass; the invariants bullet names the pinning tests.

## Done
