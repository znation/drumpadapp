// RepoRootTestSupport.swift — the repo-root locator shared by the text-pin
// test files that read checked-in repo files at test time (`Package.swift`,
// the CI workflow, the `Tools/` asset generators, the shipping manifests,
// the Sources import allowlist). The walk-up from `#filePath` was a private
// copy inside each of those files; it lives here once so the depth cannot
// drift apart. Every consumer sits in `Tests/DrumPadAppTests/`, so this
// file's own `#filePath` anchors the same root for all of them.

import Foundation

/// Repo root, found by walking up from this file:
/// `<root>/Tests/DrumPadAppTests/RepoRootTestSupport.swift`.
let repoRoot: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent() // Tests/DrumPadAppTests
    .deletingLastPathComponent() // Tests
    .deletingLastPathComponent() // repo root
