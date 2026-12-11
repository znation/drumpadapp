# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Sync the brief docs' permission line to the shipped two-key permission surface (planned 2026-12-11 by the plan role)

**Goal.** The shipped app declares two usage-description keys — `NSMicrophoneUsageDescription`
and `NSBluetoothAlwaysUsageDescription` (merged 2026-12-11, BUGS-FIXED.md; pinned by
`ShippingManifestTests.testPermissionUsageDescriptionKeysPinned`) — but two checked-in brief
docs still describe the permission surface as mic-only:

- `BRIEF.md`, Constraints bullet: "Microphone is the only permission."
- `PLAN.md` §12 acceptance criterion 6: "the only permission is Microphone."

The user answered the recorded question (QUESTIONS.md, "Answered 2026-12-11"): Option 1 —
amend the brief to "Microphone and Bluetooth are the only permissions". This plan lands that
wording in the two role-owned files.

**Approach.** Two one-line doc edits; no code, tests, plists, or project changes:

1. `BRIEF.md` Constraints privacy bullet: replace "Microphone is the only permission" with
   "Microphone and Bluetooth are the only permissions" (the exact wording the recorded
   recommendation proposed and the user accepted).
2. `PLAN.md` §12 criterion 6: "the only permission is Microphone" → "the only permissions are
   Microphone and Bluetooth", keeping "Data Not Collected" — BLE MIDI is local discovery, so
   the privacy label is unaffected (as the question's context recorded).

Explicitly out of scope: the README.md brief block (between the `tumwater:prompt` markers) is
a user-side edit — the user holds it; do not touch it. `docs/ios-app.md` already describes both
usage strings accurately. `docs/invariants.md` already records the approved widening. Do not
re-ask the question in QUESTIONS.md.

**Files touched.** `BRIEF.md`, `PLAN.md`.

**Acceptance criteria.**

1. `BRIEF.md` states Microphone and Bluetooth are the only permissions, and no sentence in
   `BRIEF.md` or `PLAN.md` claims Microphone is the only permission (grep for
   "only permission" outside README.md's brief block, QUESTIONS.md history, and the
   `docs/invariants.md` widening note returns nothing stale).
2. `PLAN.md` §12 criterion 6 still reads "Data Not Collected" and names both permissions; the
   two names match the `*UsageDescription` keys `DrumPad/Info.plist` declares and
   `testPermissionUsageDescriptionKeysPinned` pins.
3. README.md, docs/, Sources/, Tests/, and both plists are unchanged; `swift build` succeeds
   and the test suite passes unchanged (no test pins the brief wording — verified by grep).
4. The QUESTIONS.md entry stays in ## Answered with the user's decision; no new question is
   filed.

Note for the reviewer: this is an md-only content edit. The parked BUGS.md ## Open entry (merge
gate false-failing md-only settlements) concerns BUGS.md entry moves; if the gate flags this
change, that is the known harness-side issue, not a defect in the edit.

## Done
