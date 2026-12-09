// GridSessionStateTrapProbe.swift — Pins GridSessionState.flash's out-of-range trap in a subprocess.

import XCTest
@testable import DrumPadCore

/// Pins that `GridSessionState.flash(pad:)` traps on a pad index outside
/// 0..<16. Swift traps cannot be asserted in-process (the trap kills the
/// test runner), so the bad call runs in a subprocess: the probe prints a
/// sentinel, calls flash with an invalid pad, and must die before printing
/// its trailing marker.
///
/// The probe is compiled in one swiftc invocation together with the whole
/// package's sources under `-module-name DrumPadCore`. That is the only
/// layout that exposes the library's internal types to the probe: an
/// imported `.swiftmodule` (however built) hides internal declarations from
/// a separate compilation — the role's lessons store records the debugging
/// that established this. Because the probe file is part of the module, it
/// must not import the module, and (like any non-script file in a named
/// module) its entry point is `@main`.
final class GridSessionStateTrapProbe: XCTestCase {
    func testFlashOutOfRangeTrapsInSubprocess() throws {
        // `swift test` runs from the package root; #file is absolute and
        // ends in Tests/DrumPadCoreTests/<this file>.
        let testFile = URL(filePath: #file)
        let packageRoot = testFile
            .deletingLastPathComponent() // DrumPadCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // package root
        let sourcesDir = packageRoot.appendingPathComponent("Sources/DrumPadCore")
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: sourcesDir.path, isDirectory: &isDir), isDir.boolValue else {
            throw XCTSkip("package sources not reachable from \(packageRoot.path)")
        }
        let probeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GridSessionStateTrapProbe-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: probeDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: probeDir) }

        let probeURL = probeDir.appendingPathComponent("probe.swift")
        let executable = probeDir.appendingPathComponent("probe")
        let source = """
        @main struct P {
            static func main() {
                GridSessionState().flash(pad: 99)
                print("NO-TRAP")
            }
        }
        """
        try source.write(to: probeURL, atomically: true, encoding: .utf8)

        let sourceFiles = try FileManager.default
            .contentsOfDirectory(at: sourcesDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
            .map { $0.path }
            .sorted()
        var arguments = ["swiftc", "-Onone", "-module-name", "DrumPadCore"]
        arguments += sourceFiles
        arguments += [probeURL.path, "-o", executable.path]
        let compiler = Process()
        compiler.executableURL = URL(filePath: "/usr/bin/env")
        compiler.arguments = arguments
        // Redirect to files rather than Pipes: a large compile log can fill
        // the pipe buffers and deadlock a synchronous waitUntilExit.
        let errFile = probeDir.appendingPathComponent("compile.err")
        FileManager.default.createFile(atPath: errFile.path, contents: nil)
        compiler.standardError = try FileHandle(forWritingTo: errFile)
        compiler.standardOutput = compiler.standardError
        try compiler.run()
        compiler.waitUntilExit()
        let compileErr = (try? String(contentsOf: errFile, encoding: .utf8)) ?? ""
        XCTAssertEqual(compiler.terminationStatus, 0, "probe compile failed: \(compileErr)")

        let child = Process()
        child.executableURL = executable
        // The trap message lands on stderr; stdout stays empty because the
        // buffered sentinel print never flushes before the trap. Capture the
        // two streams separately.
        let outFile = probeDir.appendingPathComponent("child.out")
        let errOutFile = probeDir.appendingPathComponent("child.err")
        FileManager.default.createFile(atPath: outFile.path, contents: nil)
        FileManager.default.createFile(atPath: errOutFile.path, contents: nil)
        child.standardOutput = try FileHandle(forWritingTo: outFile)
        child.standardError = try FileHandle(forWritingTo: errOutFile)
        try child.run()
        child.waitUntilExit()
        let output = (try? String(contentsOf: outFile, encoding: .utf8)) ?? ""
        let trapOutput = (try? String(contentsOf: errOutFile, encoding: .utf8)) ?? ""
        XCTAssertTrue(trapOutput.contains("Precondition failed") && trapOutput.contains("pad index 99"),
                      "probe should die on the precondition; got: \(output)\(trapOutput)")
        XCTAssertFalse(trapOutput.contains("NO-TRAP") || output.contains("NO-TRAP"),
                       "flash(pad: 99) should trap before printing NO-TRAP; got: \(output)\(trapOutput)")
        XCTAssertNotEqual(child.terminationStatus, 0,
                          "the invalid flash should trap; probe exited cleanly: \(output)\(trapOutput)")
    }
}
