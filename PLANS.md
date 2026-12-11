# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The same controller connected over both Bluetooth MIDI and USB-C at once strikes every pad twice: `MIDILink.start` connects every current MIDI source and the session routes notes from all eligible connections, so the SMC-PAD's Bluetooth and USB-C endpoints — the multi-port confusion PLAN.md §13 lists as a risk — each deliver every strike, double-triggering the voice pool and double-flashing the pad tens of milliseconds apart (BLE transport latency is documented at ~10–30 ms, PLAN.md §13; grep of `Sources/` for any cross-endpoint note guard finds none — the note store dedupes note numbers, not repeated strikes) (planned 2026-12-11 by the plan role)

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
