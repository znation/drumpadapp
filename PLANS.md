# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Recorded session pads look identical to kit pads on the grid: every other pad state is visible on the main screen — learn mode arms an accent border, recording turns the pad solid red with its countdown, the test sweep flashes each pad, and mapping/connection read out in the status area — but a pad holding a session recording differs only inside the ⚙️ sheet ("Recorded this session" row) and in VoiceOver's label ("Pad N, recorded", `RootViewWording.padAccessibilityLabel(pad:recorded:)`): a sighted grown-up cannot see at a glance which pads still hold today's recordings on the product's whole surface, the 4×4 grid (grep of `RootView.swift` finds no recorded-state visual cue beyond the accessibility label, and docs/invariants.md pins "colors never change when a pad is recorded" with no additive marker) (planned 2026-12-11 by the plan role)

**Goal.** A pad holding a session recording carries a small always-visible corner marker on the main-screen grid, so a grown-up can see which pads sound replaced until relaunch restores the kit defaults.

**Approach.** In `Sources/DrumPadApp/RootView.swift`'s pad cell (the `ForEach(PadLayout.readingOrder(), id: \.self)` block), add one trailing-top overlay rendered only when `appState.recordedPads.contains(index)`: a small filled circle (10×10 pt, `Color.white` fill with a 1 pt `Color.black.opacity(0.35)` stroke so it reads on light kit hues), inset 6 pt from the corner via `.overlay(alignment: .topTrailing)` with `.padding(6)`. The corner placement cannot collide with the centered number overlay, the centered recording countdown, or the edge-hugging learn border, so the three existing overlays stay as they are; the marker is static (no animation attached), so Reduce Motion needs no branch. The pad's fill stays `padFillColor(index)` — the invariants guarantee "colors never change when a pad is recorded" keeps holding, the marker is purely additive. `recordedPads` already mirrors `PadSession.recordedPads()` live through `sync()` and is pinned by `AppStateRecordTests` (commits refresh it to `[3]`, "Restore pad sounds" clears it to `[]`), so no `AppState` change ships; the VoiceOver label and the sheet's recorded-pads row are untouched.

**Files touched.**
- `Sources/DrumPadApp/RootView.swift` — one conditional corner overlay on the pad cell.
- `docs/invariants.md` — extend the palette bullet that pins "colors never change when a pad is recorded" with the additive corner-marker guarantee, and the RootView + GrownUpsSheet section's main-screen read-out bullet.

**Acceptance criteria.**
1. Verifiable by reading `RootView` (no host-side SwiftUI tests exist): a pad whose index is in `appState.recordedPads` renders the white corner circle with its dark stroke; a pad not in it renders nothing; the marker overlays the unchanged `padFillColor` fill and does not touch the number overlay, the recording countdown, the learn border, the flash fill, or any gesture.
2. Given a committed recording and then "Restore pad sounds", the marker appears on commit and disappears on restore — the `recordedPads` mirror behind it is already pinned by `AppStateRecordTests`; `swift test` must still pass with no new AppState test.
3. The marker carries no animation, so Reduce Motion behavior is unchanged.
4. `swift build` and `swift test` pass, and `docs/invariants.md` states the marker guarantee beside the unchanged-colors sentence.

## Done
