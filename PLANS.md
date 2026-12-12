# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Clear the repo's last strict-concurrency warnings: Sendable MIDIEndpointInfo, @MainActor haptics seam, @MainActor @Sendable mic-permission completion (planned 2026-12-11 by the plan role)

Goal: a full `swift build --build-tests` emits zero `warning:` lines. Today it emits five unique
strict-concurrency warnings — `Sources/DrumPadApp/MicPermission.swift:57` (non-Sendable `completion`
captured in `AVAudioApplication.requestRecordPermission`'s `@Sendable` closure),
`Sources/DrumPadApp/PadHaptics.swift:80` (non-Sendable `SystemHaptics?` captured in `engine.start`'s
`@Sendable` completion), and three in `Tests/DrumPadCoreTests/PadSessionTestSupport.swift` (global
`let endpoint`/`endpointB` of non-Sendable `MIDIEndpointInfo`, plus the accompanying
`@preconcurrency` import note). Each is an error in the Swift 6 language mode; every target already
builds with `-strict-concurrency=complete`, and `PackageSettingsTests`/`StrictConcurrencyManifestTests`
pin that flag — these five warnings are the last uncleanliness it admits.

Approach — one theme (the last Sendable-capture uncleanliness), three fixes, all annotation-level:

1. `Sources/DrumPadCore/MIDIService.swift`: conform `public struct MIDIEndpointInfo` to `Sendable`.
   It is immutable — three stored `let`s of `String`/`String`/`Bool`, all Sendable — so the
   conformance is trivially correct and clears all three PadSessionTestSupport warnings at the root
   (that file needs no edit).
2. `Sources/DrumPadApp/PadHaptics.swift`: mark the `PadHaptics` protocol, `SystemHaptics`, and
   `launchDefaultHaptics()` `@MainActor` — every real call site is already main-actor: the sole
   `trigger()` call is `AppState+Routing.swift`'s strike path (`@MainActor AppState`), and
   `launchDefaultHaptics()` is called only from `AppState.init`. Move the three CoreHaptics handler
   bodies (`resetHandler`, `stoppedHandler`, and the `engine.start` completion inside `trigger()`)
   behind `Task { @MainActor in ... }` hops — the `AudioInterruptionRecovery.swift` precedent — so
   the `[weak self]` captures inside the SDK's `@Sendable` closures are legal (@MainActor classes are
   implicitly Sendable on this toolchain, verified by `swiftc -typecheck` probe) and the state
   mutation stays on the main actor. `SilentHaptics` and the test spy `HapticsSpy`
   (`Tests/DrumPadAppTests/AppStateTestSupport.swift`) stay nonisolated — a nonisolated witness
   satisfies a @MainActor protocol requirement (verified by probe). On-device behavior note: engine
   state updates become one main-actor hop later; no test constructs `SystemHaptics` (grep-verified),
   so this is compile-verified only.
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
- `SilentHaptics` and `HapticsSpy` remain nonisolated; `PadHaptics.swift`'s `#if canImport(CoreHaptics)`
  seam structure and the degrade-to-silent contract are unchanged.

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

## Done
