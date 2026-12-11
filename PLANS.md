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

## Done
