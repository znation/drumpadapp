# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### The support page parents read when pads go silent predates the degraded-audio note and says nothing about it: `docs/support-page.md`'s "When pads stop sounding, or Bluetooth is off" section covers the status line, the Bluetooth blocker, and the grown-ups-sheet rows, but not the main-screen note the app has shown since the 2026-12-11 silent-pads bugfix — `RootView.degradedAudioNote(audioDegraded:)`'s "Audio unavailable — pads are silent; retrying on the next foreground return" (pinned by `RootViewStatusTests`, rendered in `RootView`'s status area, held for `retryAudio()` on every foreground return via `AppStateLaunch.sceneBecameActive()`) — so a parent whose iPad shows exactly that note finds no guidance in the page they were told to read, while `StoreDocGroundingTests.quoteTable()` pins the section's other quoted wording but nothing covers this note's absence (verified 2026-12-11: `grep -i "audio unavailable" docs/support-page.md` is empty; no PLANS-DONE twin — the archive's support-page entries are the authoring plan and the quote-pin plan, and the archive's degraded-audio mentions are the source-side refused-MIDI-start plan, none touching the support page's troubleshooting section) (planned 2026-12-11 by the plan role)

**Goal.** A parent whose iPad shows the degraded-audio note finds an explanation and a next step in the hosted support page, and a wording drift on either side — the doc's quote or the shipped static — fails `swift test` naming the doc, the snippet, and the producing static.

**Approach.** One doc bullet, one quote-table row; no `Sources/` change:

1. `docs/support-page.md`, "When pads stop sounding, or Bluetooth is off" section: add a bullet after the "Status line" bullet (grouping the two main-screen signals), quoting the shipped note verbatim — "Audio unavailable — pads are silent; retrying on the next foreground return" — and giving the grounded next step: background the app and bring it back to the foreground to retry the audio bring-up (the behavior the note's own wording promises — `sceneBecameActive()` runs the held `retryAudio()` on every foreground return), and if the note persists after a retry, use the section's "Getting help" contact. Parent-facing wording; it promises nothing beyond what the app does (the doc's own DRAFT rule).
2. `Tests/DrumPadAppTests/StoreDocGroundingTests.swift`: extend `quoteTable()` with one row binding the new snippet to `RootView.degradedAudioNote(audioDegraded: true)`'s output — bind the MainActor-isolated static to a local first (the file's existing pattern for `RootView.micPromptMessage`/`RootView.statusText`), producer name `"RootView.degradedAudioNote(audioDegraded: true)"`. The existing bidirectional assertion (snippet in the normalized doc AND in the normalized static output) then covers the new quote with no test-logic change.

Deliberately not pinned or changed: the note's own wording (already pinned by `RootViewStatusTests`' exact-string assertion), the section's existing bullets, and `docs/store-listing.md`/`docs/app-review-notes.md` content (user-edit DRAFTs the repo deliberately leaves unpinned — the support page's quoted wording is the established pinned subset, per this test file's header). Independent of the in-flight M0 entry: it reads `docs/m0-capture.md` and `MIDIDiagnostics.swift`, neither of which this touches.

**Files touched.** `docs/support-page.md` (one new bullet); `Tests/DrumPadAppTests/StoreDocGroundingTests.swift` (one `quoteTable()` row). No `Sources/`, `Tools/`, or `docs/invariants*.md` change (the store-copy pin is outside the invariants corpus's scope — the test file's header convention).

**Acceptance criteria.**
- `grep -i "audio unavailable" docs/support-page.md` hits a bullet inside the "When pads stop sounding, or Bluetooth is off" section, and the bullet names the foreground-return retry and the help contact.
- `swift test` runs `testSupportPageQuotesMatchShippingWording` green with the extended table: the normalized snippet resolves in both the normalized `docs/support-page.md` text and the normalized output of `RootView.degradedAudioNote(audioDegraded: true)` ("Audio unavailable — pads are silent; retrying on the next foreground return").
- Editing the doc's quote or the static's wording (scratch, never committed) turns the test red naming `docs/support-page.md`, the snippet, and the producer respectively — the two-sided drift the table exists to catch.
- The table's existing rows are unchanged and still pass, and the test file stays under the `TestTreePolicyTests` 700-line cap (137 lines at 2026-12-11).

## Done
