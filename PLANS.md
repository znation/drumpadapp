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

_None yet._

## Done
