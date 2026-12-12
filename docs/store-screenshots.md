# App Store Screenshots — DRAFT

> **Draft — the user edits and selects the final shots before submission.** This is
> the repo-side capture runbook for App Store Connect's required screenshot fields.
> Which shots are selected, and their order, are the user's call; this document only
> grounds each recommended screen in UI the app already ships. The upload pass it
> feeds is `docs/m5-release.md` §3; the listing text the shots serve is the
> store-listing text-field draft at `docs/store-listing.md` — a DRAFT the user
> edits and owns.

## How to capture

Run the app in the iOS Simulator — the same scheme `docs/ios-app.md` documents — and
capture in **landscape**: the brief is landscape-first and `DrumPad/Info.plist`'s
`UISupportedInterfaceOrientations~ipad` leads with
`UIInterfaceOrientationLandscapeLeft`/`UIInterfaceOrientationLandscapeRight`. Set the
simulator orientation ( Simulator menu → Device → Rotate Left/Right, or the
⌘←/⌘→ shortcut) before each capture.

Save each shot with:

```
xcrun simctl io booted screenshot <file>.png
```

The required display sizes are whatever the App Store Connect screenshot fields ask
for at upload time (Apple changes the required classes; nothing in this repo pins
them). This document deliberately hardcodes no pixel dimensions — check the fields
in App Store Connect, capture at the simulator's native landscape size, and let
Xcode/App Store Connect tell you if a size is missing.

## Recommended screens

Each entry names a state the app already ships and the source that renders it, so
the list stays checkable against the code. No shot may depict or imply a feature
the brief does not promise (no accounts, cloud, sharing, analytics, FX chains, or
sequencers exist in this app).

1. **The main 4×4 grid with the status line** — the product's face: a 4×4 pad grid
   mirroring the SMC-PAD, with the connection/mapping status line above it.
   Source: `Sources/DrumPadApp/RootView.swift` (`RootView.statusText`).
2. **A pad holding a session recording, with its white corner marker** — shows the
   recording playback feature. Source: `Sources/DrumPadApp/RootView.swift`
   (the "Session-recording marker" corner dot).
3. **The grown-ups sheet open** — the ⚙️ sheet with its Remap, Master volume, and
   Sounds (test-all-pads sweep) rows. Source: `Sources/DrumPadApp/GrownUpsSheet.swift`.
4. **An in-flight "Test all pads" sweep flash** — pads lighting in sequence; shows
   the app is alive and fun. Source: `Sources/DrumPadCore/GridSessionState.swift`
   (flash timing) mirrored through `RootView`'s `flashingPads`.
5. **A record gesture armed** — the hold-to-record gesture mid-press, ready to arm.
   Source: `Sources/DrumPadApp/RecordingGesture.swift` (armed gesture state).
6. **The Bluetooth-blocker or connection-help read-out** — honest state handling for
   reviewers on hardware-free simulators: the blocker row or the connection help.
   Source: `Sources/DrumPadApp/BluetoothStatus.swift`; connection help rendered in
   `Sources/DrumPadApp/RootView.swift`.

## How the shots serve the listing

The shots back the text fields in the store-listing draft at
`docs/store-listing.md` (the app name, subtitle, description, keywords) and feed
the screenshot fields
walked in `docs/m5-release.md` §3 (Archive and TestFlight). Capture the list above
once on the simulator, pick the final shots, and fill the App Store Connect fields
from those three documents without duplicating each other.
