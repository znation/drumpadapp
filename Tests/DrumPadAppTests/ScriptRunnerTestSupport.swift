// ScriptRunnerTestSupport.swift — the subprocess runner shared by the pin
// tests that execute `Tools/` scripts at test time: `AssetFreshnessTests`
// regenerates the checked-in assets from the generators, and
// `M0CaptureReportTests` runs the capture-report script against fixtures.
// Each of those carried a private copy of the same Process wiring (stdout/
// stderr redirected to files, a bounded wait, terminate at the deadline);
// it lives here once so the deadlock-avoidance capture and the hang guard
// cannot drift apart between the files.

import Foundation

/// Runs `/usr/bin/env swift <scriptPath>` with `arguments`, capturing
/// stdout/stderr to `stdout`/`stderr` files under `workDir` (file capture
/// avoids the deadlock Pipes can hit) and bounding the wait so a hung
/// script fails the test instead of stalling the suite: the process is
/// terminated once the deadline passes, then reaped. Returns
/// (stdout, stderr, exitCode); output that cannot be read back as UTF-8
/// reads as `"<unreadable>"`.
func runSwiftScript(
    _ scriptPath: String,
    arguments: [String] = [],
    workDir: URL
) throws -> (stdout: String, stderr: String, exitCode: Int32) {
    let out = workDir.appendingPathComponent("stdout")
    let err = workDir.appendingPathComponent("stderr")
    FileManager.default.createFile(atPath: out.path, contents: nil)
    FileManager.default.createFile(atPath: err.path, contents: nil)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["swift"] + [scriptPath] + arguments
    process.standardOutput = try FileHandle(forWritingTo: out)
    process.standardError = try FileHandle(forWritingTo: err)
    try process.run()

    // Bounded wait so a hung script fails instead of stalling the suite.
    let deadline = Date().addingTimeInterval(300)
    while process.isRunning && Date() < deadline {
        Thread.sleep(forTimeInterval: 0.1)
    }
    if process.isRunning {
        process.terminate()
    }
    process.waitUntilExit()
    let stdoutText = (try? String(contentsOf: out, encoding: .utf8)) ?? "<unreadable>"
    let stderrText = (try? String(contentsOf: err, encoding: .utf8)) ?? "<unreadable>"
    return (stdoutText, stderrText, process.terminationStatus)
}
