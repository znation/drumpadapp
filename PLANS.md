# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Audition a committed recording: the pad plays its new sound once at commit (planned 2026-12-10 by the plan role)

**Goal.** PLAN.md §8: "the new sound plays immediately from that pad," and §12 criterion 4: release → "that pad plays the recording." Today a successful commit only swaps the pad's buffer (`PadAudio.replace`); nothing sounds until the pad is struck again, so neither the child nor the grown-up gets confirmation that the recording took. Play the committed buffer once, immediately, at commit time — an audition — so the record gesture ends with audible confirmation.

**Approach.** In `AppState.init`, the `recording.onOverrideCommit` closure (Sources/DrumPadApp/AppState.swift) currently does `audio.replace(pad:samples:)` then `sync()`. After the replace lands (so the swapped buffer is what schedules), add one `audio.play(pad: pad, gain: masterVolume)` — full-scale gain scaled by the session's master volume, the strike-equivalent level at velocity 127 (`PadMapper.gain(for: 127)` is 1.0, so `masterVolume` alone is the right gain). Sound only: no haptics, no flash — one theme. `SilentAudio.play` is a no-op, so tests and previews are unaffected; `AudioPlayback.replace` swaps `pcmBuffers[pad]` before `play` schedules it, so the audition plays the new sound. Every commit path funnels through this one closure — manual release, the 8 s auto-cap, and a late commit that lands while a newer recording is armed on another pad — so all three audition exactly once.

**Files touched.** Sources/DrumPadApp/AppState.swift, Tests/DrumPadAppTests/AppStateRecordTests.swift, docs/invariants.md (PadSession record integration section).

**Acceptance criteria.**

1. After arm → threshold → release with a fake mic returning samples, `RecordingAudio.calls` holds exactly one entry: `(pad: 3, gain: masterVolume)` — the committed pad auditions once at the session volume, in addition to its one `replaceCalls` entry. Pinned as a new test in AppStateRecordTests (e.g. `testCommitAuditionsTheRecordedSoundOnce`).
2. The same single audition happens on the 8 s auto-cap path and on the late-commit path (a commit that lands while a newer recording is armed on another pad auditions the committed pad, not the recording pad); the existing auto-cap and late-commit tests keep passing with the added assertion.
3. No audition on any path that does not commit: release before the 0.6 s threshold, abort (background/foreground), capture-start failure, nil capture result, denied permission — `RecordingAudio.calls` stays empty. The existing non-commit tests already pin `replaceCalls.isEmpty`; this entry adds a `calls.isEmpty` assertion to each of them (the one existing `calls.isEmpty` assertion, in `testAbortOnIdleSessionIsANoOp`, keeps passing unchanged).
4. With master volume 0.5, the audition's gain is 0.5; the audition fires after `replace`, so the played samples are the committed (peak-normalized) buffer, not the kit default.
5. `swift build` and `swift test` pass; docs/invariants.md updated in the same commit: the record-integration section states a successful commit auditions the pad once at master volume, naming the pinning test.

### On-screen tap strikes at the hardware's full level (planned 2026-12-10 by the plan role)

**Goal.** The on-screen grid is a real instrument for a child without the hardware (README status: "on-screen tap strikes"), but a tap strikes at a hardcoded `velocity: 100` (`RootView`'s pad `.onTapGesture` → `appState.strike(pad: index, velocity: 100)`), which `PadMapper.gain(for:)` maps to ≈0.84 — every tap is quieter than a hardware strike, which the SMC-PAD always sends at velocity 127 → gain 1.0 (PLAN.md §4; verified: the literal is a leftover of the first tap commit, c991f00, whose only motivation was "tiles were previously silent"). A tap should sound as loud as a strike. No entry in PLANS.md, PLANS-DONE.md, BUGS.md, or BUGS-FIXED.md changes tap velocity (archives' velocity hits are all hardware-path tests), so this builds on current code untouched.

**Approach.** One named constant, one call site, one test pin — a constant change, not a behavior redesign:

1. `Sources/DrumPadApp/RootView.swift` — add `static let tapStrikeVelocity = 127` beside the existing pure-static wording formatters (`micPromptTitle` etc.), documented as the hardware's fixed velocity (PLAN.md §4) so a tap sounds at the same full level as a physical strike, with the comment updated where the tap routes. Follow the `RootView.statusText` precedent: a pure static the view body and tests both read. The call site becomes `appState.strike(pad: index, velocity: Self.tapStrikeVelocity)`.
2. `Tests/DrumPadAppTests/AppStateStrikeTests.swift` — `testStrikePlaysFlashesAndFiresHapticsWithoutDiscovery` pins the gain through `RootView.tapStrikeVelocity` instead of the old formula: gain == 1.0 · masterVolume exactly (velocity 127 → `PadMapper.gain(for:)` 1.0, per the existing PadMapperTests pin), computed in the test from the constant — not pasted. Add a wording-style pin `XCTAssertEqual(RootView.tapStrikeVelocity, 127)` so a future quiet edit to the level ships loudly in review. The other two AppStateStrikeTests keep their explicit velocities (they pin the seam's guard contract, not the tap's level).
3. `docs/invariants.md` — in the RootView + GrownUpsSheet + DrumPadApp section, extend the status-wording bullet (or add a sibling) stating that on-screen tap strikes go through `RootView.tapStrikeVelocity` at the hardware's velocity 127, pinning the named test.

No change to `PadSession.strike`, `PadMapper.gain(for:)`, the record path, or the hardware pipeline; hardware strikes already come in at 127 and are untouched.

**Files touched.** Sources/DrumPadApp/RootView.swift, Tests/DrumPadAppTests/AppStateStrikeTests.swift, docs/invariants.md.

**Acceptance criteria.**

1. `RootView.tapStrikeVelocity` is 127, and the tap gesture routes through it (the literal `velocity: 100` no longer appears in RootView.swift — grep).
2. A tap-level strike (the constant, master volume 1.0) plays at gain exactly 1.0 — same level as a hardware strike at velocity 127 — pinned in AppStateStrikeTests with the gain computed from the constant; with master volume 0.5 the same strike plays at 0.5.
3. The seam's guard contract is unchanged: out-of-range pad and velocity 0 still return nil with no audio, haptics, or flash (the existing nil-outcome test keeps passing).
4. `swift build` and `swift test` pass.

## Done
