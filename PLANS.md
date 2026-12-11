# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### docs/licenses.md's zero-third-party import list is stale and nothing pins it: refresh §3 and pin the Sources import allowlist with a test (planned 2026-12-11 by the plan role)

**Goal.** `docs/licenses.md` §3 ("UI chrome — Apple system frameworks only") states the complete
set of non-`DrumPadCore` imports across `Sources/` is "Foundation, AVFoundation, CoreMIDI,
SwiftUI, UIKit, and CoreHaptics", and its header says "Verified against main 2026-12-09; every
command below was run at that tip." The tree has moved since: `Sources/DrumPadApp/BluetoothStatus.swift`
imports `CoreBluetooth`, and `AppState.swift`, `AudioBringUp.swift`, and `MIDIDiagnostics.swift`
import `os` (verified 2026-12-11: `grep -rh '^import' Sources/ | sort | uniq -c` shows
Foundation 32, DrumPadCore 7, AVFoundation 5, os 3, CoreBluetooth 1, CoreHaptics 1, CoreMIDI 1,
SwiftUI 3, UIKit 1). The doc's own quoted verification command therefore now prints modules the
prose does not list, so the provenance record a reviewer is told to check "against the tree with
the commands quoted here" self-contradicts. Nothing detects this class of drift: `ShippingManifestTests`
(Tests/DrumPadAppTests/ShippingManifestTests.swift) parses only the two plists; grep over Tests
finds no import-scanning test. No open or archived entry covers the import list (grep
PLANS-DONE.md/BUGS-FIXED.md for "licenses" finds only the completed 2026-12-09 licenses-pass plan).

**Approach.** Two parts, one theme — make the license record true and make its drift fail the
project's check:

1. **Pin the allowlist with a test.** New file
   `Tests/DrumPadAppTests/SourceImportManifestTests.swift`, host-side pure Foundation like
   `ShippingManifestTests` (same repo-root-walks-up-from-`#filePath` pattern). It collects every
   `import` line under `Sources/` (both targets) and compares the module-name set against the
   fixed allowlist `Foundation, AVFoundation, CoreBluetooth, CoreHaptics, CoreMIDI, SwiftUI, os, UIKit, DrumPadCore` (i.e. exactly the set above — `os` included, it is Apple's unified-logging
   framework). Keep the comparison in a small static helper that takes file-name→content and
   returns unexpected/missing module names, so the comparison itself is pinned by a test that
   feeds synthetic content (e.g. a line `import ThirdPartyKit` is reported unexpected; a missing
   allowlisted module is reported missing) without touching `Sources/`. On real drift the test's
   failure message must name the offending modules, not just fail.
2. **Refresh the doc.** In `docs/licenses.md`: add `CoreBluetooth` and `os` to the §3 expected
   list, and re-run every quoted verification command in the file (§1 audio-file grep, §3 import
   grep, §4 `.package(` grep) against the current tree, updating the "Verified against main …"
   date line to the date the commands actually pass. If any other section's prose no longer matches
   what its command prints, correct the prose only — do not widen the allowlist beyond the
   modules the tree actually imports.

In the same change, extend the `docs/invariants.md` section that pins `ShippingManifestTests`
(the shipping-manifest pinning section, grep "ShippingManifestTests") so it also names
`SourceImportManifestTests` and the guarantee: no module outside the allowlist is imported
anywhere under `Sources/`.

**Files touched.** `Tests/DrumPadAppTests/SourceImportManifestTests.swift` (new),
`docs/licenses.md`, `docs/invariants.md`. No production code changes.

**Acceptance criteria.**
- Given the current `Sources/` tree, `swift test` passes the new test: the set of imported module
  names equals the allowlist exactly (a run of the project's check, observed, not counted).
- Given synthetic content containing `import ThirdPartyKit` where the allowlist does not include
  it, the comparison helper reports `ThirdPartyKit` as unexpected — pinned by a test that feeds
  that synthetic input and asserts the reported name; likewise a dropped allowlisted module is
  reported missing. A plausible bug this catches: comparing sorted strings against an unsorted
  allowlist (off-by-set), or reading only `Sources/DrumPadApp` and missing a `DrumPadCore`
  import — the synthetic-input tests fail on both.
- `docs/licenses.md` §3's expected list, plus `import DrumPadCore`, equals exactly the output of
  the §3 quoted command `grep -rh '^import' Sources/ | sort -u` on the merged tree, and the
  file's verification-date line names a tip where all quoted commands were run and pass.
- `docs/invariants.md`'s shipping-manifest pinning section names `SourceImportManifestTests`.

### A "Test all pads" sweep never starts under a held pad: the toggle also refuses a pending long-press (planned 2026-12-11 by the plan role)

**Goal.** Close the last bleed path between the grown-ups sweep and a child's recording. Today `AppState.toggleTestSweep()` refuses to start a sweep only while a recording is already armed (`recordingPad != nil`), but a long-press spends its first 0.6 s as a *pending candidate* (`RecordingSession.candidatePad`) during which `recordingPad` is nil. If a grown-up taps "Test all pads" inside that window, the sweep starts; the next tick crosses the threshold, the gesture arms, and the running sweep keeps playing pads into the open mic — the child's recording captures the sweep's sounds, exactly what the invariant "a sweep never bleeds into a child's recording" promises cannot happen. The counterpart direction (a record press ends an in-flight sweep, `AppState.recordPress` → `stopTestSweep()`) already landed; this is the missing half.

**Approach.** Expose the pending candidate as a read-only and extend the toggle's guard — no new state, no behavior change for any other path:

1. `RecordingSession` (Sources/DrumPadCore/RecordingSession.swift): add a read-only `pendingPad: Int?` returning `candidatePad` (it is only non-nil while `.idle` with a held candidate; `padUp` and the arming tick already clear it, so no staleness). Pin it in Tests/DrumPadCoreTests/RecordingSessionTests.swift: nil when idle with no gesture, the pad index while a candidate is held, nil after `tick` arms the recording, nil after `padUp` cancels.
2. `PadSession` (Sources/DrumPadCore/PadSession.swift): add a public read-only `pendingRecordPad: Int?` delegating to `recording.pendingPad`, beside the existing `recordingPad` read-out.
3. `AppState.toggleTestSweep()` (Sources/DrumPadApp/AppState.swift): extend the existing guard to `guard recordingPad == nil, session.pendingRecordPad == nil else { return }` — a sweep must never start under a press that is about to arm. Update the method's doc comment ("ignored while a recording gesture is armed" → armed or pending).
4. Tests/DrumPadAppTests/AppStateTestSweepTests.swift: new `testToggleTestSweepIsIgnoredWhileLongPressIsPending` — with the `ArmedTestMic` pattern and `testSweepInterval: 0.001`: `recordPress(pad: 3)` at clock 0 (below `RecordingSession.longPressThreshold`, gesture pending, `recordingPad` nil), then `toggleTestSweep()` leaves the fake audio's `calls` empty and `isTestSweeping` false; advancing the clock to the threshold and ticking then arms the recording (`recordingPad == 3`) with the sweep still refused. A dropped guard fails on the `calls` assertion. Also extend the existing armed-guard test's comment only if the wording needs it — no existing assertion changes.
5. docs/invariants.md: in the grown-ups sheet sweep bullet ("The toggle is ignored while a recording gesture is armed (`recordingPad != nil`)…"), widen to "while a record gesture is armed or pending (a held long-press below the 0.6 s threshold)", naming the new test; the record-gesture section near `testRecordPressEndsAnInFlightSweep` gains the matching sentence that the toggle refuses a pending candidate too.

**Files touched.** Sources/DrumPadCore/RecordingSession.swift, Sources/DrumPadCore/PadSession.swift, Sources/DrumPadApp/AppState.swift, Tests/DrumPadCoreTests/RecordingSessionTests.swift, Tests/DrumPadAppTests/AppStateTestSweepTests.swift, docs/invariants.md.

**Acceptance criteria.**

1. Given a held long-press below the 0.6 s threshold (pending candidate, `recordingPad` nil), `toggleTestSweep()` starts nothing: the audio seam records zero calls and `isTestSweeping` stays false; a subsequent tick at the threshold still arms the recording normally (`recordingPad` becomes the pad).
2. Given an armed recording, the existing refusal is unchanged (existing `testToggleTestSweepIsIgnoredWhileRecordingIsArmed` still passes unmodified).
3. Given no gesture in flight, `toggleTestSweep()` still starts a sweep (existing sweep tests pass unmodified).
4. `RecordingSession.pendingPad` reads nil with no gesture, the pad index while a candidate is held, and nil again after arming or cancel — pinned in RecordingSessionTests.
5. `swift build` and `swift test` pass; docs/invariants.md's sweep bullet describes the widened guard and names the pinning tests.

_None yet._

## Done
