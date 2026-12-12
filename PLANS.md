# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### `docs/store-listing.md` states every App Store field candidate's character count in prose ("`DrumPad: 16-Pad Drum Toy` (24 characters)", the 28-character subtitle, the 68-character keywords) and Apple's limits (30/30/100), but no test reads the doc: the counts and limits are checkable arithmetic, and a candidate edited without its count — or pasted over Apple's limit — fails nothing while `swift test` stays green, sending the user to App Store Connect with a field the store rejects (verified 2026-12-11: the only test naming the doc is `StoreScreenshotsGroundingTests`, which pins the path exists, not its content; the five candidates' counts are correct at main's tip — 7/24/23/28/68; no PLANS-DONE twin — the archive's store-listing mentions are "deliberately not pinned" scope notes from the support-page and ios-app-index plans, none pinning the arithmetic) (planned 2026-12-11 by the plan role)

**Goal.** Pin `docs/store-listing.md`'s checkable claims — each field candidate's stated character count and Apple's per-field limits — so the M5 submission pass can't paste an over-limit or miscounted field because a doc edit drifted.

**Approach.** One new grounding test, same shape as `StoreDocGroundingTests.testReviewNotesCiteExistingFiles` / `StoreScreenshotsGroundingTests.testCitedPathsExist`: read the doc via `RepoRootTestSupport.readRepoText("docs/store-listing.md")`, parse the backtick-quoted candidates that carry a "(N characters)" annotation in the App name / Subtitle / Keywords sections, and assert (a) each candidate's actual `count` equals its stated N, and (b) each section's candidates stay within the limit the doc itself states for that field (name 30, subtitle 30, keywords 100 — read the limits from the doc's own "Apple's limit:" lines rather than hardcoding, so a limit change in the doc propagates). Failure messages name the candidate, its stated count, and its actual count.

This pins arithmetic only, never wording: the doc stays a user-edit DRAFT (the archive's "deliberately not pinned" decisions covered the copy — this plan deliberately does not touch copy, and a legitimate reword that keeps every count true passes).

**Files touched.** New `Tests/DrumPadAppTests/StoreListingGroundingTests.swift` only. No `docs/store-listing.md` edit needed (the counts are correct at main's tip), no `Sources/` change, no `docs/invariants*.md` change (a `docs/` store-copy pin, outside the invariants corpus's subsystem scope — the `StoreDocGroundingTests` precedent; the new file's header comment documents it).

**Acceptance criteria.**

1. At main's tip `swift test` is green: the new test parses all five annotated candidates (three name, one subtitle, one keywords) from `docs/store-listing.md` and every stated count matches the candidate's actual character count, every candidate within its stated Apple limit.
2. Editing a candidate string without updating its "(N characters)" annotation (e.g. lengthening `DrumPad` to 8 characters while the doc still says 7) fails the test, naming the candidate, the stated count, and the actual count.
3. A candidate that exceeds its field's stated limit (e.g. a 31-character name candidate) fails the test even when its count annotation is correct, naming the field and the limit.
4. `docs/store-listing.md`'s wording is unchanged by this plan: the test asserts no literal copy string, so a reword that keeps every count and limit true passes `swift test`.

Independent of everything waiting: no other entry touches `docs/store-listing.md` or adds a test that reads it.

## Done
