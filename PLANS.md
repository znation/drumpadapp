# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Recording, part 2/2: Real mic capture, long-press UI, and the permission pre-prompt for recording (planned 2026-12-09 by the plan role)

**Goal.** PLAN.md §8's full experience in the shipped app: long-press a pad (~0.6 s)
→ recording arms with a red indicator; the mic captures mono at the session sample
rate; the first long-press shows a pre-prompt explaining why the mic is needed, then
the system permission request; release or 8 s auto-cap stops, and the recorded sound
plays from that pad until relaunch. Builds on part 1/2's lifecycle and seams — this
entry is the hardware/UI half.

**Approach.**
1. Real capture beside part 1's `MicCapture` protocol (new
   `Sources/DrumPadApp/AVMicCapture.swift` or an extension of `MicCapture.swift`):
   `AVMicCapture: MicCapture` wrapping `AVAudioRecorder` — settings LinearPCM, 1
   channel, the session sample rate (default 48 kHz), writing to a unique temp file
   under `NSTemporaryDirectory()`; `start()` configures and records; `stop()` reads
   the file back to `[Float]` through a testable static helper
   `MicCapture.samples(from fileURL: URL) -> [Float]?` (AVAudioFile read, mono),
   deletes the temp file, and returns nil for an empty capture. Truncate to
   `VoicePool.maxDurationSeconds` when longer (the auto-cap usually stops first, and
   `VoicePool.setOverride` rejects over-cap buffers anyway) — that constant is
   internal, so this part makes it `public` (same visibility precedent as part 1).
2. Permission seam: AppState gains an injectable permission provider — default:
   `AVAudioApplication`'s record-permission status / `requestRecordPermission`
   under `#available(iOS 17, macOS 14, *)`; on older hosts the default reports
   granted so dev builds proceed. `recordPress` no-ops while access is denied.
   RootView owns the pre-prompt ordering (§8: "on first long-press only"): when the
   provider reports notDetermined, the first long-press shows an `.alert` explaining
   why ("DrumPad records from the microphone only to let you replace a pad's sound.
   Nothing is saved or shared."); its confirm button triggers the system request,
   and only a granted result starts the gesture. After the first decision the
   pre-prompt never shows again.
3. `RootView`: each pad gets a zero-distance drag gesture — first change calls
   `appState.recordPress(pad:)`, `.onEnded` calls `appState.recordRelease()`
   (guarded by @State so repeated changes do not re-press); the pad renders solid
   red while `appState.recordingPad == index` (§8's "red pulse"; a pulse animation
   is optional polish, the solid indicator is the acceptance bar).
4. `Sources/DrumPadApp/DrumPadApp.swift`: extend the existing 0.1 s ticker closure
   to also call `state.tickRecordGesture()` beside `tickFlashExpiry()`.
5. `AppState.launch`: attach `AVMicCapture(sampleRate:)` as the `mic` backend
   (replacing `UnavailableMicCapture`), mirroring how `AudioPlayback` is attached.
6. `docs/invariants.md`: pin the mic/permission guarantees added here.

**Files touched.** `Sources/DrumPadApp/MicCapture.swift` (real conformance + the
samples-from-file helper), `Sources/DrumPadApp/AppState.swift` (permission seam +
launch wiring), `Sources/DrumPadApp/RootView.swift` (gesture + red indicator +
pre-prompt alert), `Sources/DrumPadApp/DrumPadApp.swift` (ticker),
`Tests/DrumPadAppTests/MicCaptureTests.swift` (new),
`Tests/DrumPadAppTests/AppStateRecordTests.swift` (permission paths),
`docs/invariants.md`.

**Acceptance criteria.**
1. File round-trip (headless): write a known `[Float]` sequence to a temp WAV/CAF
   via AVAudioFile, read it back through `MicCapture.samples(from:)` → the samples
   match within 1e-6 (exactly for PCM integer depths), and the temp file is gone
   after the call.
2. Permission paths with a fake provider + fake capture: notDetermined + press → no
   recording starts until the pre-prompt is confirmed and access is granted;
   denied → `recordPress` leaves `recordingPad == nil`, no capture starts, no crash;
   granted → the part-1 lifecycle proceeds (arm at 0.6 s via tick, commit on
   release, override plays).
3. The pre-prompt alert appears on the first long-press only: after the first
   decision (granted or denied), later long-presses go straight to the gesture
   (UI ordering verified by a manual run; the AppState-level permission guards are
   pinned by criterion 2's tests).
4. Real-hardware path (manual/real-run): long-press pad 1, speak, release → pad 1
   plays the recording (`voiceIsOverride == true` outcome, red indicator while
   recording); relaunch restores the kit default (overrides are memory-only).
5. Existing tests pass unchanged; `swift build` and `swift test` green.

### Trigger feedback: haptics on mapped strikes, and an animated press response on the pad (planned 2026-12-09 by the plan role)

**Goal.** PLAN.md §10: "press animation (scale + brightness) + haptic on trigger" — the tactile and
visual half of the brief's "parity with the feeling of hitting real pads and hearing real sounds."
When a strike maps to a pad and plays (exactly when `session.handle` returns a non-nil
`PadSessionOutcome` — the same condition that plays audio and flashes the pad), the iPad gives a
brief tactile transient and the on-screen pad shows a short animated scale/brightness response.
Discovery-phase and unmapped strikes stay silent and still (nothing to feel). Pure app-layer: no
DrumPadCore change, no new dependency.

**Approach.**
1. New `Sources/DrumPadApp/PadHaptics.swift` — the repo's only file referencing CoreHaptics
   (mirroring `AudioPlayback.swift`'s sole-import pattern):
   - `protocol PadHaptics { func trigger() }` plus `struct SilentHaptics: PadHaptics` — the no-op
     default following `SilentAudio`/`UnavailableMicCapture`, so tests, previews, and haptics-less
     hosts need nothing.
   - `struct SystemHaptics: PadHaptics` under `#if canImport(CoreHaptics)`: a lazily started
     `CHHapticEngine` (restarted from its `resetHandler`/`stoppedHandler`) that plays a fixed-
     intensity transient impact pattern on each `trigger()`.
   - Unconditional factory `launchDefaultHaptics() -> PadHaptics`: returns `SystemHaptics` only
     where CoreHaptics imports and `CHHapticEngine.capabilitiesForHardware().supportsHaptics`;
     an engine that fails to start also degrades to `SilentHaptics()` — the same silent-degrade
     precedent as `AppState.launch`'s audio. Where CoreHaptics cannot be imported (macOS dev
     builds) the factory always returns `SilentHaptics()`.
2. `Sources/DrumPadApp/AppState.swift` — `init` gains a `haptics: PadHaptics = SilentHaptics()`
   parameter stored in `private let haptics` (beside `mic`), and `launch` passes
   `haptics: launchDefaultHaptics()`. In `feed` and inside `midiData`'s completed-event loop, a
   non-nil outcome calls `haptics.trigger()` beside `audio.play(pad:gain:)`. Discovery feeds,
   unmapped notes, and note-offs fire nothing.
3. `Sources/DrumPadApp/RootView.swift` — press response: per pad, `isFlashing =
   appState.flashingPads.contains(index)`; the pad's `RoundedRectangle` gains
   `.scaleEffect(isFlashing ? 1.05 : 1.0)` and `.brightness(isFlashing ? 0.12 : 0.0)` with
   `.animation(.easeOut(duration: 0.12), value: isFlashing)` so a strike reads as a brief swell.
   Fill colors, the number overlay, and flash semantics stay; no gesture changes (recording
   part 2/2 adds its own long-press gesture independently).
4. Tests — `Tests/DrumPadAppTests/AppStateTests.swift`: a `HapticsSpy: PadHaptics` counting
   `trigger()` calls, injected through the new init parameter.
5. `docs/invariants.md` — under "AppState (app-target state bridge)": a new bullet pinning that a
   mapped strike fires the injected `PadHaptics` seam exactly when audio plays, on both `feed`
   and `midiData`; discovery/unmapped strikes never fire it; `launch` degrades to `SilentHaptics`
   where CoreHaptics is unavailable or unsupported.

**Files touched.** New `Sources/DrumPadApp/PadHaptics.swift`; `Sources/DrumPadApp/AppState.swift`;
`Sources/DrumPadApp/RootView.swift`; `Tests/DrumPadAppTests/AppStateTests.swift`;
`docs/invariants.md`. No DrumPadCore change — the seam is entirely app-layer, so no visibility
widening is needed.

**Acceptance criteria.**

1. Haptics seam (new tests in `AppStateTests`): with an injected spy, a mapped strike through
   `feed(note:velocity:)` calls `trigger()` exactly once; a discovery-phase feed and an unmapped
   note call it zero times; `midiData(endpointID:endpointName:bytes:)` carrying one mapped note
   calls it once and a discovery byte stream calls it zero times. Constructing `AppState`
   without the parameter (default `SilentHaptics`) behaves exactly as today — every existing
   AppState test passes unchanged.
2. Launch degradation (verifiable by reading `PadHaptics.swift` and `AppState.launch`): where
   CoreHaptics cannot be imported or the hardware reports no haptics support, `launch` installs
   `SilentHaptics`, and `swift build` succeeds with every CoreHaptics reference inside
   `#if canImport(CoreHaptics)`.
3. Press response (verifiable by reading `RootView`): a pad in `flashingPads` renders with a
   slight scale-up and brightness lift animated over ~0.1 s while non-flashing pads are static;
   the fill colors and flash-list semantics are unchanged.
4. Layering: no new imports outside the guarded `PadHaptics.swift`; the set of files importing
   AVFoundation or CoreMIDI is unchanged.
5. `swift build` and `swift test` pass with the new tests included.

### Per-sound pad colors: a deterministic KitSound palette in the core, rendered by the grid (planned 2026-12-09 by the plan role)

**Goal.** PLAN.md §10: "one color per sound". Today every pad in `RootView` fills
`Color.gray.opacity(0.25)` regardless of its sound — two earlier plans (part 1/5 and part
4/5, both in PLANS-DONE.md) explicitly deferred per-sound colors to a sibling that never
materialized (`grep` confirms no palette/color-per-sound code in Sources or Tests). Each of
the 16 pads should carry a stable, visually distinct color derived from its kit sound, so a
grown-up can see the kit laid out before any pad is struck and a child gets the colorful
grid the brief describes.

**Approach.** Three files plus a new core file, no new dependencies:

1. New `Sources/DrumPadCore/KitPalette.swift` — pure Foundation logic: a `KitPalette` enum
   with `static func hue(for sound: KitSound) -> Double` returning an evenly spread hue in
   `0..<1` (derived from the sound's index in `KitSound.allCases`, so all 16 sounds get
   maximally separated hues and the mapping is stable), plus fixed
   `saturation`/`brightness` constants the app uses. `KitSound` is already `public` and
   `CaseIterable`; no visibility changes needed.
2. `Sources/DrumPadApp/AppState.swift` — store the `kitAssignment` mapping passed to
   `init` (it is already a parameter today, only forwarded to `PadSession`) and add
   `func kitSound(forPad pad: Int) -> KitSound?` returning `mapping[pad]` (nil outside
   `PadLayout.padRange`, matching `KitAssignment.sound(forPad:)` semantics).
3. `Sources/DrumPadApp/RootView.swift` — a non-flashing pad fills
   `Color(hue: KitPalette.hue(for: sound), saturation: …, brightness: …)` for its kit sound
   instead of gray; the flashing state keeps the existing `Color.accentColor` fill (flash
   semantics unchanged), the number overlay stays, and no gesture changes. A pad with no
   sound (defensive nil) falls back to the current gray.

Note for implementers: `KitPalette` is pure math, but the recorded-override case keeps the
kit-sound color (an override swaps the buffer, not the `KitSound`) — deliberate, so colors
never flicker when a pad is recorded.

**Files touched.** New `Sources/DrumPadCore/KitPalette.swift`, new
`Tests/DrumPadCoreTests/KitPaletteTests.swift`, `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateTests.swift`, `Sources/DrumPadApp/RootView.swift`,
`docs/invariants.md` (new bullets under "AppState (app-target state bridge)").

**Acceptance criteria.**

1. Palette (new tests in `KitPaletteTests`): `KitPalette.hue(for:)` returns values inside
   `0..<1` for all 16 `KitSound` cases, and the 16 values are pairwise distinct with
   adjacent-in-`allCases` sounds separated by the smallest even step (each successive
   sound's hue advances by `1/16` modulo 1); calling it twice with the same sound returns
   the same value.
2. AppState surface (new tests in `AppStateTests`): `kitSound(forPad: 0)` is `.kick` and
   `kitSound(forPad: 15)` is `.animalBlip` with the default kit; `kitSound(forPad: 16)` and
   `kitSound(forPad: -1)` are nil; a custom `kitAssignment` passed to `init` is what the
   accessor reflects.
3. Rendering (verifiable by reading `RootView`): the non-flashing fill of each pad is
   derived from its kit sound's palette hue; the flashing fill, pad numbers 1–16, and all
   tap/long-press gestures are unchanged from before this entry.
4. Layering: `KitPalette.swift` imports only Foundation; no new imports anywhere
   (`grep -rn "import" Sources/DrumPadApp` shows the unchanged set SwiftUI/Foundation/
   DrumPadCore/AVFoundation-in-AudioPlayback-only).
5. `swift build` and `swift test` pass with the new tests included.

## Done
