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
   injected `audioInterruptionRecovery:` parameter — defaulted to the
   no-op — to the started playback). No behavior change for tests/previews:
   the default stays silent.
4. `docs/invariants.md` — extend the AppState audio-seam section
   ("Audio seam (app-target playback, plan part 3/5)") with the new guarantee
   and name the pinning tests; update the coverage index's AppState line to
   name `AudioInterruptionRecovery.swift`.

No change to `AVAudioSession` configuration, to the recording path, or to
`MicCapture` — this is playback-side recovery only.

**Files touched.** `Sources/DrumPadApp/AudioPlayback.swift`,
`Sources/DrumPadApp/AudioInterruptionRecovery.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift`
(new), `docs/invariants.md`.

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

### Recording countdown: the recording pad shows the seconds left before the 8 s auto-cap (planned 2026-12-09 by the plan role)

**Goal.** PLAN.md §8: recording "arms (red pulse)" and stops at "8 s
auto-cap". Today the pad turns solid red (`RootView.padFillColor`) and the
cap fires silently — a grown-up (or a child watching) has no way to see how
much recording time is left, and the cut-off at 8 s arrives with no warning.
The core already tracks the recording's start time (`RecordingSession`.
`recordingStartTime`, set exactly while `state == .recording`) and the app
already drives a 0.1 s ticker into `AppState.tickRecordGesture()`
(`DrumPadApp.flashTimer`), so a countdown read-out needs no new timer — only
a remaining-time surface and a rendered number.

**Approach.** One read-out path, core to pad:

1. `Sources/DrumPadCore/RecordingSession.swift` — add
   `func recordingRemaining(now: Double) -> Double?`: `nil` unless
   `state == .recording` (and `recordingStartTime` is set — the same
   drifted-state guard `tick(now:)` uses); otherwise
   `max(0, RecordingSession.autoCapSeconds - (now - recordingStartTime))`.
   No new state, no behavior change to `tick`/`padDown`/`padUp`.
2. `Sources/DrumPadCore/PadSession.swift` — expose it publicly next to
   `recordingPad`: `public func recordingRemainingSeconds(now: Double) ->
   Double? { recording.recordingRemaining(now: now) }`. New public method on
   the existing class; nothing internal is widened (the L2 visibility lesson
   does not apply — `recording` stays private, only a new read-out is added).
3. `Sources/DrumPadApp/AppState.swift` — `@Published private(set) var
   recordingSecondsRemaining: Double?`, refreshed inside the existing
   `tickRecordGesture()` (which already runs every 0.1 s from
   `DrumPadApp.flashTimer`): assign
   `session.recordingRemainingSeconds(now: now())` only when it differs from
   the current value (the same assign-only-if-changed guard the other
   mirrors use), so idle ticks do not republish. The existing
   `onRecordingPadChange(nil)` path already fires on stop/auto-cap; the
   mirror's own recompute returns `nil` there, so the countdown clears
   itself on the next tick — no extra wiring needed.
4. `Sources/DrumPadApp/RootView.swift` — in the pad view, when
   `appState.recordingPad == index` (the red-pad branch of `padFillColor`),
   overlay `Text("\(Int(ceil(appState.recordingSecondsRemaining ?? 0)))")`
   in white, bold, centered on the pad: "8", "7", … "1" as the recording
   ages, disappearing when the mirror is `nil` (gesture not recording).
   Pure read-out of the AppState value — the view adds no timing logic.
5. `docs/invariants.md` — extend the RecordingSession section with the
   remaining-time guarantee (nil unless recording, clamped at 0, computed
   from `recordingStartTime`) and its pinning tests; extend the app-layer
   mirror list with `recordingSecondsRemaining` and note it refreshes on
   the existing 0.1 s record tick.

**Files touched.** `Sources/DrumPadCore/RecordingSession.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadCoreTests/RecordingSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. Core: a fresh `RecordingSession` reports `recordingRemaining(now:) ==
   nil`; a candidate long-press (pressed, below the 0.6 s threshold) still
   reports `nil`; after the tick that arms the recording at t=0.6 the call
   at t=0.6 reports 8.0, at t=4.6 reports 4.0, at t=8.0 reports 0.0 (never
   negative even if `now` overshoots the cap); after a manual `padUp()`
   stop it reports `nil` again.
2. `PadSession.recordingRemainingSeconds(now:)` reports the same values
   through the public surface: `nil` before arming, 8.0 at the arm tick,
   `nil` after `release()`.
3. App mirror: with the test harness's driven clock (the existing
   `RecordKit` in `AppStateRecordTests.swift`), after arming a recording at
   clock t and calling `tickRecordGesture()` at t+2.0,
   `state.recordingSecondsRemaining == 6.0`; at t+7.0 it is 1.0; after the
   auto-cap tick (t+8.6) it is `nil`; a freshly constructed `AppState`
   reports `nil`. Two consecutive idle ticks do not republish (the mirror
   stays `nil`).
4. The grid shows the countdown over the recording pad — pinned at the
   AppState level (criterion 3), the RootView overlay being a pure read-out
   of `recordingSecondsRemaining` with `ceil`, so "8…1" is what a user sees
   while the red pad records and nothing once it stops.
5. No behavior change: the arm/release/auto-cap lifecycle is untouched —
   every existing record test in `AppStateRecordTests.swift` and
   `RecordingSessionTests.swift` passes unchanged; `swift build` and
   `swift test` pass with the new tests green.

## Done
