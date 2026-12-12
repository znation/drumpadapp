# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Pin the pad fill-color precedence: extract `RootView.padFillColor`'s decision into a pure static and test it (planned 2026-12-11 by the plan role)

**Goal.** The pad's fill color encodes its state — solid red while the pad
records, accent while flashing, otherwise the kit sound's hue, dim gray for a
pad with no kit sound (`docs/invariants-appstate.md`: "flashing keeps
`Color.accentColor`, recording keeps solid red with the countdown read-out").
The decision lives in the private `RootView.padFillColor(_:)` and no test pins
its precedence: a swapped branch (e.g. a pad whose pre-record strike flash is
still active showing the accent instead of red the moment `recordingPad` is
set, or the gray fallback swallowing a kit pad) would ship silently. The
existing pins (`testKitSoundForPadFollowsDefaultKit` et al.) cover
`AppState.kitSound(forPad:)`, not the view-side ordering.

**Approach.** Follow the established `RootViewWording.swift` pattern (pure
statics, view body read-verified — no host-side SwiftUI tests exist): add a
`PadFillRole` enum (`.recording`, `.flashing`, `.kitColor`, `.noKitSound`)
and a static `RootView.padFillRole(recording: Bool, flashing: Bool,
hasKitSound: Bool) -> PadFillRole` that encodes the precedence: recording
first, then flashing, then kit color, then the no-kit fallback. Change
`RootView.padFillColor(_:)` to call the static and map the role to its
`Color` (the mapping stays in the view; the decision is the pinned part).
Pin the precedence with new tests in `RootViewStatusTests.swift`. Update the
`docs/invariants-appstate.md` kitSound bullet in the same commit to name the
new pin, per the invariants rule.

**Files touched.** `Sources/DrumPadApp/RootViewWording.swift`,
`Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/RootViewStatusTests.swift`,
`docs/invariants-appstate.md`.

**Acceptance criteria.**

1. `swift test` passes with new `RootViewStatusTests` cases pinning the
   observable precedence: a pad that is both recording and flashing (a strike
   flash still active when the record gesture arms) resolves to the recording
   role — red, not accent; flashing-without-recording resolves to the flashing
   role; neither resolves to the kit-color role when a kit sound exists, and
   to the no-kit fallback role when it does not.
2. `RootView.padFillColor(_:)` delegates the decision to the static and only
   maps role → `Color` — verifiable by reading `RootView.swift` (the rendered
   colors themselves are unchanged; the recording red, flash accent, kit hue,
   and gray fallback each still render exactly as before).
3. The `docs/invariants-appstate.md` bullet that states the fill guarantee
   names the new test(s) as its pin.

## Done
