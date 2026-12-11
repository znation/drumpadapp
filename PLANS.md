# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Correct the stale all-release-stream "Known gap" note in docs/invariants.md and pin the real behavior with a store-level test (planned 2026-12-11 by the plan role)

**Goal.** The PadSession section of `docs/invariants.md` (the bullet pinned by
`testZeroConfigFlow`, `testReleaseOnlyStreamDoesNotCompleteMapping`,
`storeIgnoresReleasesTowardQualificationCount`, and `collectorIgnoresVelocityZeroReleases`)
ends with: "Known gap: an all-release stream never creates the endpoint's collector at
all, so the collector-level guard cannot bind it; the mapper's own velocity-0 guard
(`testReleaseEventsDoNotCountTowardAutoMap`) is the backstop." That sentence misdescribes
the shipped code. `EndpointNoteStore.observe(_:from:)`
(Sources/DrumPadCore/DiscoveryState.swift) creates and appends a `NoteCollector` for an
endpoint id on its first event regardless of velocity — the collector then ignores the
release inside `NoteCollector.observe` — so an all-release stream DOES create an empty
collector, and the collector-level velocity-0 guard does bind it. The gap note predates
the current store behavior and would send a future reader (or role) looking for a
protection that already exists, or "fixing" behavior that is already correct.

**Approach.**

1. `docs/invariants.md`, PadSession section: replace the "Known gap" sentence with an
   accurate statement of the shipped behavior: an all-release stream creates an empty
   collector for the endpoint (`EndpointNoteStore.observe` creates the collector on the
   first event of any kind), the collector's velocity-0 guard keeps its note set empty,
   so the stream can never complete the auto-map or cross `PortSelector`'s 16-distinct-note
   qualification; the mapper's velocity-0 guard remains a second line of defense.
   Keep the existing pin list and add the new test's name to it.
2. `Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift`: add one test
   (e.g. `releaseOnlyStreamCreatesEmptyCollectorThatNeverQualifies`) that observes 16
   distinct velocity-0 events from one endpoint and pins: the store holds exactly one
   collector (`collectorCount == 1`), that collector's `connection().notes` is empty,
   and `PortSelector.select(from: store.connections())` yields no qualifying connection
   (merged fallback over the single empty connection — `select` returns all connections
   when none qualifies, so the selection holds the empty-note connection and it can
   never route a strike). Derive expectations from the contract (empty note set ⇒ no
   qualification), not from running the code.

**Files touched.** `docs/invariants.md`, `Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift`.

**Acceptance criteria.**

1. `docs/invariants.md` no longer claims an all-release stream fails to create a
collector; the corrected bullet states the collector is created empty and the
collector-level guard binds it, and names the new test among its pins.
2. The new test passes: after 16 distinct velocity-0 events from one endpoint,
   `collectorCount == 1`, the connection's notes are empty, and no endpoint qualifies
   under `PortSelector.select`.
3. A plausible bug the test would catch: if `EndpointNoteStore.observe` were changed to
   skip collector creation for velocity-0 events, `collectorCount == 1` fails;
   if the collector's velocity guard were removed, the notes would be non-empty and
   qualification would flip — both fail the test.
4. `swift build` succeeds and the full test suite passes; no production code changes.

## Done
