// VoicePoolTestSupport.swift — The standard VoicePool fixture shared by the
// DrumPadCore test files that build pools (moved here from the identical
// private makePool() helpers of VoicePoolTests and RecordingSessionTests).

import Foundation
@testable import DrumPadCore

/// The standard VoicePool fixture: 48 kHz with the default kit assignment —
/// pads 0–15 mapped to `KitSound.allCases` in declaration order, the same
/// mapping `KitAssignment.defaultKit` builds and `PadSessionTestSupport`
/// uses for its PadSession fixtures. Tests that need a different sample rate
/// or a mutated assignment build the pool inline instead.
func makeDefaultKitPool() throws -> VoicePool {
    try VoicePool(sampleRate: 48000.0, kitAssignment: KitAssignment.defaultKit.mapping)
}
