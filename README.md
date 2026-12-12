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
Native iPadOS drum pad app: 16-pad MIDI controller over Bluetooth or USB-C (dual-transport echo guard), on-screen tap strikes, mic recording with playback muted while a gesture is armed and aborted if the controller disconnects mid-record, a white corner marker on pads holding a session recording, toggleable haptics, a test-all-pads sweep that flashes each pad as it sounds and ends on the next strike, VoiceOver pad labels that announce recorded state, a Record rotor action, and announcements for remap-learn binds, auto-map completion, record aborts and capture failures, and controller and restored-pad events, Reduce Motion honored, a grown-ups sheet holding volume, remap, the sweep, and recording/remap/MIDI-link/latency/diagnostics read-outs, a "How to connect" help button on the main screen when disconnected, and orange main-screen notes for a Bluetooth blocker or a refused MIDI start.

Open work: [PLANS.md](PLANS.md) · [BUGS.md](BUGS.md) · [QUESTIONS.md](QUESTIONS.md)
<!-- tumwater:status:end -->
