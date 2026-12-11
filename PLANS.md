# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Auto-map progress: the status line counts discovered pads ("Listening for pads… 3/16") (planned 2026-12-10 by the plan role)

**Goal.** During discovery the top-bar status says only "Listening for pads…" — a grown-up setting up the SMC-PAD cannot see whether the app is hearing anything or how far auto-map is from completing (PLAN.md M3: "all 16 pads map correctly across presets/banks" is debugged by eye). Show the distinct-note count so far: "Connected — Listening for pads… 3/16".

**Approach.** `PadMapper` (Sources/DrumPadCore/PadMapper.swift) already collects `observedNotes` privately; expose a read-only `observedNoteCount` accessor (`observedNotes.count`; capped at `padCount` because `observe` ignores events once mapped). `PadSession` re-exports it publicly (`autoMapObservedCount`) — DrumPadCore hides mapper internals, so the visibility hop is part of this entry. `AppState` mirrors it through `sync()` with the existing changed-value guard (a new `@Published private(set) var autoMapObservedCount: Int`, refreshed wherever `isMapped` is refreshed). `RootView.statusText(connection:isMapped:)` gains a third parameter `observedCount: Int`; while unmapped the mapping arm becomes "Listening for pads… \(observedCount)/16" (16 = `PadMapper.padCount`, referenced, not literal); while mapped it stays "Ready" and the count is unused. `RootView`'s call site passes `appState.autoMapObservedCount`. The four exact-wording pins in `RootViewStatusTests` are updated in the same change — the new strings are the contract.

**Files touched.** Sources/DrumPadCore/PadMapper.swift, Sources/DrumPadCore/PadSession.swift, Sources/DrumPadApp/AppState.swift, Sources/DrumPadApp/RootView.swift, Tests/DrumPadCoreTests/PadMapperTests.swift, Tests/DrumPadCoreTests/PadSessionTests.swift (or the AppState test file that pins mirrors), Tests/DrumPadAppTests/RootViewStatusTests.swift, docs/invariants.md (PadMapper section + the top-bar read-out bullet in the RootView/GrownUpsSheet/DrumPadApp section).

**Acceptance criteria.**

1. `PadMapper.observedNoteCount` is 0 on a fresh mapper; after striking 3 distinct in-range notes it reads 3; a repeat of an already-observed note leaves it unchanged; an out-of-range note (16+) and a release (velocity 0) leave it unchanged; after all 16 distinct notes it reads 16 and stays 16 for later events. Pinned in PadMapperTests.
2. `PadSession.autoMapObservedCount` reports the same value as its mapper after the same strikes, and `AppState.autoMapObservedCount` mirrors it — 0 before any strike, 3 after three distinct strikes routed through the session, and unchanged (no re-publish churn) when a strike changes nothing. Pinned in the session/AppState tests.
3. `RootView.statusText(connection: .connected, isMapped: false, observedCount: 3)` is exactly "Connected — Listening for pads… 3/16"; `observedCount: 0` gives "Connected — Listening for pads… 0/16"; every mapped combination is unchanged ("Connected — Ready" / "Disconnected — Ready"); the disconnected-unmapped arm shows the count too. All exact strings pinned in RootViewStatusTests.
4. After `clearRemap()` with an empty note store, the published count returns to 0 and the status line reads "… 0/16" again (the existing clear-remap tests keep passing alongside a new assertion on the count).
5. `swift build` and `swift test` pass; docs/invariants.md updated in the same commit for both the count accessor and the new status wording.

## Done
