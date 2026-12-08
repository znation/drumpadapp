import XCTest
@testable import DrumPadCore

final class SynthKitTests: XCTestCase {
    let sampleRates: [Double] = [44100, 48000]

    func testKitSoundCount() {
        XCTAssertEqual(KitSound.allCases.count, 16)
    }

    func testKitSoundNamesDistinct() {
        let names = KitSound.allCases.map { $0.name }
        XCTAssertEqual(Set(names).count, 16, "All 16 names must be distinct")
    }

    func testRenderSampleCount() {
        for sound in KitSound.allCases {
            for sr in sampleRates {
                let buffer = SynthKit.render(sound, sampleRate: sr)
                let expected = Int(sound.duration * sr)
                // Allow ±1 sample tolerance
                XCTAssertTrue(
                    abs(buffer.count - expected) <= 1,
                    "\(sound.name) at \(sr) Hz: expected \(expected) samples (±1), got \(buffer.count)"
                )
            }
        }
    }

    func testRenderAllFinite() {
        for sound in KitSound.allCases {
            for sr in sampleRates {
                let buffer = SynthKit.render(sound, sampleRate: sr)
                for (i, sample) in buffer.enumerated() {
                    XCTAssertTrue(sample.isFinite, "\(sound.name) at \(sr) Hz: sample \(i) is not finite")
                }
            }
        }
    }

    func testRenderWithinRange() {
        for sound in KitSound.allCases {
            for sr in sampleRates {
                let buffer = SynthKit.render(sound, sampleRate: sr)
                for (i, sample) in buffer.enumerated() {
                    XCTAssertTrue(
                        sample >= -1.0 && sample <= 1.0,
                        "\(sound.name) at \(sr) Hz: sample \(i) = \(sample) out of range [-1, 1]"
                    )
                }
            }
        }
    }

    func testKitSoundDisplayNames() {
        // The display names are the kit's user-facing contract (pad labels).
        let expected: [(KitSound, String)] = [
            (.kick, "Kick"), (.snare, "Snare"), (.closedHat, "Closed Hat"),
            (.openHat, "Open Hat"), (.clap, "Clap"), (.tomLow, "Tom Low"),
            (.tomHigh, "Tom High"), (.rim, "Rim"), (.xylophone, "Xylophone"),
            (.bubblePop, "Bubble Pop"), (.laser, "Laser"), (.shaker, "Shaker"),
            (.toyPiano, "Toy Piano"), (.marimba, "Marimba"), (.thunder, "Thunder"),
            (.animalBlip, "Animal Blip"),
        ]
        XCTAssertEqual(expected.count, KitSound.allCases.count)
        for (sound, name) in expected {
            XCTAssertEqual(sound.name, name)
        }
    }

    func testRenderFadeOutEndsAtExactlyZero() {
        // applyFadeOut's contract: the final sample is exactly 0.
        for sound in KitSound.allCases {
            for sr in sampleRates {
                let buffer = SynthKit.render(sound, sampleRate: sr)
                guard !buffer.isEmpty else { continue }
                XCTAssertEqual(
                    buffer[buffer.count - 1], 0.0,
                    "\(sound.name) at \(sr) Hz: last sample = \(buffer[buffer.count - 1]), expected exactly 0"
                )
            }
        }
    }

    func testRenderFadeOut() {
        for sound in KitSound.allCases {
            for sr in sampleRates {
                let buffer = SynthKit.render(sound, sampleRate: sr)
                guard !buffer.isEmpty else { continue }
                // Check last 5 ms ramp to |sample| ≤ 0.01
                let fadeSamples = Int(0.005 * sr)
                let startFade = max(0, buffer.count - fadeSamples)
                let fadeLength = buffer.count - startFade
                // Check the last 10% of the fade region (where envelope should be very small)
                let checkStart = startFade + Int(Double(fadeLength) * 0.9)
                for i in checkStart..<buffer.count {
                    let sample = buffer[i]
                    XCTAssertTrue(
                        abs(sample) <= 0.01,
                        "\(sound.name) at \(sr) Hz: fade-out sample \(i) = \(sample) exceeds 0.01"
                    )
                }
            }
        }
    }

    func testRenderPeakAudible() {
        for sound in KitSound.allCases {
            for sr in sampleRates {
                let buffer = SynthKit.render(sound, sampleRate: sr)
                let peak = buffer.map { abs($0) }.max() ?? 0
                XCTAssertTrue(
                    peak >= 0.5,
                    "\(sound.name) at \(sr) Hz: peak = \(peak) < 0.5 (not audible)"
                )
            }
        }
    }

    func testKickDominantFrequency() {
        // Kick at 48 kHz: dominant frequency of first 20 ms < 130 Hz
        let sr = 48000.0
        let buffer = SynthKit.render(.kick, sampleRate: sr)
        let first20ms = Int(0.02 * sr)
        guard first20ms < buffer.count else {
            XCTFail("Kick buffer too short for 20 ms analysis")
            return
        }

        // Zero-crossing count to estimate frequency
        // Skip the first 5 ms (click transient) to analyze the tonal part
        let skipSamples = Int(0.005 * sr)
        let analysisStart = min(skipSamples, first20ms)
        var crossings = 0
        for i in (analysisStart + 1)..<first20ms {
            if (buffer[i] >= 0 && buffer[i-1] < 0) || (buffer[i] < 0 && buffer[i-1] >= 0) {
                crossings += 1
            }
        }
        let analysisDuration = Double(first20ms - analysisStart) / sr
        let estimatedFreq = Double(crossings) / (2.0 * analysisDuration)

        XCTAssertLessThan(
            estimatedFreq,
            130.0,
            "Kick dominant frequency \(estimatedFreq) Hz >= 130 Hz"
        )

        // Kick must contain at least one sample with |sample| >= 0.9 (click transient)
        let hasLoudSample = buffer.contains { abs($0) >= 0.9 }
        XCTAssertTrue(hasLoudSample, "Kick has no sample with |sample| >= 0.9 (missing click transient)")
    }

    func testRenderDeterminism() {
        for sound in KitSound.allCases {
            for sr in sampleRates {
                let buffer1 = SynthKit.render(sound, sampleRate: sr)
                let buffer2 = SynthKit.render(sound, sampleRate: sr)
                XCTAssertEqual(buffer1.count, buffer2.count, "\(sound.name) at \(sr) Hz: buffer lengths differ")
                for i in 0..<buffer1.count {
                    XCTAssertEqual(
                        buffer1[i],
                        buffer2[i],
                        accuracy: 0.0,
                        "\(sound.name) at \(sr) Hz: sample \(i) differs between renders"
                    )
                }
            }
        }
    }
}
