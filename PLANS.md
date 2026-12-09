# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Recording, part 2/2: Real mic capture, long-press UI, and the permission pre-prompt for recording (planned 2026-12-09 by the plan role — requires part 1/2 landed)

**Goal.** PLAN.md §8's full experience in the shipped app: long-press a pad (~0.6 s)
→ recording arms with a red indicator; the mic captures mono at the session sample
rate; the first long-press shows a pre-prompt explaining why the mic is needed, then
the system permission request; release or 8 s auto-cap stops, and the recorded sound
plays from that pad until relaunch. Builds on part 1/2's lifecycle and seams — this
entry is the hardware/UI half.

**Approach.**
1. Real capture beside part 1's `MicCapture` protocol (new
   `Sources/DrumPadApp/AVMicCapture.swift` or an extension of `MicCapture.swift`):
   `AVMicCapture: MicCapture` wrapping `AVAudioRecorder` — settings LinearPCM, 1
   channel, the session sample rate (default 48 kHz), writing to a unique temp file
   under `NSTemporaryDirectory()`; `start()` configures and records; `stop()` reads
   the file back to `[Float]` through a testable static helper
   `MicCapture.samples(from fileURL: URL) -> [Float]?` (AVAudioFile read, mono),
   deletes the temp file, and returns nil for an empty capture. Truncate to
   `VoicePool.maxDurationSeconds` when longer (the auto-cap usually stops first, and
   `VoicePool.setOverride` rejects over-cap buffers anyway) — that constant is
   internal, so this part makes it `public` (same visibility precedent as part 1).
2. Permission seam: AppState gains an injectable permission provider — default:
   `AVAudioApplication`'s record-permission status / `requestRecordPermission`
   under `#available(iOS 17, macOS 14, *)`; on older hosts the default reports
   granted so dev builds proceed. `recordPress` no-ops while access is denied.
   RootView owns the pre-prompt ordering (§8: "on first long-press only"): when the
   provider reports notDetermined, the first long-press shows an `.alert` explaining
   why ("DrumPad records from the microphone only to let you replace a pad's sound.
   Nothing is saved or shared."); its confirm button triggers the system request,
   and only a granted result starts the gesture. After the first decision the
   pre-prompt never shows again.
3. `RootView`: each pad gets a zero-distance drag gesture — first change calls
   `appState.recordPress(pad:)`, `.onEnded` calls `appState.recordRelease()`
   (guarded by @State so repeated changes do not re-press); the pad renders solid
   red while `appState.recordingPad == index` (§8's "red pulse"; a pulse animation
   is optional polish, the solid indicator is the acceptance bar).
4. `Sources/DrumPadApp/DrumPadApp.swift`: extend the existing 0.1 s ticker closure
   to also call `state.tickRecordGesture()` beside `tickFlashExpiry()`.
5. `AppState.launch`: attach `AVMicCapture(sampleRate:)` as the `mic` backend
   (replacing `UnavailableMicCapture`), mirroring how `AudioPlayback` is attached.
6. `docs/invariants.md`: pin the mic/permission guarantees added here.

**Files touched.** `Sources/DrumPadApp/MicCapture.swift` (real conformance + the
samples-from-file helper), `Sources/DrumPadApp/AppState.swift` (permission seam +
launch wiring), `Sources/DrumPadApp/RootView.swift` (gesture + red indicator +
pre-prompt alert), `Sources/DrumPadApp/DrumPadApp.swift` (ticker),
`Tests/DrumPadAppTests/MicCaptureTests.swift` (new),
`Tests/DrumPadAppTests/AppStateRecordTests.swift` (permission paths),
`docs/invariants.md`.

**Acceptance criteria.**
1. File round-trip (headless): write a known `[Float]` sequence to a temp WAV/CAF
   via AVAudioFile, read it back through `MicCapture.samples(from:)` → the samples
   match within 1e-6 (exactly for PCM integer depths), and the temp file is gone
   after the call.
2. Permission paths with a fake provider + fake capture: notDetermined + press → no
   recording starts until the pre-prompt is confirmed and access is granted;
   denied → `recordPress` leaves `recordingPad == nil`, no capture starts, no crash;
   granted → the part-1 lifecycle proceeds (arm at 0.6 s via tick, commit on
   release, override plays).
3. The pre-prompt alert appears on the first long-press only: after the first
   decision (granted or denied), later long-presses go straight to the gesture
   (UI ordering verified by a manual run; the AppState-level permission guards are
   pinned by criterion 2's tests).
4. Real-hardware path (manual/real-run): long-press pad 1, speak, release → pad 1
   plays the recording (`voiceIsOverride == true` outcome, red indicator while
   recording); relaunch restores the kit default (overrides are memory-only).
5. Existing tests pass unchanged; `swift build` and `swift test` green.

### Grown-ups remap "learn" mode: bind a struck note to a tapped pad, persisted across relaunch (planned 2026-12-09 by the plan role)

**Goal.** PLAN.md §7's manual remap, end to end in the shipped app: a grown-up
enters "learn" mode, taps an on-screen pad, strikes the hardware pad, and that
note is bound to the tapped pad; the binding survives relaunch (UserDefaults —
config, not user content). The core is built and tested: `PadSession.remap(note:toPad:)`,
`PadSession.savedBindings()`, `PadSession.restoreSavedBindings(from:)`, and
`PadSession.init(savedBindings:)` all exist with displacement semantics — but they
are internal to DrumPadCore (lesson L2) and nothing in DrumPadApp touches them,
no `UserDefaults` key exists anywhere in the app target, and `AppState`'s strike
path has no learn-mode interception.

**Approach.**
1. Visibility only (precedent: the recording-series widenings): in
   `Sources/DrumPadCore/PadSession.swift` make public `remap(note:toPad:)` and
   `savedBindings()`. `PadMapper.RemapError` is already public and
   `PadSession.init(savedBindings:)` is already public. No logic change.
2. New `Sources/DrumPadApp/RemapStore.swift`: protocol `RemapStore { func load() -> Data?;
   func save(_ data: Data) }` plus `UserDefaultsRemapStore: RemapStore` using a
   single suite and key (`"drumpadapp"` / `"remapBindings"`) — the same
   injectable-seam pattern as `PadAudio`/`MicCapture`. `AppState` gains an
   injectable `remapStore: RemapStore = UserDefaultsRemapStore()` init parameter
   and a default `NoRemapStore` (load nil, save no-op) for tests and previews;
   `AppState.launch` uses the real store.
3. Learn mode in `AppState` (MainActor):
   - `@Published private(set) var learningPad: Int?` — nil when idle; set by
     `startLearning(pad:)` (no-op when pad is outside `PadLayout.padRange`),
     cleared by `stopLearning()`.
   - Interception in both strike paths (`feed(note:velocity:)` and
     `midiData(endpointID:endpointName:bytes:)`): while `learningPad != nil`, a
     note-on with `velocity > 0` and `MIDINote.isValid(note)` is routed to
     `session.remap(note:toPad: learningPad!)` instead of normal triggering;
     on success the session's `savedBindings()` bytes go to `remapStore.save`,
     `learningPad` clears, and `sync()` runs. The intercepted strike is
     consumed: it plays nothing and flashes nothing (the bind is the feedback).
     A velocity-0 release, an out-of-range note, or a remap throw leaves
     `learningPad` set and plays nothing.
   - `AppState.init` (and therefore `launch`) passes
     `remapStore.load()` as `PadSession.init`'s `savedBindings:` — a relaunch
     reconstructs the remapped session; malformed bytes are skipped by the
     existing core restore path.
4. `Sources/DrumPadApp/RootView.swift`: a "Remap" button beside "How to connect"
   (always-visible chrome, matching the existing help-button placement; the
   actual re-binding still requires striking the hardware pad, so a child
   mashing pads cannot change anything). Contract: the button toggles learn
   mode — off it calls `startLearning(pad: 0)`, on it calls `stopLearning()`
   (its label flips to "Stop learning" while `learningPad != nil`);
   while `learningPad != nil`, tapping any pad retargets the gesture
   (`startLearning(pad: index)`), and the target pad renders with a distinct
   border so the grown-up sees which pad is waiting for a strike.
5. `docs/invariants.md` AppState section: pin the learn-mode guarantees
   (interception wins over triggering; only velocity > 0 valid notes bind;
   every successful bind persists; relaunch restore path).

**Files touched.** `Sources/DrumPadCore/PadSession.swift` (visibility + doc
comments), `Sources/DrumPadApp/RemapStore.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift` (new), `docs/invariants.md`.

**Acceptance criteria.** Tests use a fake `RemapStore` and the existing fake
`PadAudio` — no hardware:
1. Bind: with a mapped session, `startLearning(pad: 4)`; `feed(note: 40,
   velocity: 100)` → `learningPad == nil`, the fake store received the session's
   `savedBindings()` bytes (decodable via `RemapPersistence.decodeBindingData`
   to `[40: 4]`), the feed returned nil (the bind consumed the strike — no
   playback, no flash); a later `feed(note: 40, velocity: 100)` flashes pad 4.
2. Non-binding events: while learning, `feed(note: 40, velocity: 0)` and
   `feed(note: 200, velocity: 100)` leave `learningPad` set and the store
   untouched.
3. Restore across relaunch: a second `AppState` constructed with the same fake
   store (whose `load()` returns the bytes from criterion 1) maps note 40 to pad
   4 — `feed(note: 40, velocity: 100)` flashes pad 4 without any discovery
   re-mapping it elsewhere.
4. `stopLearning()` clears `learningPad`; a strike after it triggers normally
   (outcome plays through the audio seam).
5. `UserDefaultsRemapStore` round-trips bytes through its key (a test using a
   dedicated suite name), and `SilentAudio`/existing AppState tests pass
   unchanged.

## Done
