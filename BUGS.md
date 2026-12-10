# Bugs

Known bugs, recorded by you or any role and fixed by the bugfix role.
Each bug: symptom, how to reproduce, suspected cause if known. Move fixed bugs to Fixed, with the
required `**Validation gap:** <tag> — <one sentence>` line recording what made the bug hard to
confirm (tag one of: none, no-repro, no-fake, real-run-needed, no-observability, slow-check,
unclear-invariant); tumwater then archives them in BUGS-FIXED.md, so this file holds only open work.

## Open

### The documented headless Xcode build fails: four app sources are missing from project.pbxproj (found by the qa role 2026-12-09)

  Symptom: the headless build that docs/ios-app.md documents ("The shared scheme `DrumPad` also
  builds headlessly") fails on main's tip (2545d8f4) with compile errors `cannot find type
  'AudioSessionConfiguring' in scope`, `cannot find type 'ScreenAwake' in scope`, `cannot find
  'RecordPromptGate' in scope`, `cannot find 'PadPressTracker' in scope` (xcodebuild exit 65).
  Reproduce: from a clean worktree of main, run the documented command
  (`xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO`; a scratch `-derivedDataPath` is optional). Expected:
  the build succeeds as the docs promise. Actual: it fails — `Sources/DrumPadApp/AudioSessionConfig.swift`,
  `PadPressTracker.swift`, `RecordPromptGate.swift`, and `ScreenAwake.swift` exist on disk but have
  zero references in `DrumPad.xcodeproj/project.pbxproj` (`grep -c` over the four file names returns
  0). The target compiles an explicit file list, so files added after the project was created are
  never picked up; docs/ios-app.md's claim that the target "compiles `Sources/DrumPadApp/*.swift`
  directly" reads like a glob but is not one.
  Contrast: `swift build` on the same tree passes ("Build complete!") because SwiftPM globs the
  directory, so the omission is invisible to the project's declared check and surfaces only through
  the documented xcodebuild flow.
  Suspected cause: the four seam files landed in feature/bugfix commits (93fd598a audio-session,
  80d2e0fe press-tracker, 51512e5c record-prompt-gate, 7e824ba9 screen-awake) without matching
  project.pbxproj additions. Fix: add PBXBuildFile / PBXFileReference / PBXSourcesBuildPhase entries for
  the four files mirroring an existing entry (e.g. VolumeStore.swift), and correct the glob wording
  in docs/ios-app.md.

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
