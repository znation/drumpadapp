import XCTest
@testable import DrumPadCore

/// Focused tests for the shared render primitives, especially edge cases
/// in the fade-out helper that are hard to isolate through full kit renders.
final class SynthPrimitivesTests: XCTestCase {
    
    // MARK: - applyFadeOut edge cases
    
    func testApplyFadeOutOnEmptyBuffer() {
        var buffer: [Float] = []
        // Should not crash.
        applyFadeOut(&buffer, sampleRate: 48000.0)
        XCTAssertEqual(buffer, [])
    }
    
    func testApplyFadeOutOnSingleSample() {
        // At 48 kHz, 5 ms = 240 samples. A 1-sample buffer is shorter than
        // the fade region, so startFade = 0 and fadeLength = 1.
        // The single sample gets envelope = 1.0 - 0/1 = 1.0, then forced to 0.
        var buffer: [Float] = [0.8]
        applyFadeOut(&buffer, sampleRate: 48000.0)
        XCTAssertEqual(buffer, [0.0], "Single sample should be forced to 0")
    }
    
    func testApplyFadeOutOnBufferShorterThanFadeWindow() {
        // At 48 kHz, 5 ms = 240 samples. Use a 100-sample buffer.
        // startFade = max(0, 100 - 240) = 0, fadeLength = 100.
        // Sample i gets envelope 1.0 - i/100, then last sample forced to 0.
        let count = 100
        var buffer = [Float](repeating: 1.0, count: count)
        applyFadeOut(&buffer, sampleRate: 48000.0)
        
        // Last sample must be exactly 0.
        XCTAssertEqual(buffer[count - 1], 0.0, accuracy: 1e-7)
        
        // Check a few samples in the ramp: at i=0, envelope=1.0 (but buffer
        // value is still 1.0 since we haven't zeroed it yet); at i=50,
        // envelope=0.5, so buffer[50] should be 0.5.
        XCTAssertEqual(buffer[0], 1.0, accuracy: 1e-7)
        XCTAssertEqual(buffer[50], 0.5, accuracy: 1e-7)
    }
    
    func testApplyFadeOutOnBufferExactlyFadeWindow() {
        // At 48 kHz, 5 ms = 240 samples. Create a buffer of exactly 240 samples.
        // startFade = max(0, 240 - 240) = 0, fadeLength = 240.
        // Sample i gets envelope 1.0 - i/240, then last forced to 0.
        let count = 240
        var buffer = [Float](repeating: 1.0, count: count)
        applyFadeOut(&buffer, sampleRate: 48000.0)
        
        XCTAssertEqual(buffer[count - 1], 0.0, accuracy: 1e-7)
        // At i=120 (halfway), envelope = 1.0 - 120/240 = 0.5.
        XCTAssertEqual(buffer[120], 0.5, accuracy: 1e-7)
    }
    
    func testApplyFadeOutOnBufferLongerThanFadeWindow() {
        // At 48 kHz, 5 ms = 240 samples. Use 500 samples.
        // startFade = max(0, 500 - 240) = 260, fadeLength = 240.
        // Samples 0..259 are untouched; samples 260..499 get the ramp.
        let count = 500
        var buffer = [Float](repeating: 1.0, count: count)
        applyFadeOut(&buffer, sampleRate: 48000.0)
        
        // Last sample must be exactly 0.
        XCTAssertEqual(buffer[count - 1], 0.0, accuracy: 1e-7)
        
        // Sample 259 (just before fade) should still be 1.0.
        XCTAssertEqual(buffer[259], 1.0, accuracy: 1e-7)
        
        // Sample 260 (start of fade) gets envelope 1.0 - 0/240 = 1.0.
        XCTAssertEqual(buffer[260], 1.0, accuracy: 1e-7)
        
        // Sample 380 (120 samples into fade) gets envelope 1.0 - 120/240 = 0.5.
        XCTAssertEqual(buffer[380], 0.5, accuracy: 1e-7)
    }
    
    func testApplyFadeOutAtDifferentSampleRates() {
        // The fade window is always 5 ms, so it adapts to the sample rate.
        // At 44.1 kHz, 5 ms = 220.5 → 220 samples (truncated).
        // Use a 300-sample buffer: startFade = max(0, 300 - 220) = 80.
        let sampleRate = 44100.0
        let count = 300
        var buffer = [Float](repeating: 1.0, count: count)
        applyFadeOut(&buffer, sampleRate: sampleRate)
        
        let fadeSamples = Int(0.005 * sampleRate) // 220
        let startFade = max(0, count - fadeSamples) // 80
        
        // Last sample must be 0.
        XCTAssertEqual(buffer[count - 1], 0.0, accuracy: 1e-7)
        
        // Sample just before fade should be untouched.
        XCTAssertEqual(buffer[startFade - 1], 1.0, accuracy: 1e-7)
        
        // Sample at start of fade should be 1.0 (envelope 1.0).
        XCTAssertEqual(buffer[startFade], 1.0, accuracy: 1e-7)
    }
    
    func testApplyFadeOutPreservesZeroSilence() {
        // A buffer of all zeros should remain all zeros.
        let count = 500
        var buffer = [Float](repeating: 0.0, count: count)
        applyFadeOut(&buffer, sampleRate: 48000.0)
        
        for sample in buffer {
            XCTAssertEqual(sample, 0.0, accuracy: 1e-7)
        }
    }
    
    // MARK: - finish helper
    
    func testFinishAppliesFadeOut() {
        // finish is a thin wrapper: copy, applyFadeOut, return.
        let original = [Float](repeating: 1.0, count: 300)
        let finished = finish(original, sampleRate: 48000.0)
        
        // Last sample must be 0.
        XCTAssertEqual(finished[finished.count - 1], 0.0, accuracy: 1e-7)
        
        // Original should be unchanged (finish takes const, copies internally).
        XCTAssertEqual(original, [Float](repeating: 1.0, count: 300))
    }
    
    // MARK: - renderNoise basic properties
    
    func testRenderNoiseProducesDeterministicOutput() {
        let a = renderNoise(sampleRate: 48000.0, duration: 0.1, decayRate: 10.0, amplitude: 0.5, seed: 12345)
        let b = renderNoise(sampleRate: 48000.0, duration: 0.1, decayRate: 10.0, amplitude: 0.5, seed: 12345)
        XCTAssertEqual(a, b, "Same seed must produce identical output")
    }
    
    func testRenderNoiseDifferentSeedsDiverge() {
        let a = renderNoise(sampleRate: 48000.0, duration: 0.01, decayRate: 10.0, amplitude: 0.5, seed: 1)
        let b = renderNoise(sampleRate: 48000.0, duration: 0.01, decayRate: 10.0, amplitude: 0.5, seed: 2)
        XCTAssertNotEqual(a, b, "Different seeds must produce different output")
    }
    
    func testRenderNoiseSampleCount() {
        // duration * sampleRate, truncated to Int.
        let samples = renderNoise(sampleRate: 48000.0, duration: 0.05, decayRate: 20.0, amplitude: 0.8, seed: 42)
        XCTAssertEqual(samples.count, Int(0.05 * 48000.0)) // 2400
    }
    
    func testRenderNoiseDecays() {
        // With a positive decay rate, the envelope exp(-t * decayRate) shrinks,
        // so later samples should generally be smaller in magnitude than early ones.
        let samples = renderNoise(sampleRate: 48000.0, duration: 0.1, decayRate: 30.0, amplitude: 0.5, seed: 999)
        // Compare first 10% vs last 10% RMS.
        let first10 = Array(samples.prefix(samples.count / 10))
        let last10 = Array(samples.suffix(samples.count / 10))
        let firstRMS = sqrt(first10.map { Double($0 * $0) }.reduce(0, +) / Double(first10.count))
        let lastRMS = sqrt(last10.map { Double($0 * $0) }.reduce(0, +) / Double(last10.count))
        XCTAssertLessThan(lastRMS, firstRMS, "Noise should decay over time")
    }
    
    // MARK: - renderTone basic properties
    
    func testRenderToneSampleCount() {
        let samples = renderTone(sampleRate: 48000.0, duration: 0.1, frequency: 440.0, decayRate: 5.0)
        XCTAssertEqual(samples.count, Int(0.1 * 48000.0)) // 4800
    }
    
    func testRenderToneDecays() {
        // Exponential decay envelope: exp(-t * decayRate).
        let samples = renderTone(sampleRate: 48000.0, duration: 0.2, frequency: 440.0, decayRate: 20.0)
        // Compare peak magnitude in first half vs second half.
        let firstHalf = Array(samples.prefix(samples.count / 2))
        let secondHalf = Array(samples.suffix(samples.count / 2))
        let firstPeak = firstHalf.map { abs($0) }.max() ?? 0.0
        let secondPeak = secondHalf.map { abs($0) }.max() ?? 0.0
        XCTAssertLessThan(secondPeak, firstPeak, "Tone should decay over time")
    }
    
    // MARK: - renderSweep basic properties
    
    func testRenderSweepSampleCount() {
        let samples = renderSweep(sampleRate: 48000.0, duration: 0.1, startFreq: 200.0, endFreq: 800.0, sweepDuration: 0.05, decayRate: 10.0)
        XCTAssertEqual(samples.count, Int(0.1 * 48000.0)) // 4800
    }
    
    func testRenderSweepDecays() {
        let samples = renderSweep(sampleRate: 48000.0, duration: 0.2, startFreq: 200.0, endFreq: 800.0, sweepDuration: 0.05, decayRate: 20.0)
        let firstHalf = Array(samples.prefix(samples.count / 2))
        let secondHalf = Array(samples.suffix(samples.count / 2))
        let firstPeak = firstHalf.map { abs($0) }.max() ?? 0.0
        let secondPeak = secondHalf.map { abs($0) }.max() ?? 0.0
        XCTAssertLessThan(secondPeak, firstPeak, "Sweep should decay over time")
    }
}
