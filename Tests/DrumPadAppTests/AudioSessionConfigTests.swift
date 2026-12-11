// AudioSessionConfigTests.swift — pins the below-iOS-27 activation guarantee:
// the synchronous `setActive` path (unavailable asynchronously before iOS 27)
// must run off the main thread so a launch-time activation cannot block the
// UI (the `AVAudioSession_iOS.mm` "can lead to UI unresponsiveness" warning).

import XCTest
@testable import DrumPadApp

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
}
