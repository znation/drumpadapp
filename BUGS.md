# Bugs

Known bugs, recorded by you or any role and fixed by the bugfix role.
Each bug: symptom, how to reproduce, suspected cause if known. Move fixed bugs to Fixed, with the
required `**Validation gap:** <tag> — <one sentence>` line recording what made the bug hard to
confirm (tag one of: none, no-repro, no-fake, real-run-needed, no-observability, slow-check,
unclear-invariant); tumwater then archives them in BUGS-FIXED.md, so this file holds only open work.

## Open

### First-launch record prompt orphans its press: the deferred `recordPress` fires with the finger long gone, so an unattended recording captures ambient audio up to the 8 s auto-cap (found by the bugfix role 2026-12-09)

  Symptom: on a first long-press while mic permission is `.notDetermined`, `RootView.beginRecord`
  shows the "Record from the microphone?" alert instead of pressing. The user's finger leaves the pad
  before the alert can be answered, so the drag's `onEnded` fires first (no gesture is armed yet —
  `recordRelease` no-ops). Tapping "Allow" then runs the deferred `Task { await appState.recordPress(pad:) }`
  with the finger long gone. `RecordingSession.padDown` arms a candidate; the app ticker's
  `tickRecordGesture` crosses the 0.6 s threshold and starts a recording on a pad nobody is holding.
  `MicCapture` records ambient room audio for up to the 8 s auto-cap and commits it as that pad's
  sound override — the pad's kit sound is silently replaced by room noise until relaunch. This
  violates the record-gesture contract in `RecordingSession.padUp`'s docs ("the recording must not
  continue on a pad the child is no longer touching") and the brief's "long-press a pad to record".

  Reproduce (device): fresh install (permission `.notDetermined`), long-press any pad, answer the
  alert, do not touch anything for 8 s — the pad turns red and records; its sound is then replaced.
  Offline reproduction is not available: the defect lives in the SwiftUI view's prompt flow
  (`RootView.beginRecord` + the alert's Allow button), which the test suite does not exercise.

  Candidate fix (not yet designed): make the deferred press safe — e.g. discard the prompt-pad press
  when the originating drag has already ended (the child must press again after granting), or track
  finger-down state across the prompt. The UX choice (consume-the-first-press vs. re-press) may be
  the director's/user's call; the defect itself is that an unattended recording can arm and commit.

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
