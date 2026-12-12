# DrumPad — App Store listing metadata (DRAFT)

> **DRAFT — the copy is the user's to edit before submission.** These are App Store
> Connect field values drafted from the README brief block, the privacy posture that
> already ships (`DrumPad/Info.plist`'s two usage keys and
> `DrumPad/PrivacyInfo.xcprivacy`), PLAN.md §4/§14, and `docs/privacy-policy.md`.
> Nothing here is final: read it over, adjust the wording, and paste it into App Store
> Connect during the M5 pass (`docs/m5-release.md` §3).

## App name

Apple's limit: 30 characters. Pick one candidate:

1. `DrumPad` (7 characters)
2. `DrumPad: 16-Pad Drum Toy` (24 characters)
3. `DrumPad — MIDI Drum Toy` (23 characters)

## Subtitle

One line, Apple's limit: 30 characters.

`Hit pads, hear sounds, play.` (28 characters)

## Description

Apple's limit: 4096 characters.

> Turn an M-VAVE SMC-PAD into a 16-pad music toy for iPad.
>
> DrumPad is Koala Sampler distilled to its essence: the whole app is a 4×4 grid of
> pads that mirrors the SMC-PAD's physical layout. A small child strikes the hardware
> pads, sounds play, and the matching on-screen pad flashes. That is the whole product
> — simplicity and the exact hardware match are the features.
>
> WHAT'S IN THE BOX
>
> - 4×4 grid: 16 pads in the hardware's reading order. Strike a physical pad and its
>   sound plays, and the matching on-screen pad flashes.
> - M-VAVE SMC-PAD support: connect over Bluetooth MIDI — pair inside the app, not in
>   iOS Settings — or plug in via USB-C for zero-configuration play.
> - Built-in kit: all 16 sounds ready on first launch — no download, nothing to
>   configure.
> - Long-press recording: hold a pad, speak into the microphone, and let go — that pad
>   plays your recorded sound for the rest of the session. Recordings stay on your
>   device and disappear when the app quits.
> - Made for small hands: a landscape iPad with large touch targets, so a 4–6-year-old
>   plays independently within a minute of being handed the iPad.
> - Grown-ups sheet: master volume, pad remap, and haptics live behind a grown-ups
>   gesture, so a child mashing pads cannot break or permanently change anything.
>
> Nothing to configure — hand over the iPad and play.

## Keywords

One comma-separated string, Apple's limit: 100 characters including commas.

`drum,pads,MIDI,sampler,kids,music,SMC-PAD,rhythm,instrument,toy,ipad` (68 characters)

## What's New (1.0)

One or two lines.

> First release: connect your M-VAVE SMC-PAD over Bluetooth MIDI or USB-C and strike a
> pad — the built-in kit is ready with zero setup. Long-press any pad to record a
> replacement sound that lives just for this session.

## Privacy

App Store Connect privacy report answer: **Data Not Collected** — this matches
`DrumPad/PrivacyInfo.xcprivacy`'s empty tracking-domain and collected-data-type arrays.

The only permissions the app requests (the two usage keys in `DrumPad/Info.plist`):

- **Microphone** — used only while you hold a pad to record a replacement sound.
- **Bluetooth** — used only to discover and receive MIDI from your wireless pad.

Policy URL: point App Store Connect's "Privacy Policy URL" at the hosted copy of
`docs/privacy-policy.md` (the repo-side draft — fill in its effective date and
contact, host it, then paste the URL during the M5 pass). It is not duplicated here.

## Support

Support URL: point App Store Connect's "Support URL" at the hosted copy of
`docs/support-page.md` (the repo-side draft — fill in its contact, host it, then paste
the URL during the M5 pass). It is not duplicated here.

## Pricing

Pricing — user's decision (PLAN.md §14): **free** or **$2.99 one-time**, no IAP or
subscriptions. This draft does not choose; set the price in App Store Connect at
submission time.
