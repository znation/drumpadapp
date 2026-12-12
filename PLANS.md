# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Clear the repo's last strict-concurrency warnings: Sendable MIDIEndpointInfo, haptics-seam Sendable fix (delivered), @MainActor @Sendable mic-permission completion (planned 2026-12-11 by the plan role)

Goal: a full `swift build --build-tests` emits zero `warning:` lines. At planning time it emitted
five unique strict-concurrency warnings — `Sources/DrumPadApp/MicPermission.swift:57`
(non-Sendable `completion` captured in `AVAudioApplication.requestRecordPermission`'s `@Sendable`
closure), `Sources/DrumPadApp/PadHaptics.swift:80` (non-Sendable `SystemHaptics?` captured in
`engine.start`'s `@Sendable` completion — **cleared 2026-12-11, see item 2**), and three in
`Tests/DrumPadCoreTests/PadSessionTestSupport.swift` (global
`let endpoint`/`endpointB` of non-Sendable `MIDIEndpointInfo`, plus the accompanying
`@preconcurrency` import note). Each is an error in the Swift 6 language mode; every target already
builds with `-strict-concurrency=complete`, and `PackageSettingsTests`/`StrictConcurrencyManifestTests`
pin that flag — these five warnings are the last uncleanliness it admits.

Approach — one theme (the last Sendable-capture uncleanliness), three fixes, all annotation-level:

1. `Sources/DrumPadCore/MIDIService.swift`: conform `public struct MIDIEndpointInfo` to `Sendable`.
   It is immutable — three stored `let`s of `String`/`String`/`Bool`, all Sendable — so the
   conformance is trivially correct and clears all three PadSessionTestSupport warnings at the root
   (that file needs no edit).
2. `Sources/DrumPadApp/PadHaptics.swift`: **delivered 2026-12-11 (improve run #44) via a different
   approach than drafted below — do not apply the @MainActor plan now; the warning is gone.** The
   `PadHaptics.swift:80` warning was fixed by extracting the `engineStarted`/`engineFailed` vars
   into a lock-guarded `@unchecked Sendable` `HapticsEngineFlags` box (NSLock, `FirstResolver`
   precedent in `AudioSessionConfig.swift`) that the `resetHandler`/`stoppedHandler`/`engine.start`
   closures capture instead of `self` — no `@MainActor` annotations, no `Task { @MainActor in }`
   hops. Shipped with `Tests/DrumPadAppTests/HapticsFlagsTests.swift` (box lives outside
   `#if canImport(CoreHaptics)` so the tests run on every host) and a two-line note in
   `docs/invariants-appstate.md` (file now 696 lines, still under the 700-line
   `InvariantsIndexTests` cap — the "do not grow it" guardrail below applied to the planned
   annotation-level work, not to this). `SilentHaptics` and `HapticsSpy` remain nonisolated and
   the degrade-to-silent contract is unchanged. (Original plan, superseded: mark the `PadHaptics`
   protocol, `SystemHaptics`, and `launchDefaultHaptics()` `@MainActor` and move the three
   CoreHaptics handler bodies behind `Task { @MainActor in ... }` hops per the
   `AudioInterruptionRecovery.swift` precedent.)
3. `Sources/DrumPadApp/MicPermission.swift`: change `MicPermissionProvider.request` to
   `@MainActor func request(completion: @escaping @MainActor @Sendable (Bool) -> Void)`. The
   `@MainActor @Sendable` shape is what lets RootView's alert closure keep mutating the `@State`
   `RecordPromptGate` warning-free — a plain `@Sendable` closure warns "main actor-isolated property
   … can not be mutated", while `@MainActor @Sendable` typechecks clean (both verified by
   `swiftc -typecheck` probe). Propagate the same signature through `RecordingGesture.requestPermission`
   (`RecordingGesture.swift`) and `AppState.requestMicPermission` (`AppState+Recording.swift`);
   `SystemMicPermissionProvider.request` becomes `@MainActor` and hops the system callback with
   `Task { @MainActor in completion(granted) }`; `GrantedMicPermissionProvider.request` becomes
   `@MainActor` so it can call the isolated completion synchronously. `RootView.swift`'s Button
   closure needs no edit (contextual conversion). Tests: `FakePermission.request`
   (`AppStateRecordTestSupport.swift`) becomes `@MainActor` (its mutable counters stay race-free —
   tests drive it from main-actor code); the three `AppStateRecordStateTests.swift` sites that capture
   a mutable local (`var granted = false` then `{ granted = $0 }`) warn "mutation of captured var" under
   `@Sendable` (verified by probe) — replace each local with a tiny final-class box so the same
   assertions hold.

Files touched: `Sources/DrumPadCore/MIDIService.swift`, `Sources/DrumPadApp/PadHaptics.swift`,
`Sources/DrumPadApp/MicPermission.swift`, `Sources/DrumPadApp/RecordingGesture.swift`,
`Sources/DrumPadApp/AppState+Recording.swift`, `Tests/DrumPadAppTests/AppStateRecordTestSupport.swift`,
`Tests/DrumPadAppTests/AppStateRecordStateTests.swift`. No docs change: no guarantee changes
(annotation-level only), and `docs/invariants-appstate.md` sits at the 700-line cap that
`InvariantsIndexTests` enforces — do not grow it.

Acceptance criteria:
- After touching all sources (`touch Sources/**/*.swift Tests/**/*.swift`),
  `swift build --build-tests 2>&1 | grep 'warning:'` prints nothing. Before this change the same
  command prints the five warnings named above.
- `swift test` passes with the suite as green as before the change; assertion wording is unchanged
  everywhere except the `granted` locals becoming boxes.
- `MIDIEndpointInfo` is declared `public struct MIDIEndpointInfo: Sendable` and
  `PadSessionTestSupport.swift` is byte-unchanged.
- The mic-prompt "Allow" path still answers the gate and presses the deferred pad only while the
  originating drag is live — verifiable by reading `RootView.swift` (no host-side SwiftUI tests
  exist); `AppStateRecordStateTests`' granted/denied assertions still pass.
- `SilentHaptics` and `HapticsSpy` remain nonisolated; the degrade-to-silent contract is
  unchanged. (The `#if canImport(CoreHaptics)` seam structure gained the nonisolated
  `HapticsEngineFlags` box when item 2 landed 2026-12-11 — that addition is the delivered form
  of item 2, not a regression.)

### A parent mid-setup cannot reach the "How to connect" help from the main screen: it lives only behind the ⚙️ grown-ups sheet (planned 2026-12-11 by the plan role)

Goal: a grown-up whose first launch finds no pads — the main screen reads "Disconnected —
Listening for pads… 0/16" (`RootView.statusText`, pinned by `RootViewStatusTests`) — can reach
the pairing and recovery instructions without knowing to open the ⚙️ sheet. Today
`HowToConnectView` (Sources/DrumPadApp/RootView.swift) is presented only from
`GrownUpsSheet.swift`'s Connection-section button via its `showingHelp` `@State`. The brief makes
setup the parent's job and §13's mitigation is "in-app connect help"; the merged Bluetooth-blocker
note established that a no-pads-found explanation belongs on the main screen "so a grown-up need
not open the ⚙️ sheet to learn it". The uncovered case is Bluetooth on but the pad paired in iOS
Settings (the brief's known connection-breaker) or out of range: the main screen shows "0/16" and
no path to the recovery steps (`HowToConnectView.stepSettingsRecovery`).

Approach — one RootView edit, no state change:

1. `Sources/DrumPadApp/RootView.swift`: add `@State private var showingConnectionHelp = false`
   beside `showingGrownUps`; in the status area (after the `statusNote(...)` slots, before the
   "Hold a pad to record" hint), render a compact plain-style `Button(HowToConnectView.helpTitle)`
   gated on `appState.connectionStatus != .connected` (`ConnectionStatus`, DrumPadCore — already
   drives `statusText`/`statusNote`; per the status-mirrors-core invariant, zero AppState work);
   attach `.sheet(isPresented: $showingConnectionHelp) { HowToConnectView() }` to the root VStack,
   mirroring the `GrownUpsSheet.swift` presentation pattern. A real `Button` (not a tap gesture on
   `Text`) keeps the VoiceOver default action operable without an extra `.accessibilityAction`.
2. Nothing else changes: `HowToConnectView` and its three step statics, the grown-ups sheet's help
   button, and `RootViewWording` stay byte-unchanged; §10's minimal-chrome contract holds on the
   playing surface because the button is absent once connected.

Files touched: `Sources/DrumPadApp/RootView.swift`. Docs: `docs/invariants-app-layer.md` (472
lines, under the cap) only if the implementer extends the VoiceOver/help-button bullet to name the
second entry point; `docs/invariants-appstate.md` is AT the 700-line cap — never grow it.

Acceptance criteria:
- With `appState.connectionStatus == .disconnected`, the main screen renders a button whose label
  is `HowToConnectView.helpTitle`, and activating it presents the same `HowToConnectView` the
  grown-ups sheet presents — verifiable by reading `RootView.swift` (no host-side SwiftUI tests
  exist, per docs/invariants.md).
- With `connectionStatus == .connected`, the button is absent from the view tree.
- The button is a `Button` with no gesture gate and no extra long-press requirement, so VoiceOver's
  default double-tap action opens the help.
- `HowToConnectView`, its step statics, `GrownUpsSheet`'s help button, and `RootViewStatusTests`'
  assertions are unchanged; `swift build` and `swift test` pass.

### docs/invariants-appstate.md sits at 696 of the 700-line cap, and its four app-service seam sections are not AppState state-bridging: split them into a sibling invariants file so the corpus regains growth room (planned 2026-12-11 by the plan role)

Goal: the invariants corpus stops being one compression away from red. `docs/invariants-appstate.md`
holds 696 of the 700 lines `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap`
admits (the cap is strict-less-than, so the next guarantee bullet added turns `swift test` red);
three cap-failure bug reports were filed and fixed by compression alone on 2026-12-11. But the file
is oversized by content, not just count: its four tail sections — "Audio seam (app-target playback,
plan part 3/5)", "Audio session seam (Sources/DrumPadApp/AudioSessionConfig.swift)", "Screen-awake
seam (Sources/DrumPadApp/ScreenAwake.swift)", and "Record-press tracker
(Sources/DrumPadApp/PadPressTracker.swift)" — document app service seams, not the `## AppState
(app-target state bridge)` state bridge they sit under, and the corpus already has the sibling-file
pattern for exactly this (invariants-padsession.md, invariants-app-layer.md).

Approach — a pure docs relocation, no guarantee text rewritten:

1. New file `docs/invariants-appseams.md`, in the siblings' style: the same HTML preamble-comment
   shape as `docs/invariants-appstate.md`'s first line, then one `## ` section title — "App service
   seams (Sources/DrumPadApp/AudioPlayback.swift, AudioSessionConfig.swift, ScreenAwake.swift,
   PadPressTracker.swift)" — carrying the four `### ` sections verbatim, in their current order
   (today they are the file's tail, from the "Audio seam" heading to end of file; anchor on the
   headings, not line numbers).
2. Delete those four sections from `docs/invariants-appstate.md`, leaving the `## AppState`
   section intact. Nothing inside references them: grep of the file for "see above", "see below",
   "this file", and the four section names finds no cross-references beyond the headings themselves.
3. `docs/invariants.md`: add the Index entry `- [App service seams (…)](invariants-appseams.md)`
   directly after the `- [AppState (app-target state bridge)](invariants-appstate.md)` entry, and
   change the preamble's "the three oversized subsystem clusters live in their own sibling files"
   to "four".
4. Repoint the two comments in `Tests/DrumPadAppTests/AudioPlaybackTests.swift` that name
   "docs/invariants-appstate.md's interruption-recovery section" and "docs/invariants-appstate.md's
   Audio seam section" at the new file (comment-only edits; the guarantees they cite move with the
   sections).

No test or constant changes: `InvariantsIndexTests` enumerates `docs/invariants*.md` from disk, so
the new file is picked up automatically; the partition pin (`testSectionTitlesLiveInExactlyOneFile
AndAreIndexed`) is satisfied by the one new `## ` title plus its Index entry; and
`InvariantCitationTests`/`InvariantMethodCitationTests` scan the same glob with the moved text
unchanged, so every citation still resolves. The 700-line cap stays at 700.

Files touched: `docs/invariants-appstate.md`, `docs/invariants-appseams.md` (new),
`docs/invariants.md`, `Tests/DrumPadAppTests/AudioPlaybackTests.swift` (comments only).

Acceptance criteria:
- `swift test` is green: `InvariantsIndexTests`' three pins (index accounting, title partition,
  line cap), `InvariantCitationTests`, and `InvariantMethodCitationTests` all pass with the split
  corpus. Before this change the cap pin passed with three lines of headroom (696 vs the
  strict-less-than 700); after it, `docs/invariants-appstate.md` is ≤ 460 lines and the new file
  exists under the cap, so appstate-seam guarantees can grow without tripping the suite.
- `grep -n 'invariants-appseams' docs/invariants.md` shows the Index link, and the preamble says
  "four ... sibling files".
- The moved text is unchanged: `git diff` shows the four sections deleted from
  `docs/invariants-appstate.md` and added to `docs/invariants-appseams.md` with no rewording — the
  only added lines are the new file's preamble comment, its `## ` title, and the Index/preamble
  edits in `docs/invariants.md`.
- `grep -rn "invariants-appstate.md's" Tests/` finds no comment naming a moved section; the two
  `AudioPlaybackTests.swift` comments name `docs/invariants-appseams.md`.

## Done
