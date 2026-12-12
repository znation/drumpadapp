# DrumPad — App Store Connect "Notes for Review" (DRAFT)

> **DRAFT — the copy is the user's to edit before submission.** These are reviewer-facing
> notes drafted from the README brief block and the app's shipped behavior. Every claim
> names the shipping symbol it is grounded in so the copy stays verifiable. Read it over,
> adjust the wording, fill in the placeholders below, and paste it into the App Store
> Connect "Notes for Review" field during the M5 pass (`docs/m5-release.md`).

## What the app is

DrumPad is a 16-pad drum toy for iPad that mirrors the M-VAVE SMC-PAD Bluetooth MIDI pad
controller: a 4×4 grid where striking a pad plays its sound and flashes the matching
on-screen pad. There is no account, no login, and no purchase wall — all 16 kit sounds
are playable on first launch with zero setup.

## Reviewing without the hardware (the reviewer path)

The reviewer can exercise the entire product with fingers only, no SMC-PAD required:

- **Tap to strike** — a quick tap on any on-screen pad strikes it: the pad flashes and its
  sound plays (grounded in `Sources/DrumPadApp/RootView.swift`'s `.onTapGesture` →
  `appState.strike`).
- **Long-press to record** — long-pressing a pad records a sound from the microphone and
  replaces that pad's sound for the session; on first use the app shows its own mic
  pre-prompt before the recording arms (grounded in `Sources/DrumPadApp/RecordPromptGate.swift`
  and `Sources/DrumPadApp/MicPermission.swift`).
- **Grown-ups sheet** — the ⚙️ sheet holds volume, pad remap, the test-all-pads sweep, and
  diagnostics read-outs (grounded in `Sources/DrumPadApp/GrownUpsSheet.swift`).

A reviewer without an SMC-PAD can therefore play, record, and configure everything the app
offers; no hardware is needed to judge the submission.

## Reviewing with the SMC-PAD

If the reviewer has the hardware: connect the SMC-PAD **inside the app, never in iOS
Settings** — Settings-level pairing is known to break the app's MIDI connection (the same
warning `docs/ios-app.md`'s Bluetooth MIDI notes section gives). Once connected, the
controller's notes are picked up by auto-map and the pads flash as each note strikes.

## Permissions

The app requests exactly two permissions, matching the two usage keys in
`DrumPad/Info.plist`:

- **Microphone** (`NSMicrophoneUsageDescription`) — to record a session-only replacement
  sound when a pad is long-pressed.
- **Bluetooth** (`NSBluetoothAlwaysUsageDescription`) — Bluetooth MIDI discovery of the
  SMC-PAD controller.

Nothing is collected: the App Store privacy label is **"Data Not Collected"** — see
`docs/privacy-policy.md` for the hosted policy text rather than duplicating it here.

## Demo video and contact

Apple commonly requests a short demo video for hardware-dependent apps.

- **Demo video:** [FILL IN — record a short screen-capture demo and paste the link here.
  No URL is invented in this draft.]
- **Review contact:** [FILL IN — the contact line for App Review.]

## Related submission documents

- `docs/store-listing.md` — App Store listing metadata (name, subtitle, description, keywords).
- `docs/store-screenshots.md` — screenshot capture runbook.
- `docs/m5-release.md` — the release runbook that walks these fields in order.
- `docs/privacy-policy.md` — the hosted privacy policy draft.
