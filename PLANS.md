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

## Done
