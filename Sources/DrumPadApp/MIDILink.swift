// MIDILink.swift — The only file in the repo that imports CoreMIDI: a thin
// glue layer that receives packets from every MIDI source and forwards the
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

/// Bridges CoreMIDI to `AppState`. `start()` creates the client and input
/// port, connects every current MIDI source, and installs the client
/// notification callback that rescans on topology changes (endpoint
/// appearance/removal flips the connection dot through AppState).
@MainActor
final class MIDILink {
    private let appState: AppState
    private var client: MIDIClientRef = 0
    private var port: MIDIPortRef = 0
    private var connections: [String: (endpoint: MIDIEndpointRef, identity: SourceIdentity)] = [:]

    init(appState: AppState) {
        self.appState = appState
    }

    /// Creates the CoreMIDI client and input port and connects all current
    /// sources. Idempotent; failures leave the link inert (the app still
    /// runs — the dot simply stays disconnected).
    func start() {
        guard client == 0 else { return }
        var newClient: MIDIClientRef = 0
        let clientStatus = MIDIClientCreate("DrumPad" as CFString, Self.notifyCallback,
                                            Unmanaged.passUnretained(self).toOpaque(), &newClient)
        guard clientStatus == noErr else { return }
        client = newClient
        var newPort: MIDIPortRef = 0
        let portStatus = MIDIInputPortCreate(client, "DrumPad input" as CFString,
                                             Self.readCallback,
                                             Unmanaged.passUnretained(self).toOpaque(), &newPort)
        guard portStatus == noErr else { return }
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
            // MIDIPacketList = { numPackets: UInt32, packets: MIDIPacket[] };
            // packets begin 4 bytes in.
            let packets = UnsafeRawPointer(packetList)
                .advanced(by: MemoryLayout<UInt32>.size)
                .assumingMemoryBound(to: MIDIPacket.self)
            for index in 0..<packetCount {
                let packet = packets[index]
                let length = Int(packet.length)
                guard length > 0 else { continue }
                // MIDIPacket = { timeStamp: UInt32, length: UInt16, data: Byte[] };
                // data begins 6 bytes in (offset of `length` + its size).
                let dataPtr = UnsafeRawPointer(packetList)
                    .advanced(by: MemoryLayout<UInt32>.size + index * MemoryLayout<MIDIPacket>.stride
                        + MemoryLayout<MIDIPacket>.offset(of: \.length)! + MemoryLayout<UInt16>.size)
                    .assumingMemoryBound(to: UInt8.self)
                bytes.append(contentsOf: UnsafeBufferPointer(start: dataPtr, count: length))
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
