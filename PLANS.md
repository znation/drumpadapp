# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### docs/privacy-policy.md — the privacy policy the user hosts and App Store Connect reads — quotes the app's shipped mic-prompt wording ("Nothing is saved or shared.", tracking `RootView.micPromptMessage`) and asserts facts about the shipped privacy manifest (§4: `DrumPad/PrivacyInfo.xcprivacy` "declares exactly two" required-reason pairs, UserDefaults/`CA92.1` and System uptime/`35F9.1`) — but no test reads the doc: a wording change that updates `PrivacyPromiseWordingTests`' code-side pin, or a manifest pair added or removed without tripping `ShippingManifestTests`' presence checks, leaves the hosted policy silently false while `swift test` stays green (verified 2026-12-11: grep of `Tests/` finds no test containing "privacy-policy"; no PLANS-DONE twin — the archive's only mention is the support-page authoring plan using this doc as its convention model) (planned 2026-12-11 by the plan role)

**Goal.** A change that would make the hosted privacy policy disagree with the shipped app — the mic-prompt promise's wording, or the privacy manifest's required-reason API set — fails `swift test` naming the doc, so the policy is corrected in the same change instead of staying live on the user's hosted page and in App Store Connect's privacy report.

**Approach.** One new test file, `Tests/DrumPadAppTests/PrivacyPolicyGroundingTests.swift` (@MainActor, following `PrivacyPromiseWordingTests`). Reads `docs/privacy-policy.md` through the shared `readRepoText(_:)` (`RepoRootTestSupport.swift`) and `DrumPad/PrivacyInfo.xcprivacy` via `PropertyListSerialization` on repo-root bytes (the `ShippingManifestTests.loadPlist` parse precedent; loader local to this file). Normalize the doc text before matching — collapse every whitespace run to a single space (the doc wraps lines mid-sentence); its quotes are plain ASCII (verified by `od` at main's tip), so no quote-character mapping is needed.

Test 1, the mic-notice quote: assert the snippet `Nothing is saved or shared.` is a substring of BOTH the normalized policy text AND the normalized `RootView.micPromptMessage` output (bind the MainActor static to a local first, the `PrivacyPromiseWordingTests` autoclosure precedent). The code side is already exact-pinned by `PrivacyPromiseWordingTests.testMicPromptMessageKeepsNothingSavedOrSharedPromise`; this pin adds the doc side, and the both-directions form means the real drift path — a wording change that updates the code-side pin but leaves the doc quote stale — fails too.

Test 2, the required-reason pairs: parse the manifest's `NSPrivacyAccessedAPITypes` into (category, reason) pairs; take the doc's §4 text (between `## 4. Required-reason API uses` and end of file — §4 is the last section). Assert (a) the set of reason codes matching `[0-9A-Z]{4}\.[0-9]` in §4 equals the manifest's declared reason set — both directions: a policy listing an undeclared code fails, and a manifest pair the policy misses fails; and (b) each manifest category appears in §4 under its doc wording via a two-entry map (NSPrivacyAccessedAPICategoryUserDefaults → "UserDefaults", NSPrivacyAccessedAPICategorySystemBootTime → "System uptime"). Failure messages name the doc or manifest and the drifted code or category.

Deliberately not pinned: §1's "empty tracking-domain and collected-data-type lists" claim — `ShippingManifestTests.testNoDataCollectedPrivacyPromises` already fails if either array becomes non-empty, forcing the same change to revisit the policy. Other store docs are out of scope: `docs/store-listing.md` is an explicit user-edit DRAFT; `docs/store-screenshots.md` and `docs/m5-release.md` cite guidance, not shipped claims. Independent of the in-flight entries: feature-2's store-doc grounding creates only `StoreDocGroundingTests.swift` over `docs/support-page.md`/`docs/app-review-notes.md`; nothing here touches either.

**Files touched.** New `Tests/DrumPadAppTests/PrivacyPolicyGroundingTests.swift`. No `Sources/`, `docs/`, or `DrumPad/` change; no invariants file change (the pin is about the `docs/` policy draft, outside the invariants corpus's subsystem scope — the test's header comment documents it, the repo's pin-test convention, the in-flight store-doc entry's precedent).

**Acceptance criteria.**
- `swift test` runs the new file green against the tree as it stands (every quote and manifest pair verified resolving 2026-12-11).
- Editing `RootViewWording.swift`'s `micPromptMessage` to drop "Nothing is saved or shared." — and updating `PrivacyPromiseWordingTests`' expectation the way a real wording change would — turns the suite red with a failure naming `docs/privacy-policy.md` and the quote; reverting turns it green again (verify with a temporary edit, do not commit it).
- Adding a third required-reason pair to `DrumPad/PrivacyInfo.xcprivacy` (scratch, never committed) turns the suite red naming the policy doc's missing reason code; deleting the "UserDefaults (`CA92.1`)" bullet from §4 turns it red naming the stale code.
- The reason-code set check runs both directions (doc codes ⊆ manifest codes AND manifest codes ⊆ doc codes); a one-direction check is a defect — a manifest-only addition must not pass.
- The new test file stays under the `TestTreePolicyTests` 700-line cap like every Tests file.

## Done
