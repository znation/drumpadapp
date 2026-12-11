# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### VoiceOver users are never told when the controller connects or disconnects: the announcement seam speaks five grown-up state transitions (remap learn arm/stop, record arm/commit, test sweep, remap reset), but a connection flip only updates the status-dot label silently — VoiceOver reads that label only when focus happens to sit on it, so a blind grown-up gets no signal that the SMC-PAD arrived or left (grep of `Sources/DrumPadApp/AppState.swift` `sync()` shows the `connectionStatus` mirror flip with no `announcer` call, and `AccessibilityAnnouncement` carries no connection wording) (planned 2026-12-11 by the plan role)

**Goal.** When the MIDI connection flips connected ↔ disconnected, VoiceOver speaks it exactly once per flip; nothing is spoken at launch, on no-op syncs, or on re-registered endpoints.

**Approach.**
1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add to `AccessibilityAnnouncement` a `static func controllerConnected(name: String?) -> String` returning `"Controller connected"` for nil and `"Controller connected: \(name)"` otherwise, plus `static let controllerDisconnected = "Controller disconnected"` — matching the existing pure-static wording style the tests pin.
2. `Sources/DrumPadApp/AppState.swift`: in `sync()`'s existing `if status != connectionStatus` branch — the single place the mirror flips (`midiData`, `feed`, `midiEndpointAppeared`, `midiEndpointDisappeared` all end in `sync()`) — announce the new status: `.connected` → `controllerConnected(name: session.connectedControllerName)`, `.disconnected` → `controllerDisconnected`. A re-appeared already-registered endpoint leaves status unchanged, so it announces nothing; `init` assigns the mirrors directly (bypassing `sync()`), so launch never speaks.
3. Tests in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift` (existing `RecordingAnnouncer` + `makeState(clock:announcer:)` pattern): `midiEndpointAppeared(id:name:)` yields exactly one `"Controller connected: <name>"` and `connectionStatus == .connected`; further `midiData` feeds and a second `midiEndpointAppeared` for the same id add no announcements; `midiEndpointDisappeared(id:)` yields exactly one `"Controller disconnected"` and `connectionStatus == .disconnected`, and a second disappearance is silent; extend the wording test to pin both new constants (named and nil forms); a default-constructed `AppState` (SilentAnnouncer default) announces nothing across the same connect/disconnect sequence.
4. `docs/invariants.md`: extend the "VoiceOver announcement seam" bullet — connection flips announce through `sync()`'s status guard exactly once per flip, launch and no-op syncs are silent; pinned by the named tests.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. With a `RecordingAnnouncer` injected, `midiEndpointAppeared(id: "e1", name: "SMC-PAD")` produces exactly one announcement equal to `"Controller connected: SMC-PAD"` and `connectionStatus == .connected`.
2. Subsequent `midiData` bytes from e1 and a second `midiEndpointAppeared` for e1 produce no further announcements.
3. `midiEndpointDisappeared(id: "e1")` produces exactly one `"Controller disconnected"` and `connectionStatus == .disconnected`; repeating it is silent.
4. A default-constructed `AppState` announces nothing across the same connect/disconnect sequence.
5. `swift build` and `swift test` pass; the invariants bullet names the pinning tests.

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
