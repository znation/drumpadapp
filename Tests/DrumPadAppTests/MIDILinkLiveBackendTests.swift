// MIDILinkLiveBackendTests.swift — pins the REAL CoreMIDI closures in
// `MIDILinkBackend.makeLive()`. Every other MIDILink test injects a fake
// backend, and the test host registers no MIDI sources, so `rescan()` never
// reaches these closures: they are the production path on the device, and a
// wrong mapping here (an out-of-range index reported as an endpoint, a
// failed property read reported as "", an identity never released) would
// leak or misroute only on real hardware. The closures are exercised
// directly against the host's CoreMIDI, with the host-independent cases:
// out-of-range indices, invalid endpoint refs, a successful property read
// (against the client `createClient` makes — its name property holds the
// creation name), and the release contract (the +1-retained `SourceIdentity`
// must actually be deallocated).

import CoreMIDI
import XCTest
@testable import DrumPadApp

final class MIDILinkLiveBackendTests: XCTestCase {
    /// `source(index)` maps CoreMIDI's "no endpoint" ref (0) to `nil` — the
    /// rescan enumeration-gap contract — and reports `nil` for any index
    /// outside the registered sources, never a bogus endpoint ref.
    func testLiveSourceReturnsNilForOutOfRangeIndex() {
        let backend = MIDILinkBackend.makeLive()
        // Index == count is one past the last registered source: out of range
        // even on a host that does have sources.
        XCTAssertNil(backend.source(backend.sourceCount()),
                     "one-past-the-end index must read as nil, not an endpoint")
        XCTAssertNil(backend.source(1_000_000),
                     "a far out-of-range index must read as nil")
    }

    /// `stringProperty` is honest about failure: reading a property of an
    /// endpoint ref that does not exist returns `nil` (never an empty
    /// string, which rescan would treat as a real name/id). Checked for both
    /// properties rescan reads.
    func testLiveStringPropertyReturnsNilForInvalidEndpoint() {
        let backend = MIDILinkBackend.makeLive()
        XCTAssertNil(backend.stringProperty(0, kMIDIPropertyUniqueID as CFString),
                     "a failed unique-id read must be nil, not \"\"")
        XCTAssertNil(backend.stringProperty(0, kMIDIPropertyName as CFString),
                     "a failed name read must be nil, not \"\"")
    }

    /// `stringProperty` returns the property's string when the read succeeds
    /// — the success half of the contract the nil-path test above pins. The
    /// host registers no MIDI sources, so the readable object is the client
    /// `createClient` itself makes: CoreMIDI gives every client a name
    /// property holding the name passed to `MIDIClientCreate`, which the
    /// live closure hardcodes as "DrumPad" — the expected value comes from
    /// that contract, not from the read. A wrong mapping here (a successful
    /// read reported as nil or "") would misname every endpoint on real
    /// hardware, where rescan depends on these strings.
    func testLiveStringPropertyReturnsTheStringOnSuccess() {
        let backend = MIDILinkBackend.makeLive()
        // createClient's refCon is non-optional; the notify callback never
        // fires during this test, but hand it a real object's pointer anyway
        // and release it once the client is disposed.
        let identity = SourceIdentity(id: "probe", name: "Probe")
        let refCon = Unmanaged.passRetained(identity).toOpaque()
        let (status, client) = backend.createClient({ _, _ in }, refCon)
        XCTAssertEqual(status, noErr, "live client creation must succeed on the test host")
        let name = backend.stringProperty(client, kMIDIPropertyName as CFString)
        backend.disposeClient(client)
        Unmanaged<SourceIdentity>.fromOpaque(refCon).release()
        XCTAssertEqual(name, "DrumPad",
                       "a successful read must return the property's string, never nil or \"\"")
    }

    /// `releaseSourceIdentity` owns the release of the +1-retained identity
    /// CoreMIDI was handed as the connection refCon: the call must drop that
    /// retain (a no-op closure would leak one identity per reconnect cycle)
    /// and a `nil` refCon must be a safe no-op. The +1 is observed via the
    /// object's retain count rather than deallocation — debug-build ARC
    /// lifetimes keep extra temporaries alive, so a weak-reference dealloc
    /// check is unreliable on this toolchain.
    func testLiveReleaseSourceIdentityReleasesTheRetainedIdentity() {
        let backend = MIDILinkBackend.makeLive()
        let identity = SourceIdentity(id: "pad-abc", name: "SMC-PAD Mini")
        let refCon = Unmanaged.passRetained(identity).toOpaque()
        let before = CFGetRetainCount(identity)
        backend.releaseSourceIdentity(refCon)
        let after = CFGetRetainCount(identity)
        XCTAssertEqual(before - after, 1,
                       "releaseSourceIdentity must release exactly the +1 retain")
        // The nil guard: releasing nothing must not crash or trap.
        backend.releaseSourceIdentity(nil)
    }

    /// `connectSource`/`disconnectSource` pass their refs through to
    /// CoreMIDI and report the OSStatus: connecting or disconnecting a port
    /// that does not exist cannot succeed, so the status must be non-zero
    /// (0 means "connected"/done per the seam's contract).
    func testLiveConnectAndDisconnectReportFailureForInvalidRefs() {
        let backend = MIDILinkBackend.makeLive()
        XCTAssertNotEqual(backend.connectSource(0, 0, nil), 0,
                          "connecting a nonexistent port must not report success")
        XCTAssertNotEqual(backend.disconnectSource(0, 0), 0,
                          "disconnecting a nonexistent port must not report success")
    }
}
