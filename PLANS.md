# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A child's strike fights the diagnostic: an in-flight "Test all pads" sweep keeps sounding and flashing after the grid is actually being played — the sweep's Task is cancelled by `toggleTestSweep`/`stopTestSweep`, sheet dismissal, backgrounding (`DrumPadApp`'s phase check), and the record press (`AppState.recordPress` calls `stopTestSweep()` before pressing), but a hardware strike (`AppState.feed(note:velocity:)` → `routeStrike`) and an on-screen tap (`AppState.strike(pad:velocity:)`) never touch `testSweepTask` — so while the grown-up's diagnostic cycles all 16 pads, a child's strike plays its own sound yet the sweep keeps firing kit sounds and flashing pads the child never struck, competing with the brief's whole product (strike → sound → matching flash); the two merged "ends an in-flight sweep" plans (record press, backgrounding) established the pattern and strike is the one play path still missing it (planned 2026-12-11 by the plan role)

**Goal.** Any strike — hardware note or on-screen tap — ends an in-flight "Test all pads" sweep, so live play always wins over the grown-ups diagnostic.

**Approach.** In `Sources/DrumPadApp/AppState.swift`, call the existing `stopTestSweep()` at the top of `feed(note:velocity:)` and `strike(pad:velocity:)` — it is idempotent and a no-op when idle, the same call `recordPress` already makes. The sweep's existing `defer` in `runTestSweep` clears `isTestSweeping` and announces `testSweepEnded`, so no new announcement wording is needed; cancellation lands between pads (the loop's existing `Task.isCancelled` check), never mid-sequence, and the ending strike still plays and flashes its own pad through the normal `playStrike` path. `runTestSweep`, `toggleTestSweep`, and `GrownUpsSheet` are untouched.

**Files touched.**
- `Sources/DrumPadApp/AppState.swift` — one `stopTestSweep()` call at the top of each of `feed(note:velocity:)` and `strike(pad:velocity:)`.
- `Tests/DrumPadAppTests/AppStateTestSweepTests.swift` — two new tests mirroring the existing `testRecordPressEndsAnInFlightSweep` pattern.
- `docs/invariants.md` — extend the AppState bullet that pins `testRecordPressEndsAnInFlightSweep` with the strike-ends-sweep guarantee and the new test names.

**Acceptance criteria.**
1. Given a sweep in flight at any test interval, a hardware strike through `feed(note:velocity:)` on a mapped note ends it: `isTestSweeping` is false and no further sweep pad sounds or flashes beyond the one already in progress (new store/app-level test).
2. Given a sweep in flight, an on-screen tap through `strike(pad:velocity:)` ends it the same way (new test).
3. The strike that ended the sweep still plays its own sound and flashes its own pad, and VoiceOver receives the existing `testSweepEnded` announcement — no new announcement wording ships.
4. With no sweep in flight, `feed` and `strike` behave exactly as before (`stopTestSweep()` is a no-op when idle).
5. `swift build` and `swift test` pass, and `docs/invariants.md` names the new pinning tests.

## Done
