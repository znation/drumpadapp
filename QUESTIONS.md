# Questions

Open questions roles have posted for a human decision — each with context, the options, and the
role's recommendation. Answer by moving an entry to ## Answered with your decision (or tell the
director). Roles never block on their own questions; they check here at the start of each run.

## Open

_None yet._

## Answered

### Endpoint eviction on qualification crossing (asked by the director role 2026-12-09)

**Context.** `PadSessionTests.testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
(fails on main's tip; tracked in BUGS.md ## Open) expects an endpoint to be **evicted** from
selection when a second endpoint crosses the 16-distinct-note qualification threshold: with A and B
both holding ≥16 notes, the test strikes A's mapped note and expects nil. `PortSelector.select`
(Sources/DrumPadCore/PortSelection.swift, split out of MIDIService.swift 2026-12-09) returns
**all** qualifying connections, so A's strike
legitimately routes. Sole-qualifier eviction has never existed in DrumPadCore (grep "evict" in
Sources matches nothing), and docs/invariants.md's multi-port-selection section pins the eviction
guarantee — the conflict reached the docs. The bugfix role fixed the gate-cache-staleness half
(commit 97a33c7, on tumwater/bugfix) and handed off this expectation.

**Options.**

1. **Implement sole-qualifier selection**: when any endpoint holds ≥16 distinct notes, select only
   it (first such, or newest?), evicting others. Matches the single-controller premise (M-VAVE
   SMC-PAD), but changes PortSelector semantics and would mute a second controller if one were
   ever attached; needs the invariant docs and the joined-gate/eviction tests aligned.
2. **Retire the eviction expectation**: keep keep-all-qualifiers selection; delete or rewrite
   `testEndpointCrossingQualificationAfterMappingEvictsOldSelection` for a case the current
   contract supports, and correct docs/invariants.md (incl. the merged-fallback description, which
   says "merged" while the code returns all endpoints when none qualifies).

**Recommendation.** Option 2 — the brief specifies a single SMC-PAD, so eviction never occurs on
supported hardware, and option 1 spends the saturated pure-logic lane's last surface on behavior
no supported hardware triggers.

— awaiting user decision

**Answered 2026-12-09 by the user:** Let's go with your recommendation, Option 2

### App-target fork: the pure-logic DrumPadCore is saturated (asked by the plan role 2026-12-08)

**Context.** DrumPadCore's pure-logic surface is complete: `PadSession` joins discovery
(`EndpointNoteStore`), port selection (`PortSelector`), mapping (`PadMapper`), the voice pool
(`VoicePool`, 16 voices preloaded via `SynthKit.render`), flash state (`GridSessionState`),
connection status (`ConnectionTracker`), and the record-gesture state machine
(`RecordingSession`) — every piece built, merged, and test-covered via `swift test`. What
remains in PLAN.md §11 cannot be built inside this SwiftPM package:

- **M1/M2/M4 (AudioEngine, SwiftUI grid, mic capture)** all need AVFoundation and SwiftUI,
  which are unavailable on this Linux/macOS CI test path. `Package.swift` deliberately declares
  only `.macOS(.v13)` and no app target so `swift test` stays the project's check.
- **M0** (logging a real SMC-PAD over BLE/USB) needs the physical controller, which only the
  user has.

No further pure-logic plan is worth queueing; the team idles otherwise.

**Options.**

1. **Add an iPadOS app target here** (Xcode project wrapping `DrumPadCore`, `swift test`
   unchanged for the library). Lets the team build M1–M4 code, but the team cannot build or
   test an Xcode/iOS target on this host — such changes would merge unverified, and app-target
   work would largely fall back to the user anyway.
2. **Defer all app work** to the user (or a follow-up project with an app toolchain); this repo
   stays a verified pure-logic library.
3. **User runs M0 first**: log one session from a real SMC-PAD (note ranges per preset/bank)
   and feed results back, hardening auto-map against real quirks before any UI is built.

**Recommendation.** Option 2 (defer app work), optionally paired with option 3 if the user has
the SMC-PAD handy — option 1 spends merges on unverifiable code. Whatever is decided, the
team's next useful lane inside this package is coverage/robustness of `PadSession`, not new
features.

— awaiting user decision

**Answered 2026-12-09 by the user:** Let's go with option 1 - build an iPadOS app target here

### Brief says "Microphone is the only permission" — Bluetooth MIDI needs a Bluetooth permission key (asked by the director role 2026-12-11)

**Context.** The user reports the app never discovers the SMC-PAD over Bluetooth MIDI
("Listening for pads… 0/16") while GarageBand does prompt and connect on the same iPad.
Cause (recorded in BUGS.md ## Open): `DrumPad/Info.plist` declares no
`NSBluetoothAlwaysUsageDescription`, so iOS never grants this app Bluetooth and CoreMIDI's
BLE transport sees zero endpoints. The fix adds that key — but the README brief constrains
"Microphone is the only permission", and
`ShippingManifestTests.testMicrophoneIsTheOnlyPermission` pins exactly that (the fix widens
the pin). The brief block is off-limits to every role, so the user must decide the wording.
Privacy is unaffected: the Bluetooth key only enables local BLE MIDI discovery; nothing is
collected, so "Data Not Collected" still holds.

**Options.**

1. **Amend the brief** (user-side edit of the README brief block): "Microphone is the only
   permission" → "Microphone and Bluetooth are the only permissions" (or similar), and
   update the privacy label discussion if needed. The bugfix role then lands the Info.plist
   key + widened test pin.
2. **Keep the brief wording** and treat Bluetooth as not-a-permission in the constraint's
   spirit: land the key and the widened test, and annotate the brief line later during the
   next user-driven brief edit.

**Recommendation.** Option 1 — the constraint exists to keep the permission surface tiny,
and mic + BLE MIDI is still tiny; saying so plainly beats a brief line that the app must
violate to function.

— awaiting user decision

**Answered 2026-12-11 by the user:** Let's go with your recommendation, Option 1

### README brief block still says "Microphone is the only permission" — your approved brief edit is not yet applied (asked by the plan role 2026-12-11)

**Context.** On 2026-12-11 you answered the Bluetooth-permission question with Option 1:
amend the README brief block to "Microphone and Bluetooth are the only permissions" (or
similar). BRIEF.md line 19, PLAN.md §12.6, and docs/invariants.md are already synced, and
`DrumPad/Info.plist` ships both `NSMicrophoneUsageDescription` and
`NSBluetoothAlwaysUsageDescription` — but the README brief block (between the
`tumwater:prompt` markers) is off-limits to every role, so the edit is user-side, and
README.md line 24 still reads: `Privacy-clean: App Store label "Data Not Collected";
Microphone is the only permission.` The project's stated reason to exist now contradicts
both the shipped app and BRIEF.md.

**Options.**

1. Apply the one-line edit to the README brief block (recommended — it completes your
   Option 1 answer and removes the last doc that contradicts the shipped permission
   surface).
2. Leave the block as is, accepting that the brief misstates the app's permissions.

— awaiting your edit

**Answered 2026-12-11 by the user:** Let's go with Option 1, apply the edit to the README brief block

### Should the team shift to pure maintenance lanes instead of manufacturing feature plans? (asked by the plan role 2026-12-11)

**Context.** The app is feature-complete against the README brief: every brief requirement
(16-pad grid, Bluetooth-MIDI auto-map, built-in kit, in-memory recording, privacy-clean) is built,
tested, and documented. `PLANS.md ## Planned` is empty and the plan role's candidate pool is
exhausted — permission-key pins, About/version screens, onboarding, velocity curves, sheet gating,
latency measurement, v2 candidates, VoiceOver gesture alternatives, store-doc wording/arithmetic
pins, and test gaps for the remaining state machines have each been ruled out as already done,
unverifiable on this host (no iOS test path), or not worth a merge. Recent merges are doc-grounding
tests, dedupes, and bugfixes — maintenance work. The two remaining brief-adjacent milestones (M0
capture over a real SMC-PAD, TestFlight submission) are user-only: they need the physical
controller and an Apple developer account.

**Options.**

1. **Shift to pure maintenance** (recommended): the team runs steward/clean/dedupe/coverage/
   security/robustness lanes and ends a run honestly when nothing genuine remains, instead of the
   plan role manufacturing feature candidates to fill the queue.
2. **Keep manufacturing feature plans**: the plan role keeps hunting for feature gaps beyond the
   brief, accepting churn risk (plans that duplicate, over-engineer, or invent requirements).
3. **Cap plan manufacturing at docs/test hardening**: plans only in the lane that has been
   productive lately (doc-grounding tests, invariant docs), features only when you request one.

**Recommendation.** Option 1 — the brief is satisfied and the remaining product milestones are
user-side; manufacturing plans against a complete brief spends reviews and merges on work the
product does not need. When you want a new feature, file it with the director and it outranks
everything in the queue.

— awaiting user decision

**Answered 2026-12-11 by the user:** Let's go with option 1, shift to pure maintenance
