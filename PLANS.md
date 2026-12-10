# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Restore pad sounds: a grown-ups control that undoes this session's recordings without relaunch (planned 2026-12-09 by the plan role)

**Goal.** A parent can restore every recorded pad to its kit sound mid-session. Today the only way is restarting the app, even though `PadSession.resetOverrides()` (Sources/DrumPadCore/PadSession.swift) already exists and is core-tested — `grep -rn resetOverrides Sources/DrumPadApp/` shows no app-layer caller.

**Approach.**
1. `Sources/DrumPadApp/AppState.swift` — add `func restorePadSounds()` that calls `session.resetOverrides()` then `sync()`. No persistence, no published-state change beyond the existing mirrors (the reset is per-strike observable via `PadSessionOutcome.voiceIsOverride`).
2. `Sources/DrumPadApp/GrownUpsSheet.swift` — add a long-press-gated (~0.6 s, same `remapLongPressSeconds` idiom) "Restore pad sounds" row calling `appState.restorePadSounds()`. Long-press because it discards the session's recordings, matching the sheet's destructive-action gate; a plain tap must never do it.
3. `docs/invariants.md` — update the AppState and RootView + GrownUpsSheet sections with the new guarantee and its pinning tests.

**Files touched.** `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift` (or a new `AppStateRestoreTests.swift`), `docs/invariants.md`.

**Acceptance criteria.**
1. Using the record test harness (fake mic, driven clock): record an override on pad 3 (strike reports `voiceIsOverride == true`), call `restorePadSounds()`, strike pad 3's mapped note again — the outcome reports `voiceIsOverride == false`, and the strike's gain matches the kit-default voice path.
2. `restorePadSounds()` on a session with no recordings changes nothing observable: subsequent strikes behave identically to before the call.
3. `restorePadSounds()` leaves remap bindings, master volume, and flash state intact: a strike of a remapped pad still routes to the remapped pad after the call.
4. The grown-ups sheet shows a "Restore pad sounds" row gated by a long press; the view code contains no plain-tap path that calls `restorePadSounds()`.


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

## Done
