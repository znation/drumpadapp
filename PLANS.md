# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### A stale manual remap says so: the grown-ups sheet points at "Reset remap" when strikes stop sounding (planned 2026-12-11 by the plan role)

**Goal.** The merged bank-switch plan (PLANS-DONE.md) makes a session with no manual bindings
rebuild its map from strike evidence; a session holding manual bindings never accumulates
evidence and never re-maps — by design, "a grown-up who remapped keeps their bindings through
a bank switch and uses the sheet's 'Reset remap' to recover" — but that recovery is currently
invisible. `accumulateBankSwitchEvidence` (`Sources/DrumPadCore/PadSession.swift`)
early-returns on `mapper.hasManualBindings`, `isMapped` stays true, so `RootView.statusText`
still reads "Connected — Ready" (`Sources/DrumPadApp/RootView.swift`), the shortfall read-out
stays hidden (it renders only while unmapped — `GrownUpsSheet.remapShortfallRow`), and every
strike from the controller is silent. A grown-up who remapped in one preset and then switches
the SMC-PAD's bank (PLAN.md §4: notes 1–16 in one preset, 101–116 in another) sees a dead grid
under a "Ready" status line with nothing naming the recovery — M3's exit criterion, "all 16
pads map correctly across presets/banks", depends on that grown-up finding "Reset remap" alone.

**Approach.** Mirror the bank-switch evidence mechanism with the threshold outcome changed from
"re-map" to "raise a flag" while manual bindings exist. The bindings themselves are never
touched — the merged no-re-map guarantee stands.

1. `Sources/DrumPadCore/PadSession.swift`:
   - New private state `staleRemapEvidence: [String: Set<Int>]` — per-endpoint sets of distinct
     in-range notes whose trigger failed while `mapper.hasManualBindings`.
   - New `public private(set) var remapLooksStale: Bool` — derived state, never a latch: true
     exactly when any endpoint's stale-evidence set holds `PadMapper.padCount` (16) distinct
     notes.
   - In `accumulateBankSwitchEvidence`, replace the `guard !mapper.hasManualBindings else {
     return nil }` early-return with the manual-bindings branch: insert `event.note` into that
     endpoint's stale-evidence set and recompute the flag. The existing evidence/re-map path
     (no manual bindings) is unchanged, including the silent nil outcome for the triggering
     strike.
   - At the successful-trigger seam (where `bankSwitchEvidence.removeValue(forKey: endpoint.id)`
     runs), also remove that endpoint's stale-evidence entry and recompute the flag — an
     old-bound note sounding is evidence against a switch, exactly as it is today.
   - In `clearRemap()`, clear `staleRemapEvidence` and the flag alongside
     `mapper.clearManualBindings()`.
   - Releases, out-of-range notes, and out-of-gate notes never reach this path (step 2's guards
     drop them first), as with bank-switch evidence today.
2. `Sources/DrumPadApp/AppState.swift` — add `@Published private(set) var remapLooksStale:
   Bool = false` and one conditional mirror line in `sync()` (`session.remapLooksStale`), same
   shape as the `isMapped` mirror.
3. `Sources/DrumPadApp/GrownUpsSheet.swift` — Remap section: a pure static
   `staleRemapRow(remapLooksStale: Bool) -> String?` (shape of `remapShortfallRow`), nil when
   false and, when true, `"Strikes aren't sounding — the remap may not match the controller's
   current preset or bank. Hold \"Reset remap\" to rebuild it, then strike every pad once."`;
   render it as tap-free secondary text directly above the "Reset remap" row, so the read-out
   sits next to the row it names.
4. Tests:
   - `Tests/DrumPadCoreTests/PadSessionTests.swift` (modeled on
     `testSixteenDistinctUnmappedStrikesRemapWithoutRelaunch` and
     `testManualBindingsBlockBankSwitchRemap`): (a) a mapped session with a manual binding,
     then 16 distinct unmapped in-range strikes from one endpoint → `remapLooksStale` true,
     `savedBindings()` still holds the manual binding, every one of those strikes returns nil;
     (b) 15 distinct unbound strikes leave the flag false; (c) 10 distinct unbound strikes,
     then a successful trigger of a bound note, then 6 more distinct unbound strikes → flag
     stays false (the successful trigger cleared the endpoint's evidence); (d) raising the flag
     then `clearRemap()` → flag false.
   - `Tests/DrumPadAppTests/AppStateRemapTests.swift` — with the existing `makeState`/`discover`
     harness: bind a note via learn mode (`startLearning` + `feed`), then feed 16 distinct
     unmapped notes → `appState.remapLooksStale` reads true.
   - `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — pin the new static's wording and
     its nil-when-false.
5. `docs/invariants.md` — extend the PadSession bank-switch bullet with the stale-remap
   guarantee (the flag, what clears it, and the preserved no-re-map guarantee), the AppState
   section with the mirror, and the RootView/GrownUpsSheet section with the read-out row
   (read-verified, per that section's established no-host-side-SwiftUI pattern).

**Files touched.** `Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift`, `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`,
`docs/invariants.md`.

**Acceptance criteria.**

1. **Stale remap raises the flag, keeps the bindings (test-pinned):** a mapped session holding
   a manual binding that receives 16 distinct unmapped in-range note-ons (velocity > 0) from one
   endpoint has `remapLooksStale` read true; `savedBindings()` still contains the manual
   binding, and each of those strikes returns nil (silent) — the merged no-re-map-under-manual-
   bindings guarantee holds.
2. **Below threshold and after a recovery sound, the flag stays down (test-pinned):** 15
   distinct unbound strikes never raise it; a successful trigger from the endpoint clears its
   accumulated stale evidence, so a later batch below 16 distinct stays unflagged.
3. **Reset clears it (test-pinned):** after the flag is raised, `clearRemap()` reads false; the
   existing `clearRemap` re-derivation and persistence tests and every bank-switch test pass
   without modification.
4. **The app mirror follows the session (test-pinned):** after binding a note through learn mode
   and feeding 16 distinct unmapped strikes, `AppState.remapLooksStale` reads true; every
   existing remap, record, and strike test passes without modification; `swift build` and
   `swift test` pass.
5. **The grown-ups sheet names the recovery (verifiable by reading `GrownUpsSheet`):** the Remap
   section renders the tap-free read-out row above "Reset remap" exactly when the mirror is
   true, with the wording pinned by `GrownUpsSheetWordingTests`; nothing renders when false.
6. `docs/invariants.md` states the guarantee in the PadSession bank-switch bullet, the AppState
   section, and the sheet section, each naming its pin.

## Done
