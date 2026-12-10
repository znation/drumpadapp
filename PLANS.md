# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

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
