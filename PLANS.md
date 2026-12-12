# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### M0 real-hardware capture runbook: `docs/m0-capture.md` turns the user's SMC-PAD session into a consistent, team-actionable result (planned 2026-12-11 by the plan role)

**Goal.** The remaining milestone work the team cannot do itself is M0's exit — "Pad note port + note ranges identified on real hardware; quirks documented" (PLAN.md §11) — plus §12 criteria 1/2 (all 16 pads sound correctly over Bluetooth-only and USB) and §13's Settings-pairing quirk. The app already ships every capture instrument (the Controller activity rows, the Connection row, and the `MIDIDiagnostics` os_log mirror of every decoded event under subsystem `com.drumpad.DrumPadApp`, category `MIDI`), but nothing tells the user how to run the session or in what shape to return results — "quirks documented" has no defined output today. This plan adds the runbook so one hardware session yields what the team can act on (auto-map hardening, quirk documentation).

**Approach.**
- New `docs/m0-capture.md` with five sections:
  1. What to bring back: endpoint names as seen over USB-C and over Bluetooth (the sheet's Connection row reads "Connected controller: <name>" / "No controller connected" — `GrownUpsSheetWording.controllerRow(name:)`), the note number each of the 16 pads sends per SMC-PAD preset/bank, and observed quirks.
  2. In-app strike pass: grown-ups sheet → Controller activity; strike each pad once in reading order; read each strike's endpoint/note/velocity/pad from the activity rows (formatter `GrownUpsSheetWording.activityRow(_:)`, empty state `emptyActivityRow`); note that the on-screen monitor keeps only the newest 32 events (`MIDIActivityLog.capacity`), so a full capture uses the system-log pass below.
  3. Full system-log capture: a Console.app / `log collect` procedure filtered to subsystem `com.drumpad.DrumPadApp`, category `MIDI` (the exact `Logger(subsystem:category:)` values in `Sources/DrumPadApp/MIDIDiagnostics.swift`), and what each mirrored line means — decoded event (endpoint, note, velocity, routed pad or nil), endpoint appear/disappear, and a refused MIDI start with its `OSStatus` (the four `MIDIDiagnostics` methods).
  4. Bluetooth pass per the shipped help and §13: never pair in iOS Settings, pair inside the app; if discovery fails, follow the in-app "How to connect" recovery steps (`RootViewWording.helpTitle`/`stepBluetoothPairing`/`stepSettingsRecovery`/`stepUSBFallback`); then the same 16-pad strike pass, recording whether each strike sounds and flashes its on-screen pad.
  5. Result template: a markdown table (one row per preset/bank, note numbers for pads 1–16), endpoint-name fields for both transports, a quirks list, and where to return results (the director; or an answer on the QUESTIONS.md M0 entry when one is open).
- `docs/ios-app.md`: one pointer line to `docs/m0-capture.md` in the "Bluetooth MIDI notes" section.

**Files touched.** New `docs/m0-capture.md`; one link line in `docs/ios-app.md`. No source changes.

**Acceptance criteria.**
- `docs/m0-capture.md` exists, and every UI string it quotes matches a shipped constant verbatim — "Connected controller: "/"No controller connected" (`GrownUpsSheetWording.controllerRow(name:)`), "Listening for pads… N/16" (`RootViewWording.statusText`), and the activity-row wording (`GrownUpsSheetWording.activityRow(_:)`): grepping each quoted string in `Sources/DrumPadApp/` finds it.
- The log-capture procedure names the subsystem `com.drumpad.DrumPadApp` and category `MIDI` exactly as `MIDIDiagnostics.swift` constructs its `Logger`, and gives at least one copy-pasteable capture command (`log collect` or a Console.app filter recipe).
- The result template covers all 16 pads per preset/bank, endpoint-name fields for both USB-C and Bluetooth, and a quirks list — enough to fill M0's exit ("note port + note ranges identified … quirks documented") as a form a non-developer can complete.
- `docs/ios-app.md`'s "Bluetooth MIDI notes" section links to the runbook.
- `swift test` stays green: the new file is untouched by the docs tests (verified 2026-12-11: the only `docs/` enumerations in `Tests/` are `InvariantsIndexTests`/`TestTreePolicyTests`, both filtering `hasPrefix("invariants")`, and `PlanTreeSyncTests` scans `Sources/` only).

## Done
