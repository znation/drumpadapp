// MIDIPacketParserTests.swift — Acceptance tests for the pure byte-stream
// parser (plan part 2/5): running status, note-off as release, split
// messages across packet boundaries, sysex swallowing, and empty/status-only
// appends.

import XCTest
@testable import DrumPadCore

final class MIDIPacketParserTests: XCTestCase {
    func testRunningStatusNoteOnChannelZero() {
        let parser = MIDIPacketParser()
        // Note-on ch0 with running status: two complete messages in one append.
        let events = parser.append([0x90, 60, 100, 61, 101])
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events[0].note, 60)
        XCTAssertEqual(events[0].velocity, 100)
        XCTAssertEqual(events[1].note, 61)
        XCTAssertEqual(events[1].velocity, 101)
    }

    func testNoteOffDecodesAsVelocityZero() {
        let parser = MIDIPacketParser()
        let events = parser.append([0x80, 60, 0])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].note, 60)
        XCTAssertEqual(events[0].velocity, 0)
    }

    func testMessageSplitAcrossAppendsEmitsOnce() {
        let parser = MIDIPacketParser()
        let first = parser.append([0x91, 64])
        XCTAssertTrue(first.isEmpty, "a partial message must not emit")
        let second = parser.append([127])
        XCTAssertEqual(second.count, 1)
        XCTAssertEqual(second[0].note, 64)
        XCTAssertEqual(second[0].velocity, 127)
    }

    func testSysexBetweenNotesYieldsOnlyTheNoteEvent() {
        let parser = MIDIPacketParser()
        let events = parser.append([0xF0, 1, 2, 0xF7, 0x90, 40, 90])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].note, 40)
        XCTAssertEqual(events[0].velocity, 90)
    }

    func testTruncatedSysexResyncsOnTheNextStatusByte() {
        let parser = MIDIPacketParser()
        // A sysex opened but never terminated (stream truncated — e.g. a
        // Bluetooth MIDI dropout mid-message): the open sysex must be
        // discarded and the stream resynced on the status byte, so the
        // parser never goes permanently deaf.
        let events = parser.append([0xF0, 1, 2, 0x90, 60, 100])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].note, 60)
        XCTAssertEqual(events[0].velocity, 100)
        // Subsequent notes decode normally.
        let after = parser.append([61, 101])
        XCTAssertEqual(after.count, 1)
        XCTAssertEqual(after[0].note, 61)
    }

    func testTruncatedSysexAcrossAppendsResyncs() {
        let parser = MIDIPacketParser()
        // The truncation split across packets: the resync must work the
        // same as within one append.
        XCTAssertTrue(parser.append([0xF0, 1, 2]).isEmpty)
        let events = parser.append([0x80, 60, 0])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].note, 60)
        XCTAssertEqual(events[0].velocity, 0)
    }

    func testRealTimeBytesStaySwallowedInsideSysex() {
        let parser = MIDIPacketParser()
        // Timing clock (0xF8) may legitimately appear inside a sysex and
        // must not resync: the terminator still ends the block.
        let events = parser.append([0xF0, 1, 0xF8, 2, 0xF7, 0x90, 40, 90])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].note, 40)
        XCTAssertEqual(events[0].velocity, 90)
    }

    func testEmptyAndStatusOnlyAppendsYieldNothing() {
        let parser = MIDIPacketParser()
        XCTAssertTrue(parser.append([]).isEmpty)
        XCTAssertTrue(parser.append([0x90]).isEmpty)
        XCTAssertTrue(parser.append([]).isEmpty)
    }

    func testVelocityZeroNoteOnPassesThroughAsRelease() {
        let parser = MIDIPacketParser()
        let events = parser.append([0x92, 36, 0])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].note, 36)
        XCTAssertEqual(events[0].velocity, 0)
    }

    func testOtherStatusByteResetsRunningStatus() {
        let parser = MIDIPacketParser()
        // A program change (0xC0) must reset running status: the data bytes
        // after it are not a note message.
        let events = parser.append([0x90, 60, 100, 0xC0, 5, 7])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].note, 60)
        // After the reset, a fresh status byte works again.
        let after = parser.append([0x91, 70, 80])
        XCTAssertEqual(after.count, 1)
        XCTAssertEqual(after[0].note, 70)
    }

    func testSystemRealTimeBytesAreIgnoredMidMessage() {
        let parser = MIDIPacketParser()
        // A timing-clock byte (0xF8) inside and between messages must not
        // reset running status or drop the partial note.
        let events = parser.append([0x90, 60, 100, 0xF8, 61, 101, 0xFC])
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events[0].note, 60)
        XCTAssertEqual(events[1].note, 61)
        XCTAssertEqual(events[1].velocity, 101)
        // A split message survives a clock byte between its halves.
        let first = parser.append([0x91, 64, 0xF8])
        XCTAssertTrue(first.isEmpty)
        let second = parser.append([127])
        XCTAssertEqual(second.count, 1)
        XCTAssertEqual(second[0].note, 64)
        XCTAssertEqual(second[0].velocity, 127)
    }

    func testNoteOffWithNonzeroSecondByteIsStillRelease() {
        let parser = MIDIPacketParser()
        // Some controllers send a nonzero release velocity; note-offs must
        // still decode as velocity-0 releases.
        let events = parser.append([0x80, 60, 64])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].note, 60)
        XCTAssertEqual(events[0].velocity, 0)
    }

    func testHighBitByteAsVelocityDiscardsPartialAndEmitsNothing() {
        let parser = MIDIPacketParser()
        // MIDI 1.0 structure: every byte with the high bit set (128-255) is
        // a status byte, so only 7-bit bytes (0-127) can ever be buffered as
        // note/velocity data — an out-of-range data byte is structurally
        // impossible. A high bit byte where velocity was expected (200 =
        // 0xC8, program change) is handled as a status byte: it discards the
        // partial note message and emits no PadEvent.
        let events = parser.append([0x90, 60, 200])
        XCTAssertEqual(events.count, 0, "a high-bit byte mid-message must emit no PadEvent")
        // The partial message was discarded: running status is gone, so a
        // trailing data byte emits nothing on its own.
        XCTAssertTrue(parser.append([70]).isEmpty)
        // A fresh note message decodes normally afterward.
        let after = parser.append([0x91, 71, 72])
        XCTAssertEqual(after.count, 1)
        XCTAssertEqual(after[0].note, 71)
        XCTAssertEqual(after[0].velocity, 72)
    }

    func testHighBitByteInNoteSlotEmitsNothing() {
        let parser = MIDIPacketParser()
        // Same structural fact in the note slot: 200 (0xC8) is a status
        // byte, not note data — the second 7-bit byte arrives with no
        // running status, so nothing is emitted.
        let events = parser.append([0x90, 200, 100])
        XCTAssertEqual(events.count, 0, "a high-bit byte in the note slot must emit no PadEvent")
    }
}
