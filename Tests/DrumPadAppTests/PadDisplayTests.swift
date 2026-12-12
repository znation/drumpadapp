// PadDisplayTests.swift — Pins the 1-based pad-display convention at its
// single definition (`PadDisplay.number(of:)` in
// Sources/DrumPadApp/PadDisplay.swift): the display numbers for
// `PadLayout.padRange` must run 1…padCount with no gaps and no repeats, so a
// 0-based slip, an off-by-one, or a doubled offset fails here instead of
// silently mislabeling the grid, the VoiceOver announcements, and the
// grown-ups sheet's rows (whose exact strings the wording tests pin).
// The last two tests pin the convention's single sourcing itself: the
// wording pins hold the *current* strings, so a surface re-literalized with
// its own `+ 1` would keep them green while a convention change drifted
// between surfaces again — the source scan fails that re-literalization.

import Foundation
import XCTest
@testable import DrumPadCore
@testable import DrumPadApp

final class PadDisplayTests: XCTestCase {
    func testDisplayNumbersRunOneThroughPadCountInReadingOrder() {
        let numbers = PadLayout.padRange.map { PadDisplay.number(of: $0) }
        // Derived from the contract: 16 pads, labels 1…16 row-major, so the
        // mapped numbers must be exactly the consecutive 1…count range.
        XCTAssertEqual(numbers, Array(1...PadLayout.padRange.count))
    }

    func testDisplayNumberIsOneAboveTheIndexAtBothEndsOfTheRange() {
        XCTAssertEqual(PadDisplay.number(of: PadLayout.padRange.lowerBound), 1)
        XCTAssertEqual(
            PadDisplay.number(of: PadLayout.padRange.upperBound - 1),
            PadLayout.padRange.count)
    }

    // MARK: - Single-definition enforcement

    /// 1-based line numbers in `text` whose content holds pad-display
    /// `+ 1` arithmetic: a `+`, optional spacing, a `1` ending a word (so
    /// `pad + 1`, `index+1`, `$0 + 1` match, while `+ 10` and `+= 1` do
    /// not). Whole-line comments (`//`, `/*`, `*`) are skipped: they are
    /// prose about the convention, not a surface that renders it.
    static func padDisplayArithmeticLines(in text: String) throws -> [Int] {
        let pattern = try NSRegularExpression(pattern: "\\+\\s*1\\b")
        return text.components(separatedBy: "\n").enumerated().compactMap { offset, line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("//"), !trimmed.hasPrefix("/*"),
                  !trimmed.hasPrefix("*") else { return nil }
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            return pattern.firstMatch(in: line, range: range) != nil ? offset + 1 : nil
        }
    }

    /// The scanner flags the three re-literalization forms the wording
    /// surfaces used before the single definition existed — a string
    /// interpolation, a `String(...)` conversion, and a let-bound
    /// intermediate — with `+ 1` spelled with or without spacing, and
    /// ignores larger offsets, compound increments, prose in comments, and
    /// the `PadDisplay.number(of:)` call itself.
    func testScannerFlagsReliteralizedPadNumbersButNotProseOrLargerOffsets() throws {
        let offenders = """
        struct Cell: View { var index: Int; var body: some View { Text("\\(index + 1)") } }
        let label = "Pad \\(pad + 1)"
        let name = String($0 +1)
        let shown = index + 1
        """
        XCTAssertEqual(try Self.padDisplayArithmeticLines(in: offenders), [1, 2, 3, 4])
        let clean = """
        // renders pad N as N + 1, so the top-left pad is "Pad 1"
        /// the identity was created +1 retained for CoreMIDI
        /* pad + 1 */
        let span = count + 10
        counter += 1
        let row = "Note \\(entry.note) · pad \\(PadDisplay.number(of: entry.pad))"
        """
        XCTAssertEqual(try Self.padDisplayArithmeticLines(in: clean), [])
    }

    /// The real tree: every `.swift` file under `Sources/DrumPadApp/`
    /// except `PadDisplay.swift` itself holds no pad-display `+ 1`
    /// arithmetic outside comments — every surface that names a pad to a
    /// human renders through `PadDisplay.number(of:)`, so a convention
    /// change lands everywhere at once instead of drifting between them.
    func testNoPadDisplayArithmeticOutsideTheSingleDefinition() throws {
        let dir = repoRoot.appendingPathComponent("Sources/DrumPadApp")
        // Walk recursively so a nested directory is scanned too — "every
        // `.swift` file under" the directory, not just its direct children.
        let enumerator = FileManager.default
            .enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey])
        let urls = (enumerator?.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift"
                      && $0.lastPathComponent != "PadDisplay.swift" } ?? [])
            .sorted { $0.path < $1.path }
        XCTAssertFalse(urls.isEmpty, "No app sources found under \(dir.path)")
        var offenders: [String] = []
        for url in urls {
            let name = "Sources/DrumPadApp/" + url.path.dropFirst(dir.path.count + 1)
            let text = try readRepoText(name)
            for line in try Self.padDisplayArithmeticLines(in: text) {
                offenders.append("\(name):\(line)")
            }
        }
        XCTAssertEqual(offenders, [],
                       "Pad-display `+ 1` arithmetic outside PadDisplay.swift — the "
                       + "1-based convention has one definition; render pad numbers "
                       + "through PadDisplay.number(of:). Offenders (file:line): "
                       + "\(offenders)")
    }
}
