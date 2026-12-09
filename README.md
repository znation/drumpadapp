# drumpadapp

## Brief

<!-- tumwater:prompt:start -->
DrumPad — a cheap, kid-simple 16-pad music toy for iPad, played with an M-VAVE SMC-PAD Bluetooth MIDI pad controller.

Idea: Koala Sampler distilled to its essence. The app's entire surface is a 4×4 grid of pads mirroring the SMC-PAD's physical layout. A small child strikes the hardware pads; sounds play; the matching on-screen pad flashes. That is the whole product. Simplicity and the exact hardware match are the features — not power.

Who it's for: children roughly 4–6 years old, handed the iPad with zero instruction, and the parent who sets it up. Everything configurable lives behind a grown-ups gesture; a child mashing pads cannot break or permanently change anything.

Core experience:

- 4×4 grid, 16 pads, in the hardware's reading order (top-left = first). Striking a physical pad plays its sound and flashes the on-screen pad.
- The SMC-PAD pairs over Bluetooth MIDI (CoreMIDI): connect inside the app, not iOS Settings — Settings-level pairing is known to break the app connection. USB-C is the zero-config fallback. The controller's note numbers vary by preset/bank, so pad mapping must be number-agnostic: auto-map the distinct incoming notes in order, with manual remap as backup.
- Comes with sounds: a built-in kit, playable on first launch — no setup, no download, no account. Prefer procedurally synthesized or CC0 sounds; no licensing baggage.
- Recording: long-press a pad to record a sound from the mic and temporarily replace that pad's sound. Replacements live in memory only and vanish when the app restarts; nothing the user records is ever persisted.

Constraints:

- Native iPadOS app: Swift/SwiftUI, landscape-first, large touch targets for small fingers.
- Audio through AVAudioEngine (16 preloaded one-shot voices, velocity → gain); MIDI through CoreMIDI. No third-party audio SDKs, no backend, no analytics, no accounts.
- Cheap in both senses: buildable by a solo developer in weeks; sold free or about $3 one-time, no IAP or subscriptions.
- Privacy-clean: App Store label "Data Not Collected"; Microphone is the only permission.

Not this:

- Not a DAW, not a sequencer, no FX chains, no sample manager, no sharing, no cloud. No feature parity with Koala — parity with the feeling of hitting real pads and hearing real sounds.
- No iPhone layout yet; iPad first.

Done looks like: with the SMC-PAD connected over Bluetooth MIDI only, all 16 pads trigger the right sounds in reading order; first launch needs zero setup; a recorded sound plays from its pad until relaunch; and a 4–6-year-old plays independently within a minute of being handed the iPad.

PLAN.md in this repo holds the detailed engineering plan (architecture, milestones, acceptance criteria); this brief is the project's reason to exist.
<!-- tumwater:prompt:end -->

## Status

<!-- tumwater:status:start -->
Early development: a SwiftPM package with the DrumPadCore library — PadMapper (auto-map MIDI notes to pads; remap validates note range), SynthKit (16 procedural drum sounds, split into focused modules), MIDIService (endpoint discovery and filtering), ConnectionTracker (connected/disconnected status from endpoint events), NoteCollector/EndpointNoteStore (per-endpoint note collection feeding PortSelector), PadLayout/RemapPersistence (grid layout, remap persistence with corruption guard), GridSessionState (time-injected flash state), VoicePool (16-voice playback with velocity and session overrides; init rejects non-finite or out-of-range sample rates and bad kit keys), KitAssignment (pad→sound mapping with default layout and validation), RecordingSession (record-gesture state machine: long-press arm, 8 s auto-cap, manual stop) — with tests; no app UI yet. The engineering plan is [PLAN.md](PLAN.md).

Open work lives in [PLANS.md](PLANS.md), [BUGS.md](BUGS.md) and [QUESTIONS.md](QUESTIONS.md).
<!-- tumwater:status:end -->
