// M0CaptureReportTests.swift — pins Tools/m0_capture_report.swift against a
// fixture capture written inline: the script is run the way AssetFreshnessTests
// runs the asset generators (Process + /usr/bin/env swift), and the report's
// facts are asserted against values derived by hand from the fixture lines.

import XCTest

final class M0CaptureReportTests: XCTestCase {

    // A Console.app-style export: timestamps/process prefixes around each
    // message body, plus one unrelated noise line.
    private let fixture = """
    2026-12-11 20:14:03.123456+0100 0x1a2b3 Default 0x0 456 0 DrumPadApp: (Default) endpoint appeared id=7 name=SMC-PAD
    2026-12-11 20:14:05.000000+0100 0x1a2b4 Default 0x0 456 0 DrumPadApp: (Default) midi event endpoint=SMC-PAD note=60 velocity=100 pad=0
    2026-12-11 20:14:06.000000+0100 0x1a2b5 Default 0x0 456 0 DrumPadApp: (Default) midi event endpoint=SMC-PAD note=60 velocity=64 pad=0
    2026-12-11 20:14:07.000000+0100 0x1a2b6 Default 0x0 456 0 DrumPadApp: (Default) midi event endpoint=SMC-PAD note=61 velocity=127 pad=nil
    2026-12-11 20:14:08.000000+0100 0x1a2b7 Default 0x0 456 0 DrumPadApp: (Default) endpoint appeared id=9 name=BLE-MIDI
    2026-12-11 20:14:09.000000+0100 0x1a2b8 Default 0x0 456 0 DrumPadApp: (Default) endpoint disappeared id=7
    2026-12-11 20:14:10.000000+0100 0x1a2b9 Default 0x0 456 0 DrumPadApp: (Default) midi start refused status=-5423
    some unrelated console noise line
    """

    // Runs the report script on `input` and returns (stdout, stderr, exitCode).
    private func runReport(on input: String) throws -> (stdout: String, stderr: String, exitCode: Int32) {
        let tempRoot = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("M0CaptureReport-\(UUID().uuidString)",
                                    isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot,
                                                withIntermediateDirectories: true)
        let log = tempRoot.appendingPathComponent("capture.log")
        try input.write(to: log, atomically: true, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift",
                             repoRoot.appendingPathComponent("Tools/m0_capture_report.swift").path,
                             log.path]
        let out = tempRoot.appendingPathComponent("stdout")
        let err = tempRoot.appendingPathComponent("stderr")
        FileManager.default.createFile(atPath: out.path, contents: nil)
        FileManager.default.createFile(atPath: err.path, contents: nil)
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

    func testReportFillsResultDataFromFixtureCapture() throws {
        let result = try runReport(on: fixture)
        XCTAssertEqual(result.exitCode, 0)

        // Endpoints: one block per name, with id and appeared/disappeared counts.
        // SMC-PAD appeared once (id=7) and disappeared once; BLE-MIDI appeared
        // once (id=9) with no disappearance.
        XCTAssertTrue(result.stdout.contains("### SMC-PAD"), result.stdout)
        XCTAssertTrue(result.stdout.contains("- id: 7"), result.stdout)
        XCTAssertTrue(result.stdout.contains("- appeared: 1"), result.stdout)
        XCTAssertTrue(result.stdout.contains("- disappeared: 1"), result.stdout)
        XCTAssertTrue(result.stdout.contains("### BLE-MIDI"), result.stdout)
        XCTAssertTrue(result.stdout.contains("- id: 9"), result.stdout)

        // Notes per endpoint: note 60 struck twice (velocity 100 then 64), so
        // it appears once with range 64–100; pad=0 in the log is pad 1 in the
        // 1-based grid label. Note 61 arrived with pad=nil, so it belongs under
        // Unmapped notes, not the mapped list.
        XCTAssertTrue(result.stdout.contains("- note 60: velocity 64–100, pad 1"),
                      result.stdout)
        XCTAssertTrue(result.stdout.contains("Unmapped notes:"), result.stdout)
        XCTAssertTrue(result.stdout.contains("- note 61: velocity 127–127"),
                      result.stdout)

        // Anomalies: the refused-start line verbatim, and BLE-MIDI which
        // appeared but never produced an event line.
        XCTAssertTrue(result.stdout.contains("midi start refused status=-5423"),
                      result.stdout)
        XCTAssertTrue(result.stdout.contains("endpoint \"BLE-MIDI\" appeared but never produced an event line"),
                      result.stdout)
    }

    func testDisappearedLinesAttributeToLatestAppearIDAndMultiStrikePadsJoin() throws {
        // A re-appear (id=7 then id=8) then two disappearances (id=8 then the
        // stale id=7): the report attributes a disappearance only to the
        // endpoint whose LAST appeared id matches, so only id=8 counts.
        // Note 60 struck twice to different pads: both 1-based pad labels join
        // one line with the velocity range spanning both strikes.
        let fixture = """
        endpoint appeared id=7 name=SMC-PAD
        midi event endpoint=SMC-PAD note=60 velocity=100 pad=0
        endpoint appeared id=8 name=SMC-PAD
        endpoint disappeared id=8
        endpoint disappeared id=7
        midi event endpoint=SMC-PAD note=60 velocity=80 pad=3
        """
        let result = try runReport(on: fixture)
        XCTAssertEqual(result.exitCode, 0)

        XCTAssertTrue(result.stdout.contains("### SMC-PAD"), result.stdout)
        // The id is the LAST appeared id, not the first.
        XCTAssertTrue(result.stdout.contains("- id: 8"), result.stdout)
        XCTAssertTrue(result.stdout.contains("- appeared: 2"), result.stdout)
        // Only the id=8 disappearance matches the last appeared id; the stale
        // id=7 line is recognized but attributes to nothing.
        XCTAssertTrue(result.stdout.contains("- disappeared: 1"), result.stdout)

        // Pad labels are 1-based (pad 0 → pad 1), sorted, joined; the range
        // spans both strikes (80–100).
        XCTAssertTrue(result.stdout.contains("- note 60: velocity 80–100, pad 1, pad 4"),
                      result.stdout)
    }

    func testRefusedStartOnlyCaptureReportsNoEndpointsAndSucceeds() throws {
        // A capture where MIDI start was refused: no endpoint lines ever
        // appear. The report still succeeds (a refused start is an anomaly,
        // not a parse failure) with an empty endpoints section.
        let result = try runReport(on: "midi start refused status=-5423\n")
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.stdout.contains("## Endpoints"), result.stdout)
        XCTAssertTrue(result.stdout.contains("(none)"), result.stdout)
        XCTAssertTrue(result.stdout.contains("- midi start refused status=-5423"),
                      result.stdout)
    }

    func testUnreadableAndGarbageInputFailWithMessageNamingPath() throws {
        // A file with no recognizable log lines: non-zero exit, stderr names it.
        let garbage = try runReport(on: "just some console noise, no log lines\n")
        XCTAssertNotEqual(garbage.exitCode, 0)
        XCTAssertTrue(garbage.stderr.contains("no recognizable log lines"),
                      garbage.stderr)
        XCTAssertTrue(garbage.stderr.contains("capture.log"), garbage.stderr)

        // A missing input file: non-zero exit, stderr names the path.
        let missing = repoRoot.appendingPathComponent(
            "Tools/definitely-not-a-capture-\(UUID().uuidString).log").path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift",
                             repoRoot.appendingPathComponent("Tools/m0_capture_report.swift").path,
                             missing]
        let err = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("m0-capture-missing-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: err.path, contents: nil)
        process.standardError = try FileHandle(forWritingTo: err)
        process.standardOutput = nil
        try process.run()
        process.waitUntilExit()
        XCTAssertNotEqual(process.terminationStatus, 0)
        let stderrText = (try? String(contentsOf: err, encoding: .utf8)) ?? ""
        XCTAssertTrue(stderrText.contains(missing), stderrText)
    }
}
