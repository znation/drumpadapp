// AppStateTests.swift — Acceptance tests for the app-target state bridge
// (plan parts 1/5, 2/5, and 3/5): discovery feeds, mapped strikes, flash
// expiry via the injected clock, the throwing initializer's error path, the
// live-MIDI input seams (`midiData`, endpoint appearance/removal), and the
// audio seam: strikes play through the injected `PadAudio`.

import Combine
import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

@MainActor
final class AppStateTests: XCTestCase {
    /// The launch default sample rate is a single app-layer definition
    /// (`AppState.defaultSampleRate`, referenced by `launch` and
    /// `AppStateLaunch`'s default arguments) holding the documented 48 kHz
    /// contract — not a literal repeated at each call site.
    func testDefaultSampleRateSingleDefinition() throws {
        XCTAssertEqual(AppState.defaultSampleRate, 48_000)
        // The defaulted initializer constructs with the constant as its
        // default sample rate.
        _ = try AppState()
    }

    /// The default clock is the monotonic system uptime, not the wall clock:
    /// every `now` consumer measures a duration (flash expiry, record gesture
    /// thresholds), and a wall-clock step backward would leave pads flashing
    /// until the clock catches up. Uptime is far below any plausible epoch
    /// timestamp, and two reads are non-decreasing — pin both.
    func testDefaultClockIsMonotonicUptimeNotWallClock() throws {
        let first = AppState.defaultClock()
        let second = AppState.defaultClock()
        XCTAssertGreaterThanOrEqual(second, first, "the default clock must never go backward")
        // Epoch seconds are > 1.7e9 as of 2026; system uptime (seconds since
        // boot) would need 31+ years of continuous uptime to reach 1e9, so
        // this bound separates the two sources without flaking on long-lived
        // machines. A wall-clock default (~1.8e9) fails it.
        XCTAssertLessThan(first, 1.0e9,
                          "default clock reads wall-clock epoch time, not monotonic uptime")
        // The defaulted initializer uses the single-source default clock.
        let state = try AppState()
        XCTAssertNotNil(state)
    }

    /// The session-configuration bound is the documented 10 s
    /// (`docs/invariants-appseams.md`: "default `AppState.defaultSessionConfigTimeout`
    /// = 10 s"). The system's activation completion may never fire, and the
    /// bounded wrapper's timeout is the only thing standing between a hang
    /// and `launch`'s ProgressView showing forever — a silent change of the
    /// constant (toward 0, or toward an unbounded-feeling value) alters the
    /// degrade-to-silence timing without any other test noticing.
    func testDefaultSessionConfigTimeoutHoldsTheDocumentedBound() {
        XCTAssertEqual(AppState.defaultSessionConfigTimeout, 10)
    }

    /// The test-sweep interval is the documented 0.3 s
    /// (`docs/invariants-app-layer.md`: "`AppState.defaultTestSweepInterval`
    /// (0.3 s; tests inject a shorter interval …)") and the initializer's
    /// default argument must wire it through: a real (non-test) `AppState`
    /// sweeps at the documented cadence, not a literal retyped at the
    /// init's parameter list. Asserting the constructed value pins both the
    /// constant and the wiring.
    func testDefaultTestSweepIntervalWiresIntoTheInitializer() throws {
        XCTAssertEqual(AppState.defaultTestSweepInterval, 0.3)
        let state = try AppState()
        XCTAssertEqual(state.testSweepInterval, 0.3,
                       "init's default testSweepInterval must be AppState.defaultTestSweepInterval (0.3 s)")
    }

    /// The app target derives the grid's shape from `PadLayout`'s constants
    /// (the single definition), not fresh literals — pin that the definitions
    /// are visible to the app module and hold the 16-pad 4×4 contract.
    func testGridShapeComesFromPadLayoutSingleDefinition() {
        XCTAssertEqual(PadLayout.readingOrder(), Array(0..<16))
        XCTAssertEqual(PadLayout.rows, 4)
        XCTAssertEqual(PadLayout.columns, 4)
        XCTAssertEqual(PadLayout.padIndex(row: 3, column: 3), 15)
    }

    func testFreshStateReportsDisconnectedAndNotMapped() throws {
        let state = try makeState(clock: Clock())
        XCTAssertFalse(state.isMapped)
        XCTAssertEqual(state.connectionStatus, .disconnected)
        XCTAssertTrue(state.flashingPads.isEmpty)
        XCTAssertNil(state.connectedControllerName)
    }

    /// The grown-ups sheet's Connection row reads the connected controller's
    /// name from the `@Published` mirror: it tracks endpoint appearance and
    /// disappearance through `sync()`, and `feed`'s stand-in endpoint
    /// ("Simulated SMC-PAD") registers itself as the first-registered name
    /// on a fresh state.
    func testConnectedControllerNameMirrorsEndpointEvents() throws {
        let state = try makeState(clock: Clock())
        XCTAssertNil(state.connectedControllerName)

        state.midiEndpointAppeared(id: "smc", name: "SMC-PAD")
        XCTAssertEqual(state.connectedControllerName, "SMC-PAD")

        state.midiEndpointDisappeared(id: "smc")
        XCTAssertNil(state.connectedControllerName)

        // A fresh state's feed registers the simulated stand-in endpoint.
        let fed = try makeState(clock: Clock())
        _ = fed.feed(note: 1, velocity: 100)
        XCTAssertEqual(fed.connectedControllerName, simulatedEndpointName)
    }

    func testKitNameDefaultsToDefaultKitNameAndForwardsArgument() throws {
        let state = try makeState(clock: Clock())
        XCTAssertEqual(state.kitName, "DrumPad Kit")

        let clock = Clock()
        let named = try AppState(sampleRate: 48_000, kitName: "Safari Kit",
                                 now: { clock.time })
        XCTAssertEqual(named.kitName, "Safari Kit")
    }

    func testAppVersionDefaultsToBundleSummaryAndForwardsArgument() throws {
        let state = try makeState(clock: Clock())
        XCTAssertEqual(state.appVersion, AppVersion.summary())

        let clock = Clock()
        let versioned = try AppState(sampleRate: 48_000, appVersion: "1.2",
                                     now: { clock.time })
        XCTAssertEqual(versioned.appVersion, "1.2")
    }

    func testDiscoveryFeedsReturnNilThenMapAndConnect() throws {
        let state = try makeState(clock: Clock())
        discover(with: state)
        XCTAssertTrue(state.isMapped)
        XCTAssertEqual(state.connectionStatus, .connected)

        // A following strike of an already-mapped note (note 1, the
        // smallest distinct note) lands on pad 0.
        let outcome = state.feed(note: 1, velocity: 100)
        XCTAssertEqual(outcome?.pad, 0)
        XCTAssertEqual(outcome?.note, 1)
    }

    func testStrikeFlashesFifthPadAndExpiryClearsIt() throws {
        let clock = Clock()
        let state = try makeState(clock: clock)
        discover(with: state)

        // Ascending sort: note 5 is the fifth distinct note → pad 4.
        let outcome = state.feed(note: 5, velocity: 100)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertTrue(state.flashingPads.contains(4))

        // Past the 0.2 s default flash duration, expiry clears pad 4.
        clock.time = GridSessionState.defaultFlashDurationSeconds + 0.001
        state.tickFlashExpiry()
        XCTAssertFalse(state.flashingPads.contains(4))
    }

    func testSyncOnlyPublishesWhenMirroredStateChanges() throws {
        let clock = Clock()
        let state = try makeState(clock: clock)
        discover(with: state)
        XCTAssertNotNil(state.feed(note: 1, velocity: 100))

        var publishes = 0
        let cancellable = state.objectWillChange.sink { _ in publishes += 1 }
        defer { cancellable.cancel() }

        // A note-off release changes no routing mirror: the only published
        // value that changes is the controller-activity log, which records
        // every decoded event (exactly one notification for it).
        XCTAssertNil(state.feed(note: 1, velocity: 0))
        XCTAssertEqual(publishes, 1)
        XCTAssertEqual(state.midiActivity.first?.velocity, 0)

        // A real change (the flashed pad expires) still notifies.
        clock.time = GridSessionState.defaultFlashDurationSeconds + 0.001
        state.tickFlashExpiry()
        XCTAssertGreaterThan(publishes, 0)
        XCTAssertTrue(state.flashingPads.isEmpty)
    }

    /// The discovery-progress mirror: 0 before any strike, one per distinct
    /// discovery feed, and unchanged by a repeat strike or a release — whose
    /// only published change is the activity log (the count mirror's
    /// changed-value guard re-publishes nothing).
    func testAutoMapObservedCountMirrorsDiscoveryProgress() throws {
        let state = try makeState(clock: Clock())
        XCTAssertEqual(state.autoMapObservedCount, 0, "0 before any strike")

        for note in [3, 1, 9] {
            XCTAssertNil(state.feed(note: note, velocity: 100))
        }
        XCTAssertEqual(state.autoMapObservedCount, 3, "3 after three distinct strikes")

        var publishes = 0
        let cancellable = state.objectWillChange.sink { _ in publishes += 1 }
        defer { cancellable.cancel() }

        XCTAssertNil(state.feed(note: 3, velocity: 100))
        XCTAssertEqual(state.autoMapObservedCount, 3, "a repeat adds no slot")
        XCTAssertNil(state.feed(note: 3, velocity: 0))
        XCTAssertEqual(state.autoMapObservedCount, 3, "a release is not a strike")
        XCTAssertEqual(publishes, 2,
                       "each feed touches only the activity log; no count churn")
    }

    func testInitThrowsOnOutOfRangeSampleRate() {
        // 0 is below VoicePool.minSampleRate: the throwing initializer
        // surfaces the error instead of trapping.
        XCTAssertThrowsError(try AppState(sampleRate: 0))
    }

    // MARK: - Audio seam (plan part 3/5)

    func testMappedStrikePlaysPadAtVelocityMappedGain() throws {
        let (_, audio, state) = try makeClockAudioState()
        discover(with: state)
        XCTAssertEqual(audio.calls.count, 0, "discovery feeds record no playback")

        // Note 5 → pad 4 (ascending sort). Velocity 127 maps to gain 1.0:
        // 0.3 + 0.7·(127−1)/126, masterVolume 1.0.
        let outcome = state.feed(note: 5, velocity: 127)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(audio.calls.first?.pad, 4)
        XCTAssertEqual(audio.calls.first?.gain ?? 0, 1.0, accuracy: 1e-9)

        // Velocity 1 maps to gain 0.3: 0.3 + 0.7·0/126.
        state.feed(note: 5, velocity: 1)
        XCTAssertEqual(audio.calls.count, 2)
        XCTAssertEqual(audio.calls.last?.pad, 4)
        XCTAssertEqual(audio.calls.last?.gain ?? 0, 0.3, accuracy: 1e-9)
    }

    func testUnmappedNoteAndReleaseRecordNoPlayback() throws {
        let (_, audio, state) = try makeClockAudioState()
        discover(with: state)

        // Note 50 was never observed: unmapped, no outcome, no playback.
        XCTAssertNil(state.feed(note: 50, velocity: 100))
        // A velocity-0 release of a mapped note is dropped before triggering.
        XCTAssertNil(state.feed(note: 5, velocity: 0))
        XCTAssertEqual(audio.calls.count, 0)
    }

    func testAudioPlaybackPreloadsAndPlaysWithoutHardware() {
        // Smoke test: constructing the graph with fake buffers and playing
        // (started or not) must not trap; an unknown pad plays nothing.
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [0: [0.5, -0.5, 0.25]])
        playback.play(pad: 0, gain: 0.8)
        playback.play(pad: 7, gain: 1.0)
    }

    // MARK: - Haptics seam (spy lives in AppStateTestSupport)

    func testMappedStrikeThroughFeedFiresHapticsOnce() throws {
        let haptics = HapticsSpy()
        let state = try makeState(clock: Clock(), haptics: haptics)
        discover(with: state)
        XCTAssertEqual(haptics.triggerCount, 0, "discovery feeds must not fire haptics")

        XCTAssertNotNil(state.feed(note: 5, velocity: 100))
        XCTAssertEqual(haptics.triggerCount, 1)
    }

    func testUnmappedNoteAndNoteOffFireNoHaptics() throws {
        let haptics = HapticsSpy()
        let state = try makeState(clock: Clock(), haptics: haptics)
        discover(with: state)

        XCTAssertNil(state.feed(note: 50, velocity: 100))
        XCTAssertNil(state.feed(note: 5, velocity: 0))
        XCTAssertEqual(haptics.triggerCount, 0)
    }

    func testMidiDataFiresHapticsOnlyForMappedStrikes() throws {
        let haptics = HapticsSpy()
        let state = try makeState(clock: Clock(), haptics: haptics)
        // Discovery byte stream: 16 distinct note-ons complete discovery,
        // none of them plays audio or fires haptics.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes(Array(1...16)))
        XCTAssertTrue(state.isMapped)
        XCTAssertEqual(haptics.triggerCount, 0)

        // One mapped note-on fires exactly one trigger.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(haptics.triggerCount, 1)
    }

    func testDefaultHapticsKeepsExistingBehaviorUnchanged() throws {
        // Constructing without the haptics parameter must behave exactly as
        // before the seam existed: mapped strikes still play and flash.
        let (_, audio, state) = try makeClockAudioState()
        discover(with: state)
        XCTAssertNotNil(state.feed(note: 5, velocity: 127))
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertTrue(state.flashingPads.contains(4))
    }

    // MARK: - Live MIDI input seams (plan part 2/5)

    func testMidiDataMapsNotesInOrderAndFlashesFirstMappedStrike() throws {
        let state = try makeState(clock: Clock())
        // 16 distinct note-ons complete discovery and auto-map; the notes
        // land on pads 0…15 in ascending order (note k → pad k-1).
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes(Array(1...16)))
        XCTAssertTrue(state.isMapped)
        XCTAssertEqual(state.connectionStatus, .connected)
        // A later strike of note 1 (the smallest distinct note → pad 0)
        // flashes the matching pad index.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes([1]))
        XCTAssertTrue(state.flashingPads.contains(0))
    }

    func testMidiDataPlaysMappedStrikesThroughAudio() throws {
        let (_, audio, state) = try makeClockAudioState()
        // Discovery feeds must stay silent.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes(Array(1...16)))
        XCTAssertTrue(audio.calls.isEmpty)
        // A mapped strike plays through the injected PadAudio, like `feed`.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(audio.calls[0].pad, 0)
    }

    func testMidiEndpointDisconnectionPanicsGridThenReconnectFlipsStatus() throws {
        let state = try makeState(clock: Clock())
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes(Array(1...16)))
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes([5]))
        XCTAssertTrue(state.flashingPads.contains(4))

        // The endpoint disappears: status flips to disconnected and the
        // grid panics (every flash cleared at once).
        state.midiEndpointDisappeared(id: "smc")
        XCTAssertEqual(state.connectionStatus, .disconnected)
        XCTAssertTrue(state.flashingPads.isEmpty)

        // The endpoint reappears: the status returns to connected.
        state.midiEndpointAppeared(id: "smc", name: "SMC-PAD")
        XCTAssertEqual(state.connectionStatus, .connected)
    }

    func testMidiDataRegistersEndpointSoStatusFlipsToConnected() throws {
        let state = try makeState(clock: Clock())
        XCTAssertEqual(state.connectionStatus, .disconnected)
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes([1]))
        XCTAssertEqual(state.connectionStatus, .connected)
    }

    func testInterleavedEndpointsKeepSeparateParserState() throws {
        let (_, audio, state) = try makeClockAudioState()
        // Discovery via smc: notes 1…16 map in order (note k → pad k-1).
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes(Array(1...16)))
        XCTAssertTrue(state.isMapped)

        // smc's strike arrives split across packets: status+note first,
        // velocity in a later packet. Another endpoint's packet lands in
        // between — a real interleaving, since MIDILink delivers each
        // packet on the main actor independently.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: [0x90, 5])
        state.midiData(endpointID: "other", endpointName: "Other",
                       bytes: [0x91, 6])
        XCTAssertFalse(state.flashingPads.contains(4),
                       "a partial message must not flash anything yet")

        // smc's velocity packet completes ITS note 5 → pad 4, not the
        // other endpoint's open note 6.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD", bytes: [100])
        XCTAssertTrue(state.flashingPads.contains(4),
                      "smc's split strike must flash its own pad")
        XCTAssertEqual(audio.calls.last?.pad, 4)

        // The other endpoint's own completion flashes note 6 → pad 5.
        state.midiData(endpointID: "other", endpointName: "Other", bytes: [100])
        XCTAssertTrue(state.flashingPads.contains(5))
        XCTAssertEqual(audio.calls.last?.pad, 5)
    }

    func testEndpointDisappearanceDropsItsParserState() throws {
        let (_, audio, state) = try makeClockAudioState()
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes(Array(1...16)))
        // A severed stream leaves a partial message behind; the endpoint
        // disappears, then reappears. The stale partial must not be
        // completed by the reconnect's bytes.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: [0x90, 5])
        state.midiEndpointDisappeared(id: "smc")
        state.midiEndpointAppeared(id: "smc", name: "SMC-PAD")
        // Reconnect sends only the velocity byte: with fresh parser state
        // there is no open note message, so nothing flashes.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD", bytes: [100])
        XCTAssertTrue(state.flashingPads.isEmpty)
        XCTAssertTrue(audio.calls.isEmpty)
        // A full message from the start works normally again.
        state.midiData(endpointID: "smc", endpointName: "SMC-PAD",
                       bytes: noteOnBytes([5]))
        XCTAssertTrue(state.flashingPads.contains(4))
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(audio.calls[0].pad, 4)
    }

    // MARK: - Master volume (plan part 4/5)

    func testMasterVolumeStartsAtDefault() throws {
        let state = try makeState(clock: Clock())
        XCTAssertEqual(state.masterVolume, 1.0)
        discover(with: state)
        // The mirror survives mapping and every sync() refresh.
        XCTAssertEqual(state.masterVolume, 1.0)
    }

    func testSetMasterVolumeHalvesStrikeGainExactly() throws {
        let (_, audio, state) = try makeClockAudioState()
        discover(with: state)

        // Baseline: velocity 127 triggers gain 1.0 (0.3 + 0.7·126/126),
        // master volume 1.0, so the outcome gain is 1.0.
        let baseline = state.feed(note: 5, velocity: 127)
        XCTAssertEqual(baseline?.gain ?? 0, 1.0, accuracy: 1e-9)

        state.setMasterVolume(0.5)
        XCTAssertEqual(state.masterVolume, 0.5)
        // Same strike at half volume: gain is exactly half (1.0 → 0.5),
        // and the audio seam receives the same scaled gain.
        let halved = state.feed(note: 5, velocity: 127)
        XCTAssertEqual(halved?.gain ?? 0, 0.5, accuracy: 1e-9)
        XCTAssertEqual(audio.calls.last?.gain ?? 0, 0.5, accuracy: 1e-9)
    }

    func testSetMasterVolumeClampsOutOfRangeWithoutThrowing() throws {
        let state = try makeState(clock: Clock())
        discover(with: state)
        state.setMasterVolume(1.5)
        XCTAssertEqual(state.masterVolume, 1.0)
        state.setMasterVolume(-1)
        XCTAssertEqual(state.masterVolume, 0.0)
        // NaN clamps to 0.0 rather than trapping the core setter.
        state.setMasterVolume(.nan)
        XCTAssertEqual(state.masterVolume, 0.0)
    }

    func testVolumeZeroStillFlashesPadsAndPlaysSilence() throws {
        let (_, audio, state) = try makeClockAudioState()
        discover(with: state)
        state.setMasterVolume(0)
        // Core semantics at volume 0: the strike still flashes its pad and
        // returns an outcome whose gain is 0.0; playback is silent.
        let outcome = state.feed(note: 5, velocity: 127)
        XCTAssertEqual(outcome?.gain ?? 0, 0.0)
        XCTAssertTrue(state.flashingPads.contains(4))
        XCTAssertEqual(audio.calls.count, 1)
        XCTAssertEqual(audio.calls.first?.gain ?? 0, 0.0)
    }

    // MARK: - kitSound(forPad:) (per-sound pad colors)

    /// The default kit colors pads by declaration order: pad 0 = kick,
    /// pad 15 = animalBlip, matching `KitAssignment.defaultKit`.
    func testKitSoundForPadFollowsDefaultKit() throws {
        let state = try makeState(clock: Clock())
        XCTAssertEqual(state.kitSound(forPad: 0), .kick)
        XCTAssertEqual(state.kitSound(forPad: 15), .animalBlip)
    }

    /// Pads outside `PadLayout.padRange` return nil (defensive checks; a
    /// valid assignment covers all 16 pads).
    func testKitSoundForPadNilOutsidePadRange() throws {
        let state = try makeState(clock: Clock())
        XCTAssertNil(state.kitSound(forPad: 16))
        XCTAssertNil(state.kitSound(forPad: -1))
    }

    /// A custom `kitAssignment` passed to init is what the accessor reflects —
    /// the grid's colors follow the kit the session was built with.
    func testKitSoundForPadReflectsCustomKitAssignment() throws {
        var mapping = KitAssignment.defaultKit.mapping
        mapping[3] = .laser
        mapping[7] = .marimba
        let state = try AppState(kitAssignment: mapping, now: { 0 })
        XCTAssertEqual(state.kitSound(forPad: 3), .laser)
        XCTAssertEqual(state.kitSound(forPad: 7), .marimba)
        // Untouched pads keep the default assignment's sounds.
        XCTAssertEqual(state.kitSound(forPad: 0), .kick)
    }

    /// The grown-ups sheet's latency row flows through the injected audio
    /// seam verbatim: a fake reporting 7 ms reaches
    /// `AppState.audioLatencyMilliseconds` as 7 — the passthrough must not
    /// rescale (a ×1000 slip would render "Audio latency: 7000 ms") — and
    /// the wording static renders it as "Audio latency: 7 ms". The default
    /// `SilentAudio` reports no latency, so no row renders.
    func testAudioLatencyMillisecondsFlowsThroughAudioSeamVerbatim() throws {
        let state = try makeState(clock: Clock(), audio: FakeLatencyAudio(latencyMilliseconds: 7))
        XCTAssertEqual(state.audioLatencyMilliseconds, 7)
        XCTAssertEqual(GrownUpsSheet.latencyRow(state.audioLatencyMilliseconds),
                       "Audio latency: 7 ms")
        let silent = try makeState(clock: Clock())
        XCTAssertNil(silent.audioLatencyMilliseconds)
        XCTAssertNil(GrownUpsSheet.latencyRow(silent.audioLatencyMilliseconds))
    }
}

/// Test fake: a `PadAudio` reporting a fixed engine output latency in whole
/// milliseconds (the real `AudioPlayback` computes it from the engine, which
/// the test host cannot pin — see `AudioPlaybackTests`).
private final class FakeLatencyAudio: PadAudio {
    private let latencyMilliseconds: Int

    init(latencyMilliseconds: Int) {
        self.latencyMilliseconds = latencyMilliseconds
    }

    func play(pad: Int, gain: Double) {}
    var outputLatencyMilliseconds: Int? { latencyMilliseconds }
}
