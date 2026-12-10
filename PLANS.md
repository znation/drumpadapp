# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### App version in the grown-ups sheet's About section (planned 2026-12-09 by the plan role)

**Goal.** A parent or support contact can see which build of the app they are running. Today the
About section (`Sources/DrumPadApp/GrownUpsSheet.swift`, `Section("About")`) shows only the kit
name and the recordings-are-memory-only line; nothing in `Sources/DrumPadApp` reads any bundle
version key (grep for `CFBundleShortVersionString` / `appVersion` in Sources matches nothing).
The app's Info.plist (`DrumPad/Info.plist`) already carries `CFBundleShortVersionString` /
`CFBundleVersion`, populated from `MARKETING_VERSION` in the Xcode project.

**Approach.** Mirror the existing `kitName` seam (documented in `docs/invariants.md`'s chrome
section) — a defaulted, immutable string on `AppState` plus a forwarding parameter on `launch`:

1. New small file `Sources/DrumPadApp/AppVersion.swift`: a `Bundle`-reading seam,
   `enum AppVersion { static func summary(from bundle: Bundle = .main) -> String }` that returns
   `CFBundleShortVersionString` when the key exists (non-empty String), else
   `CFBundleVersion` when that exists, else the fixed fallback `"Version unavailable"`. Pure
   Foundation, injectable `Bundle` so tests can drive it without the app bundle.
2. `Sources/DrumPadApp/AppState.swift`: store `appVersion: String` alongside `kitName` (immutable
   for a state's life), with an `init` parameter defaulting to `AppVersion.summary()` and a
   matching defaulted parameter on `launch` forwarded to `init` — exactly the `kitName` pattern.
3. `Sources/DrumPadApp/GrownUpsSheet.swift`: the About section gains one line
   `Text(appState.appVersion)` under the kit name (or combined with it, implementer's choice;
   the exact text is not the contract, the presence of the version string is).
4. `docs/invariants.md`: extend the chrome section's `kitName` guarantee to state that
   `appVersion` is fixed for a state's life, defaults to the bundle's short version with the
   `"Version unavailable"` fallback, and is shown in the About section; name the pinning tests.

No new dependencies; no visibility changes needed (all app-layer).

**Files touched.** `Sources/DrumPadApp/AppVersion.swift` (new), `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/AppVersionTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

- Given a `Bundle` stub whose Info dictionary has `CFBundleShortVersionString = "1.2"`,
  `AppVersion.summary(from:)` returns `"1.2"`.
- Given a bundle stub with only `CFBundleVersion = "345"`, it returns `"345"`.
- Given a bundle stub with neither key (or an empty-string short version), it returns
  `"Version unavailable"`.
- Given an `AppState` built with `appVersion: "1.2"`, `state.appVersion` is `"1.2"`; given no
  argument, it equals `AppVersion.summary()` (same defaulting shape the existing
  `testKitNameDefaultsToDefaultKitNameAndForwardsArgument` pins in AppStateTests.swift).
- The grown-ups sheet's About section renders the state's `appVersion` value (the view reads
  `appState.appVersion`; a unit test on the view is not required — the invariant doc pins the
  wiring).
- `swift build` and `swift test` pass with the new tests green.


## Done
