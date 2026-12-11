# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Mic-denied feedback: the grown-ups sheet says why recording is off and where to fix it (planned 2026-12-10 by the plan role)

**Goal.** When microphone access is `.denied`, every record press is a
silent no-op (`RecordingGesture.press`'s `guard permission.status == .granted`),
the pre-prompt only ever shows while `.notDetermined`, and nothing anywhere in
the app tells the grown-up that recording is disabled or that iOS will never
re-prompt — the only fix (allow Microphone for DrumPad in iOS Settings) is
invisible. The brief's parent persona sets the app up once; a denied prompt
(easily given by a child tapping "Don't Allow") otherwise looks like a broken
recording feature. Surface the blocked state as one plain-text row in the
grown-ups sheet's Recordings section.

**Approach.** One static read-out and one conditional row; no new seam and no
behavior change:

1. `Sources/DrumPadApp/GrownUpsSheet.swift` — add
   `static func recordingBlockedRow(permission: MicPermission) -> String?`:
   `.denied` returns the blocked wording, `.granted` and `.notDetermined`
   return nil (same pure-static shape as `controllerRow(name:)` /
   `recordedPadsRow(_:)`). In the Recordings section, above the recorded-pads
   row, render `if let blocked = Self.recordingBlockedRow(permission:
   appState.permissionStatus) { Text(blocked).foregroundStyle(.secondary) }`
   — a tap-free text row, the same harmlessness class as the existing
   read-only rows. `AppState.permissionStatus` already exists and reads the
   permission seam live (`RecordingGesture.permissionStatus`), so no AppState
   change is needed; the row reflects current access whenever the sheet's body
   is evaluated (re-presenting the sheet after allowing in Settings shows it
   gone).
2. `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — pin the static:
   `.denied` returns exactly the shipped line, `.granted` and `.notDetermined`
   return nil.
3. `docs/invariants.md` — in the "RootView + GrownUpsSheet + DrumPadApp"
   section, record the new row and name its pinning test.

The exact wording is the implementer's to choose and pin, with one constraint:
it must not promise an in-app re-prompt (iOS never re-prompts after a denial).
Suggested shape: "Recording is off — DrumPad's microphone access is blocked.
Allow Microphone for DrumPad in iOS Settings, then return to the app."

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given each `MicPermission` case: `GrownUpsSheet.recordingBlockedRow(permission:)`
   returns exactly the pinned blocked line for `.denied`, and nil for
   `.granted` and `.notDetermined` — pinned by the new
   `GrownUpsSheetWordingTests` case.
2. Given a kit built with `FakePermission(status: .denied)`,
   `state.permissionStatus == .denied` (already pinned by
   `testPermissionStatusMirrorsTheInjectedProvider`), so the sheet's Recordings
   section renders the blocked row as plain text with no gesture attached;
   given `.granted` or `.notDetermined` kits, no such row renders and the rest
   of the sheet is unchanged.
3. Gesture behavior is untouched: a denied press is still refused end-to-end
   (`testDeniedPermissionBlocksRecordPressEntirely` passes unmodified), the
   pre-prompt still shows only while `.notDetermined` (`RecordPromptGate`
   and its tests unmodified), and `RecordingGesture`/`MicCapture` are not
   edited.
4. `swift build` passes, and `docs/invariants.md`'s RootView + GrownUpsSheet
   section names the new row and its pinning test.

**Out of scope.** The pre-prompt flow and its wording, any scene-phase or
permission refresh machinery (the row reads the seam live at sheet render),
and the record gesture itself.

### End an in-flight record gesture when the scene returns to the foreground (planned 2026-12-10 by the plan role)

**Goal.** The shipped background abort (`BackgroundRecordAbort` in
`Sources/DrumPadApp/DrumPadApp.swift` calling `AppState.abortRecordGesture()`,
landed ae711e2) ends a recording only on the transition to `.background`.
Its `.active`/`.inactive` cases change nothing, so a gesture can outlive the
interrupting transition that ended it: a recording armed on a pad, then the
app is suspended in a state where the transition handler missed `.background`
(backgrounded and terminated/reinstalled, a scene phase reset, an `.inactive`
stretch that ended the gesture in the system's hands while `captureArmed` was
still true) comes back to the foreground with the mic capture and countdown
mirror still "recording" a pad nobody is holding. The foreground transition is
the last moment the app controls before the child is back: end any in-flight
gesture there, unconditionally.

**Approach.** Mirror the background modifier:

1. `Sources/DrumPadApp/DrumPadApp.swift` — a sibling view modifier
   (e.g. `ForegroundRecordAbort`), same `#available(macOS 14, iOS 17, *)` shape,
   attached next to `BackgroundRecordAbort`: on a transition to `.active`, call
   `appState.abortRecordGesture()` (reuse the existing method; `.inactive`
   must change nothing, matching the shipped `.active`/`.inactive` rule — only
   `.active` ends the gesture). Generalize or duplicate the small modifier body
   as fits; no new AppState API if `abortRecordGesture()` suffices.
2. `Sources/DrumPadApp/AppState.swift` / `RecordingGesture.swift` — only if
   the existing `abortRecordGesture()` leaves an observable hole when called
   with no gesture in flight in the foreground path (it must not: `abort()`
   on an idle session is already a pinned no-op). If a hole exists, fix it
   here; otherwise no change. No `RecordingSession` API change (L2 does not
   apply — `abortRecordGesture()` is public on `AppState`).
3. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — the guarantee is pinned
   at the `abortRecordGesture()` level (the scenePhase glue stays untested
   host-side, like the shipped background abort): given a discovered session
   with an armed recording on pad 3, a second `await abortRecordGesture()`
   (the foreground-reentry call) after the first discards the capture the
   same way — `mic.stopCalls` increments, no override commits, `recordingPad`
   and `recordingSecondsRemaining` clear — and a fresh long-press afterwards
   arms normally. Plus: calling `abortRecordGesture()` on an idle session
   between gestures (the common `.active` transition) changes nothing —
   mirrors untouched, no mic stop, no commit. (The existing
   `testAbortOnIdleSessionIsANoOp` may already pin the idle half; extend the
   file rather than duplicating it.)
4. `docs/invariants.md` — extend the record-gesture background bullet
   ("A record gesture never outlives the foreground") to pin that the
   foreground `.active` transition also ends any in-flight gesture via the
   same `abortRecordGesture()` path, naming the new tests.

**Files touched.** `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`, and
only if needed per step 2 also `Sources/DrumPadApp/AppState.swift` /
`Sources/DrumPadApp/RecordingGesture.swift`. `Package.swift` untouched.

**Acceptance criteria.**

1. `DrumPadApp` attaches a scenePhase handler that calls
   `appState.abortRecordGesture()` on the transition to `.active` (and only
   `.active`); a grep of the modifier shows `.inactive` does nothing.
2. Given a discovered session with an armed recording on pad 3
   (`recordingPad == 3`, `mic.startCalls == 1`), after a second
   `await state.abortRecordGesture()`: `mic.stopCalls == 2`, `RecordingAudio.replaceCalls`
   gained no entry, `recordingPad` and `recordingSecondsRemaining` are nil,
   and a fresh long-press on another pad arms and commits normally afterwards.
3. Given an idle session, `abortRecordGesture()` changes nothing observable:
   no mic stop, no mirror change, no audio call (pinned by the existing idle
   test or a new one that states the same outcome).
4. Every existing record-lifecycle test in `AppStateRecordTests` passes
   unchanged (the normal release-commit path is untouched).
5. `docs/invariants.md`'s extended bullet names the pinning tests, and
   `swift build` passes.

## Done
