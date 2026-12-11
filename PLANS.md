# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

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
