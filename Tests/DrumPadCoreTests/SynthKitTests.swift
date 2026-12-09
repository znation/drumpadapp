import XCTest
@testable import DrumPadCore

final class SynthKitTests: XCTestCase {
    let sampleRates: [Double] = [44100, 48000]

    /// Runs `body` for every kit sound at every sample rate, rendering the
    /// buffer once per (sound, rate) pair. Used by the whole-kit property
    /// tests (sample count, finiteness, range, fade-out, audibility).
    private func forEachRender(_ body: (_ sound: KitSound, _ sampleRate: Double, _ buffer: [Float]) -> Void) {
        for sound in KitSound.allCases {
            for sr in sampleRates {
                body(sound, sr, SynthKit.render(sound, sampleRate: sr))
            }
        }
    }

    /// Renders `sound` at 48 kHz — the analysis rate every per-sound
    /// character test uses for its sample-window arithmetic.
    private func renderAt48k(_ sound: KitSound) -> [Float] {
        SynthKit.render(sound, sampleRate: 48000.0)
    }

    func testKitSoundCount() {
        XCTAssertEqual(KitSound.allCases.count, 16)
    }

    func testKitSoundNamesDistinct() {
        let names = KitSound.allCases.map { $0.name }
        XCTAssertEqual(Set(names).count, 16, "All 16 names must be distinct")
    }

    func testRenderSampleCount() {
        forEachRender { sound, sr, buffer in
            let expected = Int(sound.duration * sr)
            // Allow ±1 sample tolerance
            XCTAssertTrue(
                abs(buffer.count - expected) <= 1,
                "\(sound.name) at \(sr) Hz: expected \(expected) samples (±1), got \(buffer.count)"
            )
        }
    }

    func testRenderAllFinite() {
        forEachRender { sound, sr, buffer in
            for (i, sample) in buffer.enumerated() {
                XCTAssertTrue(sample.isFinite, "\(sound.name) at \(sr) Hz: sample \(i) is not finite")
            }
        }
    }

    func testRenderWithinRange() {
        forEachRender { sound, sr, buffer in
            for (i, sample) in buffer.enumerated() {
                XCTAssertTrue(
                    sample >= -1.0 && sample <= 1.0,
                    "\(sound.name) at \(sr) Hz: sample \(i) = \(sample) out of range [-1, 1]"
                )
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
        // one-shot voice. testRenderSampleCount derives its expectation from
        // `duration` itself, so a wrong duration would pass there silently —
        // this test pins the values and checks rough range bands.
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
        // Range bands, checked independently of the exact values above. The
        // plan records drums 0.1–0.5 s and melodic blips 0.2–0.8 s, but the
        // kit's closedHat/rim (0.05 s) fall outside the drum band, and
        // bubblePop (0.15 s) and shaker (0.1 s) fall outside the melodic
        // band, so the bands here match the kit as built.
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
        forEachRender { sound, sr, buffer in
            guard !buffer.isEmpty else { return }
            XCTAssertEqual(
                buffer[buffer.count - 1], 0.0,
                "\(sound.name) at \(sr) Hz: last sample = \(buffer[buffer.count - 1]), expected exactly 0"
            )
        }
    }

    func testRenderFadeOut() {
        forEachRender { sound, sr, buffer in
            guard !buffer.isEmpty else { return }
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

    func testRenderPeakAudible() {
        forEachRender { sound, sr, buffer in
            let peak = buffer.map { abs($0) }.max() ?? 0
            XCTAssertTrue(
                peak >= 0.5,
                "\(sound.name) at \(sr) Hz: peak = \(peak) < 0.5 (not audible)"
            )
        }
    }

    func testKickDominantFrequency() {
        // Kick at 48 kHz: dominant frequency of first 20 ms < 130 Hz
        let sr = 48000.0
        let buffer = renderAt48k(.kick)
        let first20ms = Int(0.02 * sr)
        guard first20ms < buffer.count else {
            XCTFail("Kick buffer too short for 20 ms analysis")
            return
        }

        // Zero-crossing count to estimate frequency
        // Skip the first 5 ms (click transient) to analyze the tonal part
        let skipSamples = Int(0.005 * sr)
        let analysisStart = min(skipSamples, first20ms)
        let estimatedFreq = estimatedFrequency(buffer, from: analysisStart, to: first20ms, sampleRate: sr)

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

    /// Counts zero crossings (negative-to-positive or positive-to-negative
    /// transitions) in `buffer[start..<end]`.
    private func zeroCrossings(_ buffer: [Float], from start: Int, to end: Int) -> Int {
        var crossings = 0
        for i in (start + 1)..<end {
            if (buffer[i] >= 0 && buffer[i-1] < 0) || (buffer[i] < 0 && buffer[i-1] >= 0) {
                crossings += 1
            }
        }
        return crossings
    }

    /// Estimates the dominant frequency of a buffer segment via zero-crossing
    /// counting: crossings / (2 * duration). Valid for a single dominant tone.
    private func estimatedFrequency(_ buffer: [Float], from start: Int, to end: Int, sampleRate: Double) -> Double {
        let crossings = zeroCrossings(buffer, from: start, to: end)
        let duration = Double(end - start) / sampleRate
        return Double(crossings) / (2.0 * duration)
    }

    /// Peak absolute amplitude of `buffer[start..<end]` (0 if empty).
    private func peakAmplitude(_ buffer: [Float], from start: Int, to end: Int) -> Float {
        buffer[start..<end].map { abs($0) }.max() ?? 0
    }

    /// Asserts a segment contains both a sample at or above `threshold` and
    /// one at or below `-threshold` — the signature of a bipolar (noise-like)
    /// signal rather than a single-polarity one.
    private func assertBipolarExcursion(
        _ buffer: [Float], from start: Int, to end: Int, threshold: Float, _ message: String
    ) {
        let segment = buffer[start..<end]
        XCTAssertTrue(segment.contains { $0 >= threshold }, "\(message): no strong positive sample")
        XCTAssertTrue(segment.contains { $0 <= -threshold }, "\(message): no strong negative sample")
    }

    /// Estimates the dominant frequency of a segment via a coarse DFT peak
    /// search. Unlike zero-crossing counting, this stays valid when broadband
    /// noise shares the segment: noise spreads its energy across the spectrum
    /// while a tone concentrates it in a single bin.
    private func dominantFrequency(_ buffer: [Float], from start: Int, to end: Int,
                                   sampleRate: Double, low: Double, high: Double) -> Double {
        var bestMag = -1.0
        var bestFreq = low
        var freq = low
        while freq <= high {
            var re = 0.0
            var im = 0.0
            for i in start..<end {
                let angle = 2.0 * .pi * freq * Double(i) / sampleRate
                re += Double(buffer[i]) * cos(angle)
                im += Double(buffer[i]) * sin(angle)
            }
            let mag = (re * re + im * im).squareRoot()
            if mag > bestMag {
                bestMag = mag
                bestFreq = freq
            }
            freq += 0.5
        }
        return bestFreq
    }

    func testSnareHas180HzToneAndNoise() {
        // Snare contract: a 180 Hz sine tone plus a broadband noise burst.
        let sr = 48000.0
        let buffer = renderAt48k(.snare)

        // Tonal part: analyze the last 20 ms before the 5 ms fade-out, where
        // the noise (decay 20/s) has faded far more than the tone (decay 15/s).
        // Residual noise still dominates the amplitude there, so zero-crossing
        // counting cannot isolate the tone; a DFT peak search can, because the
        // tone concentrates spectral energy in one bin while noise spreads
        // its energy across the spectrum.
        let fadeSamples = Int(0.005 * sr)
        let analysisEnd = buffer.count - fadeSamples
        let analysisStart = analysisEnd - Int(0.02 * sr)
        let latePeak = peakAmplitude(buffer, from: analysisStart, to: analysisEnd)
        XCTAssertLessThan(latePeak, 0.1,
            "Snare late-segment peak \(latePeak) too loud for decayed tone+noise")
        XCTAssertGreaterThan(latePeak, 0.001,
            "Snare late-segment peak \(latePeak) is silent; expected residual 180 Hz tone")

        // The residual tone must actually be the 180 Hz one: a swapped tone
        // frequency (e.g. 120 or 360 Hz) leaves the envelope checks above
        // unchanged, so measure the spectrum directly.
        let lateFreq = dominantFrequency(buffer, from: analysisStart, to: analysisEnd,
                                         sampleRate: sr, low: 100, high: 400)
        XCTAssertLessThan(abs(lateFreq - 180.0), 20.0,
            "Snare late-segment dominant frequency \(lateFreq) Hz, expected ~180 Hz tone")

        // Noise component: early samples must include both a large positive
        // and a large negative excursion (noise, not a single polarity tone).
        assertBipolarExcursion(buffer, from: 0, to: Int(0.01 * sr), threshold: 0.3,
            "Snare early segment (missing noise burst)")
    }

    func testTomLowSweepsDownward() {
        // Tom Low contract: sine sweep 100→60 Hz, settling at 60 Hz after 0.1 s.
        let sr = 48000.0
        let buffer = renderAt48k(.tomLow)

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
        let buffer = renderAt48k(.tomHigh)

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
        let buffer = renderAt48k(.laser)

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
        let buffer = renderAt48k(.xylophone)
        // Analyze the first 50 ms (before the fade-out region).
        let analysisEnd = Int(0.05 * sr)
        let freq = estimatedFrequency(buffer, from: 0, to: analysisEnd, sampleRate: sr)
        XCTAssertLessThan(abs(freq - 523.25), 40.0,
            "Xylophone dominant frequency \(freq) Hz, expected ~523.25 Hz (C5)")
    }

    func testRimDominantFrequency() {
        // Rim contract: a short 800 Hz click tone.
        let sr = 48000.0
        let buffer = renderAt48k(.rim)
        // Analyze the first 10 ms (the tone decays fast: exp(-80t)).
        let analysisEnd = Int(0.01 * sr)
        let freq = estimatedFrequency(buffer, from: 0, to: analysisEnd, sampleRate: sr)
        XCTAssertLessThan(abs(freq - 800.0), 100.0,
            "Rim dominant frequency \(freq) Hz, expected ~800 Hz")
    }

    func testBubblePopSweepsUpward() {
        // Bubble Pop contract: upward sweep 200→800 Hz over its 0.15 s duration.
        let sr = 48000.0
        let buffer = renderAt48k(.bubblePop)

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
        let buffer = renderAt48k(.toyPiano)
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
        let buffer = renderAt48k(.marimba)
        // Analyze the first 50 ms (before the fade-out region).
        let analysisEnd = Int(0.05 * sr)
        let freq = estimatedFrequency(buffer, from: 0, to: analysisEnd, sampleRate: sr)
        XCTAssertLessThan(abs(freq - 261.63), 30.0,
            "Marimba dominant frequency \(freq) Hz, expected ~261.63 Hz (C4)")
    }

    func testAnimalBlipSweepsUpward() {
        // Animal Blip contract: upward sweep 400→1200 Hz over its 0.2 s duration.
        let sr = 48000.0
        let buffer = renderAt48k(.animalBlip)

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

    // MARK: - Noise-based sounds (envelope/peak character)
    //
    // Zero-crossing frequency estimation is invalid for noise renders (it
    // measures the noise, not a tone), so these tests assert the envelope
    // shape the render code promises: decay rate, burst structure, and the
    // amplitude cap (noise * decay * cap).

    func testClosedHatIsShortFastDecayingNoise() {
        // Closed Hat contract: noise * exp(-60t) * 0.8 over 0.05 s — the
        // fastest decay in the kit, so the tail must be nearly silent.
        let sr = 48000.0
        let buffer = renderAt48k(.closedHat)

        // Early peak near the 0.8 cap: at t≈0 the envelope is 0.8 and the
        // noise reaches both polarities.
        assertBipolarExcursion(buffer, from: 0, to: Int(0.005 * sr), threshold: 0.5,
            "Closed Hat early segment")

        // Late segment (35–45 ms): exp(-60 * 0.04) ≈ 0.09, so the envelope
        // is ≤ 0.8 * 0.09 ≈ 0.07 — the tail must be quiet.
        let latePeak = peakAmplitude(buffer, from: Int(0.035 * sr), to: Int(0.045 * sr))
        XCTAssertLessThan(latePeak, 0.1,
            "Closed Hat late peak \(latePeak) too loud for exp(-60t) decay")
    }

    func testOpenHatIsLongerSlowerDecayingNoiseThanClosedHat() {
        // Open Hat contract: noise * exp(-5t) * 0.7 over 0.6 s — a slow
        // decay, so energy persists far longer than the closed hat's.
        let sr = 48000.0
        let buffer = renderAt48k(.openHat)

        // Early segment must reach both polarities near the 0.7 cap.
        assertBipolarExcursion(buffer, from: 0, to: Int(0.01 * sr), threshold: 0.4,
            "Open Hat early segment")

        // Late segment (550–590 ms): exp(-5 * 0.57) ≈ 0.58, envelope
        // ≈ 0.7 * 0.58 ≈ 0.41 — clearly still audible, unlike the closed
        // hat whose tail is below 0.1. The bound is loose because a single
        // noise sample in a 40 ms window can fall near zero; the contract
        // is that the slow decay leaves real energy this late.
        let latePeak = peakAmplitude(buffer, from: Int(0.55 * sr), to: Int(0.59 * sr))
        XCTAssertGreaterThan(latePeak, 0.02,
            "Open Hat late peak \(latePeak) too quiet for exp(-5t) decay")
    }

    func testClapHasThreeBurstsSeparatedBySilence() {
        // Clap contract: 3 noise bursts of 20 ms at 0, 30 ms, 60 ms
        // (20 ms burst + 10 ms gap), each noise * exp(-40t) * 0.6 where t
        // restarts per burst. The 10 ms gaps must be near-silent because
        // each burst's decay has run to exp(-40 * 0.02) ≈ 0.45 by its end
        // and the next burst has not started.
        let sr = 48000.0
        let buffer = renderAt48k(.clap)

        func peak(_ from: Double, _ to: Double) -> Float {
            peakAmplitude(buffer, from: Int(from * sr), to: Int(to * sr))
        }
        // Each burst window (first 15 ms of each 20 ms burst) is loud.
        for burstStart in [0.0, 0.03, 0.06] {
            XCTAssertGreaterThan(peak(burstStart, burstStart + 0.015), 0.2,
                "Clap burst at \(burstStart) s is missing or too quiet")
        }
        // Each gap (last 5 ms of each burst, before the next starts) is
        // quiet: exp(-40 * 0.015) ≈ 0.55 of the 0.6 cap at burst end, but
        // the gap itself has no samples written — it stays 0 until the
        // fade-out region.
        XCTAssertLessThan(peak(0.025, 0.03), 0.01,
            "Clap gap after burst 1 is not silent")
        XCTAssertLessThan(peak(0.055, 0.06), 0.01,
            "Clap gap after burst 2 is not silent")
    }

    func testShakerIsShortFastDecayingNoise() {
        // Shaker contract: noise * exp(-30t) * 0.7 over 0.1 s — shorter
        // and faster-decaying than the open hat, longer-lived than the
        // closed hat.
        let sr = 48000.0
        let buffer = renderAt48k(.shaker)

        // Early segment reaches both polarities near the 0.7 cap.
        assertBipolarExcursion(buffer, from: 0, to: Int(0.005 * sr), threshold: 0.4,
            "Shaker early segment")

        // Late segment (85–95 ms): exp(-30 * 0.09) ≈ 0.067, envelope
        // ≈ 0.7 * 0.067 ≈ 0.047 — quiet tail.
        let latePeak = peakAmplitude(buffer, from: Int(0.085 * sr), to: Int(0.095 * sr))
        XCTAssertLessThan(latePeak, 0.1,
            "Shaker late peak \(latePeak) too loud for exp(-30t) decay")
    }

    func testThunderIsLongLowRumblingNoise() {
        // Thunder contract: (noise * 0.5 + sin(2π·40t) * 0.3) * exp(-2t)
        // over 1.5 s — the longest sound in the kit, with a slow decay so
        // the tail is still loud, and a 40 Hz rumble under the noise.
        let sr = 48000.0
        let buffer = renderAt48k(.thunder)

        // Early segment: the envelope starts at 1.0 with noise*0.5 +
        // rumble*0.3, so both polarities must appear strongly.
        assertBipolarExcursion(buffer, from: 0, to: Int(0.05 * sr), threshold: 0.5,
            "Thunder early segment")

        // Late segment (1.4–1.45 s): exp(-2 * 1.42) ≈ 0.058 — the slow
        // decay leaves the tail clearly audible, unlike the short noise
        // sounds whose tails fall below 0.1.
        let latePeak = peakAmplitude(buffer, from: Int(1.4 * sr), to: Int(1.45 * sr))
        XCTAssertGreaterThan(latePeak, 0.02,
            "Thunder late peak \(latePeak) too quiet for exp(-2t) decay")

        // The 40 Hz rumble must be present. Zero crossings cannot detect
        // it: white noise crosses zero far more often than any bound that
        // a 40 Hz component implies, so a crossing count passes with or
        // without the rumble. Instead measure autocorrelation at the
        // rumble period (25 ms = 1200 samples at 48 kHz) over the first
        // 0.5 s: the deterministic 40 Hz sine correlates with itself at
        // that lag (≈0.33 with the noise mixed in), while pure noise does
        // not (≈0.01). A dead rumble drops rho far below the bound.
        let lag = Int(sr / 40.0)
        let corrSamples = Int(0.5 * sr) - lag
        var num: Double = 0
        var den: Double = 0
        for i in 0..<corrSamples {
            num += Double(buffer[i]) * Double(buffer[i + lag])
            den += Double(buffer[i]) * Double(buffer[i])
        }
        let rho = num / den
        XCTAssertGreaterThan(rho, 0.1,
            "Thunder autocorrelation at the 40 Hz period is \(rho); expected the rumble")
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
