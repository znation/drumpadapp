// MIDILinkTests.swift — Pins MIDILink.deliver's MIDIPacketList byte
// extraction and its source-identity routing. The list is built with
// CoreMIDI's own MIDIPacketListInit / MIDIPacketListAdd (the real struct
// layout), so a wrong offset or stride in deliver's pointer arithmetic shows
// up as bytes that never reach AppState. The identity tests pin that a
// non-nil SourceIdentity's id/name reach the seam (readCallback passes one
// per connected source) and that nil falls back to the "unknown" /
// "MIDI source" defaults. Delivery lands on the main actor via a Task, so
// each test awaits the observable effect through a Combine sink.

import Combine
import CoreMIDI
import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class MIDILinkTests: XCTestCase {
    /// Builds a real MIDIPacketList whose packets carry the given messages.
    /// Returns the raw buffer; the caller must deallocate it.
    private func makePacketList(_ messages: [[UInt8]]) -> UnsafeMutableRawPointer {
        let count = max(messages.count, 1)
        let size = MemoryLayout<MIDIPacketList>.stride
            + (count - 1) * MemoryLayout<MIDIPacket>.stride
        let buffer = UnsafeMutableRawPointer.allocate(
            byteCount: size, alignment: MemoryLayout<MIDIPacketList>.alignment)
        buffer.initializeMemory(as: UInt8.self, repeating: 0, count: size)
        let list = buffer.assumingMemoryBound(to: MIDIPacketList.self)
        var packet = MIDIPacketListInit(list)
        for message in messages {
            packet = message.withUnsafeBufferPointer { pointer in
                MIDIPacketListAdd(list, size, packet, 0,
                                  message.count, pointer.baseAddress!)
            }
        }
        if messages.isEmpty {
            list.pointee.numPackets = 0
        }
        return buffer
    }

    /// Builds one note-on message per note (channel 0, velocity 100).
    private func noteOnBytes(_ notes: [Int]) -> [UInt8] {
        notes.flatMap { [0x90, UInt8($0), 100] }
    }

    /// Awaits the first value from `publisher` that satisfies `matches`,
    /// then cancels the subscription. Both await helpers below share this
    /// continuation-and-cancel scaffolding.
    private func awaitFirst<P: Publisher>(
        _ publisher: P,
        _ matches: @escaping (P.Output) -> Bool
    ) async where P.Failure == Never {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var cancellable: AnyCancellable?
            cancellable = publisher
                .dropFirst()
                .sink { value in
                    guard matches(value) else { return }
                    cancellable?.cancel()
                    continuation.resume()
                }
        }
    }

    /// Awaits the first `connectionStatus` change away from `.disconnected`.
    private func awaitStatus(_ state: AppState) async {
        await awaitFirst(state.$connectionStatus) { $0 != .disconnected }
    }

    /// Awaits the first `flashingPads` value that is non-empty.
    private func awaitFlash(_ state: AppState) async {
        await awaitFirst(state.$flashingPads) { !$0.isEmpty }
    }

    func testDeliverExtractsSinglePacketBytesIntoMidiData() async throws {
        let state = try makeState(clock: Clock())
        let link = MIDILink(appState: state)
        XCTAssertEqual(state.connectionStatus, .disconnected)
        // 16 note-ons in one packet (48 bytes): extraction that drops or
        // misaligns any byte cannot complete discovery and auto-map.
        let buffer = makePacketList([noteOnBytes(Array(1...16))])
        defer { buffer.deallocate() }
        link.deliver(buffer.assumingMemoryBound(to: MIDIPacketList.self), identity: nil)
        await awaitStatus(state)
        XCTAssertTrue(state.isMapped)
        // A second delivery striking note 1 (the smallest distinct note)
        // flashes its mapped pad 0 — proving the first stream's mapping took.
        let strike = makePacketList([noteOnBytes([1])])
        defer { strike.deallocate() }
        link.deliver(strike.assumingMemoryBound(to: MIDIPacketList.self), identity: nil)
        await awaitFlash(state)
        XCTAssertTrue(state.flashingPads.contains(0))
    }

    func testDeliverConcatenatesMultiplePacketsInOrder() async throws {
        let state = try makeState(clock: Clock())
        let link = MIDILink(appState: state)
        // 16 note-ons split across three packets; only the concatenation in
        // packet order forms the full 16-note discovery stream.
        let notes = Array(1...16)
        let buffer = makePacketList([
            noteOnBytes(Array(notes[0..<5])),
            noteOnBytes(Array(notes[5..<11])),
            noteOnBytes(Array(notes[11..<16])),
        ])
        defer { buffer.deallocate() }
        link.deliver(buffer.assumingMemoryBound(to: MIDIPacketList.self), identity: nil)
        await awaitStatus(state)
        XCTAssertTrue(state.isMapped)
        // note 16 → pad 15 (ascending order across the concatenated packets):
        // striking it after mapping flashes the last pad.
        let strike = makePacketList([noteOnBytes([16])])
        defer { strike.deallocate() }
        link.deliver(strike.assumingMemoryBound(to: MIDIPacketList.self), identity: nil)
        await awaitFlash(state)
        XCTAssertTrue(state.flashingPads.contains(15))
    }

    func testDeliverWalksVariableLengthPacketsInOrder() async throws {
        let state = try makeState(clock: Clock())
        let link = MIDILink(appState: state)
        // A genuine TWO-packet list: MIDIPacketListAdd starts a new packet for
        // data following a sysex terminator, and CoreMIDI packs packets
        // variable-length — the next packet begins at &data[length] rounded up
        // to 4 bytes, NOT at a fixed MIDIPacket stride (MIDIServices.h: packets
        // "may not be accessed as an array, since they are variable-length").
        // deliver must walk the list with that MIDIPacketNext rule; fixed-stride
        // indexing reads the second packet from the wrong offset, so the stream
        // loses notes 9...16 and discovery never completes. The stray 0xF7
        // produces no PadEvent (the parser ignores a terminator with no open
        // sysex), so the 16 note-ons still form one discovery stream.
        let buffer = makePacketList([noteOnBytes(Array(1...8)), [0xF7], noteOnBytes(Array(9...16))])
        defer { buffer.deallocate() }
        XCTAssertEqual(
            buffer.assumingMemoryBound(to: MIDIPacketList.self).pointee.numPackets, 2,
            "precondition: CoreMIDI must build a two-packet list for this test to mean anything")
        link.deliver(buffer.assumingMemoryBound(to: MIDIPacketList.self), identity: nil)
        await awaitStatus(state)
        // All 16 distinct notes arrived across both packets, so auto-map completed.
        XCTAssertTrue(state.isMapped)
        // note 16 lives in the SECOND packet: it maps to pad 15, and striking
        // it after mapping flashes that pad.
        let strike = makePacketList([noteOnBytes([16])])
        defer { strike.deallocate() }
        link.deliver(strike.assumingMemoryBound(to: MIDIPacketList.self), identity: nil)
        await awaitFlash(state)
        XCTAssertTrue(state.flashingPads.contains(15))
    }

    /// A non-nil identity's id and name must reach AppState: the name
    /// names the connected controller (the grown-ups sheet's Connection row),
    /// and the id registers the endpoint — removing that id afterwards
    /// severs the stream and the status drops back to disconnected. A bug
    /// that dropped the identity (always "unknown"/"MIDI source") would
    /// leave the endpoint registered under "unknown", so the disappearance
    /// of "pad-abc" would not reconnect-status-flip and this test fails.
    func testDeliverWithIdentityRoutesIdAndNameToAppState() async throws {
        let state = try makeState(clock: Clock())
        let link = MIDILink(appState: state)
        let identity = SourceIdentity(id: "pad-abc", name: "SMC-PAD Mini")
        let buffer = makePacketList([noteOnBytes(Array(1...16))])
        defer { buffer.deallocate() }
        link.deliver(buffer.assumingMemoryBound(to: MIDIPacketList.self), identity: identity)
        await awaitStatus(state)
        // The identity's name — not the "MIDI source" default — is the
        // endpoint name the session registered.
        XCTAssertEqual(state.connectedControllerName, "SMC-PAD Mini")
        // The identity's id is the endpoint id the stream registered under:
        // removing it empties the registry, flipping status back to
        // disconnected. (If deliver had ignored the identity's id, the
        // endpoint would sit under "unknown" and this removal would be a
        // no-op, leaving the status connected.)
        state.midiEndpointDisappeared(id: "pad-abc")
        XCTAssertEqual(state.connectionStatus, .disconnected)
    }

    /// A nil identity — what CoreMIDI's read callback passes when a source
    /// connection carries no refCon — falls back to the documented defaults:
    /// endpoint id "unknown", endpoint name "MIDI source".
    func testDeliverWithNilIdentityUsesDefaultSourceName() async throws {
        let state = try makeState(clock: Clock())
        let link = MIDILink(appState: state)
        let buffer = makePacketList([noteOnBytes(Array(1...16))])
        defer { buffer.deallocate() }
        link.deliver(buffer.assumingMemoryBound(to: MIDIPacketList.self), identity: nil)
        await awaitStatus(state)
        XCTAssertEqual(state.connectedControllerName, "MIDI source")
    }

    func testDeliverEmptyPacketListReachesNoSeam() async throws {
        let state = try makeState(clock: Clock())
        let link = MIDILink(appState: state)
        let buffer = makePacketList([])
        defer { buffer.deallocate() }
        link.deliver(buffer.assumingMemoryBound(to: MIDIPacketList.self), identity: nil)
        // deliver returns early on an empty byte stream: no seam fires, so
        // give the (non-)delivery one main-actor turn and assert silence.
        await Task.yield()
        await Task.yield()
        XCTAssertEqual(state.connectionStatus, .disconnected)
        XCTAssertFalse(state.isMapped)
    }

    /// A packet whose declared data span runs past the allocation the list
    /// was handed must drop the whole list rather than read those bytes out
    /// of bounds: `deliver` bounds-checks every packet's data span (through
    /// the allocation `MIDIPacketList`'s own size) before copying any of it.
    /// The old walk trusted the declared length and copied `length` bytes
    /// from a pointer past the allocation — undefined behavior on a corrupt
    /// count/length the read callback was handed.
    func testRawBytesDropsListWhenAPacketLengthOverrunsTheAllocation() {
        let buffer = makePacketList([noteOnBytes([1, 2, 3])])
        defer { buffer.deallocate() }
        let list = buffer.assumingMemoryBound(to: MIDIPacketList.self)
        // Corrupt the single packet's declared length far beyond the
        // allocation: the packet holds one 3-byte message (velocity 100).
        list.pointee.numPackets = 1
        let dataOffset = MemoryLayout<MIDIPacket>.offset(of: \MIDIPacket.data)!
        UnsafeMutableRawPointer(mutating: UnsafeRawPointer(list))
            .advanced(by: MemoryLayout<UInt32>.size + dataOffset - MemoryLayout<UInt16>.size)
            .assumingMemoryBound(to: UInt16.self).pointee = 65_535
        XCTAssertEqual(
            MIDILink.rawBytes(packetList: list, packetListBytes: MemoryLayout<MIDIPacketList>.stride),
            [], "an overrunning length must drop the whole list")
        // The same list with its length repaired delivers the bytes.
        UnsafeMutableRawPointer(mutating: UnsafeRawPointer(list))
            .advanced(by: MemoryLayout<UInt32>.size + dataOffset - MemoryLayout<UInt16>.stride)
            .assumingMemoryBound(to: UInt16.self).pointee = 3
        XCTAssertEqual(
            MIDILink.rawBytes(packetList: list, packetListBytes: MemoryLayout<MIDIPacketList>.stride),
            [0x90, 1, 100],
            "the repaired list must still extract its packet bytes")
    }

    /// CoreMIDI packs variable-length packets contiguously from the list's
    /// first packet slot, so a perfectly valid list can declare geometry past
    /// the one-header allocation floor `deliver` bounds against — CoreMIDI
    /// never discloses the callback buffer's real size, and past the floor a
    /// truncated list and a legitimate large list are indistinguishable.
    /// The whole list therefore drops, like the corrupt-length case. This
    /// list is built by CoreMIDI's own `MIDIPacketListAdd`: a 250-byte sysex
    /// packet plus a 3-byte note — the second packet lands at offset 264 and
    /// its data ends at byte 277, past the 272-byte floor but inside the
    /// full allocation `makePacketList` made (stride + one packet stride).
    func testRawBytesDropsListWhoseDeclaredGeometryCrossesTheAllocationFloor() {
        let sysex: [UInt8] = [0xF0] + [UInt8](repeating: 0x07, count: 248) + [0xF7]
        let buffer = makePacketList([sysex, [0x90, 1, 100]])
        defer { buffer.deallocate() }
        let list = buffer.assumingMemoryBound(to: MIDIPacketList.self)
        XCTAssertEqual(
            list.pointee.numPackets, 2,
            "precondition: CoreMIDI must build a two-packet list for this test to mean anything")
        XCTAssertEqual(
            MIDILink.rawBytes(packetList: list, packetListBytes: MemoryLayout<MIDIPacketList>.stride),
            [], "declared geometry past the guaranteed allocation drops the whole list, valid or not")
    }

    /// The walk's first bound: the list header itself must sit fully inside
    /// the allocation — every read below derives from it. An allocation one
    /// byte short of `MemoryLayout<MIDIPacketList>.stride` drops the list
    /// before any read, even though the very same buffer at full size
    /// extracts its packet's bytes: the drop is the size bound, not the
    /// content.
    func testRawBytesDropsListWhenAllocationIsSmallerThanTheHeader() {
        let buffer = makePacketList([noteOnBytes([1])])
        defer { buffer.deallocate() }
        let list = buffer.assumingMemoryBound(to: MIDIPacketList.self)
        let stride = MemoryLayout<MIDIPacketList>.stride
        XCTAssertEqual(
            MIDILink.rawBytes(packetList: list, packetListBytes: stride - 1),
            [], "an allocation that cannot hold the header drops the list")
        XCTAssertEqual(
            MIDILink.rawBytes(packetList: list, packetListBytes: stride),
            [0x90, 1, 100],
            "the same buffer at full size extracts its packet bytes")
    }

    /// The declared-count bound: a `numPackets` the allocation cannot hold
    /// drops the WHOLE list — including its one valid packet — rather than
    /// walking a packet header past the allocation or splicing junk bytes
    /// into the stream. The corrupted count is repaired to the true one and
    /// the bytes extract, proving the count was the only difference.
    func testRawBytesDropsWholeListWhenDeclaredPacketCountOverrunsTheAllocation() {
        let buffer = makePacketList([noteOnBytes([1])])
        defer { buffer.deallocate() }
        let list = buffer.assumingMemoryBound(to: MIDIPacketList.self)
        let stride = MemoryLayout<MIDIPacketList>.stride
        // 200 declared packets cannot fit the one-header allocation: the
        // walk's per-packet header bound (offset + data offset within the
        // allocation) fails before any read leaves the buffer.
        list.pointee.numPackets = 200
        XCTAssertEqual(
            MIDILink.rawBytes(packetList: list, packetListBytes: stride),
            [], "a count the allocation cannot hold drops the whole list")
        list.pointee.numPackets = 1
        XCTAssertEqual(
            MIDILink.rawBytes(packetList: list, packetListBytes: stride),
            [0x90, 1, 100],
            "the repaired count must still extract its packet bytes")
    }
}
