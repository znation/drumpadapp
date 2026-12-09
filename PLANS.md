# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Recording, part 2/2: Real mic capture, long-press UI, and the permission pre-prompt for recording (planned 2026-12-09 by the plan role)

**Needs review 2026-12-09 by feature: plan defect — deliverable already merged** (db93396 on main: AVMicCapture + samples(from:) in MicCapture.swift, permission seam + AVMicCapture wiring in AppState.launch, tickRecordGesture() in DrumPadApp.swift's ticker, pre-prompt alert + red indicator in RootView, MicCaptureTests.swift, AppStateRecordTests permission paths, invariants mic section — all present and building). The merge commit added a `_None yet._` placeholder under ## Planned but never cut this entry, so it is a stale duplicate; retire it. One deviation from the entry's text: the AppState default permission provider is GrantedMicPermissionProvider (testability), with SystemMicPermissionProvider attached at launch instead of AVMicApplication as default.

**Goal.** PLAN.md §8's full experience in the shipped app: long-press a pad (~0.6 s)
→ recording arms with a red indicator; the mic captures mono at the session sample
rate; the first long-press shows a pre-prompt explaining why the mic is needed, then
the system permission request; release or 8 s auto-cap stops, and the recorded sound
plays from that pad until relaunch. Builds on part 1/2's lifecycle and seams — this
entry is the hardware/UI half.

**Approach.**
1. Real capture beside part 1's `MicCapture` protocol (new
   `Sources/DrumPadApp/AVMicCapture.swift` or an extension of `MicCapture.swift`):
   `AVMicCapture: MicCapture` wrapping `AVAudioRecorder` — settings LinearPCM, 1
   channel, the session sample rate (default 48 kHz), writing to a unique temp file
   under `NSTemporaryDirectory()`; `start()` configures and records; `stop()` reads
   the file back to `[Float]` through a testable static helper
   `MicCapture.samples(from fileURL: URL) -> [Float]?` (AVAudioFile read, mono),
   deletes the temp file, and returns nil for an empty capture. Truncate to
   `VoicePool.maxDurationSeconds` when longer (the auto-cap usually stops first, and
   `VoicePool.setOverride` rejects over-cap buffers anyway) — that constant is
   internal, so this part makes it `public` (same visibility precedent as part 1).
2. Permission seam: AppState gains an injectable permission provider — default:
   `AVAudioApplication`'s record-permission status / `requestRecordPermission`
   under `#available(iOS 17, macOS 14, *)`; on older hosts the default reports
   granted so dev builds proceed. `recordPress` no-ops while access is denied.
   RootView owns the pre-prompt ordering (§8: "on first long-press only"): when the
   provider reports notDetermined, the first long-press shows an `.alert` explaining
   why ("DrumPad records from the microphone only to let you replace a pad's sound.
   Nothing is saved or shared."); its confirm button triggers the system request,
   and only a granted result starts the gesture. After the first decision the
   pre-prompt never shows again.
3. `RootView`: each pad gets a zero-distance drag gesture — first change calls
   `appState.recordPress(pad:)`, `.onEnded` calls `appState.recordRelease()`
   (guarded by @State so repeated changes do not re-press); the pad renders solid
   red while `appState.recordingPad == index` (§8's "red pulse"; a pulse animation
   is optional polish, the solid indicator is the acceptance bar).
4. `Sources/DrumPadApp/DrumPadApp.swift`: extend the existing 0.1 s ticker closure
   to also call `state.tickRecordGesture()` beside `tickFlashExpiry()`.
5. `AppState.launch`: attach `AVMicCapture(sampleRate:)` as the `mic` backend
   (replacing `UnavailableMicCapture`), mirroring how `AudioPlayback` is attached.
6. `docs/invariants.md`: pin the mic/permission guarantees added here.

**Files touched.** `Sources/DrumPadApp/MicCapture.swift` (real conformance + the
samples-from-file helper), `Sources/DrumPadApp/AppState.swift` (permission seam +
launch wiring), `Sources/DrumPadApp/RootView.swift` (gesture + red indicator +
pre-prompt alert), `Sources/DrumPadApp/DrumPadApp.swift` (ticker),
`Tests/DrumPadAppTests/MicCaptureTests.swift` (new),
`Tests/DrumPadAppTests/AppStateRecordTests.swift` (permission paths),
`docs/invariants.md`.

**Acceptance criteria.**
1. File round-trip (headless): write a known `[Float]` sequence to a temp WAV/CAF
   via AVAudioFile, read it back through `MicCapture.samples(from:)` → the samples
   match within 1e-6 (exactly for PCM integer depths), and the temp file is gone
   after the call.
2. Permission paths with a fake provider + fake capture: notDetermined + press → no
   recording starts until the pre-prompt is confirmed and access is granted;
   denied → `recordPress` leaves `recordingPad == nil`, no capture starts, no crash;
   granted → the part-1 lifecycle proceeds (arm at 0.6 s via tick, commit on
   release, override plays).
3. The pre-prompt alert appears on the first long-press only: after the first
   decision (granted or denied), later long-presses go straight to the gesture
   (UI ordering verified by a manual run; the AppState-level permission guards are
   pinned by criterion 2's tests).
4. Real-hardware path (manual/real-run): long-press pad 1, speak, release → pad 1
   plays the recording (`voiceIsOverride == true` outcome, red indicator while
   recording); relaunch restores the kit default (overrides are memory-only).
5. Existing tests pass unchanged; `swift build` and `swift test` green.

### Grown-ups ⚙️ sheet: kit name in the top bar, and remap / connection help / volume / about behind one gate (planned 2026-12-09 by the plan role)

**Goal.** PLAN.md §10: "Minimal chrome: top bar with kit name, master volume, and a ⚙️
 grown-ups sheet (remap, connection help, about). Nothing else." Today `RootView` shows the
 Remap and "How to connect" buttons inline in the top bar and toggles the volume slider with
 a long-press on the status text — three separate chrome affordances, and the Remap button is
 one child tap away from a persisted mapping change, against the brief's "Everything
 configurable lives behind a grown-ups gesture; a child mashing pads cannot break or
 permanently change anything." No kit name exists anywhere (`grep` for kit-name strings in
 Sources/Tests matches nothing; `KitAssignment` has no name). This entry consolidates the
 chrome and gives the kit a name.

**Approach.** No new dependencies; the sheet is a plain SwiftUI view.

1. `Sources/DrumPadCore/KitAssignment.swift` — give the kit a name: add
   `public let name: String` and an `init?(_ mapping: [Int: KitSound], name: String =
   "DrumPad Kit")` (validation unchanged); `defaultKit` carries "DrumPad Kit". The existing
   single-argument `init?(_:)` call sites keep compiling via the default.
2. `Sources/DrumPadApp/AppState.swift` — store the kit name: add
   `@Published private(set) var kitName: String` with an `init` parameter
   `kitName: String = KitAssignment.defaultKit.name` (defaulted so existing tests and
   `AppState.launch` compile unchanged; `launch` forwards it).
3. New `Sources/DrumPadApp/GrownUpsSheet.swift` — a `GrownUpsSheet` view holding, in order:
   - **Remap**: a "Start remap" control that requires a long-press (~0.6 s, matching the
     record gesture's idiom) before calling `appState.startLearning(pad: 0)`; while
     `appState.learningPad != nil` it shows "Stop learning" (a plain tap ends it — stopping
     is harmless). This long-press is the grown-ups gate for the one persisted change.
   - **Master volume**: the existing `0.0...1` `Slider` bound to `appState.masterVolume` /
     `setMasterVolume` (moved here from the inline block).
   - **How to connect**: a button presenting the existing `HowToConnectView`.
   - **About**: kit name (`appState.kitName`) and one line: "DrumPad — recordings stay in
     memory and vanish when the app restarts."
4. `Sources/DrumPadApp/RootView.swift` — top bar becomes: connection dot, status text,
   kit name, and a ⚙️ button that opens `GrownUpsSheet` via `.sheet`. Remove the inline
   Remap button, the inline "How to connect" button, the `showingVolume` long-press toggle
   and its inline slider block. Pad grid, flashes, tap-to-retarget, and record gestures are
   untouched.
5. `docs/invariants.md` — add a bullet under "AppState (app-target state bridge)" pinning
   `kitName`'s default and forwarding.

**Files touched.** `Sources/DrumPadCore/KitAssignment.swift`,
`Tests/DrumPadCoreTests/KitAssignmentTests.swift`, `Sources/DrumPadApp/AppState.swift`,
new `Sources/DrumPadApp/GrownUpsSheet.swift`, `Sources/DrumPadApp/RootView.swift`,
`docs/invariants.md`.

**Acceptance criteria.**

1. Kit name (new tests in `KitAssignmentTests`): `KitAssignment.defaultKit.name` is exactly
   "DrumPad Kit"; `KitAssignment(fullMapping(), name: "Test Kit")` has `name == "Test Kit"`
   and still validates (and `KitAssignment(incompleteMapping)` returns nil regardless of
   name); the existing default-kit tests pass unchanged.
2. AppState (new test in `AppStateTests`): a launched `AppState` reports
   `kitName == "DrumPad Kit"` by default, and a `kitName:` argument is reflected verbatim.
3. Top bar (verifiable by reading `RootView`): it contains the connection dot, status text,
   the kit name, and a ⚙️ button; there is no inline Remap button, no inline "How to
   connect" button, and no volume slider outside the sheet.
4. Grown-ups gate (verifiable by reading `GrownUpsSheet` + `RootView`): the sheet opens only
   from the ⚙️ button; "Start remap" fires only on long-press (a plain tap does nothing);
   stopping learning, moving volume, opening help, and reading about are plain taps. A child
   tapping pads or the ⚙️ button cannot start or alter a remap without the long-press.
5. Layering and build: no new imports anywhere; `swift build` and `swift test` pass with the
   new tests included.

## Done
