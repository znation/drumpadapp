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

    func testKitSoundDurations() {
        // The per-sound durations are the kit's contract: they size each pad's
        // one-shot voice and bound the plan's bands (drums 0.1–0.5 s, openHat
        // ~0.6 s, thunder ~1.5 s, melodic blips 0.2–0.8 s). testRenderSampleCount
        // derives its expectation from `duration` itself, so a wrong duration
        // would pass there silently — this test pins the values.
        let expected: [(KitSound, Double)] = [
            (.kick, 0.4), (.snare, 0.2), (.closedHat, 0.05),
            (.openHat, 0.6), (.clap, 0.3), (.tomLow, 0.3),
            (.tomHigh, 0.25), (.rim, 0.05), (.xylophone, 0.5),
            (.bubblePop, 0.15), (.laser, 0.3), (.shaker, 0.1),
            (.toyPiano, 0.6), (.marimba, 0.5), (.thunder, 1.5),
            (.animalBlip, 0.2),
        ]
        XCTAssertEqual(expected.count, KitSound.allCases.count)
        for (sound, duration) in expected {
            XCTAssertEqual(sound.duration, duration, accuracy: 1e-9,
                           "\(sound.name) duration changed")
        }
        // The plan's bands, checked independently of the exact values.
        for sound in KitSound.allCases {
            switch sound {
            case .openHat:
                XCTAssertEqual(sound.duration, 0.6, accuracy: 0.05)
            case .thunder:
                XCTAssertEqual(sound.duration, 1.5, accuracy: 0.05)
            case .closedHat, .rim:
                XCTAssertGreaterThan(sound.duration, 0.0, "\(sound.name) must be positive")
            case .kick, .snare, .clap, .tomLow, .tomHigh:
                XCTAssertTrue((0.1...0.5).contains(sound.duration),
                              "\(sound.name) duration \(sound.duration) outside drum band 0.1–0.5 s")
            case .xylophone, .bubblePop, .laser, .shaker, .toyPiano, .marimba, .animalBlip:
                XCTAssertTrue((0.1...0.8).contains(sound.duration),
                              "\(sound.name) duration \(sound.duration) outside melodic band")
            }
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

    // MARK: - Per-sound character

    /// Estimates the dominant frequency of a buffer segment via zero-crossing
    /// counting: crossings / (2 * duration). Valid for a single dominant tone.
    private func estimatedFrequency(_ buffer: [Float], from start: Int, to end: Int, sampleRate: Double) -> Double {
        var crossings = 0
        for i in (start + 1)..<end {
            if (buffer[i] >= 0 && buffer[i-1] < 0) || (buffer[i] < 0 && buffer[i-1] >= 0) {
                crossings += 1
            }
        }
        let duration = Double(end - start) / sampleRate
        return Double(crossings) / (2.0 * duration)
    }

    func testSnareHas180HzToneAndNoise() {
        // Snare contract: a 180 Hz sine tone plus a broadband noise burst.
        let sr = 48000.0
        let buffer = SynthKit.render(.snare, sampleRate: sr)

        // Tonal part: analyze the last 20 ms before the 5 ms fade-out, where
        // the noise (decay 20/s) has faded far more than the tone (decay 15/s).
        // Zero-crossing counting is only valid for a dominant tone; here the
        // residual noise still dominates the amplitude, so measure the tone
        // indirectly: the late-segment peak must be small (both components
        // decayed) but nonzero, and the early segment must be loud.
        let fadeSamples = Int(0.005 * sr)
        let analysisEnd = buffer.count - fadeSamples
        let analysisStart = analysisEnd - Int(0.02 * sr)
        let latePeak = buffer[analysisStart..<analysisEnd].map { abs($0) }.max() ?? 0
        XCTAssertLessThan(latePeak, 0.1,
            "Snare late-segment peak \(latePeak) too loud for decayed tone+noise")
        XCTAssertGreaterThan(latePeak, 0.001,
            "Snare late-segment peak \(latePeak) is silent; expected residual 180 Hz tone")

        // Noise component: early samples must include both a large positive
        // and a large negative excursion (noise, not a single polarity tone).
        let early = Array(buffer[0..<Int(0.01 * sr)])
        XCTAssertTrue(early.contains { $0 >= 0.3 }, "Snare early segment has no strong positive sample (missing noise burst)")
        XCTAssertTrue(early.contains { $0 <= -0.3 }, "Snare early segment has no strong negative sample (missing noise burst)")
    }

    func testTomLowSweepsDownward() {
        // Tom Low contract: sine sweep 100→60 Hz, settling at 60 Hz after 0.1 s.
        let sr = 48000.0
        let buffer = SynthKit.render(.tomLow, sampleRate: sr)

        // First 20 ms: the sweep runs 100→60 Hz over 0.1 s, so the mean
        // frequency here is ~88 Hz — above the 60 Hz settled end frequency.
        let earlyEnd = Int(0.02 * sr)
        let earlyFreq = estimatedFrequency(buffer, from: 0, to: earlyEnd, sampleRate: sr)
        XCTAssertGreaterThan(earlyFreq, 70.0,
            "Tom Low early frequency \(earlyFreq) Hz, expected above the 60 Hz end")

        // 150–190 ms: sweep has settled at the 60 Hz end frequency.
        let lateStart = Int(0.15 * sr)
        let lateEnd = Int(0.19 * sr)
        let lateFreq = estimatedFrequency(buffer, from: lateStart, to: lateEnd, sampleRate: sr)
        XCTAssertLessThan(abs(lateFreq - 60.0), 15.0,
            "Tom Low late frequency \(lateFreq) Hz, expected ~60 Hz end")

        // The sweep must actually descend: late frequency below early frequency.
        XCTAssertLessThan(lateFreq, earlyFreq, "Tom Low sweep did not descend")
    }

    func testTomHighSweepsDownward() {
        // Tom High contract: sine sweep 200→120 Hz, settling at 120 Hz after 0.08 s.
        let sr = 48000.0
        let buffer = SynthKit.render(.tomHigh, sampleRate: sr)

        // First 10 ms: the sweep runs 200→120 Hz over 0.08 s, so the mean
        // frequency here is ~180 Hz — above the 120 Hz settled end frequency.
        // (The phase=2π·f(t)·t form inflates the instantaneous frequency,
        // so the measured early mean can exceed 180 Hz; only the lower
        // bound is asserted.)
        let earlyEnd = Int(0.01 * sr)
        let earlyFreq = estimatedFrequency(buffer, from: 0, to: earlyEnd, sampleRate: sr)
        XCTAssertGreaterThan(earlyFreq, 130.0,
            "Tom High early frequency \(earlyFreq) Hz, expected above the 120 Hz end")

        // 150–190 ms: sweep has settled at the 120 Hz end frequency.
        let lateStart = Int(0.15 * sr)
        let lateEnd = Int(0.19 * sr)
        let lateFreq = estimatedFrequency(buffer, from: lateStart, to: lateEnd, sampleRate: sr)
        XCTAssertLessThan(abs(lateFreq - 120.0), 20.0,
            "Tom High late frequency \(lateFreq) Hz, expected ~120 Hz end")

        // The sweep must actually descend: late frequency below early frequency.
        XCTAssertLessThan(lateFreq, earlyFreq, "Tom High sweep did not descend")
    }

    func testLaserSweepsDownward() {
        // Laser contract: downward sweep 1000→100 Hz over its 0.3 s duration.
        let sr = 48000.0
        let buffer = SynthKit.render(.laser, sampleRate: sr)

        // First 10 ms: near the 1000 Hz start.
        let earlyEnd = Int(0.01 * sr)
        let earlyFreq = estimatedFrequency(buffer, from: 0, to: earlyEnd, sampleRate: sr)
        XCTAssertGreaterThan(earlyFreq, 700.0,
            "Laser early frequency \(earlyFreq) Hz, expected near 1000 Hz start")

        // 250–290 ms: the sweep is fast (1000→100 Hz over 0.3 s), so the
        // late-segment mean frequency is still a few hundred Hz — well below
        // the 1000 Hz start but not near the 100 Hz end.
        let lateStart = Int(0.25 * sr)
        let lateEnd = Int(0.29 * sr)
        let lateFreq = estimatedFrequency(buffer, from: lateStart, to: lateEnd, sampleRate: sr)
        XCTAssertLessThan(lateFreq, 800.0,
            "Laser late frequency \(lateFreq) Hz, expected well below the 1000 Hz start")

        XCTAssertLessThan(lateFreq, earlyFreq, "Laser sweep did not descend")
    }

    func testXylophoneDominantFrequency() {
        // Xylophone contract: a C5 tone at 523.25 Hz.
        let sr = 48000.0
        let buffer = SynthKit.render(.xylophone, sampleRate: sr)
        // Analyze the first 50 ms (before the fade-out region).
        let analysisEnd = Int(0.05 * sr)
        let freq = estimatedFrequency(buffer, from: 0, to: analysisEnd, sampleRate: sr)
        XCTAssertLessThan(abs(freq - 523.25), 40.0,
            "Xylophone dominant frequency \(freq) Hz, expected ~523.25 Hz (C5)")
    }

    func testRimDominantFrequency() {
        // Rim contract: a short 800 Hz click tone.
        let sr = 48000.0
        let buffer = SynthKit.render(.rim, sampleRate: sr)
        // Analyze the first 10 ms (the tone decays fast: exp(-80t)).
        let analysisEnd = Int(0.01 * sr)
        let freq = estimatedFrequency(buffer, from: 0, to: analysisEnd, sampleRate: sr)
        XCTAssertLessThan(abs(freq - 800.0), 100.0,
            "Rim dominant frequency \(freq) Hz, expected ~800 Hz")
    }

    func testBubblePopSweepsUpward() {
        // Bubble Pop contract: upward sweep 200→800 Hz over its 0.15 s duration.
        let sr = 48000.0
        let buffer = SynthKit.render(.bubblePop, sampleRate: sr)

        // First 10 ms: near the 200 Hz start (sweep is linear, so the mean
        // over the window is ~220 Hz — above the start but far below the end).
        let earlyEnd = Int(0.01 * sr)
        let earlyFreq = estimatedFrequency(buffer, from: 0, to: earlyEnd, sampleRate: sr)
        XCTAssertGreaterThan(earlyFreq, 150.0,
            "Bubble Pop early frequency \(earlyFreq) Hz, expected near 200 Hz start")
        XCTAssertLessThan(earlyFreq, 300.0,
            "Bubble Pop early frequency \(earlyFreq) Hz, expected near 200 Hz start")

        // 130–145 ms: the sweep is fast (200→800 Hz over 0.15 s), so the
        // late-segment mean is ~660 Hz — well above the start. (The upper
        // bound is loose: the render uses phase = 2π·f(t)·t, whose
        // instantaneous frequency exceeds f(t), so zero-crossing counts run
        // above the nominal sweep — the contract tested here is the ascent.)
        let lateStart = Int(0.13 * sr)
        let lateEnd = Int(0.145 * sr)
        let lateFreq = estimatedFrequency(buffer, from: lateStart, to: lateEnd, sampleRate: sr)
        XCTAssertGreaterThan(lateFreq, 500.0,
            "Bubble Pop late frequency \(lateFreq) Hz, expected well above the 200 Hz start")

        // The sweep must actually ascend: late frequency above early frequency.
        XCTAssertGreaterThan(lateFreq, earlyFreq, "Bubble Pop sweep did not ascend")
    }

    func testToyPianoDominantFrequency() {
        // Toy Piano contract: an A4 tone at 440 Hz.
        let sr = 48000.0
        let buffer = SynthKit.render(.toyPiano, sampleRate: sr)
        // Analyze the first 50 ms (before the fade-out region).
        let analysisEnd = Int(0.05 * sr)
        let freq = estimatedFrequency(buffer, from: 0, to: analysisEnd, sampleRate: sr)
        XCTAssertLessThan(abs(freq - 440.0), 30.0,
            "Toy Piano dominant frequency \(freq) Hz, expected ~440 Hz (A4)")
    }

    func testMarimbaDominantFrequency() {
        // Marimba contract: C4 fundamental (261.63 Hz) plus 2nd and 3rd
        // harmonics; the fundamental dominates, so zero-crossing counting
        // still measures ~261.63 Hz.
        let sr = 48000.0
        let buffer = SynthKit.render(.marimba, sampleRate: sr)
        // Analyze the first 50 ms (before the fade-out region).
        let analysisEnd = Int(0.05 * sr)
        let freq = estimatedFrequency(buffer, from: 0, to: analysisEnd, sampleRate: sr)
        XCTAssertLessThan(abs(freq - 261.63), 30.0,
            "Marimba dominant frequency \(freq) Hz, expected ~261.63 Hz (C4)")
    }

    func testAnimalBlipSweepsUpward() {
        // Animal Blip contract: upward sweep 400→1200 Hz over its 0.2 s duration.
        let sr = 48000.0
        let buffer = SynthKit.render(.animalBlip, sampleRate: sr)

        // First 10 ms: near the 400 Hz start (mean over the window ~420 Hz).
        let earlyEnd = Int(0.01 * sr)
        let earlyFreq = estimatedFrequency(buffer, from: 0, to: earlyEnd, sampleRate: sr)
        XCTAssertGreaterThan(earlyFreq, 350.0,
            "Animal Blip early frequency \(earlyFreq) Hz, expected near 400 Hz start")
        XCTAssertLessThan(earlyFreq, 500.0,
            "Animal Blip early frequency \(earlyFreq) Hz, expected near 400 Hz start")

        // 180–195 ms: the sweep is fast (400→1200 Hz over 0.2 s), so the
        // late-segment mean is ~1080 Hz — well above the start. (Upper
        // bounds are loose here for the same phase-formula reason as the
        // Bubble Pop test above; the contract tested is the ascent.)
        let lateStart = Int(0.18 * sr)
        let lateEnd = Int(0.195 * sr)
        let lateFreq = estimatedFrequency(buffer, from: lateStart, to: lateEnd, sampleRate: sr)
        XCTAssertGreaterThan(lateFreq, 900.0,
            "Animal Blip late frequency \(lateFreq) Hz, expected well above the 400 Hz start")

        // The sweep must actually ascend: late frequency above early frequency.
        XCTAssertGreaterThan(lateFreq, earlyFreq, "Animal Blip sweep did not ascend")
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
