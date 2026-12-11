// MIDIPacketParser.swift — Pure stateful MIDI byte-stream decoding.
// No CoreMIDI import: the app's CoreMIDI glue forwards raw packet bytes
// here, and the decoded `PadEvent`s go to `PadSession`. Channel- and
// note-range-agnostic by design — auto-map owns selection.

/// Stateful decoder for raw MIDI 1.0 byte streams.
///
/// Decodes running-status note-on (0x9n) and note-off (0x8n) messages of
/// any channel into `PadEvent`s. Partial messages are buffered across
/// `append(_:)` calls, so a message split across packet boundaries emits
/// exactly once, on completion. Sysex (0xF0/0xF7) is swallowed whole, and
/// any other status byte (program change, cable events) resets the
/// running status and produces no events; system real-time bytes
/// (0xF8…0xFE) are ignored wherever they appear. A sysex left open by a
/// truncated stream (no 0xF7 before a status byte that is neither a
/// terminator nor real-time — impossible inside a valid sysex, whose data
/// bytes are 7-bit) is discarded and the stream resyncs on that byte, so
/// one glitch can never make the parser permanently deaf. Velocity-0 note-ons pass through
/// unchanged as velocity-0 `PadEvent`s (releases); `PadMapper.note`
/// already ignores them.
public final class MIDIPacketParser {
    public init() {}

    /// Running status byte for note messages (0x8n note-off, 0x9n
    /// note-on); nil when no running status is active.
    private var runningStatus: UInt8?

    /// Data bytes collected so far for the in-progress note message.
    private var pendingData: [UInt8] = []

    /// Whether a sysex (0xF0) is currently open; bytes until the
    /// terminator (0xF7) are swallowed.
    private var inSysex = false

    /// Appends raw MIDI bytes and returns the `PadEvent`s completed by
    /// them. Call once per received packet; the parser keeps whatever
    /// state a partial message leaves behind.
    public func append(_ bytes: [UInt8]) -> [PadEvent] {
        var events: [PadEvent] = []
        for byte in bytes {
            if inSysex {
                // Swallow everything up to and including the terminator.
                if byte == 0xF7 {
                    inSysex = false
                    continue
                }
                if byte >= 0x80 && !(0xF8...0xFE).contains(byte) {
                    // A status byte that is neither a terminator nor system
                    // real-time cannot appear in a valid sysex (data bytes
                    // are 7-bit): the open sysex was truncated (e.g. a
                    // Bluetooth MIDI dropout mid-message). Discard it and
                    // fall through to the status handling below, which
                    // resyncs on this byte instead of swallowing the rest
                    // of the stream forever.
                    inSysex = false
                } else {
                    continue
                }
            }
            if byte & 0x80 != 0 {
                // Status byte.
                switch byte {
                case 0x80...0x8F, 0x90...0x9F:
                    // Note message: start (or restart) a message with this
                    // status; it also becomes the running status.
                    runningStatus = byte
                    pendingData = []
                case 0xF8...0xFE:
                    // System real-time (timing clock, active sensing, …):
                    // may appear inside any message and never affects
                    // running status or a partial note message — ignored.
                    continue
                case 0xF0:
                    // Sysex start: reset running status and swallow until
                    // the terminator.
                    runningStatus = nil
                    pendingData = []
                    inSysex = true
                default:
                    // Any other status byte (program change, cable
                    // events, stray 0xF7): reset running status, produce
                    // no events.
                    runningStatus = nil
                    pendingData = []
                }
                continue
            }
            // Data byte: only meaningful while a note message is open.
            guard let status = runningStatus else { continue }
            pendingData.append(byte)
            if pendingData.count == 2 {
                let note = Int(pendingData[0])
                let velocity = (status & 0xF0) == 0x90
                    ? Int(pendingData[1])   // note-on: keep velocity (0 = release)
                    : 0                     // note-off: always a release
                // MIDI 1.0 contract: note and velocity are both 7-bit (0-127).
                // A byte with the high bit set (128-255) is a status byte and
                // cannot appear as data; reject the event to enforce the MIDI
                // boundary at the parser entry point.
                guard MIDINote.isValid(note), velocity <= 127 else {
                    pendingData = []
                    continue
                }
                events.append(PadEvent(note: note, velocity: velocity))
                pendingData = []
            }
        }
        return events
    }
}
