# DrumPad Support — DRAFT

> **Draft — not yet hosted.** This is the repo-side draft for the App Store Connect
> "Support URL" field. The user fills in the contact below, hosts the page (e.g. on a
> GitHub Pages site or gist), and pastes the URL into App Store Connect during the M5
> pass (`docs/m5-release.md` §3). Every claim below describes behavior the shipped app
> has — edit freely, but don't promise more than the app does.

## What DrumPad is

DrumPad is a music toy for iPad built around the M-VAVE SMC-PAD: the screen shows a
4×4 grid of 16 pads that mirrors the controller's layout, and striking a physical pad
plays its sound and flashes the matching on-screen pad. It comes with a built-in kit —
all 16 sounds are ready on first launch, with no setup, no download, and no account.
There are no accounts, no cloud, and no data collection; recordings and settings never
leave the device.

## Connecting the SMC-PAD

- **Pair inside the app, never in iOS Settings.** With Bluetooth on, connect the
  SMC-PAD from inside DrumPad. Pairing the pad in iOS Settings is known to break the
  app's connection.
- **If a connection fails**, forget/unpair the SMC-PAD in iOS Settings first, then
  pair again inside the app.
- **No Bluetooth?** Plug the SMC-PAD in over USB-C — it works with no setup.

## The two permissions

DrumPad asks for exactly two permissions, each used for one purpose:

- **Microphone** — used only while you hold a pad down to record a replacement sound.
  The app shows its privacy promise before recording: "Nothing is saved or shared."
- **Bluetooth** — used only to discover and receive MIDI from your wireless pad.

## Recording

Hold a pad down for a moment, speak, and release — that pad plays your new sound for
the rest of the session. Recordings stay in memory and vanish when the app restarts:
nothing is saved to disk, nothing is shared, and no cloud is involved. A relaunch comes
up with the original kit.

## When pads stop sounding, or Bluetooth is off

The app tells you what it sees:

- **Status line** — the main screen reads "Connected/Disconnected — Ready" or
  "Listening for pads… N/16" while it discovers pads.
- **Audio unavailable** — the main screen reads "Audio unavailable — pads are silent;
  retrying on the next foreground return". Background the app and bring it back to the
  foreground to retry the audio bring-up. If the note persists after a retry, use the
  contact below.
- **Bluetooth blocked** — the app says "Bluetooth is off for DrumPad. Turn it on in the
  Settings app (Settings → DrumPad)", or "Bluetooth is off on this iPad. Turn Bluetooth
  on", and says the same thing (plus "then close and reopen this sheet") in the
  grown-ups sheet.
- **Grown-ups sheet** — open the sheet behind the grown-ups gesture to check:
  - the Bluetooth blocker note (same fix as above, then close and reopen the sheet);
  - "Detected N of 16 pads" — strike every pad on the controller, or hold "Start remap"
    to bind pads manually;
  - "Strikes aren't sounding — the remap may not match the controller's current preset
    or bank. Hold \"Reset remap\" to rebuild it, then strike every pad once.";
  - if a recording didn't take, the sheet says so and the pad still plays its original
    sound — hold the pad again to try once more.

## Getting help

- **Contact:** [FILL IN — e.g. you@example.com]
