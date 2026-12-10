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
/// `RemapStore`/`MicCapture`. `MIDILinkBackend.live` wraps the real
/// `MIDIClientCreate`/`MIDIInputPortCreate`/`MIDIClientDispose`.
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

    /// The real CoreMIDI calls.
    static let live = MIDILinkBackend(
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
        disposeClient: { MIDIClientDispose($0) }
    )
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
    private var connections: [String: (endpoint: MIDIEndpointRef, identity: SourceIdentity)] = [:]

    init(appState: AppState, backend: MIDILinkBackend = .live) {
        self.appState = appState
        self.backend = backend
    }

    /// Creates the CoreMIDI client and input port and connects all current
    /// sources. Idempotent; failures leave the link inert (the app still
    /// runs — the dot simply stays disconnected).
    func start() {
        guard client == 0 else { return }
        let (clientStatus, newClient) = backend.createClient(
            Self.notifyCallback, Unmanaged.passUnretained(self).toOpaque())
        guard clientStatus == noErr else { return }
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
        let count = MIDIGetNumberOfSources()
        var seen: Set<String> = []
        for index in 0..<count {
            let endpoint = MIDIGetSource(index)
            guard let id = stringProperty(endpoint, kMIDIPropertyUniqueID),
                  let name = stringProperty(endpoint, kMIDIPropertyName) else { continue }
            seen.insert(id)
            guard connections[id] == nil else { continue }
            let identity = SourceIdentity(id: id, name: name)
            let status = MIDIPortConnectSource(port, endpoint,
                                               Unmanaged.passUnretained(identity).toOpaque())
            guard status == noErr else { continue }
            connections[id] = (endpoint, identity)
            appState.midiEndpointAppeared(id: id, name: name)
        }
        for (id, connection) in connections where !seen.contains(id) {
            MIDIPortDisconnectSource(port, connection.endpoint)
            connections.removeValue(forKey: id)
            appState.midiEndpointDisappeared(id: id)
        }
    }

    /// Reads the raw bytes of every packet in the list and delivers them to
    /// AppState on the main actor. Called from CoreMIDI's receive thread,
    /// hence nonisolated. internal (not private) so tests can pin the
    /// MIDIPacketList byte extraction without a device.
    nonisolated func deliver(_ packetList: UnsafePointer<MIDIPacketList>, identity: SourceIdentity?) {
        var bytes: [UInt8] = []
        let packetCount = Int(packetList.pointee.numPackets)
        if packetCount > 0 {
            // MIDIPacketList packets are variable-length, NOT a fixed-stride
            // array: each packet occupies only its header plus `length` data
            // bytes, and the next packet begins at &data[length] rounded up to
            // a 4-byte boundary (CoreMIDI's MIDIPacketNext rule, MIDIServices.h:
            // packets "may not be accessed as an array, since they are
            // variable-length"). Indexing with `index * MemoryLayout<MIDIPacket>.stride`
            // reads every packet after the first from the wrong offset, so walk
            // the list the way CoreMIDI documents.
            let dataOffset = MemoryLayout<MIDIPacket>.offset(of: \.data)!
            var packet = UnsafeRawPointer(packetList)
                .advanced(by: MemoryLayout<UInt32>.size)
                .assumingMemoryBound(to: MIDIPacket.self)
            for index in 0..<packetCount {
                let length = Int(packet.pointee.length)
                if length > 0 {
                    // MIDIPacket = { timeStamp: UInt64, length: UInt16, data: Byte[] };
                    // data begins at `dataOffset` into the packet.
                    let dataPtr = UnsafeRawPointer(packet)
                        .advanced(by: dataOffset)
                        .assumingMemoryBound(to: UInt8.self)
                    bytes.append(contentsOf: UnsafeBufferPointer(start: dataPtr, count: length))
                }
                // Advance to the next packet: &data[length], 4-byte aligned.
                // (Skip the advance after the final packet — there is no
                // next packet to bind.)
                guard index < packetCount - 1 else { break }
                let next = (Int(bitPattern: packet) + dataOffset + length + 3) & ~3
                packet = UnsafeRawPointer(bitPattern: next)!
                    .assumingMemoryBound(to: MIDIPacket.self)
            }
        }
        guard !bytes.isEmpty else { return }
        let id = identity?.id ?? "unknown"
        let name = identity?.name ?? "MIDI source"
        Task { @MainActor in
            self.appState.midiData(endpointID: id, endpointName: name, bytes: bytes)
        }
    }

    private func stringProperty(_ object: MIDIObjectRef, _ property: CFString) -> String? {
        var value: Unmanaged<CFString>?
        let status = MIDIObjectGetStringProperty(object, property, &value)
        guard status == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    // MARK: - C callbacks (non-capturing; state arrives via refCon)

    private static let notifyCallback: MIDINotifyProc = { _, refCon in
        guard let refCon else { return }
        let link = Unmanaged<MIDILink>.fromOpaque(refCon).takeUnretainedValue()
        Task { @MainActor in
            link.rescan()
        }
    }

    private static let readCallback: MIDIReadProc = { packetList, refCon, srcRefCon in
        guard let refCon else { return }
        let link = Unmanaged<MIDILink>.fromOpaque(refCon).takeUnretainedValue()
        let identity = srcRefCon.map {
            Unmanaged<SourceIdentity>.fromOpaque($0).takeUnretainedValue()
        }
        link.deliver(packetList, identity: identity)
    }
}
