// AudioSessionConfigTests.swift — pins the activation guarantee: the
// synchronous `setActive` path must run off the main thread so a launch-time
// activation cannot block the UI (the `AVAudioSession_iOS.mm` "can lead to UI
// unresponsiveness" warning), and the iOS backend must stay clear of the
// completion-handler activate overload the CI runner's iOS 26 SDK marks
// unavailable.

import XCTest
@testable import DrumPadApp

/// Test fake: a session configuration that never completes on its own — the
/// hang the bounded wrapper exists for. The sleep is cooperative
/// (cancellable), so a cancelled configuration task ends promptly.
private final class HangingAudioSessionConfig: AudioSessionConfiguring, @unchecked Sendable {
    private(set) var wasCancelled = false

    func configureForPlayRecord() async throws {
        do {
            try await Task.sleep(nanoseconds: 3_600_000_000_000) // an hour
        } catch is CancellationError {
            wasCancelled = true
            throw CancellationError()
        }
    }
}

final class AudioSessionConfigTests: XCTestCase {
    func testPerformOffMainRunsWorkOffTheMainThread() async throws {
        // Would fail under the old shape: a synchronous activation executed
        // directly on the caller's (main) thread.
        let ranOffMain = try await performOffMain { () -> Bool in
            !Thread.isMainThread
        }
        XCTAssertTrue(ranOffMain, "work must not run on the main thread")
    }

    func testPerformOffMainReturnsTheWorkResult() async throws {
        let value = try await performOffMain { 42 }
        XCTAssertEqual(value, 42)
    }

    func testPerformOffMainPropagatesTheWorkError() async throws {
        struct Boom: Error {}
        do {
            _ = try await performOffMain { () -> Int in throw Boom() }
            XCTFail("expected the work's error to propagate")
        } catch {
            XCTAssertTrue(error is Boom)
        }
    }

    @MainActor
    func testBoundedConfigureThrowsTimeoutWhenTheConfigurationHangs() async throws {
        // The hang the bound exists for (found by the robustness role
        // 2026-12-11): the system's activation completion may never fire, so
        // the configuration await may never resume. Without the bound, launch
        // shows its ProgressView forever; with it the timeout wins the race
        // and the caller's degrade contract takes over.
        let fake = HangingAudioSessionConfig()
        let started = Date()
        do {
            try await fake.configureForPlayRecord(boundedBy: 0.05)
            XCTFail("expected the timeout to throw")
        } catch {
            guard case AudioSessionConfigError.timeout(let seconds) = error else {
                return XCTFail("expected .timeout, got \(error)")
            }
            XCTAssertEqual(seconds, 0.05)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 2,
                          "the timeout must fire at the bound, not wait the hang out")
        // The configuration task is cancelled after the timeout resolves, so
        // a cooperative configuration does not keep running behind the
        // degrade. Let the main actor drain the cancelled task first
        // (spinUntil is @MainActor; this test pins itself to the main actor
        // so the poll closure may capture `fake`).
        await spinUntil({ fake.wasCancelled }, budget: 50)
        XCTAssertTrue(fake.wasCancelled,
                      "the hung configuration task must be cancelled on timeout")
    }

    func testBoundedConfigurePropagatesTheConfigurationError() async throws {
        // The bound must not rewrite outcomes: a throwing configuration
        // propagates its OWN error, not the timeout's — the caller logs the
        // real failure stage.
        struct Boom: Error {}
        final class ThrowingConfig: AudioSessionConfiguring, @unchecked Sendable {
            func configureForPlayRecord() async throws { throw Boom() }
        }
        do {
            try await ThrowingConfig().configureForPlayRecord(boundedBy: 5)
            XCTFail("expected the configuration's error to propagate")
        } catch {
            XCTAssertTrue(error is Boom,
                          "a fast configuration failure must surface as itself, not a timeout")
        }
    }

    /// The bound's zero edge: a zero bound leaves no wait at all, so the
    /// timeout must fire at the bound — a misconfigured launch degrades
    /// immediately instead of waiting the hang out (the unbounded-await
    /// failure the bound exists for, at its limit).
    func testZeroBoundFiresTheTimeoutAtTheBound() async {
        await assertNonPositiveBoundFiresTimeout(bound: 0,
            message: "a zero bound must fire at the bound, not wait the hang out")
    }

    /// The clamp's regression pin: `max(0, timeout)` guards the sleep's
    /// `UInt64` conversion — without it, a negative bound (e.g. a
    /// deadline-computed bound that went negative) traps the process at
    /// launch instead of degrading. With the clamp the negative bound
    /// behaves as the zero bound: the timeout fires at the bound.
    func testNegativeBoundBehavesAsTheZeroBoundInsteadOfTrapping() async {
        await assertNonPositiveBoundFiresTimeout(bound: -5,
            message: "a negative bound must fire at the clamped bound, not hang")
    }

    /// Shared pin for the two non-positive-bound edges above: a hang behind
    /// the bound must still produce `.timeout` at the bound (well under the
    /// 2 s slack), never a hang-out. Called by exactly the zero-bound and
    /// negative-bound tests; the 0.05 s hang test stays inline because it
    /// additionally pins the timeout's seconds value and the cancellation
    /// of the hung configuration task.
    private func assertNonPositiveBoundFiresTimeout(bound: Double, message: String) async {
        let fake = HangingAudioSessionConfig()
        let started = Date()
        do {
            try await fake.configureForPlayRecord(boundedBy: bound)
            XCTFail("bound \(bound) must throw the timeout, not wait the hang out")
        } catch {
            guard case AudioSessionConfigError.timeout = error else {
                return XCTFail("expected .timeout, got \(error)")
            }
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 2, message)
    }

    /// Compile-time pin: the protocol is `Sendable`, so the existential may
    /// cross into the bounded wrapper's configuration `Task` without a
    /// sending-race warning. The `any Sendable` upcast below fails to
    /// COMPILE if the protocol ever drops the `Sendable` requirement — an
    /// `any AudioSessionConfiguring` that does not refine `Sendable` cannot
    /// upcast.
    func testProtocolIsSendable() {
        let config: any AudioSessionConfiguring = NoAudioSessionConfig()
        let sendable: any Sendable = config
        XCTAssertNotNil(sendable)
    }

    func testTimeoutErrorDescriptionNamesTheBound() {
        // The invariants' error-description convention: the message names the
        // offending value — here, the bound that elapsed.
        XCTAssertEqual(AudioSessionConfigError.timeout(seconds: 10).localizedDescription,
                       "Audio session activation did not complete within 10.0 seconds")
    }

    /// The CI runner image's iOS 26 SDK marks the completion-handler
    /// `activate(options:completionHandler:)` unavailable, which fails the
    /// workflow's headless xcodebuild step — the only step that compiles the
    /// `#if os(iOS)` activation path, so the local SDK (newer) and the
    /// macOS build/test steps never see it. Pin the source clear of that API
    /// until the runner image ships an SDK that accepts it; reintroducing the
    /// call turns this test red even though every local gate stays green.
    func testIOSActivationAvoidsTheRunnerSDKUnavailableActivateOverload() throws {
        let source = try readRepoText("Sources/DrumPadApp/AudioSessionConfig.swift")
        XCTAssertFalse(
            source.contains("activate(options:"),
            "AudioSessionConfig.swift must not call activate(options:completionHandler:): "
                + "unavailable in the CI runner's iOS 26 SDK, failing the headless xcodebuild step")
    }
}
