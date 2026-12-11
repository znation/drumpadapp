# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### A corrupted saved remap says so: the grown-ups sheet reports the cleared bindings and points at auto-map (planned 2026-12-11 by the plan role)

**Goal.** When the app launches with corrupt persisted remap bindings, the
bindings are rejected and cleared silently: `AppState.remapBindingsRejectedAtLaunch`
is set (mirrored from `PadSession.remapBindingsRejectedAtLaunch`) and the
garbage bytes are overwritten at init, but no view ever reads the flag — the
grown-up's manual bindings vanish with zero signal, the only launch-time loss
in the app no read-out names (every other loss path — capture failure, stale
remap, auto-map shortfall, Bluetooth blocker — has one). This plan adds the
missing read-out row to the sheet's Remap section.

**Approach.** One static read-out function plus its `ReadoutRow` wiring, the
exact shape the section already uses (`remapShortfallRow`, `staleRemapRow`):

1. In `Sources/DrumPadApp/GrownUpsSheet.swift`, add
   `static func corruptRemapRow(rejectedAtLaunch: Bool) -> String?` — nil
   when the flag is false, otherwise the exact pinned wording:
   "Your saved remap was corrupted and cleared — the pads are back on
   auto-map. Hold \"Start remap\" to bind pads manually." (names the loss and
   the recovery, matching `staleRemapRow`'s contract; the recovery gesture
   name must match the sheet's own `remapRowTitle` output).
2. In the sheet body's Remap section, beside the existing shortfall and
   stale-remap `ReadoutRow`s, add
   `ReadoutRow(text: Self.corruptRemapRow(rejectedAtLaunch: appState.remapBindingsRejectedAtLaunch))`.
   The flag is a `let` fixed at launch, so the row shows for the whole
   session after a corrupt load — by design: it is a launch-time read-out of
   a fact that stays true (the bindings were cleared; a later rebind does not
   un-corrupt the launch). No AppState change, no new state, no gesture.
3. Tests: add `testCorruptRemapRowOnlyWhenFlagRaised` to
   `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, pinning the exact
   wording and the nil-when-false case (the existing `testStaleRemapRowOnlyWhenFlagRaised`
   is the shape). The flag itself is already pinned by
   `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch` in
   `Tests/DrumPadAppTests/AppStateRemapTests.swift` — leave it unmodified.
4. `docs/invariants.md`: extend the RootView + GrownUpsSheet section's
   read-out list with the new row and its pinning test.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a launch whose `RemapStore` held bytes that fail
   `RemapPersistence.decodeBindingData` validation, opening the grown-ups
   sheet shows the pinned "Your saved remap was corrupted and cleared — …"
   row in the Remap section; given a clean or never-remapped launch, the row
   is absent. Pinned by the new `GrownUpsSheetWordingTests` case (wording is
   the contract) and the existing `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch`
   (flag) unmodified.
2. The row is read-only: no gesture, nothing persisted, and the sheet's
   existing rows and long-press gates behave exactly as before (existing
   `GrownUpsSheetWordingTests` and `AppStateRemapTests` pass unmodified).
3. `docs/invariants.md`'s GrownUpsSheet section names the new row and its
   pinning test.
4. `swift build` and `swift test` pass.

## Done
