# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Remap learn lands silently: when a hardware note binds to a pad, the strike is consumed — `AppState.routedOutcome` returns a nil outcome (no playback, no flash) and `learningPad` goes nil with no `announcer` call — while the announcement seam speaks the learn arm ("Remap learn armed for Pad N") and stop but never the bind itself, so a blind grown-up who armed "Start remap" and struck the SMC-PAD gets no audible confirmation the note landed (the sheet's bindings list is read only when VoiceOver focus sits there; grep of AppState.swift's `announcer.announce` call sites finds none on the learn-bind path) (planned 2026-12-11 by the plan role)

**Goal.** Announce a successful learn-mode bind through the established `AccessibilityAnnouncer` seam — once per real bind, silent on echo copies, velocity-0 releases, and failed binds — the same shape as the merged connection-flip and mapping announcements.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add `AccessibilityAnnouncement.learnBound(pad:)` — `static func learnBound(pad: Int) -> String { "Pad \(pad + 1) remapped" }` — 1-based pad naming matching `RootView.padAccessibilityLabel` and the sibling learn constants.
2. `Sources/DrumPadApp/AppState.swift`, `routedOutcome(_:from:)`: inside the `do` block, after `learningPad = nil` (so only when both `session.remap` and `remapStore.save` succeeded), call `announcer.announce(AccessibilityAnnouncement.learnBound(pad: pad))`. Placement keeps the `catch` path (bind refused: stays armed, plays nothing) and the pre-remap guards (velocity-0 release, invalid note) silent, and `routeStrike`'s dual-transport echo guard runs before `routedOutcome`, so an echo copy never announces. Update `routeStrike`'s doc comment ("consumes the strike — nil outcome, no playback, no flash") to say the bind now announces.
3. Tests in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift` using the file's existing `RecordingAnnouncer`/`makeState` harness (its current tests arm/stop only — no existing expectation changes): arm pad 3, `feed(note:velocity:)` a valid note-on → announcements are `[learnArmed(pad: 3), learnBound(pad: 3)]` and `learningPad` is nil; a velocity-0 note-on while armed announces nothing; a second `stopLearning` after the bind (already disarmed) announces nothing; an echo case following `AppStateEchoGuardTests`' dual-endpoint pattern — two copies of the same note-on from different endpoints within `dualTransportEchoWindowSeconds` — yields exactly one `learnBound`; the file's wording test pins `learnBound(pad: 0)` to exactly "Pad 1 remapped".
4. `docs/invariants.md`: extend the "VoiceOver announcement seam" bullet with the learn-bind transition and its silence rules (echo copies, releases, and refused binds announce nothing). The in-flight mapping-complete sibling entry edits the same bullet — append the new clause, do not rewrite the bullet.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With a recording announcer installed, arming remap learn on pad 3 and feeding one valid note-on yields exactly two announcements — `learnArmed(pad: 3)` then `learnBound(pad: 3)` ("Pad 4 remapped") — and `learningPad` is nil afterwards; a formatter that used 0-based pad names fails this.
2. A velocity-0 note-on while learn is armed, and any bind that hits the `catch` path, announce nothing — the announce-then-nothing split is by placement inside the `do` block after `learningPad = nil`.
3. An echo copy of the bound note (second endpoint within the echo window) produces no second `learnBound` — exactly one announcement per real bind.
4. The learn arm/stop, sweep, reset, restore, and connection announcements are unchanged, and `swift build` and the suite pass.
5. `docs/invariants.md`'s announcement-seam bullet names the learn-bind transition and its silence rules.

## Done
