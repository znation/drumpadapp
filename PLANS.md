# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A controller disconnect mid-recording still commits the child's half-words as the pad's new sound: the record gesture ends on pad release or the 8 s auto-cap (`RecordingGesture`'s `.stopped` commit path), but when the SMC-PAD's Bluetooth link drops the release note never arrives, so the auto-cap fires on the severed stream and `applyRecordingOverride` commits whatever the mic captured in the last seconds — room noise, or silence-shaped garbage the quiet-capture rejection may not catch — as the pad's sound (abort paths already exist for backgrounding — `DrumPadApp`'s `RecordAbort` modifier — and audio interruptions — `bringUp.onRecordGestureAbort`, both calling `AppState.abortRecordGesture()`; grep of `Sources/DrumPadApp/AppState.swift` for a disconnect hook finds none: `midiEndpointDisappeared(id:)` clears parser state and calls `sync()` but never touches `recording`) (planned 2026-12-11 by the plan role)

**Goal.** When the last MIDI endpoint disappears while a record gesture is armed, the in-flight capture is discarded without committing — exactly like the background and interruption aborts — while disconnects with no gesture armed, and endpoint losses that leave the session still connected (another endpoint remains), change nothing.

**Approach.**
1. `Sources/DrumPadApp/AppState.swift`, in `midiEndpointDisappeared(id:)` — the only path that can flip `ConnectionStatus` to `.disconnected` (endpoint removal is the sole disappearance event; `session.endpointDisappeared` feeds the `ConnectionTracker`) — after the existing `session.endpointDisappeared` / `midiDiagnostics.logEndpointDisappeared` / `parsers.removeValue` lines and before `sync()`: when `session.connectionStatus == .disconnected` and `recordingPad != nil`, `await abortRecordGesture()`. The status check keeps a multi-endpoint loss inert (status stays `.connected`); the `recordingPad != nil` guard keeps the idle case a no-op (no await needed, and `abortRecordGesture()` on idle is already pinned harmless by `testAbortOnIdleSessionIsANoOp`). `abort()` disarms first and routes the session release, so the armed capture is stopped and the half-captured buffer is never committed — the same discard the interruption test `testInterruptionAbortDiscardsArmedCaptureAndFreshGestureCommits` pins.
2. Update `abortRecordGesture()`'s doc comment: it currently says the abort exists because "the app is going to the background" — extend it to name the disconnect path too, keeping the comment true to both call sites.
3. Tests in `Tests/DrumPadAppTests/AppStateRecordTests.swift`, on the existing `RecordKit`/`makeKit`/`longPress`/`FakeMic` harness (all `@MainActor`, controllable clock): connect an endpoint (`state.midiEndpointAppeared(id:name:)`) so the status is `.connected`; arm a gesture with `recordPress` + `tickRecordGesture` past the 0.6 s threshold; call `state.midiEndpointDisappeared(id:)` and assert `recordingPad` and `recordingSecondsRemaining` are nil, `kit.mic.stopCalls == 1`, and `kit.audio.replaceCalls`/`kit.audio.calls` are empty (nothing committed, no strike sound) — mirroring `testAbortDiscardsArmedCaptureWithoutCommitting`. Plus: a disconnect with no gesture armed performs no abort (idle no-op); and a second endpoint still present when one disappears leaves an armed gesture running (`connectionStatus == .connected`, capture still armed, `stopCalls == 0`).
4. `docs/invariants.md`: extend the "RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch" section's "A record gesture never outlives the foreground" bullet area with the sibling guarantee — a disconnect that drops the session to `.disconnected` ends an in-flight record gesture through `abortRecordGesture()` — naming the new tests; the AppState section's `midiEndpointDisappeared` description (if it enumerates its effects) gains the conditional abort.

**Files touched:** `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria:**
1. With an armed gesture (fake mic started once) and the session connected, `midiEndpointDisappeared(id:)` for the last endpoint ends the gesture: `recordingPad == nil`, `recordingSecondsRemaining == nil`, the mic was stopped exactly once, and no override was committed (`replaceCalls` empty, no strike playback).
2. A fresh long-press after the disconnect-abort arms and commits normally — the session is not poisoned.
3. With no gesture armed, a disconnect changes nothing observable: no mic calls, no audio calls, mirrors untouched.
4. With two endpoints connected and one disappearing (status stays `.connected`), an armed gesture is untouched: capture still armed, `stopCalls == 0`.
5. `swift build` and `swift test` pass, and the invariants bullet names the pinning tests.

## Done
