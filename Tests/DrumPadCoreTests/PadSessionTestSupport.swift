// PadSessionTestSupport.swift — Fixtures shared by the PadSession* test files
// (moved verbatim from PadSessionTests.swift's private fixture block): the
// caller-controlled clock, the session builders, the auto-map feeds, the
// recording-arm helper, the outcome/unmapped-strike assertions, and the
// VoicePool error assertions. Each was a private member of the test class;
// they live here once so the seven themed files share one fixture set.

import XCTest
@testable import DrumPadCore

let endpoint = MIDIEndpointInfo(id: "A", name: "PadController", isSource: true)
let endpointB = MIDIEndpointInfo(id: "B", name: "SecondCtrl", isSource: true)

// MARK: - Shared session fixtures

/// Caller-controlled clock: the session reads `time` through the closure.
final class Clock {
    var time: Double = 0
}

/// Builds a session with a caller-controlled clock; unmapped, nothing fed yet.
func makeSession() throws -> (PadSession, Clock) {
    let clock = Clock()
    let session = try PadSession(
        sampleRate: 48000,
        kitAssignment: KitAssignment.defaultKit.mapping,
        now: { clock.time }
    )
    return (session, clock)
}

/// Feeds notes 1–16 from `endpoint` so the session auto-maps them
/// ascending to pads 0–15; asserts the mapping completed.
func autoMap(_ session: PadSession) {
    for note in 1...16 {
        session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
    }
    XCTAssertTrue(session.isMapped)
}

/// Feeds notes 1–9 from `endpoint` and 100–106 from `endpointB`: the
/// merged-fallback discovery shape — neither endpoint qualifies alone
/// (16 distinct notes is the bar), so the 16-note union completes
/// auto-map; asserts the mapping completed. Tests that need to observe
/// the unmapped state between the two feeds keep their loops inline.
func autoMapMergedFallback(_ session: PadSession) {
    for note in 1...9 {
        session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
    }
    for note in 100...106 {
        session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
    }
    XCTAssertTrue(session.isMapped)
}

/// Builds a session with notes 1–16 auto-mapped ascending to pads 0–15
/// (all from `endpoint`), with a caller-controlled clock.
func makeMappedSession() throws -> (PadSession, Clock) {
    let (session, clock) = try makeSession()
    autoMap(session)
    return (session, clock)
}

/// Builds a session as if relaunched from persisted bindings: a fresh
/// store with `savedBindings` restored, unmapped, caller-controlled clock.
/// The three relaunch pins in `PadSessionRemapTests` differ only in the
/// bindings bytes they hand the session (cleared, saved, garbage).
func makeSessionWithSavedBindings(_ savedBindings: Data) throws -> (PadSession, Clock) {
    let clock = Clock()
    let session = try PadSession(
        sampleRate: 48000,
        kitAssignment: KitAssignment.defaultKit.mapping,
        now: { clock.time },
        savedBindings: savedBindings
    )
    return (session, clock)
}

/// Builds a mapped session with both endpoints live and, at clock time
/// 1.0, pads 0 and 3 flashing from mapped strikes of notes 1 and 4 on
/// `endpoint`; asserts the preamble state before returning it.
func makeMappedSessionWithFlashingPads() throws -> (PadSession, Clock) {
    let (session, clock) = try makeMappedSession()
    XCTAssertTrue(session.endpointAppeared(endpoint))
    XCTAssertFalse(session.endpointAppeared(endpointB))
    clock.time = 1.0
    _ = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
    _ = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
    XCTAssertEqual(session.flashingPads, [0, 3])
    return (session, clock)
}

/// Arms recording on pad 3 (long-press + threshold tick) and asserts
/// the session is recording. Use in tests that need an active recording
/// without caring about the arm transition's return value.
func armRecordingOnPad3(_ session: PadSession) {
    _ = session.record(pad: 3, at: 0)
    _ = session.recordTick(now: RecordingSession.longPressThreshold)
    XCTAssertTrue(session.isRecording)
}

/// Asserts two strike outcomes are identical across every field — a
/// nil-vs-nil comparison is not equality, so nil outcomes fail.
func assertOutcomesEqual(
    _ actual: PadSessionOutcome?, _ expected: PadSessionOutcome?,
    file: StaticString = #filePath, line: UInt = #line
) {
    let a = try? XCTUnwrap(actual, "outcome should not be nil", file: file, line: line)
    let e = try? XCTUnwrap(expected, "expected outcome should not be nil", file: file, line: line)
    guard let a, let e else { return }
    XCTAssertEqual(a.pad, e.pad, file: file, line: line)
    XCTAssertEqual(a.gain, e.gain, file: file, line: line)
    XCTAssertEqual(a.note, e.note, file: file, line: line)
    XCTAssertEqual(a.voiceIsOverride, e.voiceIsOverride, file: file, line: line)
}

/// Strikes each note in `notes` from `source` at velocity 127 — the
/// evidence velocity the bank-switch/stale detectors count — and asserts
/// every strike returns nil: an unmapped note stays silent, routing
/// nothing and re-mapping nothing, until a threshold is crossed.
func assertSilentUnmappedStrikes(
    _ session: PadSession, _ notes: ClosedRange<Int>, from source: MIDIEndpointInfo,
    file: StaticString = #filePath, line: UInt = #line
) {
    for note in notes {
        XCTAssertNil(session.handle(PadEvent(note: note, velocity: 127), from: source),
                     "note \(note) is unmapped: its strike must stay silent",
                     file: file, line: line)
    }
}
/// Asserts an error is `VoicePoolError.emptyBuffer` — the pool's rejection
/// of a corrupt/empty mic capture, pinned by the commit and
/// apply-override failure tests.
func assertEmptyBuffer(_ error: any Error) {
    guard case VoicePoolError.emptyBuffer = error else {
        XCTFail("Expected emptyBuffer, got \(error)")
        return
    }
}

/// Asserts `PadSession.init` throws `VoicePoolError.sampleRateOutOfRange`
/// for the supplied rate and carries that rate back in the error (NaN is
/// matched with `isNaN`, since NaN != NaN) — the shared shape the three
/// boundary tests below pin.
func assertInitThrowsSampleRateOutOfRange(_ rate: Double) {
    XCTAssertThrowsError(
        try PadSession(
            sampleRate: rate,
            kitAssignment: KitAssignment.defaultKit.mapping,
            now: { 0 }
        )
    ) { error in
        guard case let VoicePoolError.sampleRateOutOfRange(actual) = error else {
            XCTFail("Expected sampleRateOutOfRange, got \(error)")
            return
        }
        XCTAssertTrue(rate.isNaN ? actual.isNaN : actual == rate,
                      "Expected the supplied rate back, got \(actual) for \(rate)")
    }
}
