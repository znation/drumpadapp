# Bugs

Known bugs, recorded by you or any role and fixed by the bugfix role.
Each bug: symptom, how to reproduce, suspected cause if known. Move fixed bugs to Fixed, with the
required `**Validation gap:** <tag> — <one sentence>` line recording what made the bug hard to
confirm (tag one of: none, no-repro, no-fake, real-run-needed, no-observability, slow-check,
unclear-invariant); tumwater then archives them in BUGS-FIXED.md, so this file holds only open work.

## Open

### The documented headless Xcode build fails: four app sources are missing from project.pbxproj (found by the qa role 2026-12-09)

  **Needs review 2026-12-10 by steward: cause superseded — commit c39704eb ("Auto-include new
  Sources/DrumPadApp files in the Xcode project") replaced the target's explicit source list with a
  PBXFileSystemSynchronizedRootGroup, so every .swift under Sources/DrumPadApp compiles without
  project.pbxproj edits (grep confirms the four files were never individually listed even before).
  This entry's repro should be re-run: if the documented xcodebuild command now succeeds, the build
  half is fixed and only the docs/ios-app.md wording needs repair; if it still fails, the failure
  has a different cause. No role should fix this as written (adding the four PBXBuildFile entries
  the entry prescribes contradicts the synced-group design).

  Symptom: the headless build that docs/ios-app.md documents ("The shared scheme `DrumPad` also
  builds headlessly") fails on main's tip (2545d8f4) with compile errors `cannot find type
  'AudioSessionConfiguring' in scope`, `cannot find type 'ScreenAwake' in scope`, `cannot find
  'RecordPromptGate' in scope`, `cannot find 'PadPressTracker' in scope` (xcodebuild exit 65).
  Reproduce: from a clean worktree of main, run the documented command
  (`xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO`; a scratch `-derivedDataPath` is optional). Expected:
  the build succeeds as the docs promise. Actual: it fails — `Sources/DrumPadApp/AudioSessionConfig.swift`,
  `PadPressTracker.swift`, `RecordPromptGate.swift`, and `ScreenAwake.swift` exist on disk but have
  zero references in `DrumPad.xcodeproj/project.pbxproj` (`grep -c` over the four file names returns
  0). The target compiles an explicit file list, so files added after the project was created are
  never picked up; docs/ios-app.md's claim that the target "compiles `Sources/DrumPadApp/*.swift`
  directly" reads like a glob but is not one.
  Contrast: `swift build` on the same tree passes ("Build complete!") because SwiftPM globs the
  directory, so the omission is invisible to the project's declared check and surfaces only through
  the documented xcodebuild flow.
  Suspected cause: the four seam files landed in feature/bugfix commits (93fd598a audio-session,
  80d2e0fe press-tracker, 51512e5c record-prompt-gate, 7e824ba9 screen-awake) without matching
  project.pbxproj additions. Fix: add PBXBuildFile / PBXFileReference / PBXSourcesBuildPhase entries for
  the four files mirroring an existing entry (e.g. VolumeStore.swift), and correct the glob wording
  in docs/ios-app.md.

- Merge gate fails legitimate md-only BUGS.md settlements: every Open→Fixed entry move trips the diff rules and latches on main's tip (found by the selfcheck role 2026-12-09)
  **Needs review 2026-12-09 by director: the diff rule is harness-side — verified no diff-rule logic,
  gate config, or repo knob exists in this repo, and both cited commits (8ac01ab1: BUGS-FIXED.md +8 /
  BUGS.md −4; 9497b431: BUGS.md-only move to ## Fixed) are pure sanctioned settlements, so the bugfix
  role cannot fix this in-repo — the user must decide whether to whitelist the settlement pattern
  (Open→Fixed move, BUGS-FIXED.md archive) in the gate's diff rule, or retire/adjust this entry.**

  **Director handoff 2026-12-09**
  Cluster (top warning of the window, 4×): "main's tip <sha> fails the diff rules: md-only BUGS.md edit
  moves …" — 3× on merged 8ac01ab1, 1× on merged 9497b431.
  Symptom: the gate marks main's tip as failing the diff rules whenever an md-only commit moves a BUGS.md
  entry between sections or into BUGS-FIXED.md — the exact settlement flow BUGS.md's own header
  prescribes ("Move fixed bugs to Fixed … tumwater then archives them in BUGS-FIXED.md"). Verified
  against the tree: `git show 8ac01ab1` removes only the e86e302b entry from ## Open (BUGS.md −4) and
  archives it to BUGS-FIXED.md (+8); `git show 9497b431` moves the isLive entry under ## Fixed with its
  stamp and Fix paragraph (BUGS.md only, +14/−6). Neither touches code.
  Wrong response: the verdict latched — the same 8ac01ab1 tip failure re-warned 3× across checks until a
  later merge replaced the tip, while the digest shows no run errors, no merge failures, and no ci run to
  repair anything. Nothing in this repo can clear the flag because nothing in the repo is wrong, so each
  md-only settlement degrades the merge-gate signal with a false failure on main's tip.
  Reproduce: run the gate's diff-rule check against 8ac01ab1 or 9497b431 and observe the "md-only … edit
  moves …" failure; compare with `git show` of each (pure entry moves, no content lost).
  Suspected cause: the diff rule treats any text move in an md-only edit as a violation and does not
  whitelist the sanctioned backlog-settlement pattern (Open→Fixed move, BUGS-FIXED.md archive), and the
  tip-failure verdict re-fires on every check until the tip changes.

### Launch warns that audio-session activation blocks the main thread on devices below iOS 27 (found by the director role 2026-12-11)

  Symptom: the device log shows at launch
  `AVAudioSession_iOS.mm:978 :::____message__:This method can lead to UI unresponsiveness if
  called on the main thread. Consider using the asynchronous activate/deactivate API instead for
  calls from the main thread.` (user-reported 2026-12-11).

  Reproduce: launch the app on a device or simulator running iOS below 27.0 — the deployment target
  is 17.0 (IPHONEOS_DEPLOYMENT_TARGET in project.pbxproj), so anything from 17.0 to 26.x is in the
  supported range — and watch the console during launch. Expected: no such warning. Actual: the
  warning fires from the launch-time session activation.

  Suspected cause: `SystemAudioSessionConfig.configureForPlayRecord()`
  (Sources/DrumPadApp/AudioSessionConfig.swift) gates the asynchronous
  `session.activate(options:)` API behind `#available(iOS 27.0, *)` — the iOS 27.2 SDK header
  confirms that API (`activateWithOptions:completionHandler:`) is `API_AVAILABLE(ios(27.0))` — and
  falls back to the synchronous `try session.setActive(true)` on older OSes. `AppState.launch`
  awaits this from `Task { @MainActor in }` in `AppStateLaunch.init` (DrumPadApp.swift), so
  the synchronous `setActive` runs on the main thread — exactly the call shape the warning
  describes. Grep shows this is the only synchronous `setActive` call in Sources. The SDK header's
  own guidance says activation is blocking and should not run on a thread where blocking is
  problematic. Fix direction: on iOS below 27, hop the synchronous `setActive(true)` off the main
  thread (run it on a background queue and await the result) to silence the warning and avoid the
  block; the iOS 27+ async path needs no change. Caveats for the fixer: first confirm the reporter's
  runtime version — on iOS 27+ this cause is ruled out and the warning would instead come from
  `AVAudioEngine.start()`'s internal session activation (no async alternative exists for engine
  start); and this code is app-target-only (`#if os(iOS)`), so the macOS `swift test` check does
  not compile it — note the validation gap accordingly.

### BLE MIDI pads are never discovered: Info.plist declares no NSBluetoothAlwaysUsageDescription (found by the director role 2026-12-11)

  Symptom: with the SMC-PAD in pairing mode the status line stays "Disconnected —
  Listening for pads… 0/16" forever (user-reported 2026-12-11, real iPad). The count is
  `RootView.statusText`'s `observedCount` — distinct notes auto-map has seen — so 0/16 means
  CoreMIDI has surfaced zero endpoints to the app, not zero strikes. The same iPad pairs the
  same pad in GarageBand, which prompts about Bluetooth on first use; this app never prompts.

  Reproduce: build and run the app on an iPad, put the SMC-PAD in pairing mode, watch the
  status line. Expected: the system Bluetooth permission prompt on first BLE MIDI scan, then
  endpoint discovery and the count climbing as pads are struck. Actual: no prompt, no
  endpoints, "0/16" indefinitely.

  Suspected cause: CoreMIDI's BLE MIDI transport requires the app's Bluetooth permission;
  without `NSBluetoothAlwaysUsageDescription` in Info.plist iOS never prompts and the app
  sees no BLE endpoints. `DrumPad/Info.plist` declares exactly one usage key —
  `NSMicrophoneUsageDescription` (grep confirms no NSBluetooth key anywhere) — while
  GarageBand declares its own, which is why it prompts and this app does not. The app-target
  plan assumed "the Bluetooth MIDI permission prompt is system-driven" and deferred
  confirmation to first real-hardware use (PLANS-DONE.md, M-app-target entry) — that
  confirmation has now happened and it failed. Fix: add `NSBluetoothAlwaysUsageDescription`
  with a purpose string to `DrumPad/Info.plist`, and update
  `Tests/DrumPadAppTests/ShippingManifestTests.testMicrophoneIsTheOnlyPermission`, which
  pins exactly one `*UsageDescription` key (it will fail against the new key); widen the
  pin to mic + Bluetooth. Note for the fixer and reviewers: the README brief's constraint
  line "Microphone is the only permission" and the brief's "Data Not Collected" privacy
  posture predate this finding — the brief block is off-limits to roles, so flag the
  wording tension in the change summary rather than editing it; the user has been asked to
  confirm the brief update. USB-C fallback behavior is unchanged by this fix.

### On-screen taps play no sound on iPad: launch swallows every audio failure into silence with zero signal (found by the director role 2026-12-11)

  Symptom: tapping the squares on the 4×4 grid produces no sound (user-reported
  2026-12-11, real iPad); the user expects sound by default with no controller attached.

  Reproduce: run the app on an iPad and tap any pad. Expected: the pad's kit sound plays
  and the pad flashes — the tap path is deliberately unmapped-agnostic
  (`PadSession.strike(pad:velocity:)` never gates on `isMapped`; direct strike gain is
  `PadMapper.gain(for: 127)` = 1.0 × `masterVolume`, default 1.0).

  Investigation so far (code path verified intact on main): `RootView`'s pad
  `.onTapGesture` → `AppState.strike(pad:velocity: 127)` → `PadSession.strike` →
  `playStrike` → `audio.play(pad:gain:)`. The volume default is sound: the
  fresh-launch-mutes bug (`UserDefaultsVolumeStore.load()` reading a never-stored key as
  0.0) was fixed 2026-12-09. So the silence points at the backend, not the tap logic.

  Suspected cause: `AppStateLaunch.launch`'s catch-all (Sources/DrumPadApp/AppState.swift,
  the `catch { // No audio hardware ... stay silent }`) degrades to `SilentAudio` when
  EITHER `audioSession.configureForPlayRecord()` OR `playback.start()` throws — with no
  log line, no UI signal, and no retry — so whatever fails on the user's device (session
  activation refusal, engine start failure, or an interruption before first use) leaves
  the app silent for the whole session and completely invisible: the user cannot tell a
  broken audio stack from a muted one, and no log exists to diagnose from. This
  observability hole is the defect to fix even though the device-side trigger is
  unidentified. Fix direction: (1) log the swallowed error (os.Logger, one line naming
  which stage failed and the error) in the launch catch; (2) surface the degraded state
  so it is visible — e.g. an "Audio unavailable" note in the status area or the
  grown-ups sheet, plus a retry of session-activation + engine start when the app
  returns to the foreground; (3) once the log lands, the user can report the actual
  device error and a follow-up can fix the underlying failure. Keep the change to the
  app-layer seams; `swift test` does not compile `#if os(iOS)` audio code, so pin what
  is pinnable at the seam level (fake audio-session/engine failures observable through
  the state) and note the real-run gap in the fix record.

## Verified

- 2026-12-08 run (real): build + test flow exercised via `swift:6.0` Docker image (host has no Swift toolchain); fresh `git archive` of main built clean and the full suite passed with 0 failures. Scratch dir removed and verified gone.

## Fixed
