# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Invariant coverage sweep: give every subsystem not yet in `docs/invariants.md` a pinned section, each guarantee naming its pinning test (planned 2026-12-09 by the steward role — promotes the recurring `unclear-invariant` gap tag, x3)

**Why (promotion).** The `unclear-invariant` validation-gap tag now appears on three Fixed
entries in `BUGS-FIXED.md`, at the three-fold promotion threshold: "A stray note below a
controller's preset shifts the pad-note window off the pads, costing the pad port its
qualification" (bugfix role 2026-12-09 — pad-note-window anchoring had to be reconstructed
from PLAN.md §7); the "Stale mapped-gate cache survives a port-selection change" settlement
(qa role 2026-12-09 — PortSelector's keep-all-qualifiers contract reconstructed in a debug
build); and "RecordingSession.padDown accepted pad indices outside 0–15" (bugfix role
2026-12-08 — the 0–15 pad-range contract reconstructed). The fix-time protocol already
records each reconstruction in `docs/invariants.md`, but the file still has no section for
several subsystems, so the next bug there reconstructs the invariant a fourth time.

**Goal.** `docs/invariants.md` is the standing answer to "what is this subsystem supposed to
guarantee": every DrumPadCore source file and every DrumPadApp seam named in a section, each
guarantee pinned by the test(s) that hold it. After this sweep, a bug in any subsystem starts
from a written contract instead of a reconstruction.

**Approach.** Docs-only; no source or test changes. Add concise sections (one bullet per
guarantee, existing style: guarantee + "Pinned by:" test names) for the subsystems the
steward's 2026-12-09 grep of `docs/invariants.md` found uncovered:

- DrumPadCore: `SynthKit.swift` / `SynthKitDrums.swift` / `SynthKitFun.swift` /
  `SynthPrimitives.swift` / `SynthSampleRate.swift` (synthesis contracts pinned by
  SynthKitTests, SynthPrimitivesTests, SynthSampleRateTests), `SplitMix64.swift`,
  `MIDINote.swift`, `PadLayout.swift`, `ConnectionTracker.swift` (ConnectionTrackerTests).
- DrumPadApp: `RootView.swift`, `GrownUpsSheet.swift`, `RecordingGesture.swift`,
  `DrumPadApp.swift`, `RemapStore.swift` — record only the guarantees tests or the brief
  actually pin (e.g. RecordingGesture's long-press threshold, the grown-ups gate the brief
  requires: "a child mashing pads cannot break or permanently change anything"), and say
  "no pinned guarantee" where a file is pure wiring.

Guarantees are transcribed from each file's doc comments and the tests that pin them — never
invented; where a doc comment and a test disagree, the entry records the disagreement for the
director instead of picking a side. Keep the file scannable: this is a coverage sweep, not an
expansion — target at most ~2 lines per guarantee.

**Files touched.** `docs/invariants.md` only.

**Acceptance criteria.**

1. Every file under `Sources/DrumPadCore/` and every seam file under `Sources/DrumPadApp/`
   (verified by listing both directories) is named in `docs/invariants.md` — in a section of
   its own or an explicit "no pinned guarantee" mention.
2. Every new guarantee bullet names the test file(s) that hold it, and each named test exists
   in `Tests/` (verified by `ls`/`grep`, not by running).
3. `git diff` touches only `docs/invariants.md`.
4. `swift build` passes (docs-only change; run to confirm nothing else moved).

### Keep the screen awake while playing: disable idle timer sleep so a pad-only session never dims or locks (planned 2026-12-09 by the plan role)

**Goal.** The child plays by striking the *hardware* pad — the iPad screen is never touched
during play. With Auto-Lock enabled (a common iPad setting), the screen dims and locks
minutes into a session: the struck-pad flash feedback (the brief's core experience) dies on
disappearing screen, and a passcode-locked iPad cannot be recovered by a 4–6-year-old at all.
PLAN.md §12 criterion 7 ("a 4–6-year-old plays independently within a minute of handing over
the iPad") fails on any Auto-Lock-enabled device. Nothing in the repo addresses it: grep finds
no `isIdleTimerDisabled`, no screen-awake code, and no mention in `docs/`, `PLANS-DONE.md`, or
`BUGS-FIXED.md`.

**Approach.** Follow the established seam pattern (`PadHaptics`, the waiting audio-session
plan): protocol + no-op default + `launchDefault…()` factory gated per platform, so `swift
build`/`swift test` on this macOS host stay green (UIKit/`UIApplication` is iOS-only — L5).

1. **`Sources/DrumPadApp/ScreenAwake.swift`** (new) — protocol `ScreenAwake { func
   setKeptAwake(_ keptAwake: Bool) }`; `NoScreenAwake` no-op default for tests/previews;
   `IOScreenAwake` (real backend) setting `UIApplication.shared.isIdleTimerDisabled`, defined
   under `#if canImport(UIKit)`; factory `launchDefaultScreenAwake() -> ScreenAwake`
   returning the real backend where UIKit is importable and `NoScreenAwake()` elsewhere.
2. **`AppStateLaunch.init`** (`Sources/DrumPadApp/DrumPadApp.swift`) — add an
   `screenAwake: ScreenAwake = launchDefaultScreenAwake()` parameter; in the success branch,
   after `result = .success(state)`, call `screenAwake.setKeptAwake(true)` once. The failure
   branch (error view) never touches it. No scene-phase handling: the flag only matters while
   the app is foregrounded, and it persists across foreground cycles.
3. **`Tests/DrumPadAppTests/AppStateLaunchTests.swift`** — inject a fake that records calls:
   (a) a successful `AppStateLaunch()` calls `setKeptAwake(true)` exactly once; (b) a failed
   launch (`AppStateLaunch(sampleRate: 0)`) records no call.
4. **`docs/invariants.md`** — one short line in the app-target section pinning the guarantee:
   a successful launch keeps the display awake; the failure path changes nothing.

No change to `AppState`, `RootView`, the audio session, the Xcode project, or `Package.swift`.

**Files touched.** `Sources/DrumPadApp/ScreenAwake.swift` (new),
`Sources/DrumPadApp/DrumPadApp.swift`, `Tests/DrumPadAppTests/AppStateLaunchTests.swift`,
`docs/invariants.md`.

**Acceptance criteria.**

- `swift build` and `swift test` succeed on this macOS host (the UIKit backend is compiled out
  there; the no-op default keeps every existing launch test green).
- A successful `AppStateLaunch` with an injected fake records exactly one
  `setKeptAwake(true)` call; a failed launch (`sampleRate: 0`) records no call (both pinned by
  the new tests).
- On an iPad with Auto-Lock enabled (manual check, documented in the invariant): after several
  minutes of pad-only play with no screen touches, the display is still on and struck pads
  still flash.

## Done
