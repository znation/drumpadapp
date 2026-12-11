# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The two largest test files are oversized monoliths: `PadSessionTests.swift` (1723 lines, 75 test functions, 25 test MARK sections) and `AppStateRecordTests.swift` (1640 lines, 57 test functions, 20 MARK sections) each violate the "small enough to read in one sitting" principle and are 2.3× the 700-line cap the project pins for `docs/invariants*.md` (`InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap`) — the Sources side already has a split planned (the AppState.swift extension-file split, queued separately), but nothing covers the test tree, and `docs/invariants*.md` cites both filenames 48 times by path (26× in invariants-padsession.md alone, plus bare `(PadSessionTests.swift)` forms), so a move that leaves citations stale silently breaks the docs' test pins — the clean role had to repoint 4 such references by hand after the docs split (d620fbe) (planned 2026-12-11 by the plan role)

**Goal.** Bring the Tests tree under the same read-in-one-sitting bar as the rest of the repo:
split each oversized test file into themed test classes over a shared fixture-support file,
repoint every doc citation to the new homes, and pin both invariants (per-file line cap, citation
freshness) with one new test file so the split cannot rot.

Touches only `Tests/` and `docs/` — fully independent of the queued AppState.swift Sources split
(no file overlap; that plan's `SourceSizePolicyTests` pins `Sources/`, this one pins `Tests/`).

**Approach.**

1. New `Tests/DrumPadCoreTests/PadSessionTestSupport.swift` (the `AppStateTestSupport.swift`
   pattern): move the file's private fixtures here as internal declarations — `Clock` (verified
   the only `Clock` in DrumPadCoreTests), the `endpoint`/`endpointB` `MIDIEndpointInfo` lets,
   and the helpers `makeSession`, `autoMap`, `autoMapMergedFallback`, `makeMappedSession`,
   `armRecordingOnPad3`, `assertOutcomesEqual`, `assertSilentUnmappedStrikes`,
   `assertEmptyBuffer`, `assertInitThrowsSampleRateOutOfRange` (verified none of these names is
   declared elsewhere in the target). Free functions/classes, no XCTestCase.
2. Split `PadSessionTests.swift`'s test sections into seven themed `final class …: XCTestCase`
   files, methods moved verbatim (counts verified 2026-12-11, sum 75):
   - `PadSessionStrikeTests.swift` — Zero-config flow (2), Releases and unmapped notes (1),
     Direct pad strike (1), Garbage discovery stream (3), Live-endpoint strike gate (3) = 10
   - `PadSessionFlashTests.swift` — soundless flash seam (4), Flash expiry (1) = 5
   - `PadSessionEndpointTests.swift` — Multi-port (4), Endpoint lifecycle (6), Disconnect panic (3) = 13
   - `PadSessionRecordTests.swift` — Record-gesture integration (6), applyRecordingOverride/
     recordingPad (4), Record gesture release (2), resetOverrides (1), recordedPads (3),
     Record countdown read-out (1) = 17
   - `PadSessionRemapTests.swift` — Remap persistence (3), Clear remap (5), Bank-switch re-arm (4),
     Stale-remap read-out (4) = 16
   - `PadSessionVolumeTests.swift` — Master volume (6) = 6
   - `PadSessionVoiceTests.swift` — VoicePool construction failure (5), VoicePool.hasOverride (1),
     Outcome reflects session override (1), Voice-buffer seam (1) = 8
3. New `Tests/DrumPadAppTests/AppStateRecordTestSupport.swift`: move the record-private fixtures
   here as internal — `FakeMic`, `FakePermission`, `GatedThrowingFakeMic`, `RecordKit`, `makeKit`,
   `longPress`, `releasePastMinimumDuration`, `armPad3PastFloor`, `suspendGatedRelease`,
   `assertLostCaptureEndsWithoutCommit`, `assertFreshGestureArmsAndCommits`. `GatedThrowingFakeMic`
   stays distinct from `AppStateTestSupport.swift`'s `GatedFakeMic` (it throws after the gate
   opens; that one returns `stopResult`) — do not merge the two.
4. Split `AppStateRecordTests.swift`'s 20 sections into three themed files:
   - `AppStateRecordGestureTests.swift` — Arm + manual stop with commit, Accidental
     micro-recording discarded, Release before threshold, Background abort, Abort announcements,
     Refusal while learn mode armed, Auto-cap (7 sections)
   - `AppStateRecordCaptureTests.swift` — Capture-start failure, Nil capture result, Capture
     finalization failure reported, Non-blocking capture finalization, Invalid capture buffer,
     Real capture backend shape (6 sections)
   - `AppStateRecordStateTests.swift` — Audition on commit, Audio seam default, Permission gates,
     Restore pad sounds, Recorded-pads mirror + Recordings-section wording, Countdown read-out
     mirror, Record gesture mutes playback (7 sections)
5. Delete both original files once every method has moved out.
6. Repoint every citation: each `…(Tests/…/PadSessionTests.swift)` / `…AppStateRecordTests.swift`
   in `docs/invariants-padsession.md` (30), `docs/invariants-appstate.md` (11, including the three
   bare `(PadSessionTests.swift)` / `(AppStateRecordTests.swift)` forms),
   `docs/invariants-app-layer.md` (3), and `docs/invariants.md` (4) names the file that now holds
   the test it cites. Edits stay line-count-neutral (path swaps, no reflow) so no invariants file
   crosses the 700-line cap — invariants-appstate.md sits at ~677.
7. Update the two stale comments that name the old files: `AppStateTestSupport.swift`'s header
   consumer list and `AppStateStrikeTests.swift`'s "pinned by PadSessionTests" line.
8. New `Tests/DrumPadAppTests/TestTreePolicyTests.swift` (mirrors `InvariantsIndexTests`; uses
   `repoRoot`/`readRepoText` from `RepoRootTestSupport.swift`):
   - `testEveryTestsFileStaysUnderTheLineCap` — every `Tests/**/*.swift` file is under 700 lines.
   - `testEveryCitedTestsFileExists` — every token in `docs/invariants*.md` matching
     `[A-Za-z0-9_+]+Tests\.swift` (covers both the full-path and bare-name citation forms)
     names a file that exists under `Tests/` (recursive search by base name); the failure
     message quotes the doc file, the line, and the missing name.

No `Sources/` changes. `Package.swift` needs no edit — both test targets are directory-based.

**Files touched.** New: `Tests/DrumPadCoreTests/PadSessionTestSupport.swift`, the seven
`PadSession*Tests.swift` files, `Tests/DrumPadAppTests/AppStateRecordTestSupport.swift`, the three
`AppStateRecord*Tests.swift` files, `Tests/DrumPadAppTests/TestTreePolicyTests.swift`.
Deleted: `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`. Edited: `docs/invariants-padsession.md`,
`docs/invariants-appstate.md`, `docs/invariants-app-layer.md`, `docs/invariants.md`,
`Tests/DrumPadAppTests/AppStateTestSupport.swift` (header comment),
`Tests/DrumPadAppTests/AppStateStrikeTests.swift` (comment).

**Acceptance criteria.**

1. `swift test` passes, and the sorted inventory of `func test…` names under `Tests/` is
   identical before and after the split — captured with
   `grep -rhoE 'func test[A-Za-z0-9_]+' Tests | sort` before the move and compared after:
   no test lost, renamed, or duplicated. (Pre-split counts verified 2026-12-11: 75 in
   PadSessionTests.swift, 57 in AppStateRecordTests.swift.)
2. `TestTreePolicyTests.testEveryTestsFileStaysUnderTheLineCap` passes: no file under `Tests/`
   exceeds 700 lines — the 1723- and 1640-line violators are gone, and a deliberately bloated
   test file would fail the suite.
3. `TestTreePolicyTests.testEveryCitedTestsFileExists` passes, and no citation in
   `docs/invariants*.md` names `PadSessionTests.swift` or `AppStateRecordTests.swift` after the
   split (both files are deleted, so a stale citation fails the test, not just review).
4. Pure relocation: a reviewer diffing any moved test method against its pre-split body finds it
   identical apart from fixture-visibility changes (`private` → internal in the support files) —
   no assertion, helper, or fixture logic altered.
5. Each shared fixture is declared exactly once: `grep -rn 'func makeKit\|struct RecordKit\|class FakeMic\|func makeSession\|func autoMap' Tests` shows one declaration site each, in a support file.
6. `InvariantsIndexTests` stays green — the citation edits are line-neutral, so no
   `docs/invariants*.md` file crosses the 700-line cap.



## Done
