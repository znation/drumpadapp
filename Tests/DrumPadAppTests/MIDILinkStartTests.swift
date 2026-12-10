// MIDILinkStartTests.swift — Pins MIDILink.start()'s CoreMIDI lifecycle
// failure paths through the injectable MIDILinkBackend seam: a refused
// port creation must dispose the client it already created (the client's
// notification callback holds an unretained pointer to the link, so a
// leaked client keeps firing rescan() on every Bluetooth topology change
// forever) and must leave the link retryable. Client-creation failure
// must dispose nothing — there is no client yet.

import CoreMIDI
import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class MIDILinkStartTests: XCTestCase {
    /// Records every lifecycle call the backend seam receives, with
    /// switchable statuses so a test can flip port creation from refused
    /// to accepted between two `start()` calls.
    private final class Recorder {
        var createClientStatus: OSStatus = noErr
        var createPortStatus: OSStatus = noErr
        /// The client ref `createClient` hands back (0 when it fails).
        var fakeClientRef: MIDIClientRef = 0xBEEF
        var createdClients: [MIDIClientRef] = []
        var disposedClients: [MIDIClientRef] = []
        var portRequests: [MIDIClientRef] = []
    }

    private func makeBackend(_ recorder: Recorder) -> MIDILinkBackend {
        MIDILinkBackend(
            createClient: { _, _ in
                recorder.createdClients.append(recorder.fakeClientRef)
                guard recorder.createClientStatus == noErr else {
                    return (recorder.createClientStatus, 0)
                }
                return (noErr, recorder.fakeClientRef)
            },
            createPort: { client, _, _ in
                recorder.portRequests.append(client)
                guard recorder.createPortStatus == noErr else {
                    return (recorder.createPortStatus, 0)
                }
                return (noErr, 0x1234)
            },
            disposeClient: { ref in
                recorder.disposedClients.append(ref)
            }
        )
    }

    private func makeState() throws -> AppState {
        try AppState(sampleRate: 48_000)
    }

    /// A refused port creation after a successful client creation: the
    /// client must be disposed (its notification callback would otherwise
    /// live forever, firing rescan() with an unretained link pointer on
    /// every topology change), and `start()` must be retryable — a second
    /// call with an accepting port backend rebuilds the link instead of
    /// being blocked by a half-built one.
    func testPortCreationFailureDisposesClientAndLeavesLinkRetryable() throws {
        let state = try makeState()
        let recorder = Recorder()
        recorder.createPortStatus = OSStatus(1) // any non-noErr refusal
        let link = MIDILink(appState: state, backend: makeBackend(recorder))

        link.start()
        XCTAssertEqual(recorder.createdClients, [0xBEEF])
        XCTAssertEqual(recorder.portRequests, [0xBEEF])
        XCTAssertEqual(recorder.disposedClients, [0xBEEF],
                       "a leaked client keeps its notification callback firing forever")

        // Retry with an accepting backend: the half-built link must not
        // block it (client reset to 0), and success disposes nothing.
        recorder.createPortStatus = noErr
        link.start()
        XCTAssertEqual(recorder.createdClients.count, 2,
                       "start() must be retryable after a port-creation failure")
        XCTAssertEqual(recorder.disposedClients, [0xBEEF],
                       "the successful rebuild disposes nothing extra")
    }

    /// A refused client creation: no client exists, so nothing is disposed
    /// and no port is ever requested.
    func testClientCreationFailureDisposesNothingAndRequestsNoPort() throws {
        let state = try makeState()
        let recorder = Recorder()
        recorder.createClientStatus = OSStatus(1)
        let link = MIDILink(appState: state, backend: makeBackend(recorder))

        link.start()
        XCTAssertEqual(recorder.createdClients, [0xBEEF]) // attempted once
        XCTAssertEqual(recorder.portRequests, [], "no port without a client")
        XCTAssertEqual(recorder.disposedClients, [], "nothing to dispose")
    }
}
