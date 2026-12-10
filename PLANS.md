# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Privacy-promise wording: pin the mic prompt, connection help, and memory-only read-out as testable statics (planned 2026-12-09 by the plan role)

**Goal.** The brief's privacy and hardware promises are stated in user-facing
strings that no test reads: the mic-permission alert (title "Record from the
microphone?", message "DrumPad records from the microphone only to let you
replace a pad's sound. Nothing is saved or shared."), the "How to connect"
sheet (`HowToConnectView`: pair inside the app, the Settings-level-pairing
warning, the USB-C fallback), and `GrownUpsSheet`'s in-memory read-out ("No
MIDI events yet." and "DrumPad — recordings stay in memory and vanish when
the app restarts."). Grep confirms no test references any of these strings,
and `ShippingManifestTests` deliberately pins only the plists ("the
microphone usage string's exact wording (copy, not contract)" was ruled out
there — this plan is the UI-copy counterpart). A wording edit that quietly
weakens a promise — dropping "Nothing is saved or shared.", softening the
"not in iOS Settings" warning — would ship silently. Precedent: `RootViewStatusTests`
pins the top-bar wording through pure statics; `GrownUpsSheetWordingTests`
does the same for the remap and controller rows.

**Approach.** Pure extraction plus wording tests; no behavior change:

1. `Sources/DrumPadApp/RootView.swift` — add pure static string formatters
   and have the view bodies read them: `RootView.micPromptTitle`,
   `RootView.micPromptMessage` (the `.alert` at the `showingMicPrompt`
   modifier), and on `HowToConnectView` the four displayed lines
   (`helpTitle`, `stepBluetoothPairing`, `stepSettingsRecovery`,
   `stepUSBFallback`). The "Allow"/"Don't Allow" buttons stay inline —
   system chrome, not a promise.
2. `Sources/DrumPadApp/GrownUpsSheet.swift` — two statics following the
   existing `activityRow`/`recordedPadsRow` naming shape: an empty-activity
   row and the About-section memory line.
3. `Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift` (new) —
   `@testable import DrumPadApp`; one test per promise pinning the exact
   current strings (quoted in the acceptance criteria), each with a failure
   message naming the promise it protects ("nothing is saved or shared",
   "not in iOS Settings", "recordings vanish on relaunch").
4. `docs/invariants.md` — a bullet in the "RootView + GrownUpsSheet +
   DrumPadApp" section pinning the guarantee and naming
   `PrivacyPromiseWordingTests.swift` as the pinning test.

**Files touched.** `Sources/DrumPadApp/RootView.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

1. Every view reference to the pinned strings goes through a static — no
   duplicated string literal remains in the two view files (grep for the
   quoted texts finds only the static definitions and the test file).
2. `PrivacyPromiseWordingTests` pins the exact wording: mic alert title
   "Record from the microphone?"; message "DrumPad records from the
   microphone only to let you replace a pad's sound. Nothing is saved or
   shared."; "How to connect"; "1. Open Control in this app's Bluetooth MIDI
   pairing and pair your SMC-PAD there — not in iOS Settings."; "2. If a
   connection fails, forget/unpair the SMC-PAD in iOS Settings first, then
   pair again inside the app."; "3. No Bluetooth? Plug the SMC-PAD in over
   USB-C — it works with no setup."; "No MIDI events yet."; "DrumPad —
   recordings stay in memory and vanish when the app restarts.".
3. Changing or deleting any pinned string fails the suite with a failure
   message naming the promise (not a raw diff dump).
4. `swift test` passes on this macOS host — the statics are pure `String`
   members, no SwiftUI evaluation needed (the `RootViewStatusTests`
   precedent).
5. `docs/invariants.md` names `PrivacyPromiseWordingTests.swift` as the
   pinning test; no change to `Package.swift`, plists, or any behavior —
   every existing test passes unchanged.

_None yet._

## Done
