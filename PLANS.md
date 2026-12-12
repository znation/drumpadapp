# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### App Store submission needs listing metadata the repo has none of: draft `docs/store-listing.md` from the brief and the privacy posture that already ships (planned 2026-12-11 by the plan role)

**Goal.** App Store Connect asks for listing metadata at submission — app name, subtitle, description, keywords, and a What's New line — and the repo has no draft of any of it (grep of `docs/`, `PLANS-DONE.md`, and `BRIEF`/`PLAN` for "store listing", "subtitle", and "keywords" finds nothing; the only submission-path docs are `docs/m5-release.md`, whose §3 walks Archive → Upload → privacy answer but stops before the text fields, and the queued privacy-policy draft covers the policy URL, not the listing). Writing the pitch at upload time risks copy that contradicts the shipped privacy posture ("Data Not Collected"; mic + Bluetooth as the only permissions, per the user's answered Option 1 in QUESTIONS.md) or over-claims past the brief's non-goals. This plan turns the brief and the artifacts that already ship into one editable draft the user pastes into App Store Connect.

**Approach.** One new document, `docs/store-listing.md`, drafted (not final — the header banner says the copy is the user's to edit before submission) from these existing sources of truth, with nothing invented:

- The README brief block: the product pitch ("Koala Sampler distilled to its essence", 4×4 grid mirroring the SMC-PAD, zero-setup first launch, session-only recordings), the audience (a 4–6-year-old handed the iPad; the grown-ups sheet for setup), and the non-goals (no accounts, no cloud, no sharing, no FX chains) — the description is written from these, and no sentence claims anything on the "Not this" list.
- `DrumPad/Info.plist`'s two usage keys and `DrumPad/PrivacyInfo.xcprivacy`: the listing's privacy note states "Data Not Collected" and names Microphone and Bluetooth as the only permissions (the corrected wording — the README brief block's "Microphone is the only permission" line is a known-stale open question and must not propagate into the draft). The privacy section points at `docs/privacy-policy.md` (the queued draft) for the hosted policy instead of duplicating it; if that file is not yet on disk when implemented, the section says the policy draft is coming and hosts nothing.
- PLAN.md §14: pricing is the user's call ("free or $2.99 one-time, no IAP"), so the draft carries a one-line "Pricing — user's decision" note listing both options rather than choosing.
- Hardware facts from PLAN.md §4 / the brief: the draft names M-VAVE SMC-PAD compatibility over Bluetooth MIDI and USB-C in the description, since the exact-hardware match is the brief's stated selling point.

The document carries labeled blocks, one per App Store Connect field: **App name** (2–3 candidates, each within Apple's 30-character limit), **Subtitle** (one line, within 30 characters), **Description** (within 4096 characters), **Keywords** (one comma-separated string within 100 characters including commas, drawn from the brief's own vocabulary — e.g. drum, pads, MIDI, sampler, kids, music, SMC-PAD), **What's New (1.0)** (one or two lines), and **Privacy** (the Data-Not-Collected note + policy pointer above).

Finally, `docs/m5-release.md` §3 gains one pointer line so the release pass links to the listing draft at the step where the text fields get filled.

**Files touched.**
- `docs/store-listing.md` (new).
- `docs/m5-release.md` (one pointer line in §3).

**Acceptance criteria.**
- `docs/store-listing.md` exists, opens with a line marking the copy a DRAFT for the user to edit before submission, and contains the six labeled blocks above (App name, Subtitle, Description, Keywords, What's New, Privacy).
- Field limits hold as observable character counts of the file's blocks: every App name candidate and the Subtitle are at most 30 characters; the Keywords string is at most 100 characters including commas; the Description is at most 4096 characters.
- The Privacy block states "Data Not Collected" and names Microphone and Bluetooth as the only permissions — matching `DrumPad/Info.plist`'s `NSMicrophoneUsageDescription` + `NSBluetoothAlwaysUsageDescription` and the manifest's empty collected/tracking arrays — and contains no stale "Microphone is the only permission" wording.
- No sentence in the Description claims a brief non-goal (account, cloud, sharing, analytics, FX chains, sequencer, sample manager, IAP/subscription), and the description names SMC-PAD Bluetooth MIDI and USB-C compatibility.
- Pricing appears only as the "user's decision" note listing free and $2.99 one-time (PLAN.md §14), never as a chosen price.
- `docs/m5-release.md` §3 contains a link to `docs/store-listing.md`.
- `swift test` stays green: no test reads non-invariants `docs/` file contents (as with the m5-release and privacy-policy plans — re-verify with the same grep at implementation time: `InvariantsIndexTests`/`TestTreePolicyTests` filter the `invariants` prefix).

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

## Done
