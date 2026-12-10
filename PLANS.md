# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Sound survives an audio interruption: restart the engine after interruptions and route changes (planned 2026-12-09 by the plan role)

**Goal.** On iOS, an audio interruption (Siri, a call, an alarm, another app
playing sound) stops `AVAudioEngine`, and a route change can stop it too. Today
nothing ever restarts it: `AudioPlayback.start()` runs once at launch
(`AppState.launch` calls `playback.start()`, then stores the playback in
`state.audio`), and after an interruption the pads are silent for the rest of
the session — a relaunch is the only recovery. A child (or a parent) strikes a
pad, hears nothing, and the app looks broken. PLAN.md §12 criterion 1 ("all 16
pads trigger the right sounds") must hold for the whole session, not just the
first.

**Approach.** A small app-layer recovery seam, following the existing
`AudioSessionConfiguring` / `#if os(iOS)` factory pattern in
`Sources/DrumPadApp/AudioSessionConfig.swift` and the restart-on-`stoppedHandler`
precedent in `Sources/DrumPadApp/PadHaptics.swift`:

1. `Sources/DrumPadApp/AudioPlayback.swift` — add `func restartIfStopped()`: when
   `engine.isRunning == false`, call `engine.start()` again (the preloaded graph
   survives; only the running flag is lost). Expose `var isRunning: Bool`
   (read-through to `engine.isRunning`) so tests can observe it through a fake.
2. `Sources/DrumPadApp/AudioInterruptionRecovery.swift` (new) — an
   `AudioInterruptionHandling`-style seam: a protocol `AudioInterruptionRecovering`
   with `func startObserving(on: AudioPlayback)` and a no-op default (like
   `NoAudioSessionConfig`). The iOS implementation (`#if os(iOS)`) registers
   `NotificationCenter` observers for `AVAudioSession.interruptionNotification`
   and `AVAudioEngineConfigurationChangeNotification`; on an interruption that
   ends with `.shouldResume`, or on a configuration change, it calls
   `playback.restartIfStopped()`. A `launchDefaultAudioInterruptionRecovery()`
   factory returns the iOS observer or the no-op everywhere else — the exact
   shape of `launchDefaultAudioSessionConfig()`.
3. `Sources/DrumPadApp/AppState.swift` — in `launch`, after `playback.start()`
   succeeds, wire the recovery observer to the playback (one line: wire the
   injected `audioInterruptionRecovery:` parameter — defaulted to the no-op — to
   the started playback). No behavior change for tests/previews: the default
   stays silent.
4. `docs/invariants.md` — extend the AppState audio-seam section
   ("Audio seam (app-target playback, plan part 3/5)") with the new guarantee
   and name the pinning tests; update the coverage index's AppState line to
   name `AudioInterruptionRecovery.swift`.

No change to `AVAudioSession` configuration, to the recording path, or to
`MicCapture` — this is playback-side recovery only.

**Files touched.** `Sources/DrumPadApp/AudioPlayback.swift`,
`Sources/DrumPadApp/AudioInterruptionRecovery.swift` (new),
`Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

1. A fake `AVAudioEngine`-free test double of the playback seam reports
   `isRunning == false` after a simulated interruption; calling
   `restartIfStopped()` flips it back to `true`, and a subsequent
   `play(pad:gain:)` on that pad schedules its buffer again (observable via the
   test double's scheduled-play record). A strike after recovery is heard — the
   outcome path (`AppState.feed` → `audio.play`) runs the recovered playback.
2. `restartIfStopped()` while the engine is still running is a no-op: the test
   double's start count does not increase.
3. The iOS observer, given a simulated interruption-end notification carrying
   `.shouldResume`, calls `restartIfStopped()` exactly once; an interruption-end
   without `.shouldResume` does not restart.
4. On a macOS host (no `AVAudioSession`), `launchDefaultAudioInterruptionRecovery()`
   returns the no-op and a launch that simulates an interruption changes
   nothing: no crash, no restart call, and the existing launch tests still pass
   unchanged.
5. `AppState.launch` with a fake playback and a fake recovery observer wires
   them together: the observer receives the playback exactly once at launch.
6. `swift build` and `swift test` pass with the new tests green.

### Test coverage for MIDIService endpoint registry (planned 2026-12-09 by the plan role)

**Goal.** `Sources/DrumPadCore/MIDIService.swift` contains `EndpointRegistry`,
a pure-logic class that tracks MIDI endpoints as they appear and disappear
(with first-seen ordering, in-place updates on reappearance, and no-op removals
of unknown ids). While `EndpointRegistry` is tested indirectly through
`PortSelectionTests.swift` (which tests `PortSelector` and uses the registry as
a dependency), the registry itself lacks a dedicated test file pinning its
contract directly. The registry is 54 lines of pure logic with three public
methods (`endpointAppeared`, `endpointDisappeared`, `currentEndpoints`), and its
behavior is critical to MIDI connection stability. A dedicated test file would
isolate the registry's contract from `PortSelector`'s qualification logic and
make the guarantee explicit.

**Approach.** Add `Tests/DrumPadCoreTests/MIDIServiceTests.swift` pinning
`EndpointRegistry`'s three documented guarantees:

1. `endpointAppeared` appends a new endpoint in first-seen order.
2. `endpointAppeared` on an existing id updates it in place without reordering.
3. `endpointDisappeared` removes the endpoint; removing an unknown id is a no-op.

The tests construct `MIDIEndpointInfo` values directly (the struct is public and
trivial to construct), call the registry methods, and assert the resulting
`currentEndpoints()` array. No mocking or fakes needed — this is pure value-type
bookkeeping.

**Files touched.** `Tests/DrumPadCoreTests/MIDIServiceTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**
1. `testEndpointAppearedAppendsInFirstSeenOrder`: register three endpoints
   (A, B, C); `currentEndpoints()` returns `[A, B, C]` in that order.
2. `testEndpointAppearedUpdatesExistingInPlace`: register A, B; re-register A
   with updated info (different name or `isSource` flag); `currentEndpoints()`
   returns `[A', B]` (A updated, still first).
3. `testEndpointDisappearedRemovesEndpoint`: register A, B, C; remove B;
   `currentEndpoints()` returns `[A, C]`.
4. `testEndpointDisappearedUnknownIdIsNoOp`: register A; remove "ZZZ";
   `currentEndpoints()` returns `[A]`.
5. `docs/invariants.md` — extend the "ConnectionTracker + MIDIService" section
   with a line pinning `EndpointRegistry`'s three guarantees and naming
   `MIDIServiceTests.swift`.
6. `swift build` and `swift test` pass with the new tests green.

### Haptic feedback timing test: trigger fires on mapped strikes only (planned 2026-12-09 by the plan role)

**Goal.** `Sources/DrumPadApp/PadHaptics.swift` defines the haptics seam
(`PadHaptics` protocol, `SilentHaptics` default). The app triggers haptics on
mapped strikes, but there's no test pinning *when* `trigger()` fires — only the
seam's existence is tested (implicitly through `AppState` tests). A test should
pin the guarantee: haptics fire on a mapped pad strike (with audio), and do not
fire on an unmapped strike (no audio, no haptic). This prevents regressions
where haptics might fire on every MIDI event or never fire at all.

**Approach.** Add a test in `Tests/DrumPadAppTests/AppStateTests.swift` (or a
new `PadHapticsTimingTests.swift` if the existing file is too large) that:

1. Constructs an `AppState` with a fake `PadHaptics` that records `trigger()`
   calls.
2. Feeds a mapped MIDI event (a note that maps to a pad) and asserts
   `trigger()` was called once.
3. Feeds an unmapped MIDI event (a note outside the mapped range) and asserts
   `trigger()` was not called.

The test uses the existing test infrastructure (`AppState` test support, fake
seams) and follows the pattern of other `AppState` behavior tests.

**Files touched.** `Tests/DrumPadAppTests/AppStateTests.swift` or
`Tests/DrumPadAppTests/PadHapticsTimingTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**
1. A mapped strike (note maps to pad 5, for example) calls `trigger()` exactly
   once; the fake haptics seam records the call.
2. An unmapped strike (note outside the mapped range) does not call `trigger()`.
3. A strike on a pad with no audio override (no recording) still triggers
   haptics — haptics are tied to the strike, not to the audio source.
4. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section (or add a new "Haptics" section) with a line pinning "haptics fire
   on mapped strikes only" and naming the pinning test.
5. `swift build` and `swift test` pass with the new tests green.

## Done
