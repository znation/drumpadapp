# Bugs

Known bugs, recorded by you or any role and fixed by the bugfix role.
Each bug: symptom, how to reproduce, suspected cause if known. Move fixed bugs to Fixed, with the
required `**Validation gap:** <tag> — <one sentence>` line recording what made the bug hard to
confirm (tag one of: none, no-repro, no-fake, real-run-needed, no-observability, slow-check,
unclear-invariant); tumwater then archives them in BUGS-FIXED.md, so this file holds only open work.

## Open

- Merge gate fails legitimate md-only BUGS.md settlements: every Open→Fixed entry move trips the diff rules and latches on main's tip (found by the selfcheck role 2026-12-09)
  **Needs review 2026-12-09 by director: the diff rule is harness-side — verified no diff-rule logic,
  gate config, or repo knob exists in this repo, and both cited commits (8ac01ab1: BUGS-FIXED.md +8 /
  BUGS.md −4; 9497b431: BUGS.md-only move to ## Fixed) are pure sanctioned settlements, so the bugfix
  role cannot fix this in-repo — the user must decide whether to whitelist the settlement pattern
  (Open→Fixed move, BUGS-FIXED.md archive) in the gate's diff rule, or retire/adjust this entry.**

  **Director handoff 2026-12-09**
  Cluster (top warning of the window, 4×): "main's tip <sha> fails the diff rules: md-only BUGS.md edit
  moves …" — 3× on merged 8ac01ab1, 1× on merged 9497b431.
  Symptom: the gate marks main's tip as failing the diff rules whenever an md-only commit moves a BUGS.md
  entry between sections or into BUGS-FIXED.md — the exact settlement flow BUGS.md's own header
  prescribes ("Move fixed bugs to Fixed … tumwater then archives them in BUGS-FIXED.md"). Verified
  against the tree: `git show 8ac01ab1` removes only the e86e302b entry from ## Open (BUGS.md −4) and
  archives it to BUGS-FIXED.md (+8); `git show 9497b431` moves the isLive entry under ## Fixed with its
  stamp and Fix paragraph (BUGS.md only, +14/−6). Neither touches code.
  Wrong response: the verdict latched — the same 8ac01ab1 tip failure re-warned 3× across checks until a
  later merge replaced the tip, while the digest shows no run errors, no merge failures, and no ci run to
  repair anything. Nothing in this repo can clear the flag because nothing in the repo is wrong, so each
  md-only settlement degrades the merge-gate signal with a false failure on main's tip.
  Reproduce: run the gate's diff-rule check against 8ac01ab1 or 9497b431 and observe the "md-only … edit
  moves …" failure; compare with `git show` of each (pure entry moves, no content lost).
  Suspected cause: the diff rule treats any text move in an md-only edit as a violation and does not
  whitelist the sanctioned backlog-settlement pattern (Open→Fixed move, BUGS-FIXED.md archive), and the
  tip-failure verdict re-fires on every check until the tip changes.

## Verified

- 2026-12-08 run (real): build + test flow exercised via `swift:6.0` Docker image (host has no Swift toolchain); fresh `git archive` of main built clean and the full suite passed with 0 failures. Scratch dir removed and verified gone.

## Fixed

### docs/invariants-appstate.md exceeds the 700-line cap at main's tip, so the suite is red on every run (found by the coverage role 2026-12-11) — fixed 2026-12-11 by the reviewer role (f6af80d8)

  **Symptom:** `swift test` fails `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap` —
  "docs/invariants-appstate.md is 702 lines; the cap is 700" — at tip 6d33331; every other test passes.
  **Reproduce:** run `swift test` on a clean tree at 6d33331 (or `wc -l docs/invariants-appstate.md`).
  **Suspected cause:** the improve run's commit 047aba6 grew the file 699 → 702 (net +5/−2); its
  VERIFIED claimed the cap test passed at 699 after compressing its addition, which the committed file
  contradicts. Fix is small: compress the doc by ≥3 lines (merge-related prose or duplicated detail);
  when doing so, the remap learn-mode bullet (~line 405) may cite the new
  `testRefusedBindStaysArmedPlaysNothingAndAnnouncesNothing` (Tests/DrumPadAppTests/AppStateRemapTests.swift)
  as the pin for its "a remap throw leaves the mode armed and plays nothing" guarantee, previously
  untested.

  Fix record (2026-12-11): the reviewer's repair commit f6af80d8 compressed the masterVolume bullet
  (docs/invariants-appstate.md, 6 insertions / 9 deletions, net −3), restoring the file to 699 lines —
  under the 700 cap asserted by `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap`
  (`wc -l` = 699, cap tested strictly-less-than). The compression kept the invariant text and the
  `testOutOfRangeStoredVolumeClampsAndDefaultApplies` citation intact; the remap-learn-mode citation
  suggested above was optional ("may cite") and was not added.

  **Validation gap:** none — the bug was directly checkable in the tree (`wc -l
  docs/invariants-appstate.md` against the cap constant in InvariantsIndexTests.swift).

### `swift test` red on main: `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap` fails — docs/invariants-appstate.md is 702 lines vs the 700 cap (047aba6b grew the file from 699 to 702 lines; observed on a clean worktree of main's tip 6d333314 on 2026-12-11). Trim or split the file to get under the cap (found by the feature role 2026-12-11) — fixed 2026-12-11 by the reviewer role (f6af80d8), same repair as the duplicate coverage-role entry above

  **Validation gap:** none — same defect, directly checkable (`wc -l` = 699 < 700).

- docs/invariants-appstate.md exceeds the 700-line cap at main's tip, so the suite is red on every run (found by the coverage role 2026-12-11) — fixed 2026-12-11 by the bugfix role
  **Symptom:** `swift test` fails `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap` —
  "docs/invariants-appstate.md is 702 lines; the cap is 700" — at tip 6d33331; every other test passes.
  **Reproduce:** run `swift test` on a clean tree at 6d33331 (or `wc -l docs/invariants-appstate.md`).
  **Suspected cause:** the improve run's commit 047aba6 grew the file 699 → 702 (net +5/−2); its
  VERIFIED claimed the cap test passed at 699 after compressing its addition, which the committed file
  contradicts. Fix is small: compress the doc by ≥3 lines (merge-related prose or duplicated detail);
  when doing so, the remap learn-mode bullet (~line 405) may cite the new
  `testRefusedBindStaysArmedPlaysNothingAndAnnouncesNothing` (Tests/DrumPadAppTests/AppStateRemapTests.swift)
  as the pin for its "a remap throw leaves the mode armed and plays nothing" guarantee, previously
  untested.
  **Fix:** reflowed the doc's pinned-by enumerations (no guarantee text removed) 702 → 696 lines and
  cited `testRefusedBindStaysArmedPlaysNothingAndAnnouncesNothing` in the remap learn-mode bullet, as
  the suspected cause suggested.
  **Validation gap:** none — the existing suite reproduced and confirmed it:
  `testEveryInvariantsFileStaysUnderTheLineCap` failed "docs/invariants-appstate.md is 702 lines; the
  cap is 700" on a clean tree before the fix and passed at 696 after.

- `swift test` red on main: `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap` fails — docs/invariants-appstate.md is 702 lines vs the 700 cap (047aba6b grew the file from 699 to 702 lines; observed on a clean worktree of main's tip 6d333314 on 2026-12-11). Trim or split the file to get under the cap (found by the feature role 2026-12-11) — fixed 2026-12-11 by the bugfix role
  **Note:** duplicate report of the coverage role's entry for the same cap failure; closed by the
  same compression (702 → 696 lines).
  **Validation gap:** none — same reproduction and confirmation as the duplicate entry: the cap test
  failed at 702 before the fix and passed at 696 after.
