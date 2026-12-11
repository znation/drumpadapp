# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._


### AppState.swift is a 1002-line single-class file — the project's largest source file, several times the app-target median (next largest: RootView.swift at 327 lines) — against the PRINCIPLES "small enough to read in one sitting" rule: the audio bring-up cluster was already extracted to the AudioBringUp seam (PLANS-DONE, done 2026-12-11) but later merges grew the file back past 1000 lines, and it still holds four responsibilities in one class body — MIDI routing/lifecycle, the record-gesture forwarding lifecycle, grown-up controls (learn mode, test sweep, remap reset, volume, haptics), and the sync() mirror — with `private` stored dependencies and helpers that force every reader to scroll past unrelated clusters (planned 2026-12-11 by the plan role)

**Goal.** `Sources/DrumPadApp/AppState.swift` keeps one readable core — the stored
state, `init`, `launch`, `sync()`, and the audio forwarders — while the behavior
clusters move, bodies and doc comments unchanged, into same-class extension files.
Pure reorganization: no behavior change, no call-site change, no test edit.

**Approach.** Swift extensions of the same class in sibling files; stored properties
cannot move (Swift restriction), so the main file keeps every stored property and the
extension files hold methods only.

- `Sources/DrumPadApp/AppState.swift` keeps: all stored properties (the `@Published
  private(set)` mirrors, the `private let` dependency seams — `session`, `recording`,
  `remapStore`, `volumeStore`, `hapticsStore`, `haptics`, `announcer`, `bluetooth`,
  `midiDiagnostics`, `bringUp`, `kitSoundMap`, `now`, `testSweepInterval` — and the
  `parsers`/`midiLog`/`echoGuard`/`testSweepTask` storage), `init`, the `launch`
  factory, `sync()`, and the four audio forwarders (`startEngine`, `holdAudioRetry`,
  `retryAudio`, `restartAudioIfStopped`).
- New `Sources/DrumPadApp/AppState+Routing.swift` — `feed(note:velocity:)`,
  `strike(pad:velocity:)`, `kitSound(forPad:)`, `routeStrike(_:from:)`,
  `routedOutcome(_:from:)`, `playStrike(_:)`, `tickFlashExpiry()`,
  `midiData(endpointID:endpointName:bytes:)`, `midiEndpointAppeared(id:name:)`,
  `midiEndpointDisappeared(id:)`, `noteMIDIStartFailure()`, `retryMIDILink()`,
  `clearMIDIActivity()`.
- New `Sources/DrumPadApp/AppState+Recording.swift` — `recordPress(pad:)`,
  `recordRelease()`, `tickRecordGesture()`, `abortRecordGesture()`,
  `refreshCountdownMirror()`, `requestMicPermission(completion:)`,
  `restorePadSounds()`.
- New `Sources/DrumPadApp/AppState+GrownUps.swift` — `startLearning(pad:)`,
  `stopLearning()`, `runTestSweep()`, `toggleTestSweep()`, `stopTestSweep()`,
  `clearRemap()`, `setMasterVolume(_:)`, `setHapticsEnabled(_:)`.
- Access relaxation is the only visibility change, and only where a member's caller
  lands in a different file: the stored dependencies and `parsers`/`midiLog`/
  `echoGuard`/`testSweepTask` go `private` → internal, and `sync()` goes private →
  internal (every cluster calls it). Helpers that move together with their callers
  (`routeStrike`, `routedOutcome`, `playStrike`, `refreshCountdownMirror`) stay
  `private` — file-local to their new extension file. No `public` symbol appears;
  every moved signature stays byte-identical.
- New `Tests/DrumPadAppTests/SourceSizePolicyTests.swift` — walks
  `Sources/DrumPadCore/` and `Sources/DrumPadApp/` (directory-walk precedent:
  `ShippingManifestTests`; root via `repoRoot` from `RepoRootTestSupport.swift`,
  file reads via `readRepoText`) and fails if any `.swift` file exceeds 700 lines,
  naming the file and its count — the same bound `InvariantsIndexTests` pins on the
  invariants corpus. A size regression (any future cluster bolted back onto the
  coordinator) fails the suite instead of re-growing a 1000-line file.
- No `project.pbxproj` edit is needed — `Sources/DrumPadApp` is a
  `PBXFileSystemSynchronizedRootGroup` (verified for `MicPermission.swift` and
  `AudioBringUp.swift` in prior extractions).
- Docs: a pure move changes no guarantee, so no invariants file needs an edit — but
  grep `docs/invariants*.md` for each moved symbol name and, where a bullet names a
  symbol's owning file, update the file name to the extension file that now holds it.

**Files touched.**
- `Sources/DrumPadApp/AppState.swift` — shrinks to the core above
- `Sources/DrumPadApp/AppState+Routing.swift`, `AppState+Recording.swift`,
  `AppState+GrownUps.swift` — new
- `Tests/DrumPadAppTests/SourceSizePolicyTests.swift` — new
- `docs/invariants*.md` — file-name updates only if a bullet names a moved symbol's file
- Tests: the existing suite must pass with zero test-file edits (criterion 2)

**Acceptance criteria.**

1. `swift build` and `swift test` pass with zero edits to any existing test file:
   the suite drives `feed`/`strike`/`recordPress`/`toggleTestSweep`/`clearRemap`/
   `setMasterVolume` and the `@Published` mirrors exactly as today — signatures and
   bodies are unchanged, only their files move.
2. Each moved method body exists in exactly one file: grep `Sources/` for
   `runTestSweep`, `routeStrike`, `abortRecordGesture`, `midiData`, `sync()` finds
   the definition once (in its extension file / the main file) plus call sites;
   `AppState.swift` contains no `// MARK: - Test sweep`, `// MARK: - Record gesture
   lifecycle`, or `// MARK: - Learn mode` section afterwards.
3. The size pin is real: `SourceSizePolicyTests` passes on the split tree, and fails
   with the file named when any `Sources/` file exceeds 700 lines — the implementer
   proves it by temporarily adding a 701-line file (or lowering the bound to a count
   an existing file exceeds), observing the named failure, then restoring.
4. AppState.swift is under 600 lines after the move (measured 1002 before), and no
   file under `Sources/` exceeds 700 lines.
5. Plausible-bug guard: an extension file that duplicates a moved method instead of
   moving it (or a missed `private` → internal relaxation that compiles only because
   a second copy exists) would break criterion 2's grep and criterion 1's suite —
   the implementer confirms the grep finds one definition per symbol.

## Done
