// SourceSizePolicyTests.swift — Pins the "small enough to read in one
// sitting" bound on shipped source: no `.swift` file under
// `Sources/DrumPadApp/` or `Sources/DrumPadCore/` exceeds 700 lines — the
// same cap `InvariantsIndexTests` pins on the invariants corpus. The
// AppState split (AppState.swift plus its AppState+Routing /
// AppState+Recording / AppState+GrownUps extensions) landed under it; a
// future cluster bolted back onto a coordinator fails the suite here,
// naming the file and its line count, instead of re-growing a 1000-line
// file (see PLANS-DONE's AppState-split entry).

import Foundation
import XCTest

final class SourceSizePolicyTests: XCTestCase {
    /// The per-file line cap. Matches the invariants-corpus bound
    /// (`InvariantsIndexTests.invariantsFileLineCap`): a file at or under
    /// the cap passes; one line over fails, naming the file and count.
    /// Counts via the shared `lineCount(of:)` helper, so a file's
    /// terminating newline never counts as an extra line.
    private let sourceFileLineCap = 700

    /// Every `.swift` file under `Sources/DrumPadApp/` and
    /// `Sources/DrumPadCore/` stays at or under `sourceFileLineCap` lines.
    /// Test-target code does not ship, so `Tests/` is out of scope (same
    /// scope as `ShippingManifestTests`' source scan).
    func testSourceFilesStayUnderLineCap() throws {
        var checked = 0
        var offenders: [String] = []
        for dir in ["Sources/DrumPadApp", "Sources/DrumPadCore"] {
            let dirURL = repoRoot.appendingPathComponent(dir)
            guard let enumerator = FileManager.default.enumerator(
                at: dirURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                XCTFail("Size guard: cannot enumerate \(dir)")
                return
            }
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                checked += 1
                let text = try String(contentsOf: url, encoding: .utf8)
                // Trailing-newline-safe count (shared helper): a file exactly at
                // the cap passes, as this test's contract says.
                let lines = lineCount(of: text)
                if lines > sourceFileLineCap {
                    let relative = url.path.replacingOccurrences(of: repoRoot.path + "/", with: "")
                    offenders.append("\(relative): \(lines) lines")
                }
            }
        }
        XCTAssertGreaterThan(checked, 0,
            "Size guard: expected .swift files under Sources/DrumPadApp and Sources/DrumPadCore")
        XCTAssertTrue(offenders.isEmpty,
            "Source file over \(sourceFileLineCap) lines — split it (extension files for a "
            + "same-class cluster are the project's precedent) so it stays readable in one "
            + "sitting:\n" + offenders.joined(separator: "\n"))
    }
}
