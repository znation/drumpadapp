# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The connection help sends grown-ups to a "Control" screen the app does not have: step 1 reworded to the real pairing flow (planned 2026-12-11 by the plan role)

**Goal.** `HowToConnectView.stepBluetoothPairing` (Sources/DrumPadApp/RootView.swift) reads
"1. Open Control in this app's Bluetooth MIDI pairing and pair your SMC-PAD there — not in iOS
Settings." There is no "Control" screen, view, or tab anywhere in the app: grep over
`Sources/DrumPadApp/` finds no such surface — the app's only UI is `RootView` (grid + top bar),
`GrownUpsSheet` (its seven sections), and `HowToConnectView` itself. The grown-up's very first
step for connecting the controller therefore points at UI that does not exist, while the promise
the step carries — pair inside the app, not in iOS Settings (README brief; PLAN.md §7 "connect
**inside the app**, not iOS Settings"; §13's Settings-pairing quirk) — is exactly right and is
the thing `PrivacyPromiseWordingTests.testConnectionHelpKeepsSettingsPairingWarning` guards.
The broken reference shipped with the first MIDI wiring (commit 3150c7d) and was pinned verbatim
by the wording-pin plan (PLANS-DONE.md "Privacy-promise wording"); no open or archived entry
fixes the wording itself. Steps 2 and 3 are accurate and stay untouched.

**Approach.** Reword only the `stepBluetoothPairing` static to drop the phantom "Control"
reference and keep the pairing promise at the level the repo already documents (docs/ios-app.md:
pair and connect from inside the app; never Settings-level pairing). Pin the exact new wording:

```
static let stepBluetoothPairing = "1. With Bluetooth on, pair your SMC-PAD from inside DrumPad — never pair it in iOS Settings."
```

No view-structure change: `HowToConnectView.body` already renders the three statics in order.
Update the test pin to the new exact string, keeping its guard message's intent (the step must
still say the pairing happens inside the app and not in iOS Settings). Keep
`stepSettingsRecovery` and `stepUSBFallback` byte-identical.

**Files touched.** `Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. The grown-ups sheet's "How to connect" step 1 no longer names a screen the app does not
   have: `HowToConnectView.stepBluetoothPairing` equals the exact string pinned above, and
   grep for "Control" over the string returns nothing.
2. The pairing promise is not weakened: the new step still directs pairing from inside the app
   and still forbids iOS Settings pairing ("never pair it in iOS Settings");
   `testConnectionHelpKeepsSettingsPairingWarning` is updated to assert the new exact string
   for step 1 and still asserts steps 2 and 3 byte-identical to their current wording.
3. `docs/invariants.md`'s RootView + GrownUpsSheet + DrumPadApp section: the line describing
   the three step lines ("pair inside the app — 'not in iOS Settings' …") is updated so the
   quoted promise matches the shipped wording.
4. `swift build` and `swift test` pass.

## Done
