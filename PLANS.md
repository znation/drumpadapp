# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Audition a committed recording: the pad plays its new sound once at commit (planned 2026-12-10 by the plan role)

**Goal.** PLAN.md §8: "the new sound plays immediately from that pad," and §12 criterion 4: release → "that pad plays the recording." Today a successful commit only swaps the pad's buffer (`PadAudio.replace`); nothing sounds until the pad is struck again, so neither the child nor the grown-up gets confirmation that the recording took. Play the committed buffer once, immediately, at commit time — an audition — so the record gesture ends with audible confirmation.

**Approach.** In `AppState.init`, the `recording.onOverrideCommit` closure (Sources/DrumPadApp/AppState.swift) currently does `audio.replace(pad:samples:)` then `sync()`. After the replace lands (so the swapped buffer is what schedules), add one `audio.play(pad: pad, gain: masterVolume)` — full-scale gain scaled by the session's master volume, the strike-equivalent level at velocity 127 (`PadMapper.gain(for: 127)` is 1.0, so `masterVolume` alone is the right gain). Sound only: no haptics, no flash — one theme. `SilentAudio.play` is a no-op, so tests and previews are unaffected; `AudioPlayback.replace` swaps `pcmBuffers[pad]` before `play` schedules it, so the audition plays the new sound. Every commit path funnels through this one closure — manual release, the 8 s auto-cap, and a late commit that lands while a newer recording is armed on another pad — so all three audition exactly once.

**Files touched.** Sources/DrumPadApp/AppState.swift, Tests/DrumPadAppTests/AppStateRecordTests.swift, docs/invariants.md (PadSession record integration section).

**Acceptance criteria.**

1. After arm → threshold → release with a fake mic returning samples, `RecordingAudio.calls` holds exactly one entry: `(pad: 3, gain: masterVolume)` — the committed pad auditions once at the session volume, in addition to its one `replaceCalls` entry. Pinned as a new test in AppStateRecordTests (e.g. `testCommitAuditionsTheRecordedSoundOnce`).
2. The same single audition happens on the 8 s auto-cap path and on the late-commit path (a commit that lands while a newer recording is armed on another pad auditions the committed pad, not the recording pad); the existing auto-cap and late-commit tests keep passing with the added assertion.
3. No audition on any path that does not commit: release before the 0.6 s threshold, abort (background/foreground), capture-start failure, nil capture result, denied permission — `RecordingAudio.calls` stays empty. The existing non-commit tests already pin `replaceCalls.isEmpty`; this entry adds a `calls.isEmpty` assertion to each of them (the one existing `calls.isEmpty` assertion, in `testAbortOnIdleSessionIsANoOp`, keeps passing unchanged).
4. With master volume 0.5, the audition's gain is 0.5; the audition fires after `replace`, so the played samples are the committed (peak-normalized) buffer, not the kit default.
5. `swift build` and `swift test` pass; docs/invariants.md updated in the same commit: the record-integration section states a successful commit auditions the pad once at master volume, naming the pinning test.

## Done
