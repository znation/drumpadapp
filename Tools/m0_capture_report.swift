// m0_capture_report.swift — turns a raw M0 capture (Console.app export or
// `log stream` text) into the M0 result data as markdown on stdout, so the
// §5 result template in docs/m0-capture.md is filled from the report instead
// of hand-reading log lines.
//
// Usage: swift Tools/m0_capture_report.swift <captured-log-path>
//
// Plain stdlib-only script: it cannot import DrumPadApp or DrumPadCore (same
// constraint the asset generators live under), so the four log-line formats it
// scans for are repeated here verbatim from the strings pinned in
// Sources/DrumPadApp/MIDIDiagnostics.swift:
//   midi event endpoint=<name> note=<n> velocity=<v> pad=<p|nil>
//   endpoint appeared id=<id> name=<name>
//   endpoint disappeared id=<id>
//   midi start refused status=<n>
// Console.app exports carry timestamps/process prefixes around the message
// body, so each line is scanned for the documented substrings rather than
// matched whole-line.
//
// Exit status: 0 for any parseable capture (anomalies are reported, not
// failures); 1 with a one-line stderr message when the input file is missing,
// unreadable, or carries zero recognizable log lines.

import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    fail("usage: swift Tools/m0_capture_report.swift <captured-log-path>")
}
let inputPath = arguments[1]
guard let text = try? String(contentsOfFile: inputPath, encoding: .utf8) else {
    fail("m0_capture_report: cannot read input file: \(inputPath)")
}

// MARK: - Parsed record types

struct EndpointRecord {
    var name: String
    var lastID: String?
    var appearedCount = 0
    var disappearedCount = 0
    var eventCount = 0
    var mappedNotes: [Int: (minVel: Int, maxVel: Int, pads: Set<Int>)] = [:]
    var unmappedNotes: [Int: (minVel: Int, maxVel: Int)] = [:]
}

var endpoints: [String: EndpointRecord] = [:]
var endpointOrder: [String] = []
var refusedLines: [String] = []
var recognizedLineCount = 0

func endpoint(_ name: String) -> EndpointRecord {
    if let existing = endpoints[name] { return existing }
    let fresh = EndpointRecord(name: name)
    endpointOrder.append(name)
    endpoints[name] = fresh
    return fresh
}

func integer(after marker: String, in line: Substring, upTo stops: [String]) -> Int? {
    guard let range = line.range(of: marker) else { return nil }
    var value = line[range.upperBound...]
    for stop in stops {
        if let stopRange = value.range(of: stop) {
            value = value[..<stopRange.lowerBound]
            break
        }
    }
    return Int(value.trimmingCharacters(in: .whitespaces))
}

// MARK: - Scan

for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
    let line = rawLine.trimmingCharacters(in: .whitespaces)
    if line.contains("midi event endpoint=") {
        guard let noteRange = line.range(of: "midi event endpoint=") else { continue }
        let body = line[noteRange.upperBound...]
        guard let nameEnd = body.range(of: " note=") else { continue }
        let name = String(body[..<nameEnd.lowerBound])
        let stops = [" note=", " velocity=", " pad="]
        guard let note = integer(after: "note=", in: body, upTo: stops),
              let velocity = integer(after: "velocity=", in: body, upTo: [" pad="])
        else { continue }
        var record = endpoint(name)
        record.eventCount += 1
        if let padRange = body.range(of: " pad=") {
            let padValue = body[padRange.upperBound...]
                .trimmingCharacters(in: .whitespaces)
            if padValue == "nil" {
                var entry = record.unmappedNotes[note] ?? (velocity, velocity)
                entry.minVel = min(entry.minVel, velocity)
                entry.maxVel = max(entry.maxVel, velocity)
                record.unmappedNotes[note] = entry
            } else if let pad = Int(padValue) {
                var entry = record.mappedNotes[note] ?? (velocity, velocity, [pad])
                entry.minVel = min(entry.minVel, velocity)
                entry.maxVel = max(entry.maxVel, velocity)
                entry.pads.insert(pad)
                record.mappedNotes[note] = entry
            } else {
                continue
            }
        } else {
            continue
        }
        endpoints[name] = record
        recognizedLineCount += 1
    } else if line.contains("endpoint appeared id=") {
        guard let idRange = line.range(of: "endpoint appeared id=") else { continue }
        let body = line[idRange.upperBound...]
        guard let nameRange = body.range(of: " name=") else { continue }
        let id = String(body[..<nameRange.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        let name = String(body[nameRange.upperBound...])
            .trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty, !name.isEmpty else { continue }
        var existing = endpoint(name)
        existing.appearedCount += 1
        existing.lastID = id
        endpoints[name] = existing
        recognizedLineCount += 1
    } else if line.contains("endpoint disappeared id=") {
        guard let idRange = line.range(of: "endpoint disappeared id=") else { continue }
        let id = line[idRange.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { continue }
        // The line carries no name, so attribute it to the endpoint whose
        // last appeared id matches; if none matches, the line still counts as
        // recognized but changes no endpoint block.
        for name in endpoints.keys {
            guard var existing = endpoints[name], existing.lastID == id else { continue }
            existing.disappearedCount += 1
            endpoints[name] = existing
        }
        recognizedLineCount += 1
    } else if line.contains("midi start refused status=") {
        refusedLines.append(line)
        recognizedLineCount += 1
    }
}

guard recognizedLineCount > 0 else {
    fail("m0_capture_report: no recognizable log lines in \(inputPath)")
}

// MARK: - Report

var report = "# M0 Capture Report\n\n"
report += "## Endpoints\n\n"
if endpointOrder.isEmpty {
    report += "(none)\n"
}
for name in endpointOrder.sorted() {
    guard let record = endpoints[name] else { continue }
    report += "### \(name)\n\n"
    report += "- id: \(record.lastID ?? "unknown")\n"
    report += "- appeared: \(record.appearedCount)\n"
    report += "- disappeared: \(record.disappearedCount)\n"
    report += "- Connection-row name: `\(name)`\n\n"
}

report += "## Notes per endpoint\n\n"
if endpointOrder.isEmpty {
    report += "(none)\n"
}
for name in endpointOrder.sorted() {
    guard let record = endpoints[name], record.eventCount > 0 else { continue }
    report += "### \(name)\n\n"
    for note in record.mappedNotes.keys.sorted() {
        guard let entry = record.mappedNotes[note] else { continue }
        let pads = entry.pads.sorted().map { "pad \($0 + 1)" }.joined(separator: ", ")
        report += "- note \(note): velocity \(entry.minVel)–\(entry.maxVel), \(pads)\n"
    }
    if !record.unmappedNotes.isEmpty {
        report += "\nUnmapped notes:\n\n"
        for note in record.unmappedNotes.keys.sorted() {
            guard let entry = record.unmappedNotes[note] else { continue }
            report += "- note \(note): velocity \(entry.minVel)–\(entry.maxVel)\n"
        }
    }
    report += "\n"
}

report += "## Anomalies\n\n"
var anomalyLines: [String] = []
for refused in refusedLines {
    anomalyLines.append("- \(refused)")
}
for name in endpointOrder.sorted() {
    guard let record = endpoints[name],
          record.appearedCount > 0, record.eventCount == 0 else { continue }
    anomalyLines.append("- endpoint \"\(name)\" appeared but never produced an event line")
}
if anomalyLines.isEmpty {
    report += "(none)\n"
} else {
    report += anomalyLines.joined(separator: "\n") + "\n"
}

print(report, terminator: "")
