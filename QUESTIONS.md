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
