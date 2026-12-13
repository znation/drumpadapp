// MIDILinkStartTests.swift — Pins MIDILink.start()'s CoreMIDI lifecycle
// failure paths through the injectable MIDILinkBackend seam: a refused
// port creation must dispose the client it already created (the client's
// notification callback holds an unretained pointer to the link, so a
// leaked client keeps firing rescan() on every Bluetooth topology change
// forever) and must leave the link retryable. Client-creation failure
// must dispose nothing — there is no client yet.
//
// Also pins rescan()'s source-enumeration failure behavior: a transient
// property-read failure for an already-connected source must NOT evict
// it (the enumeration is incomplete, so absence proves nothing), a nil
// `source(index)` read for a listed index is the same incomplete-
// enumeration gap, and a complete enumeration that omits a connected
// source must evict it. A refused `connectSource` must release the
// identity it was handed (leak-free) and leave the source to be retried.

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
            },
            sourceCount: { 0 }
        )
    }

    /// The start()-lifecycle tests' opening: a fresh state, a recorder, and
    /// a link wired to that recorder's backend (the state is retained by
    /// the link). Callers flip recorder statuses and attach hooks before
    /// calling start() — the backend closures read the recorder at call
    /// time, so a status set after the link exists behaves identically.
    private func startFixture() throws -> (Recorder, MIDILink) {
        let state = try makeState(clock: Clock())
        let recorder = Recorder()
        let link = MIDILink(appState: state, backend: makeBackend(recorder))
        return (recorder, link)
    }

    /// A refused port creation after a successful client creation: the
    /// client must be disposed (its notification callback would otherwise
    /// live forever, firing rescan() with an unretained link pointer on
    /// every topology change), and `start()` must be retryable — a second
    /// call with an accepting port backend rebuilds the link instead of
    /// being blocked by a half-built one.
    func testPortCreationFailureDisposesClientAndLeavesLinkRetryable() throws {
        let (recorder, link) = try startFixture()
        recorder.createPortStatus = OSStatus(1) // any non-noErr refusal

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
        let (recorder, link) = try startFixture()
        recorder.createClientStatus = OSStatus(1)

        link.start()
        XCTAssertEqual(recorder.createdClients, [0xBEEF]) // attempted once
        XCTAssertEqual(recorder.portRequests, [], "no port without a client")
        XCTAssertEqual(recorder.disposedClients, [], "nothing to dispose")
    }

    /// A refused client creation is REPORTED, not swallowed: the hook fires
    /// once with the refused call's client status (the app raises
    /// `midiStartFailed` from it, names it in the grown-ups sheet, and
    /// retries on foreground return).
    func testClientCreationFailureFiresTheStartFailureHookWithTheClientStatus() throws {
        let (recorder, link) = try startFixture()
        recorder.createClientStatus = 42 // any non-noErr refusal
        var firedStatuses: [Int] = []
        link.onStartFailure = { firedStatuses.append($0) }

        link.start()
        XCTAssertEqual(firedStatuses, [42],
                       "a refused client creation must report its status exactly once")
        XCTAssertFalse(link.isLive, "a refused start leaves the link inert")
    }

    /// A refused port creation is REPORTED with the PORT status (after the
    /// client it already created is disposed — the existing guarantee, which
    /// this test leaves unmodified in spirit but re-checks here since the
    /// hook fires on the same path).
    func testPortCreationFailureFiresTheStartFailureHookWithThePortStatus() throws {
        let (recorder, link) = try startFixture()
        recorder.createPortStatus = 7
        var firedStatuses: [Int] = []
        link.onStartFailure = { firedStatuses.append($0) }

        link.start()
        XCTAssertEqual(firedStatuses, [7],
                       "a refused port creation must report its status exactly once")
        XCTAssertFalse(link.isLive)
        XCTAssertEqual(recorder.disposedClients, [0xBEEF],
                       "the port-failure dispose guarantee still holds")
    }

    /// `isLive` is the retry seam's tell: false after a refused start (the
    /// client ref stays 0), true once a start succeeds — and the hook never
    /// fires on the successful path.
    func testIsLiveIsFalseAfterAFailedStartAndTrueAfterASuccessfulOne() throws {
        let (recorder, link) = try startFixture()
        var firedStatuses: [Int] = []
        link.onStartFailure = { firedStatuses.append($0) }
        XCTAssertFalse(link.isLive, "a fresh link has no client yet")

        recorder.createClientStatus = 3
        link.start()
        XCTAssertFalse(link.isLive, "a refused start leaves no client")

        recorder.createClientStatus = noErr
        link.start()
        XCTAssertTrue(link.isLive, "a successful start installs the client")
        XCTAssertEqual(firedStatuses, [3],
                       "only the refused attempt fires the hook; success never does")
    }

    // MARK: - rescan() enumeration-seam failures

    /// The full lifecycle seam for rescan tests: the creation calls succeed
    /// with inert refs, and the enumeration/connect/disconnect/release calls
    /// record against the knobs below.
    private final class RescanRecorder {
        /// The fake endpoint refs by source index (index 0 = first source).
        var sourcesByIndex: [MIDIEndpointRef] = []
        /// Per-endpoint queue of `stringProperty` return values, consumed
        /// in call order. The fake never inspects the property argument:
        /// dispatching on the CoreMIDI string constants (CFEqual against
        /// `kMIDIPropertyUniqueID`/`kMIDIPropertyName`) traps with signal 5
        /// on this host, so tests script each endpoint's reads instead —
        /// rescan() reads a source's unique id then its name, in that
        /// order, and a `nil` at the front fails that read.
        var propertyReadQueue: [MIDIEndpointRef: [String?]] = [:]
        /// Source indices whose `source(index)` read yields nil even though
        /// `sourceCount` lists them (the enumeration-gap flake rescan() must
        /// treat as an incomplete enumeration).
        var nilSourceIndices: Set<Int> = []
        /// The OSStatus `connectSource` returns (flip from noErr to a
        /// refusal to drive the refused-connect path).
        var connectStatus: OSStatus = noErr

        /// Scripts the next `stringProperty` reads for `endpoint`
        /// (unique id first, then name; a `nil` entry fails the read).
        func queueReads(_ endpoint: MIDIEndpointRef, _ values: [String?]) {
            propertyReadQueue[endpoint] = values
        }
        /// Endpoints passed to the last `connectSource` calls, in order.
        var connectedEndpoints: [MIDIEndpointRef] = []
        /// refCons handed to `connectSource`, in order — the refused-connect
        /// path must release the very identity it was handed.
        var connectedRefCons: [UnsafeMutableRawPointer?] = []
        /// Endpoints passed to `disconnectSource`, in order.
        var disconnectedEndpoints: [MIDIEndpointRef] = []
        /// refCons passed to `releaseSourceIdentity`, in order.
        var releasedRefCons: [UnsafeMutableRawPointer?] = []

        func backend() -> MIDILinkBackend {
            MIDILinkBackend(
                createClient: { _, _ in (noErr, 0xBEEF) },
                createPort: { _, _, _ in (noErr, 0x1234) },
                disposeClient: { _ in },
                sourceCount: { [weak self] in self?.sourcesByIndex.count ?? 0 },
                source: { [weak self] index in
                    guard let self, index < self.sourcesByIndex.count,
                          !self.nilSourceIndices.contains(index) else { return nil }
                    return self.sourcesByIndex[index]
                },
                stringProperty: { [weak self] endpoint, _ in
                    guard var queue = self?.propertyReadQueue[endpoint],
                          !queue.isEmpty else { return nil }
                    let value = queue.removeFirst()
                    self?.propertyReadQueue[endpoint] = queue
                    return value
                },
                connectSource: { [weak self] _, endpoint, refCon in
                    self?.connectedEndpoints.append(endpoint)
                    self?.connectedRefCons.append(refCon)
                    return self?.connectStatus ?? noErr
                },
                disconnectSource: { [weak self] _, endpoint in
                    self?.disconnectedEndpoints.append(endpoint)
                    return noErr
                },
                releaseSourceIdentity: { [weak self] refCon in
                    self?.releasedRefCons.append(refCon)
                }
            )
        }
    }

    /// The rescan-test opening: a fresh state plus a recorder whose
    /// enumeration lists `sources` in order, each endpoint's unique-id-then-
    /// name reads scripted as given. The caller builds the backend, starts
    /// the link, and then adjusts the recorder (re-arming reads, refusing
    /// connects, gapping sources) before each rescan.
    private func rescanFixture(
        _ sources: [(endpoint: MIDIEndpointRef, reads: [String?])]
    ) throws -> (AppState, RescanRecorder) {
        let state = try makeState(clock: Clock())
        let recorder = RescanRecorder()
        recorder.sourcesByIndex = sources.map(\.endpoint)
        for source in sources {
            recorder.queueReads(source.endpoint, source.reads)
        }
        return (state, recorder)
    }

    /// A transient property-read failure for an ALREADY-CONNECTED source
    /// (the Bluetooth MIDI flake): the enumeration is incomplete, so the
    /// source's absence from `seen` must not evict the live connection —
    /// the child's pads would go silent mid-play until the next topology
    /// change. The connection survives; nothing is disconnected; the
    /// connection's identity refCon is not released.
    func testTransientPropertyReadFailureDoesNotEvictLiveConnection() throws {
        // Source 0x11 is the connected controller; 0x22 is a second source
        // the first rescan also connects.
        let (state, recorder) = try rescanFixture([
            (0x11, ["smc-1", "SMC-PAD"]), (0x22, ["other-2", "Other"]),
        ])
        let link = MIDILink(appState: state, backend: recorder.backend())
        link.start()
        XCTAssertEqual(recorder.connectedEndpoints, [0x11, 0x22])

        // Topology-change notification arrives while source 0x11's unique-id
        // read transiently fails: the enumeration is incomplete. The leading
        // nil fails the unique-id read (its name is never read); 0x22's
        // reads are re-armed so only 0x11 is the flaky source.
        recorder.queueReads(0x11, [nil])
        recorder.queueReads(0x22, ["other-2", "Other"])
        link.rescan()
        XCTAssertEqual(recorder.disconnectedEndpoints, [],
                       "a flaky property read must not evict a live connection")
        XCTAssertEqual(recorder.releasedRefCons, [],
                       "the surviving connection keeps its identity refCon")

        // The read recovers: the rescan completes normally and still evicts
        // nothing (both sources present).
        recorder.queueReads(0x11, ["smc-1", "SMC-PAD"])
        recorder.queueReads(0x22, ["other-2", "Other"])
        link.rescan()
        XCTAssertEqual(recorder.disconnectedEndpoints, [])
        XCTAssertEqual(recorder.connectedEndpoints, [0x11, 0x22],
                       "no duplicate connect for an already-connected source")
    }

    /// A COMPLETE enumeration that omits a connected source must evict it:
    /// the disconnect is issued, the AppState is told the endpoint vanished,
    /// and the connection's identity refCon is released (no leak per
    /// reconnect cycle).
    func testCompleteEnumerationEvictsVanishedSourceAndReleasesIdentity() throws {
        let (state, recorder) = try rescanFixture([(0x11, ["smc-1", "SMC-PAD"])])
        let link = MIDILink(appState: state, backend: recorder.backend())
        link.start()
        XCTAssertEqual(recorder.connectedEndpoints, [0x11])
        XCTAssertEqual(state.connectionStatus, .connected)

        // The controller is really gone: the enumeration is complete and
        // simply does not list it.
        recorder.sourcesByIndex = []
        link.rescan()
        XCTAssertEqual(recorder.disconnectedEndpoints, [0x11])
        XCTAssertEqual(state.connectionStatus, .disconnected)
        XCTAssertEqual(recorder.releasedRefCons.count, 1,
                       "the evicted connection's identity must be released")
    }

    /// An enumeration whose `source(index)` read yields nil for a listed
    /// index (the gap between a source's existence and its readable
    /// identity): that index is skipped, the enumeration is incomplete, and
    /// the eviction pass is skipped with it — an already-connected source
    /// missing from the pass-through must NOT be evicted over the gap, while
    /// a readable NEW source later in the same enumeration still connects.
    func testNilSourceEnumerationSkipsTheGapAndBlocksEviction() throws {
        let (state, recorder) = try rescanFixture([(0x11, ["smc-1", "SMC-PAD"])])
        let link = MIDILink(appState: state, backend: recorder.backend())
        link.start()
        XCTAssertEqual(recorder.connectedEndpoints, [0x11])

        // Topology change with a gap at index 0 (its source read fails) and
        // a readable new source at index 1.
        recorder.nilSourceIndices = [0]
        recorder.sourcesByIndex = [0x11, 0x22]
        recorder.queueReads(0x22, ["other-2", "Other"])
        link.rescan()

        XCTAssertEqual(recorder.connectedEndpoints, [0x11, 0x22],
                       "the readable new source connects; the gapped index is skipped")
        XCTAssertEqual(recorder.disconnectedEndpoints, [],
                       "an incomplete enumeration must not evict a live connection")
        XCTAssertEqual(recorder.releasedRefCons, [],
                       "the surviving connection keeps its identity refCon")
        XCTAssertEqual(state.connectionStatus, .connected)
    }

    /// A refused `connectSource` (non-`noErr` status): the +1-retained
    /// identity handed to CoreMIDI is released right there — the refusal
    /// path must leak nothing — no connection is stored, AppState hears no
    /// appearance, and the next enumeration retries the source instead of
    /// treating the refusal as a live connection.
    func testRefusedSourceConnectReleasesIdentityAndRetriesNextPass() throws {
        let (state, recorder) = try rescanFixture([(0x11, ["smc-1", "SMC-PAD"])])
        // Any status other than noErr is a refusal; rescan() only compares
        // against noErr, so the exact code is not part of the contract.
        recorder.connectStatus = OSStatus(bitPattern: 0x88880001)
        let statusBefore = state.connectionStatus
        let link = MIDILink(appState: state, backend: recorder.backend())
        link.start()

        XCTAssertEqual(recorder.connectedEndpoints, [0x11],
                       "the refused source was still handed to connectSource")
        XCTAssertEqual(recorder.releasedRefCons, recorder.connectedRefCons,
                       "the refusal path releases the very identity it was handed")
        XCTAssertEqual(state.connectionStatus, statusBefore,
                       "a refused connect reports no appearance to AppState")

        // The refusal is not a connection: the next complete pass connects.
        recorder.connectStatus = noErr
        recorder.queueReads(0x11, ["smc-1", "SMC-PAD"])
        link.rescan()
        XCTAssertEqual(recorder.connectedEndpoints, [0x11, 0x11],
                       "the refused source is retried, not treated as connected")
        XCTAssertEqual(state.connectionStatus, .connected)
    }

    /// The source-enumeration and connect-path closures the struct omits
    /// default to inert no-ops (the struct doc's stated policy): `source`
    /// and `stringProperty` answer "unknown" (`nil`), never evidence of
    /// absence, and the connect path (`connectSource`/`disconnectSource`)
    /// answers `noErr` while `releaseSourceIdentity` does nothing. A test
    /// backend that exercises none of them may omit them; if a default
    /// ever stops being inert, the connect path silently changes behavior
    /// for every backend that relies on the defaults, so each one is
    /// pinned here at its documented contract value.
    func testOmittedEnumerationAndConnectClosuresDefaultToInertNoOps() throws {
        // The backend supplies only the required members: everything the
        // assertions below read comes from the struct's member defaults.
        let backend = makeInertMemberDefaultBackend()

        // "`nil` when the index is out of range or the endpoint vanished
        // under the enumeration" — the default answers unknown for any index.
        XCTAssertNil(backend.source(0),
                     "the default source must answer unknown (nil), not a ref")
        XCTAssertNil(backend.source(99))

        // "`nil` when the read fails or the value is not a string" — the
        // default read fails, so callers treat the source as unknown.
        XCTAssertNil(backend.stringProperty(0x11, kMIDIPropertyUniqueID),
                     "the default stringProperty read must fail (nil)")
        XCTAssertNil(backend.stringProperty(0x11, kMIDIPropertyName))

        // "returns the OSStatus (0 = connected)" — the default connect and
        // disconnect report success without touching CoreMIDI.
        XCTAssertEqual(backend.connectSource(0x1234, 0x11, nil), noErr,
                       "the default connectSource must report noErr")
        XCTAssertEqual(backend.disconnectSource(0x1234, 0x11), noErr,
                       "the default disconnectSource must report noErr")

        // The default release is a no-op: it must not crash or trap on any
        // refCon, including a non-nil one — a backend that never connected
        // has nothing to release, and the default must not try.
        backend.releaseSourceIdentity(nil)
        let fakeRefCon = UnsafeMutableRawPointer.allocate(byteCount: 8, alignment: 8)
        defer { fakeRefCon.deallocate() }
        backend.releaseSourceIdentity(fakeRefCon)
    }

    /// The same defaults, exercised through `rescan()`'s real caller: a
    /// backend whose `sourceCount` lists one source but omits the rest gets
    /// the default `source`, which answers `nil` — rescan() must treat that
    /// as the incomplete-enumeration gap it documents (skip the index,
    /// connect nothing, evict nothing) rather than crashing or reporting a
    /// vanished endpoint.
    func testRescanTreatsDefaultSourceAsAnIncompleteEnumerationGap() throws {
        let state = try makeState(clock: Clock())
        let link = MIDILink(
            appState: state,
            backend: makeInertMemberDefaultBackend()
        )
        link.start()

        // The listed index yields the default nil source: the enumeration is
        // incomplete, so the pass returns without connecting or evicting —
        // the status dot stays disconnected rather than reporting a
        // vanished or unknown endpoint.
        link.rescan()
        XCTAssertEqual(state.connectionStatus, .disconnected,
                       "the default nil source is an enumeration gap, not a connection")
    }

    /// A MIDILinkBackend supplying only the four required members, so the
    /// five omitted closures fall back to the struct's member defaults —
    /// the defaults pinned by
    /// `testOmittedEnumerationAndConnectClosuresDefaultToInertNoOps` and
    /// exercised through rescan() by
    /// `testRescanTreatsDefaultSourceAsAnIncompleteEnumerationGap`.
    private func makeInertMemberDefaultBackend() -> MIDILinkBackend {
        MIDILinkBackend(
            createClient: { _, _ in (noErr, 0xBEEF) },
            createPort: { _, _, _ in (noErr, 0x1234) },
            disposeClient: { _ in },
            sourceCount: { 1 }
        )
    }
}

