# DrumPad (working title) — a cheap, simplified Koala-style pad sampler for iPad

**Repo:** `drumpadapp` · **Platform:** iPadOS, native (Swift) · **Status:** in progress — DrumPadCore library and DrumPadApp target exist; milestone progress tracked in PLANS.md

## 1. Summary

A cheap, kid-simple iPad app that turns an **M-VAVE SMC-PAD** into a 16-pad music toy:

- A 4×4 on-screen grid that mirrors the SMC-PAD's physical pad layout.
- Sounds are played by striking the hardware pads; paired over **Bluetooth MIDI** (USB-C works as a zero-config fallback).
- Ships with a built-in sound kit — no setup, no account, works offline.
- A record gesture captures a sound from the mic and **temporarily replaces any pad's sound for the session** (reverts on relaunch).

Scope is Koala Sampler minus everything except pad triggering: no sequencer, no FX chains, no sample manager, no sharing, no persistence of recorded sounds (remap bindings and master volume do persist).

## 2. Requirements

| # | Requirement | Design implication |
|---|---|---|
| R1 | Same grid as the SMC-PAD | 4×4 = 16 pads, hardware reading order (top-left = first note) |
| R2 | Pair with SMC-PAD over Bluetooth MIDI | CoreMIDI + BLE MIDI; connect **inside the app**, not iOS Settings |
| R3 | Runs on iPad as a native app | Swift/SwiftUI, iPadOS target, landscape-first |
| R4 | Comes with sounds | Bundled/procedural starter kit; playable on first launch, zero setup |
| R5 | Record to temporarily replace a sample, session-duration | Mic capture → in-memory per-pad override; never persisted |
| R6 | Cheap | No backend/account/analytics/SDKs; buildable solo in weeks; free or ~$3 |

## 3. Non-goals (v1)

- No sequencer/timeline/loop recording (v2 candidate).
- No effects, pitch/time controls, or multi-page banks.
- No sample import/export/sharing, cloud, or accounts.
- No persistence of recorded sounds — R5 is session-only **by design**.
- No hardware LED control (lights on the SMC-PAD's DAW-mode port; stretch for later).
- No iPhone layout (iPad-first; iPhone is a later port).
- SMC-PAD encoders and function buttons are ignored in v1.

Anything not traceable to R1–R6 waits for v2. This list is the anti-scope-creep contract.

## 4. Hardware facts that shape the design

From the SMC-PAD manual and the community-measured MIDI reference
(`github.com/SDR3078/mvave-smc-pad-ableton`):

- 16 velocity-sensitive RGB pads in a 4×4 grid; 8 encoders; 5 function buttons; a PAD BANK switch.
- USB-C or Bluetooth MIDI; class-compliant (no drivers); confirmed working with iOS.
- Pads emit **note-on velocity 127**; "release" is **note-on velocity 0**, not note-off. Trigger logic treats velocity 0 as "do not retrigger" (one-shot samples don't care).
- **Note numbers vary by preset/bank** (e.g., notes 1–16 in one preset, 101–116 in another), always in reading order. → The mapper must be number-agnostic; never hardcode note values.
- The device enumerates as **multiple MIDI ports**; the app must select the port(s) that carry pad notes (verify on real hardware in M0).
- User-reported BLE quirk: if the pad is paired at the iOS Settings level, app-level Bluetooth MIDI connection can fail; the fix is to forget/unpair it there and connect inside the app. → Ship connection help text; verify behavior in M0.

## 5. Tech stack

| Area | Choice | Why |
|---|---|---|
| Language/UI | Swift + SwiftUI | Native, free, fastest path to a 3-view app |
| Min OS | iPadOS 17 | Modern BLE MIDI + SwiftUI maturity, no legacy burden |
| Audio playback | `AVAudioEngine` + 16 × `AVAudioPlayerNode` | Free, low-latency, trivially handles 16 one-shots |
| Recording | `AVAudioEngine` input tap (fallback: `AVAudioRecorder` → temp file) | Mic capture with zero extra deps |
| MIDI | CoreMIDI (C API behind a thin Swift wrapper) | The only route to BLE MIDI on iOS; no third-party libs |
| Sound content | Procedural synth kit (default) + optional CC0 pack | Zero licensing cost, tiny app size |
| Backend | **None** | "Cheap": no servers, no analytics; privacy label = "Data Not Collected" |

Rejected: AudioKit (heavy dependency, more surface than 16 players need), Web MIDI/PWA (shaky on iPadOS, not "native"), Unity (overkill).

## 6. Architecture

Shipped as a SwiftPM package with two targets — a testable library and a
thin app executable — instead of the original App//Audio//MIDI//UI directory
sketch (flat layout within each target; deliberate, settled by the organize
role 2026-12-09).

```
DrumPad/
  Sources/DrumPadCore/       Library — SwiftUI-free, unit-testable
    MIDI        MIDIService.swift      — endpoint value types + registry
                MIDIPacketParser.swift — raw byte stream → PadEvent
                DiscoveryState.swift   — per-endpoint note collectors
                PortSelection.swift    — port qualification + pad-note filter
                ConnectionTracker.swift — endpoint connection status
                MIDINote.swift         — note-number range definition
                MIDIVelocity.swift     — velocity-range definition
    Session     PadSession.swift       — orchestration facade over the below
                GridSessionState.swift — pad-flash state (pure logic)
                RecordingSession.swift — record-gesture state machine
                PadMapper.swift        — note → pad assignment
                PadLayout.swift        — the 4×4 grid shape
                KitAssignment.swift    — kit-sound → pad assignment
                RemapPersistence.swift — saved bindings (UserDefaults)
                PadErrors.swift        — error descriptions
    Audio       VoicePool.swift        — per-pad player nodes + gain
                KitSound.swift         — kit catalog + render spec
                KitPalette.swift       — per-sound pad-color hues
                SynthKit.swift         — procedural kit renderer
                SynthKitDrums.swift, SynthKitFun.swift — kit sound specs
                SynthPrimitives.swift, SynthSampleRate.swift
                SplitMix64.swift       — seeded PRNG for reproducible renders
  Sources/DrumPadApp/        Executable — the only SwiftUI/CoreMIDI layer
    DrumPadApp.swift         — app entry: window, launch-outcome switch, scene-phase modifiers
    AppStateLaunch.swift     — async launch coordinator (state build, keep-awake, MIDILink, ticker)
    AppState.swift           — session-backed observable state
    AppState+Routing.swift   — AppState extension: MIDI routing + strike lifecycle
    AppState+Recording.swift — AppState extension: record-gesture forwarding
    AppState+GrownUps.swift  — AppState extension: learn mode, sweep, remap reset, volume, haptics
    DualTransportEchoGuard.swift — drops the second transport copy of a strike
    RecordingGesture.swift   — record-gesture lifecycle (mic + permission seams)
    PadPressTracker.swift    — which pad owns the active record press
    RecordPromptGate.swift   — first-launch prompt's orphaned-press routing
    RootView.swift           — numbered grid, top bar with kit name and ⚙️ button
    RootViewWording.swift    — the main screen's pure static wordings and formatters
    PadDisplay.swift         — the 1-based pad-display convention's single definition
    MIDILink.swift           — CoreMIDI glue (packets → AppState seams)
    MIDIActivityLog.swift    — capped in-memory MIDI-event log (grown-ups monitor)
    MIDIDiagnostics.swift    — os_log mirror of every MIDI event + endpoint change (M0 diagnostics)
    AudioPlayback.swift      — AVAudioEngine graph, launch-time preload
    AudioInterruptionRecovery.swift — restart the engine after iOS interruptions and route changes
    AudioSessionConfig.swift — AVAudioSession seam (.playAndRecord at launch)
    AudioBringUp.swift       — audio bring-up seam: session config + engine start + degraded retry
    ScreenAwake.swift        — idle-timer seam keeping the display awake
    AccessibilityAnnouncer.swift — VoiceOver announcement seam (grown-up state transitions)
    MicCapture.swift         — mic capture seam (AVFoundation backend)
    MicPermission.swift      — mic-permission seam (access state + providers)
    BluetoothStatus.swift    — Bluetooth blocker status seam (grown-ups Connection read-out)
    PadHaptics.swift         — CoreHaptics seam for strike feedback
    HapticsStore.swift       — haptics on/off preference persistence seam (grown-ups setting)
    RemapStore.swift         — remap-binding persistence seam
    VolumeStore.swift        — master-volume persistence seam
    AppVersion.swift         — bundle version string for the About section
    GrownUpsSheet.swift      — gated grown-ups ⚙️ sheet
    GrownUpsSheetWording.swift — the sheet's pure static row wordings
  Tests/                     DrumPadCoreTests/, DrumPadAppTests/ — mirror Sources
```

The optional CC0 Resources/ pack is not built yet; all 16 kit sounds are
procedurally synthesized.

**Audio graph.** One `AVAudioEngine`; per pad: `AVAudioPlayerNode → per-pad gain`. All `AVAudioBuffer`s preloaded at launch (kit is small: 16 × <1 MB). Trigger = schedule buffer at `now`. Latency target: <25 ms pad-to-speaker over USB-C; BLE adds ~10–30 ms (hardware-bound, acceptable for a toy).

**Session sample model (R5).** `padOverrides: [Int: AVAudioBuffer]`, memory-only. Playback checks overrides first, then kit defaults. App relaunch → overrides gone, defaults restored. No files persist (temp capture file is deleted after buffer load). This is what keeps the app storage-free and privacy-clean.

## 7. MIDI mapping design

- **Auto-map (default, zero-config):** on connection, collect the first 16 distinct pad note numbers from the device's note stream (sorted ascending) and assign them to pads 1–16 in reading order. Works for both the 1–16 and 101–116 presets with no user configuration.
- **Velocity:** map to gain (0.3–1.0) when velocity varies; ignore gracefully when a preset sends fixed 127.
- **Releases:** note-on velocity 0 → ignored (one-shots).
- **Filtering:** ignore encoder CCs and function-button notes outside the detected pad range; with multiple enumerated ports, prefer the port that emits pad notes, else merge all.
- **Remap (grown-ups gesture):** in the settings sheet, "learn" mode → tap an on-screen pad → strike the hardware pad. Bindings persist in `UserDefaults` (config, not user content).
- **Connection UI:** status dot (connected/disconnected) + "How to connect" sheet including the forget-in-Settings workaround.

## 8. Recording (R5)

- **Gesture:** long-press a pad (~0.6 s) → recording arms (red pulse); long-press again or 8 s auto-cap → stop. No mode toggle to forget; a child mashing pads can't trigger it accidentally, and even if they do, it's harmless (session-only).
- **Permission:** mic-permission pre-prompt explaining why, then the system prompt, on first long-press only.
- **Capture:** mono, 48 kHz → `AVAudioBuffer`, peak-normalized, capped at 8 s (~3 MB worst case — trivial).
- **Replace:** the pad's override is set; the new sound plays immediately from that pad. Relaunch restores the kit default.

## 9. Sound content (R4)

Default kit is **procedurally synthesized** (generated at build/first launch): zero licensing, zero download, tiny binary.

- 8 "drums": kick (sine sweep 120→50 Hz + click), snare (noise burst + 180 Hz tone), closed hat, open hat, clap (3 noise bursts), two toms, rim/cowbell.
- 8 "fun/melodic": pentatonic xylophone notes, bubble pop, laser, shaker, toy piano, marimba-ish blip, thunder rumble, animal-ish blip.

Optional v1.5: a curated **CC0** one-shot pack behind a kit selector, with a `LICENSES` manifest. The record feature (R5) already covers "my own sounds," so the pack is a nice-to-have, not a requirement.

## 10. UI/UX

- Full-bleed landscape 4×4 grid; pad order matches the hardware reading order (top-left pad = first note).
- Large rounded pads (~120 pt on a 11" iPad), one color per sound, press swell (scale + brightness — suppressed under the system's Reduce Motion, where the fill-color flash stays) + haptic on trigger (grown-ups toggle, persisted; on by default).
- On-screen pad flashes when the corresponding **physical** pad is struck — the grid doubles as feedback.
- Minimal chrome: top bar with kit name and a ⚙️ grown-ups sheet (remap, master volume, test-all-pads sweep, haptics toggle, recorded pads, restore pad sounds, connection help, controller activity, about). Nothing else.
- A 4-year-old can play with zero instruction; every configurable thing lives behind the grown-ups sheet.

## 11. Milestones

| M | Scope | Effort | Exit criterion |
|---|---|---|---|
| M0 | Xcode scaffold; CoreMIDI discovery; log every message from a real SMC-PAD over BLE **and** USB | 1–2 d | Pad note port + note ranges identified on real hardware; quirks documented |
| M1 | Audio engine: 16 preloaded voices, note → trigger, velocity → gain | 2–3 d | Latency measured <25 ms over USB; no clicks/dropouts |
| M2 | SwiftUI grid + procedural kit + press feedback | 2 d | Playable end-to-end by touch |
| M3 | Auto-mapper + remap + connection status/help | 2–3 d | All 16 pads map correctly across presets/banks |
| M4 | Recording: long-press → mic → session override + permission flow | 2–3 d | Recorded sound plays from its pad; gone after relaunch |
| M5 | Polish: licenses pass, privacy labels, TestFlight with a real kid + real SMC-PAD | 2 d | §12 acceptance criteria pass |

Total ≈ **2–3 weeks part-time / ~1.5 weeks focused**, solo developer, no contractors.

## 12. Acceptance criteria

1. With the SMC-PAD connected over **Bluetooth MIDI only** (no cable), all 16 pads trigger the correct sound and light the correct on-screen pad, in reading order.
2. USB-C connection works with zero configuration, same behavior.
3. First launch, zero setup: all 16 kit sounds playable immediately.
4. Long-press a pad, speak into the mic, release → that pad plays the recording for the rest of the session; app relaunch restores defaults.
5. Master volume + velocity feel natural; no perceptible latency over USB.
6. App Store privacy report: "Data Not Collected"; the only permissions are Microphone and Bluetooth.
7. A 4–6-year-old plays independently within a minute of handing over the iPad.

## 13. Risks & mitigations

| Risk | Likelihood | Mitigation |
|---|---|---|
| SMC-PAD BLE quirk: Settings-paired state blocks app connection | Medium (user-reported) | Verify in M0; in-app connect help; USB fallback always works |
| Note numbers differ across presets/banks/firmware | High (documented) | Number-agnostic auto-map + manual remap |
| Multi-port enumeration confuses source selection | Medium | M0 identifies the note port; prefer it, else merge all ports |
| BLE latency (~10–30 ms) | Certain (hardware-bound) | Acceptable for a toy; document; USB for lowest latency |
| Mic-permission friction with a child user | Low | Pre-prompt before system prompt; recording is optional |
| Scope creep (Koala's FX/sequencer/sharing) | High | §3 non-goals enforced; everything not in R1–R6 waits for v2 |
| Sound licensing | Low (procedural default) | CC0-only packs + manifest if added later |

## 14. Cost & pricing

- **Build:** solo dev, ~2–3 weeks; zero runtime cost (no backend); zero third-party SDK licenses; art = SF Symbols + solid colors.
- **Only unavoidable cost:** Apple Developer account, $99/year.
- **Price:** free or **$2.99** one-time, no IAP/subscriptions. Koala is $4.99 and far more capable — we sell simplicity + exact hardware match, not features.

## 15. v2 candidates (explicitly out of scope)

4-bar loop/step sequencer · hardware LED mirroring (DAW-mode port + palette) · persistent custom kits · aftertouch → filter · encoders → volume/tempo · PAD BANK → second kit.