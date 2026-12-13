// MIDILink.swift — The only app source file that imports CoreMIDI (its test,
// `MIDILinkTests.swift`, imports CoreMIDI too): a thin glue layer that
// receives packets from every MIDI source and forwards the
// raw bytes to AppState's tested seams (`midiData`, `midiEndpointAppeared`,
// `midiEndpointDisappeared`). All decoding and routing happens behind those
// seams; `deliver`'s MIDIPacketList byte extraction is pinned by
// MIDILinkTests, and the remaining CoreMIDI wiring is verified only on a
// device (the user's M0 hardware pass exercises it).

import CoreMIDI
import Foundation

/// Identity of one connected MIDI source, handed to CoreMIDI as the
/// connection refCon so the read callback can tell sources apart.
/// internal (not private): `deliver` is internal for MIDILinkTests, so its
/// `identity` parameter type must be internal too. Tests pass `nil`.
final class SourceIdentity {
    let id: String
    let name: String
    init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// The CoreMIDI lifecycle calls `MIDILink.start()` makes, as injectable
/// closures so the failure paths (client or port creation refused) are
/// testable host-side without hardware — the same seam precedent as
/// `RemapStore`/`MicCapture`. `MIDILinkBackend.makeLive()` wraps the real
/// `MIDIClientCreate`/`MIDIInputPortCreate`/`MIDIClientDispose`. The source-
/// enumeration and connect-path closures default to inert no-ops: a test
/// backend that does not exercise them omits them; `makeLive()` and any
/// backend that does exercise them passes every member explicitly.
struct MIDILinkBackend {
    /// Creates the client, installing `notify` with `refCon`; returns the
    /// status and the client ref (0 on failure).
    var createClient: (_ notify: MIDINotifyProc, _ refCon: UnsafeMutableRawPointer)
        -> (OSStatus, MIDIClientRef)
    /// Creates the input port on `client`, installing `read` with `refCon`;
    /// returns the status and the port ref (0 on failure).
    var createPort: (_ client: MIDIClientRef, _ read: MIDIReadProc, _ refCon: UnsafeMutableRawPointer)
        -> (OSStatus, MIDIPortRef)
    /// Disposes a client returned by `createClient`.
    var disposeClient: (MIDIClientRef) -> Void
    /// The number of MIDI sources currently registered with CoreMIDI
    /// (`MIDIGetNumberOfSources`).
    var sourceCount: () -> Int
    /// The source at `index` (`MIDIGetSource`); `nil` when the index is
    /// out of range or the endpoint vanished under the enumeration.
    var source: (Int) -> MIDIEndpointRef? = { _ in nil }
    /// Reads one string property of a source endpoint
    /// (`MIDIObjectGetStringProperty`); `nil` when the read fails or the
    /// value is not a string. Bluetooth MIDI endpoints flake, so this must
    /// stay honest about failure — callers treat `nil` as "unknown", never
    /// as evidence of absence.
    var stringProperty: (MIDIEndpointRef, CFString) -> String? = { _, _ in nil }
    /// Connects the port to one source endpoint, passing `identity`'s
    /// opaque pointer as the connection refCon
    /// (`MIDIPortConnectSource`); returns the OSStatus (0 = connected).
    var connectSource: (MIDIPortRef, MIDIEndpointRef, UnsafeMutableRawPointer?) -> OSStatus
        = { _, _, _ in noErr }
    /// Disconnects the port from one source endpoint
    /// (`MIDIPortDisconnectSource`); returns the OSStatus.
    var disconnectSource: (MIDIPortRef, MIDIEndpointRef) -> OSStatus = { _, _ in noErr }
    /// Releases the connection refCon handed to `connectSource` — the
    /// `SourceIdentity` was created +1 retained for CoreMIDI, so the link
    /// owns the release when the connection ends (without it, every
    /// reconnect of a flaky endpoint leaks one identity object).
    var releaseSourceIdentity: (UnsafeMutableRawPointer?) -> Void = { _ in }

    /// The real CoreMIDI calls. A factory, not a `static let`: the closure
    /// members are not `Sendable`, so a shared static would trip
    /// `-strict-concurrency=complete` (`MIDILinkBackend` may have shared
    /// mutable state). Each call rebuilds the same lifecycle closures over the
    /// stateless CoreMIDI C functions, so there is no shared state to protect.
    static func makeLive() -> MIDILinkBackend {
        return MIDILinkBackend(
        createClient: { notify, refCon in
            var ref: MIDIClientRef = 0
            let status = MIDIClientCreate("DrumPad" as CFString, notify, refCon, &ref)
            return (status, ref)
        },
        createPort: { client, read, refCon in
            var ref: MIDIPortRef = 0
            let status = MIDIInputPortCreate(client, "DrumPad input" as CFString, read, refCon, &ref)
            return (status, ref)
        },
        disposeClient: { MIDIClientDispose($0) },
        sourceCount: { MIDIGetNumberOfSources() },
        source: { index in
            let ref = MIDIGetSource(index)
            return ref == 0 ? nil : ref
        },
        stringProperty: { object, property in
            var value: Unmanaged<CFString>?
            let status = MIDIObjectGetStringProperty(object, property, &value)
            guard status == noErr, let value else { return nil }
            return value.takeRetainedValue() as String
        },
        connectSource: { port, endpoint, refCon in
            MIDIPortConnectSource(port, endpoint, refCon)
        },
        disconnectSource: { port, endpoint in
            MIDIPortDisconnectSource(port, endpoint)
        },
        releaseSourceIdentity: { refCon in
            guard let refCon else { return }
            Unmanaged<SourceIdentity>.fromOpaque(refCon).release()
        }
        )
    }
}

/// Bridges CoreMIDI to `AppState`. `start()` creates the client and input
/// port, connects every current MIDI source, and installs the client
/// notification callback that rescans on topology changes (endpoint
/// appearance/removal flips the connection dot through AppState).
@MainActor
final class MIDILink {
    private let appState: AppState
    private let backend: MIDILinkBackend
    private var client: MIDIClientRef = 0
    private var port: MIDIPortRef = 0
    private var connections: [String: (endpoint: MIDIEndpointRef, identity: SourceIdentity, identityRefCon: UnsafeMutableRawPointer?)] = [:]

    /// Fires with the refused call's `OSStatus` when `start()` cannot bring
    /// the link up (client or input-port creation refused) — the report
    /// half of the failure contract: without it a refused start leaves the
    /// same zero-signal state as every connection problem and nothing in
    /// the app names the cause. `AppState.noteMIDIStartFailure(status:)` is
    /// the consumer (it also mirrors the status to the diagnostics seam);
    /// the flag it raises drives the grown-ups sheet's row and
    /// the foreground retry (`AppState.retryMIDILink`). Fires on every
    /// failed attempt (the retry may fail again); `start()` is
    /// synchronous on the main actor, so the call is direct.
    var onStartFailure: (@MainActor (Int) -> Void)?

    /// Whether the CoreMIDI client exists: true after a successful
    /// `start()`, false after a refused one (both failure paths leave the
    /// client ref at 0). The retry seam reads it to tell recovery from a
    /// second refusal.
    var isLive: Bool { client != 0 }

    init(appState: AppState, backend: MIDILinkBackend = .makeLive()) {
        self.appState = appState
        self.backend = backend
    }

    /// Creates the CoreMIDI client and input port and connects all current
    /// sources. Idempotent. A refused creation is reported through
    /// `onStartFailure` with the failing `OSStatus` and leaves the link
    /// inert (the app still runs), retryable by a later `start()`; the
    /// report is what lets the app name the failure (the grown-ups sheet's
    /// row) and retry it on the next foreground return instead of the dot
    /// staying disconnected forever with no named cause.
    func start() {
        guard client == 0 else { return }
        let (clientStatus, newClient) = backend.createClient(
            Self.notifyCallback, Unmanaged.passUnretained(self).toOpaque())
        guard clientStatus == noErr else {
            onStartFailure?(Int(clientStatus))
            return
        }
        client = newClient
        let (portStatus, newPort) = backend.createPort(
            client, Self.readCallback, Unmanaged.passUnretained(self).toOpaque())
        guard portStatus == noErr else {
            // The client exists but the port was refused: dispose the client
            // so its notification callback (which holds an unretained pointer
            // to this link) cannot keep firing rescan() on every Bluetooth
            // topology change, and reset `client` to 0 so a later start()
            // can rebuild the link instead of being blocked by a half-built
            // one. The app still runs — the dot simply stays disconnected.
            backend.disposeClient(client)
            client = 0
            onStartFailure?(Int(portStatus))
            return
        }
        port = newPort
        rescan()
    }

    /// Enumerates MIDI sources, connects new ones, disconnects vanished
    /// ones, and reports appearance/removal to AppState. Runs on the main
    /// actor (the client notification fires on the run loop that created
    /// the client).
    func rescan() {
        let count = backend.sourceCount()
        var seen: Set<String> = []
        // Whether this enumeration was complete: every index yielded a
        // source whose unique id read succeeded. When it was not, the
        // eviction pass below is skipped — an absent id from an incomplete
        // enumeration proves nothing, and evicting on it would disconnect a
        // LIVE controller over one transient property-read failure (the
        // child's pads go silent mid-play until the next topology change).
        var enumerationComplete = true
        for index in 0..<count {
            guard let endpoint = backend.source(index) else {
                enumerationComplete = false
                continue
            }
            guard let id = backend.stringProperty(endpoint, kMIDIPropertyUniqueID),
                  let name = backend.stringProperty(endpoint, kMIDIPropertyName) else {
                // A flaky property read: this source is present but its
                // identity is momentarily unknown. Do not connect a second
                // identity for it, and do not treat its absence from `seen`
                // as evidence it vanished.
                enumerationComplete = false
                continue
            }
            seen.insert(id)
            guard connections[id] == nil else { continue }
            let identity = SourceIdentity(id: id, name: name)
            // Hand CoreMIDI the identity +1 retained: it reads the pointer
            // on every packet of the connection's life, so an unretained
            // pointer could dangle if the link drops its last reference
            // first. The eviction pass releases it through
            // `releaseSourceIdentity` when the connection ends; a refused
            // connection releases it here so the failure path leaks
            // nothing.
            let refCon = Unmanaged.passRetained(identity).toOpaque()
            let status = backend.connectSource(port, endpoint, refCon)
            guard status == noErr else {
                backend.releaseSourceIdentity(refCon)
                continue
            }
            connections[id] = (endpoint, identity, refCon)
            appState.midiEndpointAppeared(id: id, name: name)
        }
        guard enumerationComplete else { return }
        for (id, connection) in connections where !seen.contains(id) {
            // The OSStatus of a teardown disconnect is deliberately dropped:
            // the endpoint is gone, so a nonzero status carries no action —
            // the explicit `_ =` says so (and keeps the declared check's
            // output warning-free, per docs/invariants.md).
            _ = backend.disconnectSource(port, connection.endpoint)
            // End of the connection: release the identity we created +1 so
            // a flaky reconnect cycle cannot leak one per pass.
            backend.releaseSourceIdentity(connection.identityRefCon)
            connections.removeValue(forKey: id)
            appState.midiEndpointDisappeared(id: id)
        }
    }

    /// Reads the raw bytes of every packet in the list and delivers them to
    /// AppState on the main actor. Called from CoreMIDI's receive thread,
    /// hence nonisolated. internal (not private) so tests can pin the
    /// MIDIPacketList byte extraction without a device.
    ///
    /// Trusts no geometry the list declares: the declared packet count and
    /// per-packet lengths come from the buffer CoreMIDI handed the read
    /// callback, and a corrupt or truncated list (a count or length that
    /// overruns the allocation) is delivered as no bytes at all — dropped
    /// like an empty stream — rather than walked out of bounds. Reading past
    /// the allocation is undefined behavior (a crash or heap garbage), and a
    /// partial walk would splice junk bytes into the stream, so the whole
    /// list is dropped when any declared packet overruns.
    nonisolated func deliver(_ packetList: UnsafePointer<MIDIPacketList>, identity: SourceIdentity?) {
        // CoreMIDI never tells the read callback how large its buffer is, so
        // the only allocation size the walk can soundly bound against is the
        // guaranteed minimum: one full `MIDIPacketList` — the struct CoreMIDI
        // hands out, including its first packet slot. The walk never reads
        // past that floor, so a corrupt count or length can never walk out of
        // bounds. The trade, pinned by `MIDILinkTests`: CoreMIDI packs
        // variable-length packets contiguously from the first packet slot, so
        // a perfectly valid list — a sysex dump, or a run of small packets —
        // can declare geometry past the floor. Without the buffer's real size
        // a truncated list and a legitimate large list are indistinguishable
        // there, so a list declaring geometry past the floor drops whole,
        // corrupt or not.
        let bytes = Self.rawBytes(
            packetList: packetList,
            packetListBytes: MemoryLayout<MIDIPacketList>.stride)
        guard !bytes.isEmpty else { return }
        let id = identity?.id ?? "unknown"
        let name = identity?.name ?? "MIDI source"
        Task { @MainActor in
            self.appState.midiData(endpointID: id, endpointName: name, bytes: bytes)
        }
    }

    /// Extracts the raw bytes of every packet in `packetList`, given the
    /// size of the allocation `packetListBytes` the caller guarantees the
    /// list (and its trailing packet data) sits in. Returns `[]` when the list declares no
    /// packets, and when ANY declared packet — its header or its data —
    /// would be read outside that allocation: a corrupt `numPackets` or an
    /// oversized `length` drops the whole list rather than reading out of
    /// bounds (see `deliver`).
    nonisolated static func rawBytes(
        packetList: UnsafePointer<MIDIPacketList>,
        packetListBytes: Int
    ) -> [UInt8] {
        // The list header itself must sit fully inside the allocation:
        // every read below derives from it.
        guard packetListBytes >= MemoryLayout<MIDIPacketList>.stride else { return [] }
        let packetCount = Int(packetList.pointee.numPackets)
        guard packetCount > 0 else { return [] }
        // MIDIPacketList packets are variable-length, NOT a fixed-stride
        // array: each packet occupies only its header plus `length` data
        // bytes, and the next packet begins at &data[length] rounded up to
        // a 4-byte boundary (CoreMIDI's MIDIPacketNext rule, MIDIServices.h:
        // packets "may not be accessed as an array, since they are
        // variable-length"). Indexing with `index * MemoryLayout<MIDIPacket>.stride`
        // reads every packet after the first from the wrong offset, so walk
        // the list the way CoreMIDI documents.
        let dataOffset = MemoryLayout<MIDIPacket>.offset(of: \.data)!
        let base = UnsafeRawPointer(packetList)
        var bytes: [UInt8] = []
        // `packetOffset` is the current packet's offset from `base`, bounds-
        // checked against `packetListBytes` before ANY read. Advancing uses
        // `addingReportingOverflow` so a corrupt length cannot wrap a huge
        // offset back into range; every offset stays non-negative by
        // construction (the alignment mask runs on a checked value).
        var packetOffset = MemoryLayout<UInt32>.size
        for index in 0..<packetCount {
            // The packet's READ header fields — the `length` UInt16 ending at
            // `dataOffset` — must sit fully inside the allocation before the
            // packet is read. The bound is `dataOffset`, NOT
            // `MemoryLayout<MIDIPacket>.stride`: a variable-length packet
            // occupies its header plus `length` data bytes only, so a
            // stride-sized check would reject every packet but the first
            // (the second starts at `dataOffset + length`, far below the
            // stride) and drop the whole list.
            guard packetOffset + dataOffset <= packetListBytes,
                  let header = Self.boundPointer(base, at: packetOffset)
            else { return [] }
            // MIDIPacket = { timeStamp: UInt64, length: UInt16, data: Byte[] };
            // `length` is the last header field, immediately before `data`.
            let length = Int(header.load(fromByteOffset: dataOffset - MemoryLayout<UInt16>.stride, as: UInt16.self))
            // The packet's data must sit fully inside the allocation too —
            // an oversized length is the truncated/corrupt case.
            guard length >= 0,
                  packetOffset + dataOffset + length <= packetListBytes,
                  let data = Self.boundPointer(base, at: packetOffset + dataOffset)
            else { return [] }
            if length > 0 {
                let dataBytes = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: length)
                bytes.append(contentsOf: dataBytes)
            }
            // Advance to the next packet: &data[length], 4-byte aligned.
            // (No advance after the final packet — there is no next packet.)
            guard index < packetCount - 1 else { break }
            let advanced = packetOffset.addingReportingOverflow(dataOffset + length)
            guard !advanced.overflow else { return [] }
            packetOffset = advanced.partialValue
            packetOffset = (packetOffset + 3) & ~3
        }
        return bytes
    }

    /// A raw pointer `offset` bytes into `base`, or nil when `offset` is
    /// negative or its sum with `base`'s address is not a valid raw-pointer
    /// value — the guard keeps the walk's arithmetic free of force-unwraps.
    nonisolated private static func boundPointer(
        _ base: UnsafeRawPointer,
        at offset: Int
    ) -> UnsafeRawPointer? {
        guard offset >= 0 else { return nil }
        return UnsafeRawPointer(bitPattern: Int(bitPattern: base) + offset)
    }

    // MARK: - C callbacks (non-capturing; state arrives via refCon)

    /// Decodes the unretained `MIDILink` from a C callback's `refCon`
    /// pointer; nil when the pointer is null. The only place callback
    /// refCons are decoded into a `MIDILink`.
    private static func link(from refCon: UnsafeMutableRawPointer?) -> MIDILink? {
        guard let refCon else { return nil }
        return Unmanaged<MIDILink>.fromOpaque(refCon).takeUnretainedValue()
    }

    private static let notifyCallback: MIDINotifyProc = { _, refCon in
        guard let link = MIDILink.link(from: refCon) else { return }
        Task { @MainActor in
            link.rescan()
        }
    }

    private static let readCallback: MIDIReadProc = { packetList, refCon, srcRefCon in
        guard let link = MIDILink.link(from: refCon) else { return }
        let identity = srcRefCon.map {
            Unmanaged<SourceIdentity>.fromOpaque($0).takeUnretainedValue()
        }
        link.deliver(packetList, identity: identity)
    }
}
