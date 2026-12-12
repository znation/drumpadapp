# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### The App Store submission kit has the policy URL (`docs/privacy-policy.md`, merged) and the queued listing text (`docs/store-listing.md`), but nothing covers App Store Connect's required screenshots: draft `docs/store-screenshots.md`, a capture runbook grounding every recommended screen in UI the app already ships (planned 2026-12-11 by the plan role)

**Goal.** App Store Connect requires at least one screenshot per required iPad display size at submission, and the repo has no guidance for producing them: grep of `docs/`, `PLAN.md`, `PLANS.md`, and `PLANS-DONE.md` for "screenshot" finds nothing, `docs/m5-release.md` §3 walks Archive → Upload → the privacy answer but stops before the screenshot fields, and the queued `docs/store-listing.md` draft covers text fields only. Without a runbook, the user captures whatever is on screen at upload time — risking shots that show a state the app does not ship, claim a brief non-goal, or miss the product's selling points (the 4×4 grid mirroring the SMC-PAD, the session-recording corner marker, the grown-ups sheet). This plan turns the shipped UI surface into one capture checklist the user works through on a simulator before filling the screenshot fields.

**Approach.** One new document, `docs/store-screenshots.md`, opening with the same DRAFT banner style the other submission docs use (the copy and the final shot selection are the user's to make before submission), with three sections:

- **How to capture** — the concrete path: run the app in the iOS Simulator (the same headless-built scheme `docs/ios-app.md` documents), capture in **landscape** (the brief is landscape-first and `DrumPad/Info.plist` ships `UIInterfaceOrientationLandscapeLeft`/`UIInterfaceOrientationLandscapeRight`), and save with `xcrun simctl io booted screenshot <file>.png`. The doc states that the required display sizes are whatever the App Store Connect screenshot fields request at upload time, and hardcodes no pixel dimensions (none are verifiable in this repo, and Apple changes the classes).
- **Recommended screens** — a short list of states the app already ships, each naming the source file or symbol that renders it so the list stays grep-checkable against the code: the main 4×4 grid with the status line (`RootView.swift`, `RootView.statusText`), a pad holding a session recording with its white corner marker (`RootView.swift`'s "Session-recording marker"), the grown-ups sheet open with its volume/remap/sweep rows (`GrownUpsSheet.swift`), an in-flight "Test all pads" sweep flash (`GridSessionState` flash mirrored through `RootView`), a record gesture armed (`RecordingGesture.swift`), and the Bluetooth-blocker or connection-help read-out (`BluetoothStatus.swift`, connection help in `RootView`). No screen may depict or imply a brief non-goal (account, cloud, sharing, analytics, FX chains, sequencer).
- **How the shots serve the listing** — one paragraph pointing at `docs/store-listing.md` (the queued text-field draft) and `docs/m5-release.md` §3 (the upload pass), so the three submission docs cross-reference without duplicating each other.

The plan deliberately does **not** edit `docs/m5-release.md` or `docs/store-listing.md` — the in-flight store-listing plan adds its own pointer line to m5-release §3, and touching the same region from two plans invites a merge conflict; cross-references are by path only.

**Files touched.**
- `docs/store-screenshots.md` (new).
- `docs/ios-app.md` (one bullet in the shipping-artifacts list, next to the existing `docs/privacy-policy.md` and `docs/m5-release.md` bullets, same pattern).

**Acceptance criteria.**
- `docs/store-screenshots.md` exists, opens with a line marking it a DRAFT for the user to edit before submission, and contains the three sections above.
- The How-to-capture section names `xcrun simctl io booted screenshot` and requires landscape capture, matching `DrumPad/Info.plist`'s landscape keys and the brief's landscape-first constraint; it contains no hardcoded screenshot pixel dimensions.
- Every recommended screen names a state and source file/symbol that exists in the repo at implementation time (each named symbol greps: `RootView.swift`, `GrownUpsSheet.swift`, `RecordingGesture.swift`, `BluetoothStatus.swift`, `GridSessionState`), and no recommended screen or sentence implies a brief non-goal.
- The document cross-references `docs/store-listing.md` and `docs/m5-release.md` by path.
- `docs/ios-app.md`'s artifact list contains a bullet linking `docs/store-screenshots.md`.
- `swift test` stays green: no test reads non-invariants `docs/` file contents (same filter facts as the m5-release, privacy-policy, and store-listing plans — re-verify with the same grep at implementation time).

### The App Store submission kit covers the privacy URL, the listing text fields, and screenshots, but nothing covers App Store Connect's "Notes for Review" field — draft `docs/app-review-notes.md`, grounded in the hardware-free reviewer path the app already ships (planned 2026-12-11 by the plan role)

**Goal.** The app's core experience depends on external hardware (an M-VAVE SMC-PAD over Bluetooth MIDI), and App Review routinely stalls or rejects hardware-dependent apps when the notes do not tell the reviewer how to exercise them (the hardware side is captured for the team in `docs/m0-capture.md`, but the reviewer-facing notes field has no draft anywhere: grep of `docs/`, `PLAN.md`, `PLANS-DONE.md`, and `BRIEF.md` for "review note", "notes to reviewer", and "app review" finds nothing that covers the submission field — `docs/licenses.md` mentions App Store reviewers only as consumers of the provenance record). The app already ships a complete hardware-free path — on-screen taps strike pads (`RootView.swift`'s `.onTapGesture` → `appState.strike`), long-press records with the mic pre-prompt (`RecordPromptGate.swift`, `MicPermission.swift`), and the grown-ups sheet holds every setting (`GrownUpsSheet.swift`) — but nothing tells a reviewer that, so a reviewer without an SMC-PAD may see "Listening for pads… 0/16" and reject the app as incomplete. This plan turns the shipped UI into one reviewer-notes draft the user pastes into App Store Connect.

**Approach.** One new document, `docs/app-review-notes.md`, opening with the same DRAFT banner style the other submission docs use (the copy is the user's to edit before submission), with five labeled sections:

- **What the app is** — two or three sentences from the README brief block's pitch: a 16-pad drum toy for iPad mirroring the SMC-PAD; no account, no login, no purchase wall; all 16 kit sounds playable on first launch with zero setup.
- **Reviewing without the hardware (the reviewer path)** — states plainly that the reviewer can play the entire product with fingers only: quick tap on an on-screen pad strikes it (sound + flash), long-press a pad to record a mic replacement (with the app's own mic pre-prompt), and the grown-ups sheet holds volume, remap, sweep, and diagnostics. Each claim names the shipping symbol it is grounded in (`RootView.swift` `.onTapGesture`/`appState.strike`, `RecordPromptGate.swift`, `GrownUpsSheet.swift`) so the section stays grep-checkable.
- **Reviewing with the SMC-PAD** — connect inside the app, never in iOS Settings (Settings-level pairing breaks the connection — the same warning `docs/ios-app.md`'s Bluetooth MIDI notes section gives), then auto-map picks up the controller's notes; pads flash on strike.
- **Permissions** — Microphone (record a session-only replacement sound) and Bluetooth (BLE MIDI discovery) are the only two permissions, matching `DrumPad/Info.plist`'s `NSMicrophoneUsageDescription` + `NSBluetoothAlwaysUsageDescription`; nothing is collected — "Data Not Collected", pointing at `docs/privacy-policy.md` rather than duplicating it. The stale "Microphone is the only permission" wording must not appear.
- **Demo video and contact** — a placeholder block: Apple commonly requests a short demo video for hardware-dependent apps; the user records one and pastes the link here, and fills in the review-contact line. No URL is invented.

The document cross-references `docs/store-listing.md`, `docs/store-screenshots.md`, `docs/m5-release.md`, and `docs/privacy-policy.md` by path only. The plan deliberately touches **no existing file**: the in-flight store-listing plan adds its own pointer line to `docs/m5-release.md` §3 and the queued store-screenshots plan adds a bullet to `docs/ios-app.md`'s artifact list — editing those regions from a third plan invites merge conflicts.

**Files touched.**
- `docs/app-review-notes.md` (new; no other file changes).

**Acceptance criteria.**
- `docs/app-review-notes.md` exists, opens with a line marking it a DRAFT for the user to edit before submission, and contains the five labeled sections above.
- The hardware-free section names the three reviewer-reachable behaviors (tap-to-strike, long-press record with mic pre-prompt, grown-ups sheet settings) and each names a symbol that exists in the repo at implementation time (`RootView.swift`, `RecordPromptGate.swift`, `MicPermission.swift`, `GrownUpsSheet.swift`); the hardware section carries the "connect in-app, not in iOS Settings" warning.
- The Permissions section states "Data Not Collected" and names Microphone and Bluetooth as the only permissions, and contains no "Microphone is the only permission" wording.
- No sentence claims a brief non-goal (account, cloud, sharing, analytics, FX chains, sequencer, sample manager, IAP/subscription), and the Demo-video block is a placeholder with no invented URL.
- The document cross-references `docs/store-listing.md`, `docs/store-screenshots.md`, `docs/m5-release.md`, and `docs/privacy-policy.md` by path, and `git status` shows the change touches only the new file.
- `swift test` stays green: no test reads non-invariants `docs/` file contents (same filter facts as the m5-release, privacy-policy, store-listing, and store-screenshots plans — re-verify with the same grep at implementation time).

## Done
