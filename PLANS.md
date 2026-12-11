# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Refuse a record gesture that starts while remap learn mode is armed (planned 2026-12-10 by the plan role)

**Goal.** Remap learn mode (`AppState.startLearning(pad:)`, `learningPad != nil`)
and the record gesture are independent today: `AppState.recordPress(pad:)`
has no `learningPad` guard, and `RootView`'s pad drag still routes its long
press through `recordPress` while learn mode is armed (the retarget branch
only changes the tap path). A parent who arms "Start remap", forgets it is
armed, and then long-presses a pad gets a live mic recording instead of the
bind/strike their mental model expects — and the same press consumes the
session's single record-gesture slot. The record press must be refused while
learn mode is armed.

**Approach.** One guard, no new files:

1. `Sources/DrumPadApp/AppState.swift` — in `recordPress(pad:)`, return
   early when `learningPad != nil` (same no-op shape as the existing
   `guard permission.status == .granted` line): the record gesture never
   starts, `RecordingGesture.press` is not reached, and no candidate,
   capture, or mic activity occurs. Learn mode stays armed and the pad
   remains retargetable by taps. `recordRelease()` and `tickRecordGesture()`
   are unchanged — with no gesture ever started they are no-ops anyway.
2. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — new test on the
   existing `RecordKit`/`FakeMic` harness.
3. `docs/invariants.md` — in the remap "learn" mode bullet (AppState
   section), pin the refusal and name the new test.

**Files touched.** `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a discovered session with learn mode armed
   (`startLearning(pad: 4)`, so `learningPad == 4`), a long-press on pad 3
   (`await state.recordPress(pad: 3)` followed by `tickRecordGesture()` past
   the 0.6 s threshold): `recordingPad` stays nil, the fake mic's `startCalls`
   stays 0 and `stopCalls` stays 0, `RecordingAudio.replaceCalls` stays empty,
   and `learningPad` is still 4 — the gesture was refused, learn mode is
   untouched.
2. Given the same state, `await state.recordRelease()` and
   `await state.tickRecordGesture()` are no-ops (no mic calls, no mirror
   change), and a later strike still binds normally: `feed(note: 40,
   velocity: 100)` returns nil, `learningPad` clears, and the fake
   `RemapStore` received a `save`.
3. With learn mode NOT armed, the record lifecycle is unchanged: the existing
   `AppStateRecordTests` arm/commit tests pass untouched.
4. `swift build` passes and `docs/invariants.md`'s learn-mode bullet names
   the new test.

**Out of scope.** RootView tap-vs-long-press routing (the guard at the
`AppState` seam covers every caller), audio-session interaction, and any GrownUpsSheet
changes — learn mode's UI stays as is.

## Done
