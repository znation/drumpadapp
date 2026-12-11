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

- Stray scratch file `new_vis.txt` committed at the repo root by the "No file changes" bugfix run 077ef087 (34 lines of AppState method names, presumably script scratch that belonged in $TMPDIR); nothing in the repo references it (found by the readme role 2026-12-11)
  Delete with `git rm new_vis.txt` — one-line cleanup, no code or docs impact; recorded here
  because tree uncleanliness is the clean role's lane and this run only reports it.

## Verified

- 2026-12-08 run (real): build + test flow exercised via `swift:6.0` Docker image (host has no Swift toolchain); fresh `git archive` of main built clean and the full suite passed with 0 failures. Scratch dir removed and verified gone.

## Fixed

### On-screen taps play no sound on iPad: launch swallows every audio failure into silence with zero signal (found by the director role 2026-12-11)

  Symptom: tapping the squares on the 4×4 grid produces no sound (user-reported
  2026-12-11, real iPad); the user expects sound by default with no controller attached.

  Reproduce: run the app on an iPad and tap any pad. Expected: the pad's kit sound plays
  and the pad flashes — the tap path is deliberately unmapped-agnostic
  (`PadSession.strike(pad:velocity:)` never gates on `isMapped`; direct strike gain is
  `PadMapper.gain(for: 127)` = 1.0 × `masterVolume`, default 1.0).

  Investigation so far (code path verified intact on main): `RootView`'s pad
  `.onTapGesture` → `AppState.strike(pad:velocity: 127)` → `PadSession.strike` →
  `playStrike` → `audio.play(pad:gain:)`. The volume default is sound: the
  fresh-launch-mutes bug (`UserDefaultsVolumeStore.load()` reading a never-stored key as
  0.0) was fixed 2026-12-09. So the silence points at the backend, not the tap logic.

  Suspected cause: `AppStateLaunch.launch`'s catch-all (Sources/DrumPadApp/AppState.swift,
  the `catch { // No audio hardware ... stay silent }`) degrades to `SilentAudio` when
  EITHER `audioSession.configureForPlayRecord()` OR `playback.start()` throws — with no
  log line, no UI signal, and no retry — so whatever fails on the user's device (session
  activation refusal, engine start failure, or an interruption before first use) leaves
  the app silent for the whole session and completely invisible: the user cannot tell a
  broken audio stack from a muted one, and no log exists to diagnose from. This
  observability hole is the defect to fix even though the device-side trigger is
  unidentified. Fix direction: (1) log the swallowed error (os.Logger, one line naming
  which stage failed and the error) in the launch catch; (2) surface the degraded state
  so it is visible — e.g. an "Audio unavailable" note in the status area or the
  grown-ups sheet, plus a retry of session-activation + engine start when the app
  returns to the foreground; (3) once the log lands, the user can report the actual
  device error and a follow-up can fix the underlying failure. Keep the change to the
  app-layer seams; `swift test` does not compile `#if os(iOS)` audio code, so pin what
  is pinnable at the seam level (fake audio-session/engine failures observable through
  the state) and note the real-run gap in the fix record.
  Fix record (2026-12-11): the observability/recovery half landed as claimed —
  `AppState.startEngine` logs each failing stage via `os.Logger`, `audioDegraded`
  flips for the status area (`RootView.degradedAudioNote`: "Audio unavailable —
  pads are silent; retrying on the next foreground return"), and
  `AppStateLaunch.sceneBecameActive` retries the audio bring-up on every
  foreground return. Pinned at the seam level per the fix direction: degraded
  flag set on a failing-session launch, `retryAudio` re-invokes the session
  seam, healthy launches never retry, and the note wording is pinned in
  `RootViewStatusTests`. The device-side trigger remains unidentified.

  **Validation gap:** real-run-needed — the seam tests prove the degraded flag,
  retry wiring, and status note, but only a real iPad run can confirm the
  actual audio failure and that foreground-return recovery silences it.
