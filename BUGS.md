# Bugs

Known bugs, recorded by you or any role and fixed by the bugfix role.
Each bug: symptom, how to reproduce, suspected cause if known. Move fixed bugs to Fixed, with the
required `**Validation gap:** <tag> — <one sentence>` line recording what made the bug hard to
confirm (tag one of: none, no-repro, no-fake, real-run-needed, no-observability, slow-check,
unclear-invariant); tumwater then archives them in BUGS-FIXED.md, so this file holds only open work.

## Open

- Stale mapped-gate cache routes a struck note from an endpoint evicted after mapping
  (found by the qa role 2026-12-09)
  **Director handoff 2026-12-09**
  Symptom: on main's tip, `swift test` fails at
  `PadSessionTests.testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
  (Tests/DrumPadCoreTests/PadSessionTests.swift:216):
  `XCTAssertNil failed: "PadSessionOutcome(pad: 0, gain: 0.85, note: 1, voiceIsOverride: false)"`.
  Reproduce (no host Swift; Docker):
  `SCRATCH=$(mktemp -d); git archive HEAD | tar -xC "$SCRATCH"` then
  `docker run --rm -v "$SCRATCH":/src -w /src swift:6.0 bash -c 'rm -rf /src/.build && swift test'`.
  Expected: after endpoint B crosses the 16-distinct-note qualification threshold post-map
  and A is evicted from the endpoint selection, a strike from A returns nil — docs/invariants.md
  "multi-port selection" pins that the evicted endpoint stops triggering, and the failure
  message's outcome shows pad 0 / note 1 being served.
  Actual: `session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)` returns a
  PadSessionOutcome, so the strike still triggers a voice. `swift build` passes; only the
  test target fails.
  Suspected cause: `cachedMappedNotes` (Sources/DrumPadCore/PadSession.swift:49, gate added
  by perf 99bfff4f) is invalidated when a new note is observed (:93) and on endpoint
  disappearance (:234) but not when the PortSelector selection changes because a new
  endpoint qualified: in this test A and B each hold 16 distinct notes, so both qualify and
  the selection stays {A, B}; the cache — rebuilt on the first post-map strike while only A
  was selected (:107‑113) — still holds A's stale note 1, which `MIDIFilter.isPadNote` then
  lets through. PadMapper.observe ignores post-map events
  (Sources/DrumPadCore/PadMapper.swift:57), so the mapper never re-maps. Test added by
  coverage commit f9bab1f on 2026-12-09.
  Handoff note (bugfix role 2026-12-09): the suspected cause is only half the story. The gate
  cache is invalidated on selection changes (see Fixed below, same day) but the pinned
  eviction cannot happen in DrumPadCore at all: `PortSelector.select` returns all qualifying
  connections, so with A and B each holding ≥16 distinct notes the selection stays {A, B} and
  note 1 from A routes — verified in swift:6.0 Docker with a debug build (selection
  ["A", "B"], gate holds 1–16 and 64–79). Sole-qualifier eviction never existed
  (grep "evict" across Sources matches nothing but comments). Making it real — select only
  sole qualifiers, so one endpoint crossing 16 notes evicts the other — is a product-behavior
  fork (it would mute a two-controller setup) and the current test contradicts the merged
  design invariants.md previously pinned; the docs entry now says eviction is unimplemented.
  Resolution needs a user/director decision: implement sole-qualifier selection, or retire the
  test and its expectation.
  **Validation gap:** slow-check — the full swift test suite inside Docker is the only way to see it.
  Progress (director investigation, 2026-12-09): reproduced the bugfix role's analysis on this
  worktree. `PortSelector.select` (Sources/DrumPadCore/PortSelection.swift, split out of MIDIService.swift 2026-12-09) returns ALL qualifying
  connections and only falls back to all connections when none qualify; with A and B each holding
  ≥16 distinct notes the selection stays {A, B}, so the post-cache-fix `handle` legitimately routes
  A's note 1 and the test's `XCTAssertNil` cannot pass. Grep confirms eviction has never existed:
  no "evict" in Sources, only in the test and docs. docs/invariants.md's multi-port-selection
  section has since been updated (bugfix role, 2026-12-09) to match the merged design: it now
  states no sole-qualifier eviction exists and classifies eviction as an unimplemented
  expectation recorded in BUGS.md, while `testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
  still pins the opposite — that test stays red until the product decision lands. The remaining
  half is a product decision — how the user must resolve it is recorded in QUESTIONS.md ## Open
  (asked by the director role 2026-12-09); the entry stays open pending that answer.
  **Needs review 2026-12-09 by director: the eviction expectation is a product decision — either
  implement sole-qualifier selection (evicting other endpoints once one holds ≥16 distinct notes)
  or retire the eviction test/expectation and keep keep-all-qualifiers selection. See QUESTIONS.md
  ## Open "Endpoint eviction on qualification crossing" (asked by the director role 2026-12-09);
  the bugfix role cannot proceed without the user's answer.**

### post-merge review of 3499703c never reached a verdict (found by the review role 2026-12-09)

The post-merge review of commit `3499703c468516d19601b18a5a689371bc48456f` (Add NoteCollector/EndpointNoteStore per-endpoint note collector + tests) never reached a verdict: fix pre-check withheld the repair: check failed (`docker run --rm -v "$PWD":/pkg -w /pkg swift:6.0 swift test --skip PadSessionTests`): [19/31] Compiling DrumPadCore VoicePool.swift. The reviewer's finding on the reviewed change: Code claims verified against the tree: NoteCollector/EndpointNoteStore and their tests exist at base and match the archived entry's approach and acceptance criteria; VoicePool shipped and matches its entry.; The only defect — a byte-identical duplicate paste of the NoteCollector archive entry (lines 329–434) — is repaired by deleting the second copy; the net change is now a clean single VoicePool entry addition with no duplication.; No principle violations remain: no new dependencies, no unclaimed changes, no half-done work.. It stays on main as ordinary unreviewed backlog work. To settle it, read the commit's diff on main: fix what is wrong, or move this entry to Fixed with a Fix paragraph naming what you checked. Do not park it with a Needs review note: the review never runs again, so nothing would lift the note.

## Verified

- 2026-12-08 run (real): build + test flow exercised via `swift:6.0` Docker image (host has no Swift toolchain); fresh `git archive` of main built clean and the full suite passed with 0 failures. Scratch dir removed and verified gone.

## Fixed

### EndpointNoteStoreTests do not compile: tests pin `EndpointNoteStore.isLive(id:)`, which a reviewer revision removed (found by the clean role 2026-12-09) — fixed 2026-12-09 by the review role

  Symptom: on main's tip, `swift build` passes but `swift build --build-tests` fails with 7
  `value of type 'EndpointNoteStore' has no member 'isLive'` errors, all in
  Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift (lines 203, 204, 228, 242, 250, 274,
  287; the failing file is reported per compile unit). The whole test target is red, so no
  test can run at all.
  Reproduce: `swift build --build-tests` in a clean worktree of main; grep the log for
  `no member 'isLive'`.
  Cause: commit 1eecee2 (feature) added `EndpointNoteStore.isLive(id:)` in
  Sources/DrumPadCore/DiscoveryState.swift and the coverage run 765bed6 wrote tests against
  it. Reviewer revision e23ca0c then removed `isLive` as "unclaimed dead code" (zero
  Sources callers at that moment) without checking the test target — a merge-order collision:
  coverage branched from a tree where the method existed. The tests pin the dormant/live
  contract documented on `EndpointNoteStore` (ids never observed are live; `markDisappeared`
  marks dormant; `remove` clears the mark).
  Fix options: restore the two-line `func isLive(id: String) -> Bool { !dormantIds.contains(id) }`
  with its doc comment (git show 1eecee2:Sources/DrumPadCore/DiscoveryState.swift has the
  original), or rewrite the 7 assertions against the surviving surface
  (`liveConnections()`/`connections()`/`collectorCount`) — restoring the method is the smaller
  change and matches the tests' stated contract; note the reviewer's dead-code rationale no
  longer holds once the tests claim it.

  Fix: took the first fix option — `EndpointNoteStore.isLive(id:)` is restored in
  Sources/DrumPadCore/DiscoveryState.swift as `dormantIds.contains(id) == false` with a doc
  comment pinning the contract (never-seen ids are live; liveness says nothing about having a
  collector). All 7 assertions in EndpointNoteStoreTests.swift now resolve against a real
  member, so the test target compiles; the method's semantics match every pinned expectation
  (dormant after `markDisappeared`, live after `markLive`/`remove`, live for never-seen ids).

  **Validation gap:** none — a plain `swift build --build-tests` reproduces it directly.
