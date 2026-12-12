// PlanTreeSyncTests.swift — pins PLAN.md §6's architecture tree to the
// on-disk `Sources/` listing: every `.swift` file under
// `Sources/DrumPadCore` and `Sources/DrumPadApp` appears in the tree block,
// and every `.swift` filename the tree lists exists on disk. A file added,
// renamed, or removed without updating the tree fails `swift test` here
// instead of leaving the architecture doc silently stale (the clean role had
// to repoint stale AppState-split pointers by hand after 5fc44ac).
//
// The comparison is a pure helper over tree-text tokens and disk-name sets,
// so synthetic drift is unit-tested without editing PLAN.md or `Sources/` —
// mirroring `ShippingManifestTests`'s `*MarkerReportsViolation` shape. The
// real-tree guard reads PLAN.md and enumerates the two directories at test
// time; `repoRoot` / `readRepoText` come from `RepoRootTestSupport.swift`.

import Foundation
import XCTest

/// One direction of tree/disk drift, with the filenames that caused it.
struct PlanTreeDrift {
    /// `.swift` filenames that exist on disk but are absent from the tree.
    let missingFromTree: [String]
    /// `.swift` filenames the tree lists but that do not exist on disk.
    let extraInTree: [String]
    var isEmpty: Bool { missingFromTree.isEmpty && extraInTree.isEmpty }
}

/// Pulls every `*.swift` token out of tree text — the bare filename token at
/// each end, including comma-joined specs (`SynthKitDrums.swift,
/// SynthKitFun.swift`) and the `AppState+Routing.swift` plus-sign name.
/// Directory tokens (`Sources/DrumPadCore/`) contain no `.swift` suffix, so
/// they never match.
func planTreeSwiftTokens(_ text: String) -> Set<String> {
    var tokens: Set<String> = []
    for line in text.split(separator: "\n") {
        var current = ""
        for char in line {
            if char.isLetter || char.isNumber || char == "_" || char == "+" || char == "." {
                current.append(char)
            } else {
                if current.hasSuffix(".swift") { tokens.insert(current) }
                current = ""
            }
        }
        if current.hasSuffix(".swift") { tokens.insert(current) }
    }
    return tokens
}

/// The pure comparison: names on disk missing from the tree, and tree names
/// not on disk. A rename (delete + add) shows up as one name in each set —
/// no separate rename logic.
func planTreeDrift(treeTokens: Set<String>, diskNames: Set<String>) -> PlanTreeDrift {
    PlanTreeDrift(
        missingFromTree: diskNames.subtracting(treeTokens).sorted(),
        extraInTree: treeTokens.subtracting(diskNames).sorted())
}

/// The fenced code block of `text` — the tree block is the only fenced block
/// in PLAN.md, and this keeps the guard anchored to that block if a second
/// fence is ever added: it takes the first pair of ``` lines.
func firstFencedBlock(of text: String) -> String? {
    var inside = false
    var collected: [String] = []
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
        if line.trimmingCharacters(in: .whitespaces) == "```" {
            if inside { return collected.joined(separator: "\n") }
            inside = true
            collected = []
        } else if inside {
            collected.append(String(line))
        }
    }
    return nil
}

/// Enumerates the bare `.swift` filenames under `relativeDir` (repo-root-
/// relative), recursively.
func swiftFileNamesUnder(_ relativeDir: String) throws -> Set<String> {
    let url = repoRoot.appendingPathComponent(relativeDir)
    guard let enumerator = FileManager.default.enumerator(at: url,
                                                         includingPropertiesForKeys: nil)
    else {
        throw NSError(domain: "PlanTreeSyncTests", code: 1,
                      userInfo: [NSLocalizedDescriptionKey:
                                 "Cannot enumerate \(relativeDir)"])
    }
    var names: Set<String> = []
    for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
        names.insert(fileURL.lastPathComponent)
    }
    return names
}

final class PlanTreeSyncTests: XCTestCase {

    /// The docs promise becomes an enforced gate: drift between PLAN.md §6's
    /// tree block and the `Sources/` listing fails here, naming the missing
    /// (on disk, absent from the tree) and extra (in the tree, absent from
    /// disk) filenames — instead of leaving the architecture doc stale.
    func testPlanTreeMatchesSourcesListing() throws {
        let planText = try readRepoText("PLAN.md")
        guard let treeBlock = firstFencedBlock(of: planText) else {
            XCTFail("PLAN.md has no fenced code block (the architecture tree)")
            return
        }
        let treeTokens = planTreeSwiftTokens(treeBlock)
        XCTAssertFalse(treeTokens.isEmpty,
            "Tree block lists no .swift files — extraction is broken or the tree moved")
        var diskNames: Set<String> = []
        for dir in ["Sources/DrumPadCore", "Sources/DrumPadApp"] {
            diskNames.formUnion(try swiftFileNamesUnder(dir))
        }
        let drift = planTreeDrift(treeTokens: treeTokens, diskNames: diskNames)
        XCTAssertTrue(drift.isEmpty,
            "PLAN.md §6's architecture tree is out of sync with Sources/: "
            + "update the tree block.\n"
            + "Missing from the tree (exist on disk): \(drift.missingFromTree)\n"
            + "Extra in the tree (not on disk): \(drift.extraInTree)")
    }

    /// Helper drift cases over synthetic tree text: a disk file the tree
    /// omits is reported missing, naming the file.
    func testDiskFileAbsentFromTreeReportsMissing() {
        let drift = planTreeDrift(
            treeTokens: planTreeSwiftTokens("  RootView.swift — the grid"),
            diskNames: ["RootView.swift", "NewSeam.swift"])
        XCTAssertEqual(drift.missingFromTree, ["NewSeam.swift"])
        XCTAssertTrue(drift.extraInTree.isEmpty)
    }

    /// Helper drift cases: a tree entry with no file on disk is reported
    /// extra, naming the file (the rename's stale half).
    func testTreeNameAbsentFromDiskReportsExtra() {
        let drift = planTreeDrift(
            treeTokens: planTreeSwiftTokens("  OldName.swift — gone\n  RootView.swift"),
            diskNames: ["RootView.swift"])
        XCTAssertEqual(drift.extraInTree, ["OldName.swift"])
        XCTAssertTrue(drift.missingFromTree.isEmpty)
    }

    /// Helper drift cases: a rename is one name missing and one extra in the
    /// same result — the two directions compose without rename logic.
    func testRenameReportsBothDirections() {
        let drift = planTreeDrift(
            treeTokens: planTreeSwiftTokens("  AppStateSplit.swift\n  Other.swift"),
            diskNames: ["AppStateCore.swift", "Other.swift"])
        XCTAssertEqual(drift.missingFromTree, ["AppStateCore.swift"])
        XCTAssertEqual(drift.extraInTree, ["AppStateSplit.swift"])
    }

    /// Helper gating: a tree that matches disk produces no drift either way.
    func testMatchingTreeAndDiskProduceNoDrift() {
        let drift = planTreeDrift(
            treeTokens: planTreeSwiftTokens(
                "  SynthKitDrums.swift, SynthKitFun.swift — kit sound specs\n"
                + "  AppState+Routing.swift   — extension"),
            diskNames: ["SynthKitDrums.swift", "SynthKitFun.swift", "AppState+Routing.swift"])
        XCTAssertTrue(drift.isEmpty)
    }

    /// Token-extraction sanity over the tree's real shapes: comma-joined
    /// specs and plus-sign filenames come through; directory tokens do not.
    func testTokenExtractionHandlesTreeShapes() {
        let tokens = planTreeSwiftTokens(
            "  SynthKitDrums.swift, SynthKitFun.swift — kit sound specs\n"
            + "  AppState+Routing.swift   — extension\n"
            + "  Sources/DrumPadCore/       Library")
        XCTAssertEqual(tokens, ["SynthKitDrums.swift", "SynthKitFun.swift",
                                "AppState+Routing.swift"])
    }
}
