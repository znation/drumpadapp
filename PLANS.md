# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### App Store submission needs a privacy-policy URL and the repo has no privacy policy: draft `docs/privacy-policy.md` from the privacy posture that already ships (planned 2026-12-11 by the plan role)

**Goal.** Every App Store submission requires a privacy-policy URL — a field App Store Connect asks for even on "Data Not Collected" apps, on the M5 shipping path the queued runbook (`docs/m5-release.md`) walks. Nothing in the repo backs that field today: `git ls-files | grep -i privacy` finds only `DrumPad/PrivacyInfo.xcprivacy` (the manifest) and `PrivacyPromiseWordingTests`, and grep for "privacy policy" across `docs/`, `PLAN.md`, and `BRIEF.md` finds nothing. The manifest, the Info.plist usage strings, and the brief already pin the app's privacy facts; this plan turns them into one hostable draft so the user pastes/hosts it and the M5 pass has something to put in the URL field.

**Approach.**
- New `docs/privacy-policy.md`, a draft (header says so, with a date/contact placeholder for the user to fill — hosting and the URL are the user's) with four sections, each grounded in an artifact that already ships:
  1. Data collected: none — "Data Not Collected", matching the brief, the empty `NSPrivacyTrackingDomains`/`NSPrivacyCollectedDataTypes` arrays in `DrumPad/PrivacyInfo.xcprivacy`, and PLAN.md §12 criterion 6.
  2. Permissions: Microphone — "only while you hold a pad to record a replacement sound", mirroring `DrumPad/Info.plist`'s `NSMicrophoneUsageDescription` and the promise `RootView.micPromptMessage` pins ("Nothing is saved or shared.", via `PrivacyPromiseWordingTests`); Bluetooth — "only to discover and receive MIDI from your wireless pad", mirroring `NSBluetoothAlwaysUsageDescription`.
  3. What stays on the device: settings (remap bindings, master volume, haptics toggle) in UserDefaults via `RemapStore`; recorded sounds are in-memory only and vanish at relaunch (R5, `RecordingSession`); no accounts, no analytics, no network calls at all (verified 2026-12-11: grep of `Sources/` finds no `URLSession`, `NWConnection`, or Network import).
  4. Required-reason API uses, mirroring the manifest's two `NSPrivacyAccessedAPITypes` entries so the hosted policy and `PrivacyInfo.xcprivacy` cannot drift apart in spirit: UserDefaults (CA92.1) for on-device settings; system uptime (35F9.1) for `AppState.defaultClock` and `MicCapture`'s capture deadline.
- `docs/ios-app.md`: one bullet for `docs/privacy-policy.md` in the "What is where" list, next to the `DrumPad/PrivacyInfo.xcprivacy` bullet (the queued m5-release plan puts its own bullet elsewhere in the same list — a different spot in the same file).

**Files touched.** New `docs/privacy-policy.md`; one bullet in `docs/ios-app.md`'s "What is where". No source changes.

**Acceptance criteria.**
- `docs/privacy-policy.md` exists with all four sections above, contains the exact phrase "Data Not Collected", names both permission purposes in wording that matches the two `*UsageDescription` strings in `DrumPad/Info.plist`, and states that recorded sounds are never persisted while settings are stored on-device.
- Every factual claim in the policy greps to a shipped artifact: the manifest's empty arrays and two categories, both usage-description keys, `RootView.micPromptMessage`'s "Nothing is saved or shared.", and the absence of any network API in `Sources/` (the policy asserts no network calls; the criterion verifies it by grep).
- The document contains no markdown link to a file that is not tracked in git; `docs/m5-release.md` is referenced in backticks only (that plan is queued/claimed and may not have merged when this one lands).
- `docs/ios-app.md`'s "What is where" section lists `docs/privacy-policy.md`.
- `swift test` stays green: no test reads `docs/*.md` contents (verified 2026-12-11: `InvariantsIndexTests`/`TestTreePolicyTests` filter `hasPrefix("invariants")`; the only `docs/ios-app.md` mentions under `Tests/` are failure-message strings in `AssetGeneratorMirrorTests`).

## Done
