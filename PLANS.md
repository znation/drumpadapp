# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### VoiceOver users cannot operate the grown-ups sheet's three long-press-gated rows: "Start remap"/"Stop learning", "Reset remap", and "Restore pad sounds" are bare `Text` with `.onLongPressGesture` and VoiceOver has no long-press gesture, so a blind grown-up can never arm, reset, or restore anything — while the rest of the app is already VoiceOver-labeled (status dot, ⚙️ button, volume slider, and the grid pads planned in the sibling entry) (planned 2026-12-11 by the plan role)

**Goal.** The sheet's only safety gate — the long-press that keeps a child's random touch from firing persisted or destructive actions — has also locked out the one user who could never trigger it by accident: a VoiceOver grown-up cannot perform a timed press, so the three `LongPressRow` actions are inoperable for them, unlike every other control in the app. Give each gated row a standard VoiceOver activation path, leaving the touch gate byte-for-byte as it is. (The `ReadoutRow`s need nothing — plain `Text` rows VoiceOver already reads.)

**Approach.** Accessibility-only change inside the private `LongPressRow` — touch semantics (long-press timing, optional tap) are untouched:

1. `Sources/DrumPadApp/GrownUpsSheet.swift`, in `LongPressRow.body`'s `Text(title)`: add `.accessibilityAddTraits(.isButton)` and a default accessibility action `.accessibilityAction { onLongPress() }` — VoiceOver's double-tap (magic tap) fires the row's gated action with no timing. The gate exists so a child's fingers cannot fire these actions; an intentional VoiceOver action is a grown-up act, so the closure fires as-is. Both APIs are in the SDK at the iOS 17 deployment target (`IPHONEOS_DEPLOYMENT_TARGET = 17.0` in `DrumPad.xcodeproj/project.pbxproj`; `accessibilityAction` family since iOS 15/macOS 12, so no availability guard, and the macOS host build is unaffected).
2. Rows that also carry a plain-tap action (the remap row's `onTap` = stop learning) get a second named rotor action `.accessibilityAction(named: "Stop") { onTap?() }`, so a VoiceOver user who armed learning can disarm it. The existing closures are already self-guarded (`startLearning` arms only when unarmed, the remap row's `onTap` stops only when armed), so no state needs threading through the row.
3. New pure static `GrownUpsSheet.stopActionName = "Stop"` beside the row-title statics (`remapRowTitle`, `testSweepRowTitle`), so the action wording is pinnable like the rest of the sheet's wording.
4. Tests: `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` pins `stopActionName == "Stop"` and leaves the existing row-title pins untouched; the trait/action wiring is view wiring with no host-side SwiftUI tests (`docs/invariants.md`) — verified by reading `LongPressRow`.
5. `docs/invariants.md`: extend the "RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch" section — each long-press-gated row announces as a button and is VoiceOver-operable (double-tap fires the gated closure; the "Stop" rotor action on rows with a plain-tap action), touch gate unchanged.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With VoiceOver on, each of the three gated rows announces as a button with its title, and a double-tap fires that row's gated action: "Start remap" arms learning, "Reset remap" clears the persisted bindings, "Restore pad sounds" discards this session's recordings — no timed press needed.
2. The remap row exposes a "Stop" rotor action that disarms learning, and the row title still toggles "Start remap" ↔ "Stop learning" with `learningPad`.
3. Touch behavior is unchanged: the long-press timing (`remapLongPressSeconds`), the optional-tap semantics, and the plain-tap-never-fires-a-gated-action guarantee all hold — the change adds accessibility metadata only, and the existing `GrownUpsSheetWordingTests` pins still hold.
4. `swift test` stays green with the `stopActionName` pin added; `docs/invariants.md` states the operability guarantee in the same commit.

**Plausible-bug guard.** The realistic failure is wiring the default action to `onTap?()` instead of `onLongPress()` — on "Reset remap" and "Restore pad sounds" (no `onTap`) a double-tap would then do nothing and the row would stay inoperable for VoiceOver; the read-verified step names the exact closure per row, and criterion 1's three-row enumeration catches a row wired to the wrong closure.

## Done
