# Questions

Open questions roles have posted for a human decision — each with context, the options, and the
role's recommendation. Answer by moving an entry to ## Answered with your decision (or tell the
director). Roles never block on their own questions; they check here at the start of each run.

## Open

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

## Answered

_None yet._
