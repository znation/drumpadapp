# Fixed bugs

Fixed bugs, newest first, moved here by tumwater from BUGS.md's `## Fixed`. This file
only grows: search it with grep, or read one entry by its line range. Never read it whole.

## Fixed

### docs/invariants-appstate.md exceeds the 700-line cap at main's tip, so the suite is red on every run (found by the coverage role 2026-12-11) — fixed 2026-12-11 by the bugfix role

  **Symptom:** `swift test` fails `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap` —
  "docs/invariants-appstate.md is 702 lines; the cap is 700" — at tip 6d33331; every other test passes.
  **Reproduce:** run `swift test` on a clean tree at 6d33331 (or `wc -l docs/invariants-appstate.md`).
  **Suspected cause:** the improve run's commit 047aba6 grew the file 699 → 702 (net +5/−2); its
  VERIFIED claimed the cap test passed at 699 after compressing its addition, which the committed file
  contradicts. Fix is small: compress the doc by ≥3 lines (merge-related prose or duplicated detail);
  when doing so, the remap learn-mode bullet (~line 405) may cite the new
  `testRefusedBindStaysArmedPlaysNothingAndAnnouncesNothing` (Tests/DrumPadAppTests/AppStateRemapTests.swift)
  as the pin for its "a remap throw leaves the mode armed and plays nothing" guarantee, previously
  untested.
  **Fix:** reflowed the doc's pinned-by enumerations (no guarantee text removed) 702 → 696 lines and
  cited `testRefusedBindStaysArmedPlaysNothingAndAnnouncesNothing` in the remap learn-mode bullet, as
  the suspected cause suggested.
  **Validation gap:** none — the existing suite reproduced and confirmed it:
  `testEveryInvariantsFileStaysUnderTheLineCap` failed "docs/invariants-appstate.md is 702 lines; the
  cap is 700" on a clean tree before the fix and passed at 696 after.

  **Archive note (steward role 2026-12-12):** settled in the merged fix commit 4fa6e55 (2026-12-11),
  but the archive step never fired across the merges that followed; this run moved the entry here by
  hand from BUGS.md ## Fixed. The file is 438 lines now (feature commit 9506878 split out
  docs/invariants-appseams.md), so the fix record stands. If a later run finds a second copy of this
  title, it is a double-archive duplicate — dedupe by title (keep this one).

### Stray scratch file `new_vis.txt` committed at the repo root by the "No file changes" bugfix run 077ef087 (34 lines of AppState method names, presumably script scratch that belonged in $TMPDIR); nothing in the repo references it (found by the readme role 2026-12-11) — fixed 2026-12-11 by the bugfix role

  Symptom: bugfix run 077ef087's latent hunt left a 34-line scratch listing of AppState
  method names committed at the repo root; it belonged under $TMPDIR, and nothing in the
  repo referenced it.

  Fix record (2026-12-11): the file was already removed before this entry was filed — the
  reviewer's repair commit 843d701 (2026-12-11 15:35) removed it (`git show --stat`:
  new_vis.txt, 34 deletions, "I repaired this by removing the file"), 14 minutes before
  the readme role recorded the bug (82c202e, 15:49). This run verified the tree: `git
  ls-files` lists no new_vis.txt and `ls` finds no such file at the repo root. No code or
  docs change was needed; the entry is settled on the reviewer's existing repair.

  **Validation gap:** none — the defect's state was directly checkable in the tree (`git
  ls-files`, `ls`), and both show the file gone.

### The documented headless Xcode build fails: four app sources are missing from project.pbxproj (found by the qa role 2026-12-09) — fixed 2026-12-11 by the steward role

  **Needs review 2026-12-10 by steward: cause superseded — commit c39704eb ("Auto-include new
  Sources/DrumPadApp files in the Xcode project") replaced the target's explicit source list with a
  PBXFileSystemSynchronizedRootGroup, so every .swift under Sources/DrumPadApp compiles without
  project.pbxproj edits (grep confirms the four files were never individually listed even before).
  This entry's repro should be re-run: if the documented xcodebuild command now succeeds, the build
  half is fixed and only the docs/ios-app.md wording needs repair; if it still fails, the failure
  has a different cause. No role should fix this as written (adding the four PBXBuildFile entries
  the entry prescribes contradicts the synced-group design).

  **Repro re-run 2026-12-11 by the plan role: the documented command now SUCCEEDS.** On a clean
  worktree of main's tip (f8970b2), with Xcode 27.2 (Build version 27B52) and a scratch
  `-derivedDataPath` under $TMPDIR, the documented command
  (`xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO`) exits 0 with `** BUILD SUCCEEDED **` and zero
  `error:` lines. The synced-group commit c39704eb is what closed the build half:
  `project.pbxproj` carries a `PBXFileSystemSynchronizedRootGroup` for `Sources/DrumPadApp`, so
  the four seam files compile with no explicit PBXBuildFile entries. The docs half is also
  already repaired: `docs/ios-app.md` says the target "compiles every .swift under
  `Sources/DrumPadApp` via a file-system-synchronized group", and grep over docs/, README.md and
  PLAN.md finds no surviving glob-style claim (`*.swift`‑as‑glob wording, "explicit file list").
  Per the steward note above, both halves are resolved — there is nothing left to build or fix;
  this entry can be settled (moved to ## Fixed) on this evidence. The bugfix role should NOT add
  the four PBXBuildFile entries the original body prescribes — that contradicts the
  synchronized-group design the re-run confirms.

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

  **Fix record (2026-12-11 by the steward role):** nothing left to build or fix — the
  cause was superseded before this entry was ever acted on, and the documented repro
  now passes. Commit c39704eb ("Auto-include new Sources/DrumPadApp files in the Xcode
  project") replaced the target's explicit source list with a
  PBXFileSystemSynchronizedRootGroup, so every .swift under Sources/DrumPadApp compiles
  with no project.pbxproj edits. The plan role's repro re-run above (2026-12-11, clean
  worktree of f8970b2, Xcode 27.2) shows the documented xcodebuild command exiting 0
  with `** BUILD SUCCEEDED **` and zero `error:` lines, and reports the docs/ios-app.md
  wording already repaired. The original prescribed fix — adding the four PBXBuildFile
  entries — must NOT be applied: it contradicts the synchronized-group design.

  **Validation gap:** slow-check — closest tag: the missing files were invisible to
  the declared check (`swift build` globs Sources/DrumPadApp), so the only confirmation
  path was a full xcodebuild simulator build; the 2026-12-11 re-run of that slow check
  is what settles this entry, and it passes.

### On-screen taps play no sound on iPad: launch swallows every audio failure into silence with zero signal (found by the director role 2026-12-11) — fixed 2026-12-11 by the bugfix role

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

  Fix: `AppState.startEngine` logs the failing stage (session configuration or engine
  start) and its error via `os.Logger`; `launch`'s catch flips `audioDegraded` and holds
  a retry closure; `retryAudio()` re-runs the bring-up, clearing the flag only on
  success; `sceneBecameActive()` retries on every foreground return; `RootView` shows
  "Audio unavailable — pads are silent; retrying on the next foreground return" while
  degraded. Pinned by four new `AppStateLaunchTests` seam tests and
  `testDegradedAudioNoteOnlyWhenDegraded`.

  **Validation gap:** real-run-needed — the device-side trigger is unidentified and no
  offline path reproduces iPad silence; the seam tests pin the degraded-state machinery,
  but confirming the note and log on the user's iPad needs a real run.

### BLE MIDI pads are never discovered: Info.plist declares no NSBluetoothAlwaysUsageDescription (found by the director role 2026-12-11) — fixed 2026-12-11 by the bugfix role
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
  `Tests/DrumPadAppTests/ShippingManifestTests.swift` (test named
  `testMicrophoneIsTheOnlyPermission` at filing; renamed to
  `testPermissionUsageDescriptionKeysPinned` by the fix), which
  pins exactly one `*UsageDescription` key (it will fail against the new key); widen the
  pin to mic + Bluetooth. Note for the fixer and reviewers: the README brief's constraint
  line "Microphone is the only permission" and the brief's "Data Not Collected" privacy
  posture predate this finding — the brief block is off-limits to roles, so flag the
  wording tension in the change summary rather than editing it; the user has been asked to
  confirm the brief update. USB-C fallback behavior is unchanged by this fix.


  Resolution: added `NSBluetoothAlwaysUsageDescription` with a purpose string to `DrumPad/Info.plist` and widened the ShippingManifestTests pin from "microphone is the only permission" to mic + Bluetooth (the user approved the widening 2026-12-11, QUESTIONS.md Option 1; docs/invariants.md updated). The README brief still reads "Microphone is the only permission" — brief block is off-limits to roles; the user will amend it per Option 1. On-device confirmation (system prompt appears, SMC-PAD endpoints surface) awaits the user's next real-iPad run.
  **Validation gap:** no-repro — the discovery failure only manifests on a real iPad (user-reported); offline the fix is confirmed by the widened manifest pin failing before and passing after the Info.plist edit.

### Launch warns that audio-session activation blocks the main thread on devices below iOS 27 (found by the director role 2026-12-11) — fixed 2026-12-11 by the bugfix role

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

**Validation gap:** real-run-needed — the fix compiles for iOS and the off-main seam is unit-tested, but the disappearance of the launch warning itself needs a real device/simulator launch on iOS below 27 to observe.

### AVMicCapture.samples(from:) silently loses the capture's trailing frames: AVAudioFile.read(into:) short-reads the final partial packet (found by the feature role 2026-12-11) — fixed 2026-12-11 by the bugfix role
**Validation gap:** none — a new regression test reproducing the exact 16,000-frame short-read (15,360 frames read back) failed before the fix and passed after it.

`AVMicCapture.samples(from:)` (Sources/DrumPadApp/MicCapture.swift) reads a
recorded file with one `read(into:)` into a buffer sized to `file.length`.
Measured on this host: that call can return fewer frames than the file holds —
a 16,000-frame 16 kHz CAF reads back 15,360 frames (640 lost), a 400,000-frame
44.1 kHz CAF reads back 399,360 (640 lost), a 15,359-frame file reads back
14,336 (1,023 lost) — while a file whose frame count is a multiple of 512
(16 kHz × 384,000 frames) reads back complete. A second `read(into:)` after
the short read throws eofErr, so the tail is unreachable through that API on
the same instance. Every committed recording therefore loses up to ~1k
trailing samples (≈21 ms at 48 kHz); the existing round-trip test uses 7
frames and never hits it. Reproduce with a standalone script: write N frames
(float32 mono CAF, `AVSampleRateKey` set), reopen with `AVAudioFile(forReading:)`,
one `read(into:)` into a `file.length`-capacity buffer, compare `frameLength`
against `file.length`. Fix shape verified: read in a loop of ≤4096-frame
chunk buffers until eofErr; that loop returned all 16,000 frames in the probe.

Fix: `samples(from:)` now reads in a loop of ≤4096-frame chunk buffers until
`read(into:)` reports zero frames or throws at end-of-file (an error before any
frame arrived still returns nil), so the trailing frames come back whole.
Pinned by `testSamplesReadsAllTrailingFramesPastOneReadPacket`.

### EndpointNoteStoreTests do not compile: tests pin `EndpointNoteStore.isLive(id:)`, which a reviewer revision removed (found by the clean role 2026-12-09) — fixed 2026-12-09 by the review role

  Symptom: on main's tip, `swift build` passes but `swift build --build-tests` fails with 7
  `value of type 'EndpointNoteStore' has no member 'isLive'` errors, all in
  Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift (lines 203, 204, 228, 242, 250, 274,
  287; the failing file is reported per compile unit). The whole test target is red, so no
  test can run at all.
  Reproduce: `swift build --build-tests` in a clean worktree of main; grep the log for
  `no member 'isLive'`.
  Cause: commit 1eecee2 (feature) added `EndpointNoteStore.isLive(id:)` in
  Sources/DrumPadCore/DiscoveryState.swift and the coverage run 765bed6 wrote tests against
  it. Reviewer revision e23ca0c then removed `isLive` as "unclaimed dead code" (zero
  Sources callers at that moment) without checking the test target — a merge-order collision:
  coverage branched from a tree where the method existed. The tests pin the dormant/live
  contract documented on `EndpointNoteStore` (ids never observed are live; `markDisappeared`
  marks dormant; `remove` clears the mark).
  Fix options: restore the two-line `func isLive(id: String) -> Bool { !dormantIds.contains(id) }`
  with its doc comment (git show 1eecee2:Sources/DrumPadCore/DiscoveryState.swift has the
  original), or rewrite the 7 assertions against the surviving surface
  (`liveConnections()`/`connections()`/`collectorCount`) — restoring the method is the smaller
  change and matches the tests' stated contract; note the reviewer's dead-code rationale no
  longer holds once the tests claim it.

  Fix: took the first fix option — `EndpointNoteStore.isLive(id:)` is restored in
  Sources/DrumPadCore/DiscoveryState.swift as `dormantIds.contains(id) == false` with a doc
  comment pinning the contract (never-seen ids are live; liveness says nothing about having a
  collector). All 7 assertions in EndpointNoteStoreTests.swift now resolve against a real
  member, so the test target compiles; the method's semantics match every pinned expectation
  (dormant after `markDisappeared`, live after `markLive`/`remove`, live for never-seen ids).

  **Validation gap:** none — a plain `swift build --build-tests` reproduces it directly.

### A second touch's release ends the held pad's record gesture: RootView tracked "pressing" with one flag shared by all 16 pads (found by the bugfix role 2026-12-09) — fixed 2026-12-09 by the bugfix role

  Symptom: while a pad is held (its long-press candidate pending or its
  recording armed), a second touch pressing and lifting off ANY other pad
  fires `recordRelease()`, ending the held pad's gesture — the recording is
  stopped early (or the candidate cancelled, so the hold never arms) even
  though the finger is still on the pad; the held pad's own later release is
  then ignored, because the shared flag was already cleared by the stray
  touch.
  Cause: `RootView`'s `@State private var pressing = false` was one flag for
  the whole grid; each pad's `DragGesture.onEnded` guard was `guard pressing`
  (any-press), not "this pad pressed". `RecordingSession.padUp` then ends
  whatever gesture the session holds — by contract, the wrong caller.
  Reproduce: `PadPressTracker` with the old semantics (an `ended` that
  releases whenever any press is active) fails
  `testSecondTouchesReleaseDoesNotEndTheHeldPadsPress` with "a stray release
  on another pad must not fire recordRelease()" and the held pad's press
  cleared (`pressedPad` nil, expected 3).
  Fix: extracted the flag into `PadPressTracker`
  (Sources/DrumPadApp/PadPressTracker.swift) — `began(pad:)` accepts only the
  first press while none is active, `ended(pad:)` releases only the pad that
  actually pressed; `RootView`'s drag gestures route through it, preserving
  the one-press-at-a-time behavior while killing the cross-pad release. The
  one-press block and per-pad identity are pinned by four tests in
  Tests/DrumPadAppTests/PadPressTrackerTests.swift; docs/invariants.md's
  record-gesture section now names the seam.

  **Validation gap:** no-fake — RootView's inline drag guards had no test
  harness, so confirming the cross-pad release needed extracting the flag
  logic into a seam (`PadPressTracker`) that did not exist; the session-side
  contract was already pinned and correct.

### First-launch record prompt orphans its press: the deferred `recordPress` fires with the finger long gone, so an unattended recording captures ambient audio up to the 8 s auto-cap (found by the bugfix role 2026-12-09) — fixed 2026-12-09 by the bugfix role

  Symptom: on a first long-press while mic permission is `.notDetermined`, `RootView.beginRecord`
  shows the "Record from the microphone?" alert instead of pressing. The user's finger leaves the pad
  before the alert can be answered, so the drag's `onEnded` fires first (no gesture is armed yet —
  `recordRelease` no-ops). Tapping "Allow" then runs the deferred `Task { await appState.recordPress(pad:) }`
  with the finger long gone. `RecordingSession.padDown` arms a candidate; the app ticker's
  `tickRecordGesture` crosses the 0.6 s threshold and starts a recording on a pad nobody is holding.
  `MicCapture` records ambient room audio for up to the 8 s auto-cap and commits it as that pad's
  sound override — the pad's kit sound is silently replaced by room noise until relaunch. This
  violates the record-gesture contract in `RecordingSession.padUp`'s docs ("the recording must not
  continue on a pad the child is no longer touching") and the brief's "long-press a pad to record".

  Reproduce (device): fresh install (permission `.notDetermined`), long-press any pad, answer the
  alert, do not touch anything for 8 s — the pad turns red and records; its sound is then replaced.
  Offline reproduction is not available: the defect lives in the SwiftUI view's prompt flow
  (`RootView.beginRecord` + the alert's Allow button), which the test suite does not exercise.

  Candidate fix (not yet designed): make the deferred press safe — e.g. discard the prompt-pad press
  when the originating drag has already ended (the child must press again after granting), or track
  finger-down state across the prompt. The UX choice (consume-the-first-press vs. re-press) may be
  the director's/user's call; the defect itself is that an unattended recording can arm and commit.

  Fix: extracted the pre-prompt's press routing out of `RootView`'s `@State` into `RecordPromptGate`
  (Sources/DrumPadApp/RecordPromptGate.swift). The two candidate fixes converge — both must avoid
  arming a recording with no finger down — so no product fork remained: the gate discards the pending
  press when the drag that triggered the prompt ends (`dragEnded(pad:)`), so the Allow button
  (`answer(granted:)`) presses nothing for an orphaned press and the child presses again after
  granting; a granted press whose drag is still live presses for real exactly as before, and the
  pre-prompt still shows only on the first `.notDetermined` press. `RootView` now routes the pad
  drag's begin/end and the alert's answer through the gate. The red→green regression test
  `testDragEndingBeforeTheAnswerDiscardsTheDeferredPress`
  (Tests/DrumPadAppTests/RecordPromptGateTests.swift) fails with the discard removed and passes
  with it.

  **Validation gap:** no-repro — the orphaned press lived in `RootView`'s SwiftUI view-state prompt
  flow, which the suite does not exercise and which had no offline reproduction (the entry records
  "offline reproduction is not available"); confirming the fix required extracting the press routing
  into a testable `RecordPromptGate` seam whose red-then-green test reproduces the orphaned press
  deterministically.

### A fresh launch comes up muted: `UserDefaultsVolumeStore.load()` reads a never-stored key as 0.0, not nil (found by the bugfix role 2026-12-09) — fixed 2026-12-09 by the bugfix role

  Symptom: on a first launch (or any relaunch before the grown-ups slider was ever moved),
  the app restored master volume 0.0 — every pad silent — instead of the 1.0 default.
  Cause: `UserDefaults.double(forKey:)` returns `0.0` for a missing key, so the real
  `VolumeStore` backend violated its own protocol contract (`load()` returns nil only when
  nothing was ever stored; a stored 0.0 is a deliberate mute). The `FakeVolumeStore` tests
  honored the nil contract, so the suite never exercised the real backend's read path.
  Fix: `load()` now reads via `object(forKey:)` and casts to `Double?` — nil until stored,
  0.0 only when deliberately muted. Regression test
  `testUserDefaultsBackendDistinguishesMissingFromZero` (unique per-test UserDefaults
  suite): failed 2 asserts pre-fix (load returned 0.0; fresh AppState came up at 0.0),
  green post-fix, including a 0.7 round trip against truncating conversions.

  **Validation gap:** no-fake — the existing suite's fake store honored the nil contract, so confirming the bug needed a test against the real `UserDefaults` backend with an isolated suite, which did not exist.

### A late record commit ends a newer recording armed on another pad while the old mic finalization is awaited (found by the bugfix role 2026-12-09) — fixed 2026-12-09 by the bugfix role

  Symptom: record pad A, release it (its capture's finalization awaits up to 2 s), then
  long-press pad B before the await completes. The late commit for pad A went through
  `PadSession.commitRecording`, whose `RecordingSession.commit` unconditionally calls
  `endRecording()` — it killed pad B's in-progress recording: pad B's strike stopped being
  suppressed and played its kit voice, pad B's buffer was never committed, its
  `AVAudioRecorder` capture kept running (never stopped), and AppState's `recordingPad`
  mirror was left nil (nulled before the await) while the session still recorded pad B.
  The robustness run's RISK note (5b880df2) flagged exactly this ordering and relied on a
  "RecordingSession guard" that did not exist.
  Reproduce: `testLateCommitAfterNewRecordStartDoesNotEndTheNewRecording`
  (Tests/DrumPadAppTests/AppStateRecordTests.swift) with a gated fake mic — failed 5
  assertions before the fix, passes after.
  Cause: `RecordingGesture.handle(.stopped)` suspended on `await mic.stop()` between the
  gesture ending and the buffer committing, and committed via the state-ending path.
  Fix: `PadSession` gains `recordingPad` (the pad currently recording, nil otherwise) and
  `applyRecordingOverride(_:forPad:)` (pool override without touching gesture state); the
  gesture commits through the latter — a no-op difference in the normal flow, where
  `.stopped` already ended the gesture before the await — and republishes
  `onRecordingPadChange(session.recordingPad)` after the await so the mirror is never
  stale. `commitRecording` keeps its pinned core contract; docs/invariants.md gained the
  new guarantee.

  **Validation gap:** no-fake — confirming it needed a gated fake mic that suspends
  `stop()` until the test opens it; the existing `SlowFakeMic` (fixed 0.3 s sleep) could
  not interleave a new record gesture deterministically.

### the stage self-check finding "the change's own RISK or VERIFIED declares it "incomplete": make the failing tests pass, or revert the change, before i…" was not closed by the fix-up turn and re-fires each run (filed by tumwater 2026-12-09) — fixed 2026-12-09 by the bugfix role

- **Symptom:** the pre-queue self-check raised this finding on the run's change; the one-turn fix-up could not close it and reverted the whole change instead, so the run ended `no_change` (`selfCheckReverted`) and the finding lived only in the run's warning event.
- **Finding:** `the change's own RISK or VERIFIED declares it "incomplete": make the failing tests pass, or revert the change, before it is queued`
- **Reproduce:** author a change that trips a pre-queue self-check finding the fix-up resolves by reverting the whole change (clean tree); the run ends `no_change` with only the self-check warning carrying the finding.
- **Cause:** a finding the fix-up could not close was never filed to BUGS.md, so the same finding re-burned the same authoring each run instead of becoming bugfix work.
- **Fix sketch:** fix the finding's cause — the file and line it names, or the check that raised it — and move this entry to Fixed with a Fix paragraph showing the finding gone.

**Fix.** The finding's cause — the change whose own RISK/VERIFIED declared it incomplete — no longer exists: the fix-up turn reverted it (the run ended `no_change`, self-check reverted), nothing was ever committed, and the worktree is clean at main's tip (91de5c7) with no trace of the change in the tree or in git history. The finding no longer "lived only in the run's warning event": the operator filed it into BUGS.md (commit 65687e68), turning the re-burning finding into tracked bugfix work — this entry, now settled. Verified that nothing in the repo can re-trip a finding of this kind: `swift build` and the full test suite pass at this worktree's main tip, and `tumwater-team runs` shows no run ending `no_change (self-check reverted)` since the filing. The check that raised the finding — the pre-queue stage self-check and its one-turn fix-up — is harness-side: a tree-wide grep for "self-check", "pre-queue", "fix-up", and "RISK or VERIFIED" across the repo's .md/.json/.swift/.yml files matches only BUGS.md's entries describing this process, and .tumwater is off-limits to every role. If this finding ever re-fires unfiled, the selfcheck role owns filing it from the team's failure digest — the filing loop that failed once now has an owner.

**Validation gap:** no-repro — its Reproduce requires authoring a run whose change declaration trips the pre-queue self-check, a harness-level event that cannot be authored from a worktree, so confirmation came from direct evidence instead: the reverted change absent from tree and history, the filing commit on main, a green build and suite at the tip, and the run list showing no self-check revert since the filing.

### On real hardware, struck pads stay flashed forever: no app code drives flash expiry (found by the perf role 2026-12-09) — fixed 2026-12-09 by the bugfix role

  Symptom: after a mapped strike, the on-screen pad lights and never dims; only a controller
  disconnect (grid panic) clears the grid. The brief's core experience is "the matching on-screen
  pad flashes", and docs/invariants.md's GridSessionState section pins the 0.2 s expiry contract —
  but the expiry is never advanced in the shipped app.
  Cause: `GridSessionState.flash(pad:at:)` records `time + 0.2 s` and pads stay flashing until
  `advance(to:)`/`unflash`. The only path to `advance` is `PadSession.advance(now:)` via
  `AppState.tickFlashExpiry()`, whose sole callers were tests; RootView just highlights whatever
  `flashingPads` contains.
  Reproduce: run the app with hardware (or `AppState.feed` then observe without calling
  `tickFlashExpiry`): `flashingPads` still holds the struck pad indefinitely.

  Fix: `AppStateLaunch` (Sources/DrumPadApp/DrumPadApp.swift) now owns a low-rate repeating
  `Timer` (0.1 s) on the main run loop that calls `state.tickFlashExpiry()`, so `sync()` clears
  flashes within 0.1 s of their expiry; the closure self-invalidates if the state is released, and
  the injectable-clock test seam is unchanged. Regression test
  `AppStateLaunchTests.testLaunchDrivesFlashExpiryWithoutManualTick` feeds a strike and spins the
  main run loop until the pad dims (no manual tick anywhere); it fails with the timer removed and
  passes with it.

  **Validation gap:** none — reproducible headlessly without hardware or a new harness: the
  regression test fails with the ticker removed and passes with it, and the cause was confirmable
  by grep (no non-test caller of `tickFlashExpiry`) before the fix existed.

### Denormal-peak override normalizes to ±inf/NaN: Float scale overflows in VoicePool.setOverride (found by the bugfix role 2026-12-09) — fixed 2026-12-09 by the bugfix role

  Symptom: a near-silent recording whose peak sample is a denormal Float (e.g.
  `Float.leastNonzeroMagnitude` ≈ 1.4e-45) passed the new non-finite input
  guard, then `Float(1.0 / Double(peak))` overflowed to `.infinity` (1/peak ≈
  7.1e44 > Float.max ≈ 3.4e38), so every normalized sample became ±inf — or
  NaN via `0 * Infinity` — and was stored as the pad's override: a silently
  garbage voice reported as `voiceIsOverride == true`, exactly the failure the
  input guard exists to prevent.
  Reproduce: `swift test --filter
  VoicePoolTests/testSetOverrideNormalizesDenormalPeakWithoutOverflow` — 9
  assertion failures before the fix (inf/NaN samples, peak ≠ 1.0), 0 after.
  Cause: the scale was computed in the `Float` domain; only the input side of
  normalization had a finiteness guard.
  Fix: normalize in the `Double` domain — `scale = 1.0 / Double(peak)` (Double
  holds any positive finite Float reciprocal), each sample
  `Float(Double($0) * scale)` (|sample| ≤ peak keeps every product within
  ±1.0). New test pins finite, within-±1.0 samples and exact peak 1.0 / zero 0
  for a denormal-peak buffer; docs/invariants.md records the Double-domain
  guarantee next to the non-finite-input rule.

  **Validation gap:** none — a new deterministic unit test reproduced it (9 failures before the fix, green after); the existing suite needed no new harness.

### A stray note below a controller's preset shifts the pad-note window off the pads, costing the pad port its qualification (found by the bugfix role 2026-12-09) — fixed 2026-12-09 by the bugfix role

  Symptom: `PortSelector.padNoteRange(from:)` anchored the pad-note window at the
  absolute minimum note of the first connection holding 16 distinct notes, so one
  stray note *below* the preset (a bank message, a stuck note) slid the 16-wide
  window off the notes the controller actually emits. The pad port then held fewer
  than 16 in-range notes, nothing qualified, and selection dropped to the merged
  fallback — where a junk port's notes route too.
  Reproduce: `PortSelector.padNoteRange(from: [connection(notes: [5] + Array(101...116))])`
  returned `5..<21` instead of `101..<117`; with a second junk port holding
  `1...16`, `select` returned both ports instead of just the pad port.
  Cause: the anchor was the set's minimum rather than the start of a populated
  16-note window. A window of 16 consecutive notes is 16 adjacent entries of the
  sorted distinct set, so the lowest such run is the anchor the reading-order
  preset implies.
  Fix: `padNoteRange` now scans the first connection's sorted distinct notes for
  the lowest fully populated 16-note run and anchors there, skipping connections
  that hold no such run; the merged fallback still applies when no connection
  holds one. `docs/invariants.md`'s port-selection guarantee is re-pinned to the
  populated-window anchor and names the two new tests as their pinners.

  **Validation gap:** unclear-invariant — the docs pinned "the lowest note of the
  first connection holding 16 distinct notes" without saying whether that meant
  the set's minimum or a populated window's start, so the intended guarantee had
  to be reconstructed from PLAN.md §7 before the fix could be judged; the
  reconstructed invariant is recorded in docs/invariants.md in this commit.

### Stale mapped-gate cache routes a struck note from an endpoint evicted after mapping (found by the qa role 2026-12-09) — fixed 2026-12-09 by the bugfix role

Symptom: on main's tip, `swift test` fails at
`PadSessionTests.testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
(Tests/DrumPadCoreTests/PadSessionTests.swift:216):
`XCTAssertNil failed: "PadSessionOutcome(pad: 0, gain: 0.85, note: 1, voiceIsOverride: false)"`.
Reproduce (no host Swift; Docker):
`SCRATCH=$(mktemp -d); git archive HEAD | tar -xC "$SCRATCH"` then
`docker run --rm -v "$SCRATCH":/src -w /src swift:6.0 bash -c 'rm -rf /src/.build && swift test'`.
Expected: after endpoint B crosses the 16-distinct-note qualification threshold post-map
and A is evicted from the endpoint selection, a strike from A returns nil — docs/invariants.md
"multi-port selection" pins that the evicted endpoint stops triggering, and the failure
message's outcome shows pad 0 / note 1 being served.
Actual: `session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)` returns a
PadSessionOutcome, so the strike still triggers a voice. `swift build` passes; only the
test target fails.
Suspected cause: `cachedMappedNotes` (Sources/DrumPadCore/PadSession.swift:49, gate added
by perf 99bfff4f) is invalidated when a new note is observed (:93) and on endpoint
disappearance (:234) but not when the PortSelector selection changes because a new
endpoint qualified: in this test A and B each hold 16 distinct notes, so both qualify and
the selection stays {A, B}; the cache — rebuilt on the first post-map strike while only A
was selected (:107‑113) — still holds A's stale note 1, which `MIDIFilter.isPadNote` then
lets through. PadMapper.observe ignores post-map events
(Sources/DrumPadCore/PadMapper.swift:57), so the mapper never re-maps. Test added by
coverage commit f9bab1f on 2026-12-09.
Handoff note (bugfix role 2026-12-09): the suspected cause is only half the story. The gate
cache is invalidated on selection changes (see Fixed below, same day) but the pinned
eviction cannot happen in DrumPadCore at all: `PortSelector.select` returns all qualifying
connections, so with A and B each holding ≥16 distinct notes the selection stays {A, B} and
note 1 from A routes — verified in swift:6.0 Docker with a debug build (selection
["A", "B"], gate holds 1–16 and 64–79). Sole-qualifier eviction never existed
(grep "evict" across Sources matches nothing but comments). Making it real — select only
sole qualifiers, so one endpoint crossing 16 notes evicts the other — is a product-behavior
fork (it would mute a two-controller setup) and the current test contradicts the merged
design invariants.md previously pinned; the docs entry now says eviction is unimplemented.
Resolution needs a user/director decision: implement sole-qualifier selection, or retire the
test and its expectation.
**Validation gap:** slow-check — the full swift test suite inside Docker is the only way to see it.
Progress (director investigation, 2026-12-09): reproduced the bugfix role's analysis on this
worktree. `PortSelector.select` (Sources/DrumPadCore/PortSelection.swift, split out of MIDIService.swift 2026-12-09) returns ALL qualifying
connections and only falls back to all connections when none qualify; with A and B each holding
≥16 distinct notes the selection stays {A, B}, so the post-cache-fix `handle` legitimately routes
A's note 1 and the test's `XCTAssertNil` cannot pass. Grep confirms eviction has never existed:
no "evict" in Sources, only in the test and docs. docs/invariants.md's multi-port-selection
section has since been updated (bugfix role, 2026-12-09) to match the merged design: it now
states no sole-qualifier eviction exists and classifies eviction as an unimplemented
expectation recorded in BUGS.md, while `testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
still pins the opposite — that test stays red until the product decision lands. The remaining
half is a product decision — how the user must resolve it is recorded in QUESTIONS.md ## Open
(asked by the director role 2026-12-09); the entry stays open pending that answer.

  Resolution (bugfix role, 2026-12-09): the user answered QUESTIONS.md "Endpoint eviction on
  qualification crossing" with option 2 — keep keep-all-qualifiers selection, retire the eviction
  expectation. The feature lane already implemented it: commit 0f443da1 rewrote the failing test as
  `testEndpointCrossingQualificationAfterMappingJoinsGate` (B's qualification excludes A's notes as
  outside the anchored pad-note range, so the XCTAssertNil passes under keep-all-qualifiers) and
  re-pinned docs/invariants.md; the reviewer approved it (bd7ba199). This run closes the entry and
  updates the stale invariants line that still pointed at this open BUGS entry.

### Stale mapped-gate cache routes a struck note from an endpoint evicted after mapping (found by the qa role 2026-12-09) — fixed 2026-12-09 by the ci role

  **Director handoff 2026-12-09**
  Symptom: on main's tip, `swift test` fails at
  `PadSessionTests.testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
  (Tests/DrumPadCoreTests/PadSessionTests.swift:216):
  `XCTAssertNil failed: "PadSessionOutcome(pad: 0, gain: 0.85, note: 1, voiceIsOverride: false)"`.
  Reproduce (no host Swift; Docker):
  `SCRATCH=$(mktemp -d); git archive HEAD | tar -xC "$SCRATCH"` then
  `docker run --rm -v "$SCRATCH":/src -w /src swift:6.0 bash -c 'rm -rf /src/.build && swift test'`.
  Expected: after endpoint B crosses the 16-distinct-note qualification threshold post-map
  and A is evicted from the endpoint selection, a strike from A returns nil — docs/invariants.md
  "multi-port selection" pins that the evicted endpoint stops triggering, and the failure
  message's outcome shows pad 0 / note 1 being served.
  Actual: `session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)` returns a
  PadSessionOutcome, so the strike still triggers a voice. `swift build` passes; only the
  test target fails.
  Suspected cause: `cachedMappedNotes` (Sources/DrumPadCore/PadSession.swift:49, gate added
  by perf 99bfff4f) is invalidated when a new note is observed (:93) and on endpoint
  disappearance (:234) but not when the PortSelector selection changes because a new
  endpoint qualified: in this test A and B each hold 16 distinct notes, so both qualify and
  the selection stays {A, B}; the cache — rebuilt on the first post-map strike while only A
  was selected (:107‑113) — still holds A's stale note 1, which `MIDIFilter.isPadNote` then
  lets through. PadMapper.observe ignores post-map events
  (Sources/DrumPadCore/PadMapper.swift:57), so the mapper never re-maps. Test added by
  coverage commit f9bab1f on 2026-12-09.
  Handoff note (bugfix role 2026-12-09): the suspected cause is only half the story. The gate
  cache is invalidated on selection changes (see Fixed below, same day) but the pinned
  eviction cannot happen in DrumPadCore at all: `PortSelector.select` returns all qualifying
  connections, so with A and B each holding ≥16 distinct notes the selection stays {A, B} and
  note 1 from A routes — verified in swift:6.0 Docker with a debug build (selection
  ["A", "B"], gate holds 1–16 and 64–79). Sole-qualifier eviction never existed
  (grep "evict" across Sources matches nothing but comments). Making it real — select only
  sole qualifiers, so one endpoint crossing 16 notes evicts the other — is a product-behavior
  fork (it would mute a two-controller setup) and the current test contradicts the merged
  design invariants.md previously pinned; the docs entry now says eviction is unimplemented.
  Resolution needs a user/director decision: implement sole-qualifier selection, or retire the
  test and its expectation.
  **Validation gap:** slow-check — the full swift test suite inside Docker is the only way to see it.
  Progress (director investigation, 2026-12-09): reproduced the bugfix role's analysis on this
  worktree. `PortSelector.select` (Sources/DrumPadCore/PortSelection.swift, split out of MIDIService.swift 2026-12-09) returns ALL qualifying
  connections and only falls back to all connections when none qualify; with A and B each holding
  ≥16 distinct notes the selection stays {A, B}, so the post-cache-fix `handle` legitimately routes
  A's note 1 and the test's `XCTAssertNil` cannot pass. Grep confirms eviction has never existed:
  no "evict" in Sources, only in the test and docs. docs/invariants.md's multi-port-selection
  section has since been updated (bugfix role, 2026-12-09) to match the merged design: it now
  states no sole-qualifier eviction exists and classifies eviction as an unimplemented
  expectation recorded in BUGS.md, while `testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
  still pins the opposite — that test stays red until the product decision lands. The remaining
  half is a product decision — how the user must resolve it is recorded in QUESTIONS.md ## Open
  (asked by the director role 2026-12-09); the entry stays open pending that answer.
  **Needs review 2026-12-09 by director: the eviction expectation is a product decision — either
  implement sole-qualifier selection (evicting other endpoints once one holds ≥16 distinct notes)
  or retire the eviction test/expectation and keep keep-all-qualifiers selection. See QUESTIONS.md
  ## Open "Endpoint eviction on qualification crossing" (asked by the director role 2026-12-09);
  the bugfix role cannot proceed without the user's answer.**
  Fix (ci role 2026-12-09): the gate-cache half was fixed by the bugfix role
  (selection changes now invalidate the cached mapped gate). The remaining half
  was the product decision the user answered in QUESTIONS.md ("Endpoint eviction
  on qualification crossing", answered 2026-12-09) with Option 2: retire the
  eviction expectation and keep keep-all-qualifiers selection. The ci role
  rewrote the red test as
  `testEndpointCrossingQualificationAfterMappingKeepsBothQualifiers`, pinning
  the current contract (both qualifiers kept; A's mapped note 1 still routes to
  pad 0; B's never-auto-mapped notes 64–79 trigger nothing; session stays
  connected), and updated docs/invariants.md's multi-port bullet so
  keep-all-qualifiers is the contract rather than an unimplemented expectation.

### post-merge review of 3499703c never reached a verdict (found by the review role 2026-12-09) — fixed 2026-12-09 by the bugfix role

The post-merge review of commit `3499703c468516d19601b18a5a689371bc48456f` (Add NoteCollector/EndpointNoteStore per-endpoint note collector + tests) never reached a verdict: fix pre-check withheld the repair: check failed (`docker run --rm -v "$PWD":/pkg -w /pkg swift:6.0 swift test --skip PadSessionTests`): [19/31] Compiling DrumPadCore VoicePool.swift. The reviewer's finding on the reviewed change: Code claims verified against the tree: NoteCollector/EndpointNoteStore and their tests exist at base and match the archived entry's approach and acceptance criteria; VoicePool shipped and matches its entry.; The only defect — a byte-identical duplicate paste of the NoteCollector archive entry (lines 329–434) — is repaired by deleting the second copy; the net change is now a clean single VoicePool entry addition with no duplication.; No principle violations remain: no new dependencies, no unclaimed changes, no half-done work.. It stays on main as ordinary unreviewed backlog work. To settle it, read the commit's diff on main: fix what is wrong, or move this entry to Fixed with a Fix paragraph naming what you checked. Do not park it with a Needs review note: the review never runs again, so nothing would lift the note.

**Fix.** Settled by reading the commit's diff on main and repairing the defect it named. Commit 3499703c pasted a NoteCollector entry plus a headed VoicePool entry at the top of PLANS-DONE.md's Done section, but the NoteCollector entry was already archived lower in the file (by b2f133c) followed by a VoicePool body orphaned without its heading — so that paste duplicated the NoteCollector entry and left the orphan in place. Deleted the 106-line byte-identical duplicate block (the second copy the reviewer flagged). Verified the clean NoteCollector and VoicePool entries each remain exactly once under their headings, no duplicate heading and no headingless orphan body remain anywhere in the file, and the edit is a pure deletion touching only PLANS-DONE.md (0 insertions, 106 deletions). No code or tests were touched, so the Swift suite is unaffected by this change.

**Validation gap:** none — the duplicate was confirmed by direct inspection of PLANS-DONE.md and git history (a byte-identical 106-line block) rather than by the test suite, since an archive-file duplicate has no code path for tests to exercise and nothing was missing to confirm it.

### post-merge review of e86e302b never reached a verdict (found by the review role 2026-12-09) — fixed 2026-12-09 by the bugfix role

The post-merge review of commit `e86e302ba47f787b270632add3ba2254ba92df4b` (recovered leftover work from robustness: Reject out-of-range MIDI notes (outside 0–127) at collector and filter) never reached a verdict: fix pre-check withheld the repair: check failed (`docker run --rm -v "$PWD":/pkg -w /pkg swift:6.0 swift test --skip PadSessionTests`): [20/32] Compiling DrumPadCore VoicePool.swift. The reviewer's finding on the reviewed change: **Diff matches the claim.** Only the two guards, their doc updates, two tests, and the invariants pin — no unclaimed changes. The WHY's hijack scenario is real: pre-diff, out-of-range notes could enter `NoteCollector`, occupy auto-map slots via `feedMapperUntilMapped` (PadSession.swift:290-301), an…; **VERIFIED claims consistent.** Both named tests exist and are in the diff; the range guard is genuinely load-bearing in both (the filter test puts 128/−1 *into* `mappedNotes`, so only the new guard can flip the result; the collector test pins the in-range boundaries 0/127). Expected values come fr…; **Suite safety.** The `--skip PadSessionTests` hides a possible breakage, so I traced the three note-200 uses by hand: `testEndpointCrossingQualificationAfterMappingJoinsGate`'s endpoint B crosses the 16-note threshold at note 115 (7 discovery + 9 loop), so the dropped note-200 strike changes nothi…; **Finding (repaired):** the change is framed as recovering the leftover plan "Ignore MIDI notes outside 0–127 wherever they enter the core" (PLANS.md:135), yet left the entry fully open — a reader cannot tell step 2 has landed, and the entry's test-preservation paragraph is now factually wrong abou…; **Principles:** no new dependencies, both files stay small and single-purpose, every behavior change ships with a test, and the guard is the one rule applied at every site it holds in this diff — one theme.. It stays on main as ordinary unreviewed backlog work. To settle it, read the commit's diff on main: fix what is wrong, or move this entry to Fixed with a Fix paragraph naming what you checked. Do not park it with a Needs review note: the review never runs again, so nothing would lift the note.

**Fix:** verified the commit is on main (`git merge-base --is-ancestor e86e302b HEAD` succeeds) and each claim of the reviewer's finding against the current tree: the range guard is live in both sources — `guard event.velocity > 0, (0...127).contains(event.note) else { return }` in `NoteCollector.observe` (Sources/DrumPadCore/DiscoveryState.swift:46) and `(0...127).contains(event.note)` in `MIDIFilter.isPadNote` (Sources/DrumPadCore/PortSelection.swift:31); both named tests exist (Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift `collectorIgnoresNotesOutsideMIDIRange`, Tests/DrumPadCoreTests/PortSelectionTests.swift `testIsPadNoteRejectsNotesOutsideMIDIRange`); the invariants pin is present (docs/invariants.md line 103). The reviewer's only finding (plan framing) was already marked repaired by the reviewer. No code change needed.

**Validation gap:** none — the reviewer's finding plus the current tree confirmed the state directly; nothing was missing.

### post-merge review of 87af44ba never reached a verdict (found by the review role 2026-12-09) — fixed 2026-12-09 by the bugfix role

The post-merge review of commit `87af44ba19d3e0350c9b733bea4b49aef9455f8a` (recovered leftover work from coverage: Pin PadSession.isFlashing out-of-range guard with a focused test) never reached a verdict: fix pre-check withheld the repair: check failed (`docker run --rm -v "$PWD":/pkg -w /pkg swift:6.0 swift test --skip PadSessionTests`): [20/32] Compiling DrumPadCore VoicePool.swift. The reviewer's finding on the reviewed change: The diff is exactly what the summary claims: a focused out-of-range guard test for `PadSession.isFlashing(pad:)` plus a docs bullet; the guard behavior is real (`flashingPads` can only contain 0–15 since `flash` traps on out-of-range indices).; The test's expected values are externally grounded (note-to-pad convention, 0.2 s default flash duration, 0–15 range), and it would fail under an unguarded always-true implementation.; The single defect found — comment and docs bullet claiming coverage "after a full clear" that the test never exercises — was repaired in place to match actual coverage.; No PLANS/BUGS entry is stale; the referenced known-red eviction test is untouched, consistent with the stated risk.. It stays on main as ordinary unreviewed backlog work. To settle it, read the commit's diff on main: fix what is wrong, or move this entry to Fixed with a Fix paragraph naming what you checked. Do not park it with a Needs review note: the review never runs again, so nothing would lift the note.

Fix: Read the commit diff on main. The reviewer found the test comment claimed coverage "after a full clear" but the test never exercises `session.clear()` or equivalent. Corrected the comment in `Tests/DrumPadCoreTests/PadSessionTests.swift` to say "during and after a flash" instead, matching what the test actually covers. The docs/invariants.md bullet is fine as-is — it describes the invariant (out-of-range is always false), not the test's coverage.

**Validation gap:** none — the commit diff and reviewer's findings were enough to confirm the defect and fix it.

### post-merge review of fb48600b never reached a verdict (found by the review role 2026-12-09) — fixed 2026-12-09 by the bugfix role

The post-merge review of commit `fb48600bf5b81b49ccae3fa3648e67566419ec26` (Drop vanished endpoints' collectors from the note store on disappearance) never reached a verdict: fix pre-check withheld the repair: check failed (`docker run --rm -v "$PWD":/pkg -w /pkg swift:6.0 swift test --skip PadSessionTests`): [19/31] Compiling DrumPadCore SynthKitDrums.swift. The reviewer's finding on the reviewed change: Diff matches summary/WHY exactly; no unclaimed changes.; VERIFIED claims are internally consistent with the diff (ghost outcome matches the pre-fix fallback behavior; the only failing test is the pre-existing BUGS.md entry this change does not claim to fix).; New tests fail without the fix; expected values derive from inputs and PortSelector's documented rule, not from the code under test.; No PLANS/BUGS entry contradicts or is left stale by this change.; One defect found and repaired: docs/invariants.md pinned the new invariant to a nonexistent test file (NoteCollectorTests.swift); corrected to the real file, EndpointNoteStoreTests.swift.. It stays on main as ordinary unreviewed backlog work. To settle it, read the commit's diff on main: fix what is wrong, or move this entry to Fixed with a Fix paragraph naming what you checked. Do not park it with a Needs review note: the review never runs again, so nothing would lift the note.

Fix: read the commit's diff on main — `EndpointNoteStore.remove(id:)` plus `collectorCount` (DiscoveryState.swift) wired into `PadSession.endpointDisappeared` (store.remove) exactly bound the store to the live endpoint population; all five pinned tests (three in EndpointNoteStoreTests.swift, two in PadSessionTests.swift) exist in the tree and pass, and the reviewer's docs/invariants.md correction (pin now names EndpointNoteStoreTests.swift) is committed. `swift build` is green; the two new PadSession lifecycle tests and the EndpointNoteStore tests all passed when run.

**Validation gap:** none — the existing suite reproduced and confirmed it; nothing was missing.

### post-merge review of 8a685a29 never reached a verdict (found by the review role 2026-12-09) — fixed 2026-12-09 by the bugfix role

The post-merge review of commit `8a685a29099403dc5d35653a64591e80816cf684` (Remove PadSession's cachedMappedNotes gate cache; rebuild per strike) never reached a verdict: fix pre-check withheld the repair: check failed (`docker run --rm -v "$PWD":/pkg -w /pkg swift:6.0 swift test --skip PadSessionTests`): [19/31] Compiling DrumPadCore SynthPrimitives.swift. The reviewer's finding on the reviewed change: — the diff does exactly what it claims (gate cache removed, per-strike gate rebuild, doc/comments aligned), the claimed pre-existing `EvictsOldSelection` failure is structurally identical with or without the cache per PortSelector's keep-all-qualifiers policy, gating behavior stays pinned by existi…. It stays on main as ordinary unreviewed backlog work. To settle it, read the commit's diff on main: fix what is wrong, or move this entry to Fixed with a Fix paragraph naming what you checked. Do not park it with a Needs review note: the review never runs again, so nothing would lift the note.

Fix: read the commit's diff on main and checked it against the current tree — the cache fields (`cachedMappedNotes`, `cachedSelection`) are absent from PadSession.swift, the gate is rebuilt fresh per post-map strike (`Set(selected.flatMap { $0.notes })`, PadSession.swift:112), the updated test comments and docs/invariants.md match the per-strike-rebuild behavior, and the only later commits on main touching PadSession.swift (fb48600b, 440cdc6) did not reintroduce a cache. The only failing test the review named, `EvictsOldSelection`, is the pre-existing red expectation owned by the director-pending eviction entry (this BUGS.md, above), which this change explicitly does not claim to fix. Nothing in the change is wrong, so the entry is settled by this Fix paragraph; no code change was needed.

**Validation gap:** none — the review's own evidence plus a read of the commit diff and current PadSession.swift confirmed the change is sound; no code defect existed to reproduce.

- Stale mapped-gate cache survives a port-selection change (found by the qa role 2026-12-09)
  Symptom: `PadSession`'s `cachedMappedNotes` gate set was invalidated on new notes and
  endpoint disappearance but not when `PortSelector.select` returned a different selection,
  so the first post-map strike's cached set could persist across a selection change.
  Fix: `PadSession.handle` now recomputes the selection on every post-map strike and rebuilds
  the cache when the selected endpoint ids differ from the ones the cache was built from
  (`cachedSelection`), keeping the perf-gate rebuild-avoidance for the steady state.
  Scope: this closes the cache-staleness half only; the eviction the original entry expected
  does not exist in DrumPadCore and remains open above with the director.
  **Validation gap:** unclear-invariant — confirming which half failed required reconstructing
  PortSelector's keep-all-qualifiers contract in a debug build; docs/invariants.md updated in
  the same commit to record it.

- RecordingSession.padUp did not end the gesture when the finger left after the long-press threshold (found by the bugfix role 2026-12-08)
  Symptom: after `padDown` started a candidate and before `tick` armed the recording (hold ≥ 0.6 s),
  `padUp` kept the candidate armed and returned `nil` — so a later `tick` started a recording on a
  pad the child was no longer touching, contradicting the gesture contract ("released after the
  threshold: the candidate is still valid") and the brief's "a child mashing pads cannot trigger
  [recording] accidentally". Also, `padUp` during an active recording was a no-op: the recording
  continued (to auto-cap) even after the finger left the pad, so the mic could keep capturing after
  release.
  Reproduce (on pre-fix source): `padDown(pad: 3, at: 0)`, `padUp(at: 0.7)` (returned nil, candidate
  stayed), then `tick(now: 0.8)` returned `.recordingStarted(pad: 3)`; and during
  `.recording(pad: 2)`, `padUp(at: 2.0)` returned nil and the state stayed `.recording`, so
  `tick(now: 8.7)` fired `.stopped(reason: .autoCap)` for the already-released pad.
  Fix: `padUp` now ends the hold in every case — during `.recording` it stops manually
  (`.stopped(pad:, reason: .manual)`); with a pending candidate it clears the candidate and returns
  `.cancelled` regardless of held duration, so a later `tick` can never arm a released pad. Tests:
  testReleaseAfterThresholdCancelsCandidate (replaces the old
  testReleaseAfterThresholdDoesNothing, which pinned the buggy behavior) and
  testReleaseDuringRecordingStopsItManually in RecordingSessionTests.swift. `padUp`'s now-unused
  `at:` time parameter was dropped (its callers were tests only).
  **Validation gap:** none — both new tests failed on the pre-fix source and the whole
  RecordingSessionTests suite passed after (18 tests, 0 failures), in swift:6.0 Docker.
  — fixed 2026-12-08 by the bugfix role

- RecordingSessionTests.swift does not compile on main, breaking `swift test`/CI (found by the bugfix role 2026-12-08)
  Symptom: `Tests/DrumPadCoreTests/RecordingSessionTests.swift:12:62: error: cannot convert value
  of type 'KitAssignment' to expected argument type '[Int : KitSound]'` — `makePool()` passed
  `KitAssignment.defaultKit` (a `KitAssignment`) where `VoicePool.init` expects `[Int: KitSound]`, and
  called the init without `try` even though 00777ef (security role) made it throwing. The whole test
  target fails to build, so no test in the package can run from a fresh checkout of main.
  Reproduce: `git archive main | tar -x -C $(mktemp -d)` then
  `docker run --rm -v $PWD:/src -w /src swift:6.0 swift build --build-tests` — the error above is the
  only compile error; confirmed on pristine main before any fix.
  Fix: `makePool()` now returns `try VoicePool(sampleRate: 48000.0, kitAssignment: kit.mapping)`
  (passing the validated `KitAssignment.mapping` dictionary) and is `throws`; its four call sites
  became `let pool = try makePool()` in the already-`throws` test methods.
  **Validation gap:** none — the compile error reproduced on pristine main and the suite passed after,
  both in swift:6.0 Docker.
  — fixed 2026-12-08 by the bugfix role

- RecordingSession.padDown accepted pad indices outside 0–15 (found by the bugfix role 2026-12-08)
  Symptom: the documented contract says `pad` is "The pad index (0–15)", but `padDown` validated
  nothing: `padDown(pad: 16, at: 0)` then `tick(now: 1.0)` armed a recording and moved the session to
  `.recording(pad: 16)` — an out-of-range pad that `commit` can only reject later, after the gesture
  already claimed to record a pad that does not exist. Negative indices behaved the same.
  Reproduce: on main with the test-target compile break fixed, a unit test asserted
  `padDown(pad: 16, at: 0)` returns nil and state stays `.idle`; before the fix the session reached
  `.recording(pad: 16)` and both the new tests failed.
  Fix: one-line `guard (0..<16).contains(pad) else { return nil }` at the top of `padDown` — an
  invalid press is ignored without any state change (including during `.recording`, where it must not
  stop the current recording). Tests: testPadDownWithOutOfRangePadIsIgnored,
  testPadDownWithNegativePadIsIgnored, testInvalidPadDuringRecordingDoesNotStopIt in
  RecordingSessionTests.swift.
  **Validation gap:** unclear-invariant — the code guarantees a `RecordingSession` only ever holds
  pad indices 0–15 (matching VoicePool's pad-range contract); reconstructed into docs/invariants.md.
  — fixed 2026-12-08 by the bugfix role

- VoicePoolTests.swift does not compile, breaking `swift test`/CI on main (found by the qa role 2026-12-08)
  Symptom: the test target fails to build, so the whole SwiftPM package's test suite cannot run
  from a fresh checkout of main. Library target builds clean (`swift build` succeeds).
  Reproduce: `git archive main | tar -x -C $(mktemp -d)` then in that dir
  `docker run --rm -v $PWD:/src -w /src swift:6.0 bash -c 'swift build && swift test'` (Swift 6.0.3):
  `Tests/DrumPadCoreTests/VoicePoolTests.swift:183:33: error: cannot convert value of type 'Double?'
  to expected argument type 'Double'` — `XCTAssertEqual(trigger?.gain, 1.0, accuracy: 1e-6)` where
  `trigger` is an optional (`pool.trigger(event, using: mapper)` returns `Trigger?`) and
  `Trigger.gain` is a non-optional `Double`. The optional-chained comparison yields `Double?`, which
  the `accuracy:` overload does not accept.
  Expected: the suite compiles and runs on main.
  Resolution: already fixed on main by 654cd2e2 (ci role) — the assertion now reads
  `XCTAssertEqual(trigger!.gain, 1.0, accuracy: 1e-6)`, force-unwrapped after the existing
  `XCTAssertNotNil(trigger)` guard. Confirmed on this worktree's clean main: `swift build`
  succeeds and the full suite runs in swift:6.0 Docker with 0 failures; the only `accuracy:`
  assertions in the file use non-optional or unwrapped values.
  **Validation gap:** none — the suite on clean main compiled and passed, confirming the qa entry's
  compile error no longer reproduces.
  — fixed 2026-12-08 by the bugfix role

- PadMapper.remap cannot move a note to a pad already bound by auto-map (found by the coverage role 2026-12-08)
  Symptom: after auto-map completes, `remap(note:toPad:)` throws `padTaken` for every pad whose
  auto-mapped note differs from the note being moved, so a manual remap can only ever target a pad
  that is already free — which after auto-map is never. The documented "manual remap as backup"
  (README brief; PLAN.md M3) is unreachable once auto-map has run.
  Reproduce: observe notes 1...16 (auto-map done), then `try mapper.remap(note: 7, toPad: 10)` —
  throws `padTaken(pad: 10, existingNote: 11, newNote: 7)` even though note 7 is being moved, not
  added.
  Fix: `remap` now displaces the destination pad's existing note — it is unbound and left unmapped
  — instead of throwing `padTaken`; the moved note's old pad is still freed. The now-unused
  `RemapError.padTaken` case was removed and the doc comments updated. Tests:
  testRemapDisplacesExistingNoteAfterAutoMap replaces the two padTaken tests in PadMapperTests.swift.
  **Validation gap:** none — the new unit test reproduced the padTaken throw before the fix and passed after.
  — fixed 2026-12-08 by the bugfix role

- PadMapper.observe counted velocity-0 release events toward the 16-distinct-notes auto-map (found by the coverage role 2026-12-08)
  Symptom: a release (note-on velocity 0) observed before auto-map completed occupied one of the 16
  distinct-note slots, so 15 strikes + 1 release completed the map with the released note bound to a
  pad — contradicting PLAN.md §7 ("Releases: note-on velocity 0 → ignored") and the observe doc
  comment ("collect distinct note numbers as they arrive" of struck notes).
  Reproduce: observe notes 1...15 at velocity 127, then note 50 at velocity 0, then note 16 —
  before the fix, note 50 mapped to pad 15 and note 16 stayed unmapped.
  Fix: one-line `guard event.velocity > 0 else { return }` at the top of `observe`, plus
  testReleaseEventsDoNotCountTowardAutoMap in PadMapperTests.swift.
  **Validation gap:** none — the new unit test reproduces and confirms the fix directly.
  — fixed 2026-12-08 by the coverage role
