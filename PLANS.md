# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The invariants corpus pins every behavior to tests by name, but nothing verifies the cited tests still exist: `swift test` never fails when a cited test file is renamed, moved, or deleted, or when a cited test function is renamed, leaving `docs/invariants*.md` silently stranding its guarantees — the clean role already had to repoint 4 stale test references by hand after the PadSessionTests/AppStateRecordTests split (PLANS-DONE.md's test-split entry), and the corpus carries 144 backtick-quoted `Tests/…swift` path citations across 49 distinct files plus 503 backtick-quoted `test*` symbol citations, all resolving today (verified 2026-12-11: every cited path exists on disk; the only two `test*`-prefixed tokens that are not functions are `testSweepEnded` and `testSweepInterval`, which resolve as `let`s in `AccessibilityAnnouncer.swift` and `AppState.swift`) — pin the citations the way the repo already pins its other prose guarantees (zero-baggage dependencies, the PLAN.md §6 architecture tree, the pbxproj wiring, the generator assets) (planned 2026-12-11 by the plan role)

**Goal.** A rename, move, or deletion of any test file or test function that `docs/invariants*.md` cites fails `swift test` with a message naming the invariants file, the line, and the dead citation — the docs' test pins stop being able to rot silently. The corpus is the repo's guarantee record ("Pinned by:" appears 128 times across the four invariants files); `InvariantsIndexTests` already pins the index, section ownership, and the 700-line cap, but nothing checks that what the corpus cites still exists.

**Approach.** One new test file, `Tests/DrumPadAppTests/InvariantCitationTests.swift` (under the 700-line `TestTreePolicyTests` cap; follows the `RepoRootTestSupport.swift` `repoRoot`/loader precedent and the `FileManager.contentsOfDirectory` enumeration `InvariantsIndexTests` uses for `docs/invariants*.md`). Two citation scans, each with its parser unit-tested against inline sample strings:

- **Path citations** — every backtick-quoted token starting with `Tests/` and ending in `.swift` must exist on disk relative to `repoRoot`. Failure message: the invariants file, line number, and the missing path.
- **Symbol citations** — every backtick-quoted token matching `test[A-Z][A-Za-z0-9]*` must be defined somewhere under `Sources/` or `Tests/` as `func <name>(`, `let <name>`, or `var <name>` (substring scan of file contents, the manifest-tests' pattern). The `let`/`var` arm keeps today's two non-function citations green (`testSweepEnded`, `testSweepInterval`) while still failing when a renamed test function's citation goes stale.
- **Anti-vacuity** — the test fails if the path-citation scan finds zero citations, so a broken parser cannot pass silently; it prints the counts it saw.

The plan touches **no file under `docs/`**: main's tip currently carries one known-red test from the open BUGS.md cap entry (`docs/invariants-appstate.md` at 702 lines vs the 700 cap, bugfix lane), and staying out of that file keeps this change independent of it.

**Files touched.**
- `Tests/DrumPadAppTests/InvariantCitationTests.swift` (new; no other file changes).

**Acceptance criteria.**
- The test file exists, runs under `swift test`, and passes on the current tree: every cited `Tests/…swift` path resolves and every cited `test[A-Z]…` token resolves to a `func`/`let`/`var` definition (the implementer re-verifies both facts with the same two shell scans at implementation time — the counts above were verified 2026-12-11 and may have moved).
- A dead citation fails loudly: the parser unit tests (inline samples, no docs edits) include a missing-path case and a renamed-function case, and each asserts the failure names the citation.
- The anti-vacuity assertion is present and fails on an empty-citation corpus sample.
- `TestTreePolicyTests`/`SourceSizePolicyTests` stay satisfied: the new file is a single test file under the 700-line cap.
- Pre-existing known-red: the open BUGS.md cap entry (invariants-appstate.md 702 > 700) is orthogonal — this plan edits no `docs/` file; if the cap bug is still open when implemented, verify with `swift test --filter InvariantCitationTests` plus the full suite's pre-existing-red list, and do not mark the cap failure as caused by this change.

## Done
