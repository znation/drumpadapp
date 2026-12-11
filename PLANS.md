# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### A refused MIDI start leaves the main screen silent about why no controller can connect: `MIDILink.onStartFailure` raises `AppState.midiStartFailed` (docs/invariants.md: the flag is raised on a refused CoreMIDI client/input-port start and cleared only by a successful `retryMIDILink()` on foreground return), and the grown-ups sheet names the cause (`GrownUpsSheet.midiStartFailedRow(midiStartFailed:)`, rendered above the Bluetooth blocker row), but the main screen shows only "Disconnected — Listening for pads… 0/16" — while a degraded audio stack already gets a main-screen explanation (`RootView.degradedAudioNote(audioDegraded:)` renders the status-area orange footnote "so the user can tell a broken audio stack from a muted one" — the same "tell the user why it's silent" contract applies to a refused MIDI start, whose sheet row is the only place the root cause is visible) (planned 2026-12-11 by the plan role)

**Goal.** When `midiStartFailed` is raised, the main screen shows an orange status-area footnote naming the failure and its automatic retry, so a grown-up learns why no controller can connect without opening the ⚙️ sheet — mirroring the merged `degradedAudioNote` pattern.

**Approach.**

1. `Sources/DrumPadApp/RootView.swift`: add `static func midiStartFailedNote(midiStartFailed: Bool) -> String?` returning main-screen wording for the failure — `"Could not start MIDI — no controller can connect; retrying on the next foreground return"` — and `nil` when the flag is clear. Wording is RootView's own (the sheet row's wording says nothing sheet-specific but lives in `GrownUpsSheetWording`; like `degradedAudioNote`, each surface owns its pinned sentence — do NOT share the string across the two files). In the body, render it beside the existing `degradedAudioNote` footnote block: `if let note = Self.midiStartFailedNote(midiStartFailed: appState.midiStartFailed) { Text(note).font(.footnote).foregroundColor(.orange) }` — same style, own slot, so a degraded-audio launch and a refused MIDI start can each show their note and both can show at once (the status area is a VStack of footnotes; no exclusivity between notes). Gate on the flag alone, no connection-status gate: `retryMIDILink()` clears the flag only on a live link, so a connected session never shows it (a retry that succeeds clears before the next render).
2. Tests in `Tests/DrumPadAppTests/RootViewStatusTests.swift`, following the file's existing pure-static formatter pins (L13: no host-side SwiftUI tests — the call site is "verifiable by reading RootView"): pin `midiStartFailedNote(midiStartFailed: true)` to the exact wording above and `midiStartFailedNote(midiStartFailed: false)` to `nil`; a read-verified step names the `appState.midiStartFailed` call site in `RootView`'s body beside the `degradedAudioNote` block.
3. `docs/invariants.md`: in the RootView status-area section (the one pinning `degradedAudioNote`), add the MIDI start-failure footnote bullet — raised flag renders the note, clear flag renders nothing, the flag's raise/clear contract stays `MIDILink.onStartFailure`/`retryMIDILink()` — and in the MIDI-link section's `midiStartFailedRow` bullet, note that the main screen now mirrors the cause with its own wording.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. `RootViewStatusTests` pins `midiStartFailedNote(midiStartFailed: true)` to exactly `"Could not start MIDI — no controller can connect; retrying on the next foreground return"` and the false case to `nil` (a formatter that swapped the branches, or returned the sheet's wording, fails this).
2. Reading `RootView` shows the footnote rendered from `appState.midiStartFailed` in the status area with `.footnote`/`.orange` styling matching the `degradedAudioNote` block, independent of it — with `audioDegraded` and `midiStartFailed` both true, both notes render (a bug that made the two notes mutually exclusive fails a read-verified step naming both call sites).
3. `docs/invariants.md`'s RootView status-area section names the MIDI start-failure footnote and its raise/clear flags, and the MIDI-link section's sheet-row bullet points at the main-screen mirror; `swift build` and the suite pass.

### The main screen never says why no pads are found when Bluetooth blocks discovery: the grown-ups sheet's Connection section carries the Bluetooth blocker row (`GrownUpsSheet.bluetoothBlockerRow(_:)`, gated `appState.connectionStatus != .connected`), but the main screen shows only "Disconnected — Listening for pads… 0/16" (`RootView.statusText`) — a parent whose first launch finds nothing must open the ⚙️ sheet to learn Bluetooth is off or denied, while degraded audio already gets a main-screen explanation (`RootView.degradedAudioNote(audioDegraded:)` renders the status-area orange footnote "so the user can tell a broken audio stack from a muted one" — the same "tell the user why it's silent" contract applies to a Bluetooth-blocked discovery) (planned 2026-12-11 by the plan role)

**Goal.** When Bluetooth definitively blocks pad discovery and no controller is connected, the main screen itself explains it — the same status-area treatment degraded audio gets — so a grown-up sees the reason without opening the grown-ups sheet.

**Approach.** Mirror the `degradedAudioNote` pattern exactly (pure static wording function in `RootView`, rendered as an orange `.footnote` in the status area, `RootView.body` right after the degraded-audio note):

1. `Sources/DrumPadApp/RootView.swift`: add `static func bluetoothBlockerNote(connection: ConnectionStatus, blocker: BluetoothBlocker?) -> String?` returning nil unless `connection != .connected` and the blocker is definitive — `.denied` → exactly `"Bluetooth is off for DrumPad. Turn it on in the Settings app (Settings → DrumPad)."`, `.poweredOff` → exactly `"Bluetooth is off on this iPad. Turn Bluetooth on."`. The sheet's rows (`GrownUpsSheetWording.bluetoothBlockerRow`) keep their existing wording untouched — they end "…then close and reopen this sheet", which is wrong outside the sheet, so the main screen gets its own two lines reusing the sheet's first sentences verbatim. `RootView.body` renders the note when non-nil, same orange footnote style as `degradedAudioNote`; both notes can render together (they are independent facts).
2. `Tests/DrumPadAppTests/RootViewStatusTests.swift`: pin the wording function the way `testDegradedAudioNote`/`testDegradedAudioNoteOnlyWhenDegraded` pin the audio note — exact strings for `.denied` and `.poweredOff` while disconnected; nil while `.connected` even with a blocker (a connected session is never second-guessed — the sheet row's contract); nil for no blocker.
3. `docs/invariants.md`: the RootView + GrownUpsSheet + DrumPadApp section (where `degradedAudioNote` is pinned) gains the main-screen Bluetooth-blocker note bullet naming the gating rule and the tests; the Connection section's blocker-row bullet cross-references it.

**Files.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. With Bluetooth denied and no controller connected, the main screen shows the orange footnote exactly "Bluetooth is off for DrumPad. Turn it on in the Settings app (Settings → DrumPad)."; with the radio powered off, exactly "Bluetooth is off on this iPad. Turn Bluetooth on." — pinned by new `RootViewStatusTests` cases on the pure wording function (no host-side SwiftUI test needed, per the view-wiring pattern).
2. While `connectionStatus == .connected`, the note is absent even with a definitive blocker; with no blocker it is absent; the status text, connection dot, and the sheet's blocker row are unchanged.
3. A degraded-audio launch with a Bluetooth blocker shows both notes (each renders independently).
4. `docs/invariants.md`'s RootView section names the note, its gating, and its tests; `swift build` and the suite pass.

## Done
