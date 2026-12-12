# DrumPad Privacy Policy — DRAFT

> **Draft — not yet hosted.** This is the repo-side draft for the App Store Connect
> "Privacy Policy URL" field. The user fills in the effective date and contact below,
> hosts the document (e.g. on a GitHub Pages site or gist), and pastes the URL into
> App Store Connect during the M5 pass (`docs/m5-release.md`).

- **Effective date:** [FILL IN — e.g. December 2026]
- **Contact:** [FILL IN — e.g. you@example.com]

DrumPad is an iPad drum-pad replacement app. This policy states what the app does
and does not do with data. It matches the app's App Store privacy labels, which are
"Data Not Collected", and the app's privacy manifest (`DrumPad/PrivacyInfo.xcprivacy`).

## 1. Data collected: none

DrumPad collects no data. There is no tracking, no analytics, no advertising, and no
account. The app's privacy manifest declares empty tracking-domain and
collected-data-type lists, so the App Store privacy label reads **Data Not Collected**.

## 2. Permissions

DrumPad asks for two permissions, each used for exactly one purpose:

- **Microphone** — used only while you hold a pad down to record a replacement
  sound. The app shows this notice before recording: "Nothing is saved or shared."
- **Bluetooth** — used only to discover and receive MIDI from your wireless pad.

Neither permission feeds any data off the device.

## 3. What stays on the device

- **Settings** — remap bindings (which pad triggers which sound), master volume, and
  the haptics toggle are stored on your device in standard app preferences
  (UserDefaults). They never leave the device and are not synced by the app.
- **Recorded sounds** — sounds you record are kept in memory only, so the new sound
  works for the current session. They are never written to disk, never uploaded, and
  vanish when the app quits; a relaunch comes up with the original kit.
- **No network access** — DrumPad makes no network calls of any kind. There are no
  accounts, no analytics, no crash-reporting services, and no telemetry.

## 4. Required-reason API uses

Apple requires apps to declare uses of certain "required-reason" APIs. DrumPad's
privacy manifest (`DrumPad/PrivacyInfo.xcprivacy`) declares exactly two:

- **UserDefaults (`CA92.1`)** — to store the app's settings on your device, as
  described in section 3.
- **System uptime (`35F9.1`)** — to time internal operations such as measuring how
  long you hold a pad while recording. No timestamps of your activity are stored.

If this policy and the app's privacy manifest ever disagree, the manifest in the
shipped app bundle is authoritative and this draft should be corrected.
