# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

**Note (steward 2026-12-08, third run) — queue depth is 1 behind the in-flight entries; plan the next pure-logic candidate now.**
Both Planned entries (PadSession record-gesture and endpoint-lifecycle integrations) are claimed
by feature roles and touch the same file (`PadSession.swift`), so no feature can claim behind them;
BUGS.md ## Open is empty. The plan role should add the next milestone plan rather than let the
queue idle once these merge: the M1 AudioEngine shell (PLAN.md §11 — 16 preloaded voices, note →
trigger, velocity → gain) is the natural pure-logic candidate. `VoicePool` (trigger/setOverride),
`KitAssignment`, `SynthKit.render` and `PadMapper.gain(for:)` all exist as pure Foundation and are
the symbols it can cite; the AVAudioEngine wiring itself is app-layer. M0's real-SMC-PAD logging
step still needs the user's device — if hardware access is unconfirmed, that is a QUESTIONS.md
entry (director's lane), not a plan.

_None yet._

### Wire live MIDI input into the app: CoreMIDI connection, pure byte-stream parsing, and the connection dot + "How to connect" help (planned 2026-12-09 by the plan role — part 2/5 of the app-target series)

**Goal.** PLAN.md R2/M0: the app connects to the SMC-PAD over Bluetooth MIDI
*inside the app*, and struck pads must reach `PadSession` from real CoreMIDI
traffic. Today the app layer only has `AppState.feed(note:velocity:)`, a
simulation seam with a hard-coded "simulated" endpoint; nothing imports
CoreMIDI, nothing parses raw MIDI bytes, and `PadSession.endpointDisappeared`
(Sources/DrumPadCore/PadSession.swift) is internal, so the app module cannot
report a disconnect at all. After this part, plugging in the controller (or a
virtual MIDI source) flips the status dot to connected, strikes auto-map and
flash the grid, and the brief's Settings-pairing quirk gets ship help text.

**Approach.**

1. **Pure parser in DrumPadCore — `Sources/DrumPadCore/MIDIPacketParser.swift`
   (new).** A small stateful `MIDIPacketParser` (final class, no CoreMIDI
   import): `mutating func append(_ bytes: [UInt8]) -> [PadEvent]` decodes
   running-status note-on (0x9n)/note-off (0x8n) messages of any channel — the
   controller's channel and note numbers vary by preset, so nothing here is
   channel- or note-range-specific (auto-map owns that) — and buffers a
   partial message across calls so a message split across packet boundaries
   emits once, on completion. Any other status byte (sysex 0xF0/0xF7, program
   change, system real-time, cable events) resets running status and produces
   no events; clock/tick bytes are ignored. Velocity 0 note-ons decode to
   velocity-0 `PadEvent`s (releases) unchanged — `PadMapper.note` already
   ignores them. No new PadSession logic: the parser only produces `PadEvent`s.
2. **Public disconnect seam — `Sources/DrumPadCore/PadSession.swift`.** Make
   `endpointDisappeared(id:)` public (it already returns whether the status
   flipped and unflashes the grid; no behavior change) so the app module can
   report endpoint loss. Doc comment updated to say callers use it on
   CoreMIDI endpoint-removal notifications.
3. **AppState input seam — `Sources/DrumPadApp/AppState.swift`.** Add
   `func midiData(endpointID: String, endpointName: String, bytes: [UInt8])`
   (parses via an owned `MIDIPacketParser`, feeds each event through
   `session.handle(_:from:)` with a `MIDIEndpointInfo` for that id) and
   `func midiEndpointAppeared(id:name:)` / `func midiEndpointDisappeared(id:)`
   forwarding to the session's public methods; both refresh the published
   mirrors via the existing `sync()`. The existing `feed(note:velocity:)`
   simulation stays. All parsing and session routing stay testable here
   without CoreMIDI.
4. **CoreMIDI glue — `Sources/DrumPadApp/MIDILink.swift` (new).** A thin
   `MIDILink` wrapper around `MIDISourceCreate`/`MIDIResolveEndpoints`
   (CoreMIDI, app module only): enumerates MIDI sources, opens one
   connection, receives packets and forwards them to `AppState.midiData`, and
   installs a property-change listener mapping endpoint appearance/removal to
   `midiEndpointAppeared`/`midiEndpointDisappeared`. Started from
   `DrumPadApp.swift`'s success branch. This file is the only CoreMIDI import
   in the repo; it is glue over the tested seams above.
5. **UI — `Sources/DrumPadApp/RootView.swift`.** Add a connection-status dot
   (filled green when `connectionStatus == .connected`, gray otherwise) next
   to the status text, and a "How to connect" button presenting a sheet with
   the ship help text: pair the SMC-PAD over Bluetooth MIDI *inside this app*
   (not iOS Settings — Settings-level pairing is known to break the app
   connection; unpair/forget it in Settings if a connection fails), USB-C is
   the zero-config fallback. Exact strings are not contract; keep them short
   and kid-parent friendly.

No changes to mapping, selection, or synthesis. `swift test` covers the parser
and AppState wiring; the CoreMIDI glue itself is verified only on a device —
the user's M0 hardware pass exercises it.

**Files touched.** `Sources/DrumPadCore/MIDIPacketParser.swift` (new),
`Sources/DrumPadCore/PadSession.swift` (one visibility change),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/MIDILink.swift`
(new), `Sources/DrumPadApp/DrumPadApp.swift` (start the link),
`Sources/DrumPadApp/RootView.swift` (dot + help sheet),
`Tests/DrumPadCoreTests/MIDIPacketParserTests.swift` (new),
`Tests/DrumPadAppTests/AppStateTests.swift`, `docs/invariants.md` (new
subsystem section pinning the parser guarantees).

**Acceptance criteria.**

1. Parser (new `MIDIPacketParserTests`): `append([0x90, 60, 100, 61, 101])`
   (note-on, channel 0, running status) yields two events — note 60 velocity
   100, then note 61 velocity 101. A note-off `append([0x80, 60, 0])` yields
   note 60 velocity 0. A message split across two appends
   (`[0x91, 64]` then `[127]`) yields nothing on the first call and one event
   (note 64 velocity 127) on the second. Sysex between notes
   (`[0xF0, 1, 2, 0xF7, 0x90, 40, 90]`) yields only the note-40 event. Empty
   and single-status-byte appends yield nothing.
2. AppState wiring (new tests in `AppStateTests`):
   `midiData(endpointID: "smc", ...)` with bytes carrying 16 distinct
   note-ons maps the notes in order and flashes the matching pad index
   (`flashingPads` contains 0 after the first mapped strike); a subsequent
   `midiEndpointDisappeared(id: "smc")` sets `connectionStatus == .disconnected`
   and empties `flashingPads` (grid panic via the existing session behavior);
   `midiEndpointAppeared` afterwards returns the status to `.connected`.
   Existing `feed`/`tickFlashExpiry` tests keep passing unchanged.
3. UI: with `connectionStatus == .connected` the dot renders in the connected
   state and with `.disconnected` in the other (verifiable by reading
   `RootView`'s switch over `ConnectionStatus` — both cases handled, no
   default-less gap); the "How to connect" sheet exists and its text tells
   the user to connect inside the app, warns about Settings-level pairing,
   and mentions the USB-C fallback.
4. `MIDIPacketParser.swift` and `PadSession.swift` contain no CoreMIDI import
   (grep `import CoreMIDI` over `Sources/DrumPadCore` finds nothing); the only
   file importing CoreMIDI is `MIDILink.swift`.
5. `swift build` and `swift test` pass with the new tests included.

### Play pad sounds through an AVAudioEngine graph: preloaded one-shot voices, velocity → gain (planned 2026-12-09 by the plan role — part 3/5 of the app-target series)

**Goal.** PLAN.md M1: "Audio engine: 16 preloaded voices, note → trigger,
velocity → gain" — the brief's core experience: a struck pad *plays its sound*.
Today nothing produces audio: `VoicePool` (Sources/DrumPadCore/VoicePool.swift)
renders and preloads kit buffers but is pure Foundation, and the app layer has
no sound path at all — `AppState.feed` returns the `PadSessionOutcome`
(pad, gain) with nowhere to send it. After this part, striking a mapped pad
plays its preloaded one-shot through `AVAudioEngine` at the velocity-mapped
gain, with the pure logic and the audio glue cleanly separated.

**Approach.**

1. **Public buffer seam — `Sources/DrumPadCore/PadSession.swift`.** Add
   `public func voiceBuffer(forPad index: Int) -> [Float]?` forwarding to the
   internal `pool.voice(forPad:)?.buffer` (nil for unassigned/out-of-range
   pads). No behavior change; this is the app's only route to the rendered
   kit buffers (`pool` is internal — DrumPadApp cannot reach it otherwise).
   Doc comment notes the caller is the app-layer audio graph, which preloads
   at launch. `VoicePool` itself is untouched and stays pure.
2. **Audio seam protocol + playback engine —
   `Sources/DrumPadApp/AudioPlayback.swift` (new).** A small
   `protocol PadAudio { func play(pad: Int, gain: Double) }` plus two
   conformances: `SilentAudio` (no-op, the default so tests and previews need
   no hardware) and `AudioPlayback`, the AVAudioEngine implementation: built
   with the session's sample rate and the 16 kit buffers (from
   `PadSession.voiceBuffer(forPad:)`), it creates one `AVAudioPlayerNode` per
   pad with its buffer preloaded as an `AVAudioPCMBuffer`, connected to the
   engine's main mixer; `play(pad:gain:)` sets that node's volume to `gain`
   and schedules the buffer at `now`. `start()` starts the engine and throws
   on failure. This file is the only `import AVFoundation` in the repo.
3. **AppState wiring — `Sources/DrumPadApp/AppState.swift`.** Add an
   injected `audio: PadAudio` (default `SilentAudio()`) stored property set
   at init; in `feed(note:velocity:)`, when the session outcome is non-nil,
   call `audio.play(pad: outcome.pad, gain: outcome.gain)` (outcome gain
   already includes masterVolume). No new session logic.
4. **App entry — `Sources/DrumPadApp/DrumPadApp.swift`.** Construct an
   `AudioPlayback` from the session's buffers, attempt `start()`; if it
   throws (no audio hardware), fall back to `SilentAudio` rather than
   crashing — the app stays usable silently. Inject the result into
   `AppState`.

The graph shape is PLAN.md's: one `AVAudioEngine`, 16 × `AVAudioPlayerNode`
(one-shot, schedule at now, per-pad volume as the gain). No FX, no sequencer,
no input tap (recording is part 5/5).

**Files touched.** `Sources/DrumPadCore/PadSession.swift` (one public
forwarder), `Sources/DrumPadApp/AudioPlayback.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateTests.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`docs/invariants.md` (new subsection pinning the audio-seam guarantees under
the existing AppState section).

**Acceptance criteria.**

1. Trigger path (new tests in `AppStateTests` with a recording fake
   `PadAudio`): after feeding 16 distinct notes so the session maps, a strike
   of a mapped note at velocity 127 records `play(pad: <the mapped pad>,
   gain: 1.0)` (velocity 127 → `PadMapper.gain` returns 0.3 + 0.7·126/126 =
   1.0, masterVolume defaults to 1.0); at velocity 1 the recorded gain is
   0.3. An unmapped note and a velocity-0 release record no call. The
   existing flash/connection tests keep passing unchanged.
2. Buffer seam (new test in `PadSessionTests`): after mapping, a mapped pad's
   `voiceBuffer(forPad:)` returns the kit buffer (non-empty, same count as
   `SynthKit.render` produces at the session's sample rate); an unassigned or
   out-of-range index returns nil.
3. Audio glue: `AudioPlayback` preloads one buffer per assigned pad and
   `play(pad:gain:)` schedules it at the given volume (verifiable by reading
   the implementation: per-pad node lookup, volume assignment, schedule call —
   no audio hardware needed for the check); engine start failure degrades to
   `SilentAudio`, not a crash (DrumPadApp's fallback branch handles the throw).
4. Layering: `grep -rn "import AVFoundation" Sources` finds it only in
   `AudioPlayback.swift`; `Sources/DrumPadCore` contains no AVFoundation
   import; `VoicePool.swift` is unchanged.
5. `swift build` and `swift test` pass with the new tests included.

## Done

### Count endpoint qualification from pad-range notes only (planned 2026-12-09 by the plan role)

**Reworked 2026-12-09 by the plan role after the feature role's plan-defect note: the mixed-set rule is now the in-range count (Approach step 2), and the eviction-test/invariants fate is decided in the entry below.**

**ci-role note 2026-12-09:** the user answered QUESTIONS.md "Endpoint eviction on qualification crossing" with Option 2 (retire the eviction expectation, keep keep-all-qualifiers), and the ci role implemented it on main: the red `testEndpointCrossingQualificationAfterMappingEvictsOldSelection` is rewritten as `testEndpointCrossingQualificationAfterMappingKeepsBothQualifiers` (green, pins keep-all), docs/invariants.md's multi-port bullet re-pins keep-all-qualifiers as the contract, and the BUGS.md entry moved to Fixed. This entry's defect-2 premise ("the eviction test is red on main's tip … this plan rewrites it") is therefore stale for the plan role to rework: the pad-range qualification rule still stands as a behavior change, but its session-level rewrite should either land as a new test beside `testEndpointCrossingQualificationAfterMappingKeepsBothQualifiers` or be dropped; the invariants pin list already names the ci-rewritten test.

**Goal.** PLAN.md §7: "with multiple enumerated ports, prefer the port that emits
pad notes, else merge all" — a port "emits pad notes" only when its notes fall in the
detected pad range. Today `PortSelector.select` (Sources/DrumPadCore/PortSelection.swift)
qualifies a connection on its raw distinct-note count
(`Set($0.notes).count >= PadMapper.padCount`), so noise notes qualify junk endpoints:
each 0–127 guard is per-note, not per-port, and the sibling plan ("Ignore MIDI
notes outside 0–127 wherever they enter the core") closes only that one source. Any
future junk source — a function-button note the controller re-labels into range, a
duplicate endpoint — still qualifies, and `handle` merges the junk endpoint's gate
notes with the pad endpoint's (merged fallback), reintroducing the wrong-route the
qualification exists to prevent. With the per-note 0–127 guard merged (2026-12-09),
out-of-range notes never enter a connection's note set, so the existing count qualifies
everything and this plan's range rule becomes the only active filter — the observable
behavior change is at the port level.

**Approach.** Replace the raw count in `PortSelector.select` with a pad-range count:

1. New pure helper in PortSelection.swift: `static func padNoteRange(
   from connections: [MIDIConnection]) -> Range<Int>?` — the first connection, in
   first-seen order, whose note set holds at least `PadMapper.padCount` (16) distinct
   notes anchors the range: its lowest note through lowest + 15, or nil when no
   connection holds 16 distinct notes. It answers the spec's first clause (the
   single-controller case determines the range; no connection, no range).
2. Qualification becomes: a connection qualifies iff its note set holds at least
   `PadMapper.padCount` (16) distinct notes **inside the derived range**. Junk notes
   mixed into an otherwise valid set do not disqualify the connection — a controller
   emitting pad notes plus an occasional extra note inside 0–127 (e.g. note 17 beside
   1…16) is still the pad port — while a connection whose notes all lie outside the
   range never qualifies. If nothing qualifies the merged fallback returns all
   connections unchanged (today's contract). This is the mixed-set rule the defect
   note asked the plan to pick: the in-range count, not an all-notes-in-range test.
3. `PortSelector` stays the only place the rule lives; `handle` (step-2 gate) and
   `feedMapperUntilMapped` keep calling `select` and passing full note sets. Doc
   comment: state "prefer the port that emits pad notes" as the range rule — a port
   qualifies on ≥16 distinct notes inside the derived range — and that mixed
   pad-plus-extra sets still qualify.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Eviction-test and invariant fate (defect 2).**
`testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
(Tests/DrumPadCoreTests/PadSessionTests.swift) pins a sole-qualifier eviction that has
never existed; it is red on main's tip and owned by the open BUGS.md entry and the open
QUESTIONS.md decision "Endpoint eviction on qualification crossing". This plan rewrites
it — QUESTIONS.md option 2's "rewrite ... for a case the current contract supports" —
as `testEndpointWithOutOfRangeNotesNeverQualifies`, pinning the range rule at the
session level: with A auto-mapped from 1…16 and B accumulating 64…79 (16 distinct,
none inside range 1–16), B never joins the selection — B's note-70 strike returns nil
— while A keeps serving (note 1 routes to pad 0, `connectionStatus == .connected`).
The rewrite does not decide the eviction question: the BUGS.md entry and the
QUESTIONS.md entry stay open and untouched, and if the user later chooses
sole-qualifier eviction, that work revisits this test's A-routes assertion.
docs/invariants.md's multi-port guarantee is re-pinned to the range rule (qualify =
≥16 distinct notes inside the derived range; all qualifiers are kept —
keep-all-qualifiers is unchanged; eviction remains an unimplemented expectation per the
open question) and its pin list names the rewritten test. In PadSessionTests, also
correct `testEndpointDisappearanceDropsItsCollectorFromSelection`'s comment: it claims
the merged fallback keeps both endpoints selected, but A qualifies alone both before
and after this change (B's single note 5 is inside the range but below 16 distinct);
B's note-5 strike routes through A's gate because note 5 is among A's notes.

**Files touched.** `Sources/DrumPadCore/PortSelection.swift`,
`Tests/DrumPadCoreTests/PortSelectionTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift` (the eviction-test rewrite and the one
stale comment), `docs/invariants.md` (re-pin the multi-port-selection guarantee with
the pad-range rule; the spec names §7 filtering).

**Acceptance criteria.** Given connections built from `MIDIEndpointInfo` with note
sets (a fresh `PortSelector` call each time):

1. Single controller 1...16 → `select` returns it. Two controllers on the two
   documented presets — one holding 1...16 and one holding 101...116 — with the
   1...16 connection first-seen: the derived range anchors at 1 (1–16), the
   101...116 set lies outside it, and the selection is {1...16} only — the
   pad-only port wins, which is §7's "prefer the port that emits pad notes".
2. Mixed set: a connection holding 1...16 plus note 17 (17 distinct, 16 inside the
   derived range 1–16) → it qualifies and `select` includes it; a connection of pure
   junk (notes 100...115, all outside 1–16) → excluded from the selection when
   another connection qualifies.
3. No connection holds 16 distinct notes — or none holds 16 distinct notes inside
   the derived range (a scattered 16-note set can anchor a range it does not fill) —
   → merged fallback: `select` returns all connections (existing fallback tests keep
   passing).
4. Session level: the rewritten `testEndpointWithOutOfRangeNotesNeverQualifies` passes
   — B's out-of-range accumulation never joins the selection (B's strikes return nil)
   and A's mapped strikes keep routing.
5. The existing tests keep passing unchanged —
   `testSelectPrefersQualifyingConnectionsInFirstSeenOrder`,
   `testSelectFallsBackToAllWhenNoneQualify`, `testSelectQualifiesOnDistinctNotesNotDuplicates`,
   `testSelectWithEmptyInputReturnsEmpty`, `testMultiPortOnlySelectedTrigger`,
   `testMergedFallbackMultiPort`, `testEndpointCrossingQualificationAfterMappingJoinsGate`,
   `testEndpointDisappearanceDropsItsCollectorFromSelection` — each one's note sets stay
   within their derived range or hold under 16 distinct notes, so the range rule is
   invisible to them.

**Verification note.** `swift build` passes on main's tip; the open BUGS.md entry
"EndpointNoteStoreTests do not compile" (the `isLive` break) had merged as fixed when this
plan was claimed, so `swift test` compiles and ran green (272 XCTest tests, 0 failures;
the renamed and new tests observed passing).

### Grid polish and a grown-ups-only master volume in the app UI (planned 2026-12-09 by the plan role — part 4/5 of the app-target series)

**Goal.** PLAN.md §10: "top bar with kit name, master volume, and a ⚙️ grown-ups sheet";
the brief: "Everything configurable lives behind a grown-ups gesture; a child mashing pads
cannot break or permanently change anything" and "4×4 grid … in the hardware's reading order
(top-left = first)". The core multiplier already exists and is tested (`PadSession.masterVolume`,
`setMasterVolume(_:)` throwing `PadSessionVolumeError.outOfRange`, gain multiplied once at the
outcome — done 2026-12-09, "Add master-volume surface to PadSession" in PLANS-DONE.md, which
defined the slider UI as app-layer work left for this entry). `RootView` shows a bare grid with
no pad identity, and both symbols are internal to DrumPadCore (lesson L2 pattern), so this entry
adds: numbered pads in reading order, and a master-volume slider reachable only through a
long-press (grown-ups) gesture on the status text.

**Approach.** Three files, no new dependencies:

1. `Sources/DrumPadCore/PadSession.swift` — visibility only: make `masterVolume` a
   `public private(set)` property and `setMasterVolume(_:)` `public` (same forwarder pattern as
   `voiceBuffer(forPad:)` in part 3/5). No behavior change; existing PadSessionTests are the
   behavior pin.
2. `Sources/DrumPadApp/AppState.swift` — add `@Published private(set) var masterVolume: Double`
   mirrored from the session in `init` and `sync()`, plus
   `func setMasterVolume(_ value: Double)` that clamps to `0.0...1.0` (so the throwing core
   setter can never reject the UI's value) and forwards, then `sync()`s.
3. `Sources/DrumPadApp/RootView.swift` — label each pad with its reading-order number
   (index + 1, 1–16, top-left first) as overlay text on the pad shape; add a slider
   (`0.0...1.0`) bound to `appState.masterVolume` via `appState.setMasterVolume`, hidden by
   default and toggled by `.onLongPressGesture` on the status text. Update the file's header
   comment, which currently says siblings own master volume.

No AVFoundation, no CoreMIDI: builds with `swift build`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/AppStateTests.swift`,
`docs/invariants.md` (new bullets under the existing "AppState (app-target state bridge)"
section).

**Acceptance criteria.**

1. Volume surface (new tests in `AppStateTests`): after feeding 16 distinct notes so the session
   maps, `appState.masterVolume` starts at `1.0`; after `setMasterVolume(0.5)`, a strike of a
   mapped note returns an outcome whose gain is exactly half the gain the same strike returned
   at default volume (velocity 127: 1.0 → 0.5); `setMasterVolume(1.5)` and `setMasterVolume(-1)
   ` clamp to `1.0` and `0.0` respectively and never throw; the flashing pad list is unchanged
   at volume 0 (existing core semantics). `sync()` refresh means the published mirror matches
   `session.masterVolume` after each call.
2. Pad identity (verifiable by reading `RootView`): the grid renders 16 pads labeled `1`…`16`
   row-major with `1` at top-left, matching the hardware reading order; existing flash
   highlighting is untouched.
3. Grown-ups gate (verifiable by reading `RootView`): the volume slider is not in the default
   view; a long-press on the status text reveals it, and dragging it within `0...1` updates
   `appState.masterVolume` through `setMasterVolume`. A child tapping pads cannot reach it
   (no tap gesture reveals it).
4. Layering: no new imports anywhere (`grep -rn "import" Sources/DrumPadApp` unchanged set:
   SwiftUI, Foundation, DrumPadCore); `PadSession.swift` changes are visibility modifiers only.
5. `swift build` and `swift test` pass with the new tests included; the existing
   master-volume PadSessionTests pass unchanged.

