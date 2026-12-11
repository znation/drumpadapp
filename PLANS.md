# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The repo has no CI: nothing on GitHub runs the test suite — the remote is github.com/znation/drumpadapp yet no `.github/` directory exists, so a broken build or test regression is caught only on someone's machine (planned 2026-12-11 by the plan role)

**Goal.** Add a GitHub Actions workflow that runs the project's declared checks on every
push to `main` and every pull request, so a red build or failing test shows up on GitHub
instead of only in a local `swift build`, and the team's ci role has a real workflow to run.

**Measured starting point.** The repo root has no `.github/` directory (`ls -a`),
`git log --all -- .github` is empty, and the remote is
`https://github.com/znation/drumpadapp.git`. No Planned entry and no PLANS-DONE.md entry
mentions a workflow (grep "GitHub Actions\|workflow" matches only the ci-role notes about
test fixes).

**Approach.**

1. New `.github/workflows/ci.yml`: one job, runner `macos-latest`, triggered by `push`
   (branch `main`) and `pull_request`; steps: `actions/checkout`, then
   `swift --version`, `swift build`, `swift test` (the declared check plus the suite, in
   that order). No third-party actions beyond checkout. No `xcodebuild` job: the
   documented headless xcodebuild flow carries an open BUGS.md entry ("The documented
   headless Xcode build fails"), so a job pinned to it would be red on arrival — it is
   out of scope until that entry resolves.
2. New `Tests/DrumPadAppTests/CIWorkflowTests.swift`, following the existing manifest-pin
   pattern (`ShippingManifestTests`/`SourceImportManifestTests`: walk up from `#filePath`
   to the repo root, read the file as text — the workflow's commands are the contract, so
   no YAML parser or dependency is needed): pin that `.github/workflows/ci.yml` exists,
   names a macOS runner, contains `swift build` and `swift test` as run steps, and
   triggers on both `push` to `main` and `pull_request`.
3. `docs/invariants.md`: add a bullet beside the `SourceImportManifestTests` pin (the
   RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch section) stating the guarantee:
   CI runs `swift build` then `swift test` on macOS on every push to `main` and every pull
   request; pinned by `CIWorkflowTests`.

**Files touched.** new `.github/workflows/ci.yml`, new
`Tests/DrumPadAppTests/CIWorkflowTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Pushing to `main` or opening a pull request on GitHub runs the workflow; a failing
   `swift build` or `swift test` marks the commit red there (observable on GitHub; the
   workflow file is the only in-repo artifact).
2. `swift test` stays green and includes `CIWorkflowTests`; deleting
   `.github/workflows/ci.yml`, or removing either the `swift build` or `swift test` step,
   or moving the runner off macOS, fails `CIWorkflowTests`.
3. The workflow runs exactly the project's declared check and the suite, in the order the
   local toolchain runs them (`swift build` then `swift test`), and both are green on the
   implementer's machine before the workflow is pushed (the implementer confirms this with
   a local run; the plan role measured neither as a baseline).
4. Nothing else changes: `Package.swift`, `Sources/`, and every existing test are
   untouched — the diff is the workflow file, the pin test, and the invariants bullet.

**Plausible-bug guard.** The realistic failures are a pin test that passes on drift it
should catch (e.g. matching `swift build` inside a comment while the run step is gone) and
a workflow YAML that GitHub rejects only on push — the implementer should eyeball the
YAML's indentation and key names against the Actions schema, and the pin test should
assert against the step command lines specifically, not loose substrings anywhere in the
file.

## Done
