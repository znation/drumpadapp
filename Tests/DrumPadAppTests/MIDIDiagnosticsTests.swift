// MIDIDiagnosticsTests.swift — Acceptance tests for the MIDI diagnostics
// seam: every decoded event fed through `midiData` mirrors to the injected
// `MIDIDiagnostics` with the same endpoint-name/note/velocity/outcome-pad
// values the activity monitor records, endpoint appearance/removal mirror
// one call each, a refused MIDI start mirrors its OSStatus, the seam does not
// depend on endpoint lifecycle state, and the default `SilentMIDIDiagnostics`
// changes no observable behavior.

import XCTest
@testable import DrumPadApp

/// Records every diagnostics call so tests can pin the mirror path.
final class RecordingMIDIDiagnostics: MIDIDiagnostics {
    private(set) var events: [(endpointName: String, note: Int, velocity: Int, pad: Int?)] = []
    private(set) var appeared: [(id: String, name: String)] = []
    private(set) var disappeared: [String] = []
    private(set) var startFailures: [Int] = []

    func logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?) {
        events.append((endpointName, note, velocity, pad))
    }

    func logEndpointAppeared(id: String, name: String) {
        appeared.append((id, name))
    }

    func logEndpointDisappeared(id: String) {
        disappeared.append(id)
    }

    func logStartFailure(status: Int) {
        startFailures.append(status)
    }
}

@MainActor
final class MIDIDiagnosticsTests: XCTestCase {
    /// Acceptance 1: after discovery, a mapped strike fed through `midiData`
    /// with endpoint name "SMC-PAD" records one event whose endpointName,
    /// note, velocity, and pad equal what the activity monitor holds — the
    /// pad the strike actually routed to.
    func testMIDIDataEventMirrorsToDiagnostics() throws {
        let diagnostics = RecordingMIDIDiagnostics()
        let state = try makeState(clock: Clock(), midiDiagnostics: diagnostics)
        discover(with: state)
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes([5]))
        XCTAssertTrue(state.isMapped)

        let entry = try XCTUnwrap(state.midiActivity.first)
        // The discovery feed itself struck note 5, so pick the LAST note-5
        // event: the one `midiData` just mirrored.
        let event = try XCTUnwrap(diagnostics.events.last(where: { $0.note == 5 }))
        XCTAssertEqual(event.endpointName, entry.endpointName)
        XCTAssertEqual(event.note, entry.note)
        XCTAssertEqual(event.velocity, entry.velocity)
        XCTAssertEqual(event.pad, entry.pad, "the mirrored pad must equal the routed pad")
        XCTAssertNotNil(entry.pad, "note 5 auto-maps after 1…16 discovery")
    }

    /// Acceptance 2: `midiEndpointAppeared` records one appeared call with
    /// the given id and name; `midiEndpointDisappeared` one disappeared call
    /// with the id.
    func testEndpointLifecycleMirrorsToDiagnostics() throws {
        let diagnostics = RecordingMIDIDiagnostics()
        let state = try makeState(clock: Clock(), midiDiagnostics: diagnostics)
        state.midiEndpointAppeared(id: "smc", name: "SMC-PAD")
        XCTAssertEqual(diagnostics.appeared.count, 1)
        XCTAssertEqual(diagnostics.appeared.first?.id, "smc")
        XCTAssertEqual(diagnostics.appeared.first?.name, "SMC-PAD")
        state.midiEndpointDisappeared(id: "smc")
        XCTAssertEqual(diagnostics.disappeared, ["smc"])
    }

    /// Acceptance 2 (cont.): the seam does not depend on endpoint lifecycle
    /// state — an event fed after the endpoint disappears still logs its
    /// event (`midiData` registers the endpoint as a source on first data).
    func testEventLogsAfterEndpointDisappeared() throws {
        let diagnostics = RecordingMIDIDiagnostics()
        let state = try makeState(clock: Clock(), midiDiagnostics: diagnostics)
        state.midiEndpointAppeared(id: "smc", name: "SMC-PAD")
        state.midiEndpointDisappeared(id: "smc")
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(diagnostics.events.count, 1)
        XCTAssertEqual(diagnostics.events.first?.endpointName, "SMC-PAD")
        XCTAssertEqual(diagnostics.events.first?.note, 1)
    }

    /// Acceptance 3 (cont.): the production `OSLogMIDIDiagnostics` backend —
    /// the one `AppState.launch` wires, never reached by the fake-injecting
    /// tests above — completes every seam call on this host for both a mapped
    /// pad and a nil outcome pad. The doc comment promises the seam is
    /// "non-throwing and never touches routing, playback, or the activity
    /// log": each method must run to completion (no trap in the availability-
    /// guarded `os.Logger` call or the pad formatting) on a host at or above
    /// the macOS 14 / iOS 17 floor the backend documents.
    func testOSLogBackendCompletesEverySeamCall() {
        let log = OSLogMIDIDiagnostics()
        log.logEvent(endpointName: "SMC-PAD", note: 5, velocity: 100, pad: 4)
        log.logEvent(endpointName: "SMC-PAD", note: 6, velocity: 0, pad: nil)
        log.logEndpointAppeared(id: "smc", name: "SMC-PAD")
        log.logEndpointDisappeared(id: "smc")
        log.logStartFailure(status: 42)
    }

    /// Acceptance 3 (cont.): a refused MIDI start mirrors its OSStatus:
    /// `noteMIDIStartFailure(status:)` raises the start-failed flag and
    /// records one start-failure call carrying the refused call's status, so
    /// a capture session can name the cause of an inert link. The hook fires
    /// on every failed attempt (including retries), so each attempt mirrors
    /// once while the flag stays raised.
    func testRefusedMIDISetMirrorsStatusToDiagnostics() throws {
        let diagnostics = RecordingMIDIDiagnostics()
        let state = try makeState(clock: Clock(), midiDiagnostics: diagnostics)
        XCTAssertFalse(state.midiStartFailed)
        state.noteMIDIStartFailure(status: 42) // any non-noErr refusal
        XCTAssertTrue(state.midiStartFailed)
        XCTAssertEqual(diagnostics.startFailures, [42])
        state.noteMIDIStartFailure(status: 43) // a second refused attempt
        XCTAssertTrue(state.midiStartFailed, "the flag stays raised across attempts")
        XCTAssertEqual(diagnostics.startFailures, [42, 43],
                       "every refused attempt mirrors its own status")
    }

    /// Acceptance 3: the default construction (no `midiDiagnostics`
    /// argument) routes strikes with `SilentMIDIDiagnostics` — a mapped
    /// strike still plays, flashes, and records, exactly as before the seam
    /// existed.
    func testDefaultDiagnosticsKeepsBehaviorUnchanged() throws {
        let audio = RecordingAudio()
        let state = try makeState(clock: Clock(), audio: audio)
        discover(with: state)
        XCTAssertNotNil(state.feed(note: 5, velocity: 100))
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertTrue(state.flashingPads.contains(4))
        XCTAssertEqual(state.midiActivity.first?.pad, 4)
    }

    /// The default construction's refused-start path: `SilentMIDIDiagnostics`
    /// is the seam type tests never inject, so its `logStartFailure` runs
    /// only here. Under default construction a refused MIDI start still
    /// raises `midiStartFailed` (the launch contract), the silent seam
    /// completes the call without trapping, and — per the seam's doc
    /// contract ("never touches routing, playback, or the activity log") —
    /// the activity log stays empty.
    func testDefaultSilentBackendCompletesStartFailure() throws {
        let audio = RecordingAudio()
        let state = try makeState(clock: Clock(), audio: audio)
        XCTAssertFalse(state.midiStartFailed)
        state.noteMIDIStartFailure(status: -50) // any non-noErr refusal
        XCTAssertTrue(state.midiStartFailed)
        XCTAssertTrue(state.midiActivity.isEmpty,
                      "the silent seam must not touch the activity log")
        XCTAssertEqual(audio.calls.count, 0,
                       "a refused start plays nothing")
    }
}
