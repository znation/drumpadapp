// AppStateRecordStateTests.swift — Audition on commit, the audio seam, permission gates, restore,
// the recorded-pads/countdown mirrors, and record-gesture muting.

import XCTest
@testable import DrumPadApp
@testable import DrumPadCore

/// Box for a permission completion's result: the completion is
/// `@MainActor @Sendable`, so a captured `var` would warn "mutation of
/// captured var". `@unchecked Sendable` is sound because every access
/// (test and completion) runs on the main actor.
private final class PermissionResultBox: @unchecked Sendable {
    var value: Bool?
}

@MainActor
final class AppStateRecordStateTests: XCTestCase {
    // MARK: - Audition on commit

    /// A successful commit auditions the recorded pad once at master volume.
    /// With master volume set to 0.5, the audition gain is 0.5 (not 1.0).
    func testCommitAuditionsTheRecordedSoundOnceAtMasterVolume() async throws {
        let kit = try makeKit()
        kit.state.setMasterVolume(0.5)
        XCTAssertEqual(kit.state.masterVolume, 0.5)

        await longPress(kit)
        await releasePastMinimumDuration(kit)

        // Exactly one replace and one play (audition).
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.calls.count, 1)
        XCTAssertEqual(kit.audio.calls.first?.pad, 3)
        XCTAssertEqual(kit.audio.calls.first?.gain, 0.5,
                       "the audition gain tracks the session master volume")
    }

    // MARK: - Audio seam default

    func testSilentAudioNeedsNoReplaceImplementation() {
        // `SilentAudio` conforms without implementing `replace`: the default
        // protocol-extension no-op must keep it compiling and inert.
        let audio = SilentAudio()
        audio.replace(pad: 3, samples: [0.5, -0.25])
    }

    // MARK: - Permission gates

    func testDeniedPermissionBlocksRecordPressEntirely() async throws {
        let permission = FakePermission(status: .denied)
        let kit = try makeKit(permission: permission)
        await longPress(kit)

        // Denied: the press never reaches the session, so nothing arms, no
        // capture starts, and no buffer commits.
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.startCalls, 0)
        XCTAssertEqual(kit.mic.stopCalls, 0)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
        XCTAssertTrue(kit.audio.calls.isEmpty)
        let outcome = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(outcome?.voiceIsOverride, false)
    }

    func testNotDeterminedPressStartsNothingUntilPrePromptGrant() async throws {
        let permission = FakePermission(status: .notDetermined)
        let kit = try makeKit(permission: permission)

        // The first long-press shows the pre-prompt instead of recording:
        // the press is blocked until access is granted.
        await longPress(kit)
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.startCalls, 0)

        // The pre-prompt's confirm button triggers the system request; only
        // a granted result lets the gesture proceed (part-1 lifecycle).
        let box = PermissionResultBox()
        kit.state.requestMicPermission { box.value = $0 }
        XCTAssertEqual(permission.requestCalls, 1)
        XCTAssertEqual(box.value, true)

        // The blocked press never reached the session, so this press starts a
        // fresh pending long-press at 0.6 s; a tick at 1.2 s arms it.
        await kit.state.recordPress(pad: 3)
        kit.clock.time = 1.2
        await kit.state.tickRecordGesture()
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)
        kit.clock.time = 1.8  // release clock past the minimum-duration floor
        await kit.state.recordRelease()
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.stopCalls, 1)
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        XCTAssertEqual(kit.audio.calls.count, 1,
                       "the granted-permission commit auditions once")
    }

    func testNotDeterminedWithDeniedRequestStaysBlocked() async throws {
        let permission = FakePermission(status: .notDetermined)
        permission.grantResult = false
        let kit = try makeKit(permission: permission)

        let box = PermissionResultBox()
        kit.state.requestMicPermission { box.value = $0 }
        XCTAssertEqual(box.value, false)
        XCTAssertEqual(permission.status, .notDetermined, "a denied request never grants")

        await longPress(kit)
        XCTAssertNil(kit.state.recordingPad)
        XCTAssertEqual(kit.mic.startCalls, 0)
    }

    func testGrantedProviderRunsThePartOneLifecycleUnchanged() async throws {
        // Sanity anchor: the default (granted) provider is the state the
        // part-1 lifecycle tests run under — press arms at 0.6 s directly.
        let kit = try makeKit()
        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.mic.startCalls, 1)
    }

    /// `AppState.permissionStatus` is the seam RootView's pre-prompt ordering
    /// reads (`beginPress(pad:permission:)`), so it must mirror the injected
    /// provider's status exactly — including the flip a granted system request
    /// produces. A misrouted or frozen mirror would make RootView show the
    /// explanation alert on the wrong presses (or never suppress it).
    func testPermissionStatusMirrorsTheInjectedProvider() throws {
        // Granted: presses proceed, no prompt.
        let grantedKit = try makeKit(permission: FakePermission(status: .granted))
        XCTAssertEqual(grantedKit.state.permissionStatus, .granted)

        // Denied: RootView must not re-prompt.
        let deniedKit = try makeKit(permission: FakePermission(status: .denied))
        XCTAssertEqual(deniedKit.state.permissionStatus, .denied)

        // Not determined: RootView shows the pre-prompt on the first press.
        let undeterminedKit = try makeKit(permission: FakePermission(status: .notDetermined))
        XCTAssertEqual(undeterminedKit.state.permissionStatus, .notDetermined)

        // The mirror tracks the provider live: the pre-prompt's confirm runs
        // requestMicPermission, and a granted result flips the status so the
        // next press proceeds instead of prompting again.
        let box = PermissionResultBox()
        undeterminedKit.state.requestMicPermission { box.value = $0 }
        XCTAssertEqual(box.value, true)
        XCTAssertEqual(undeterminedKit.state.permissionStatus, .granted)

        // The default provider grants without any permission machinery.
        let defaultKit = try makeKit()
        XCTAssertEqual(defaultKit.state.permissionStatus, .granted)
    }

    // MARK: - Restore pad sounds

    /// Recording an override on pad 3, restoring, and striking pad 3's mapped
    /// note again returns the kit-default voice path: the outcome stops
    /// reporting the override and the strike's gain matches the gain the same
    /// note produced before the recording existed.
    func testRestorePadSoundsRevertsStrikeToKitDefaultPath() async throws {
        let kit = try makeKit()
        let before = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(before?.pad, 3)
        XCTAssertEqual(before?.voiceIsOverride, false)
        let strikesBeforeCommit = kit.audio.calls.count

        await longPress(kit)
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.audio.replaceCalls.count, 1)
        // One strike + one audition.
        XCTAssertEqual(kit.audio.calls.count, strikesBeforeCommit + 1,
                       "the commit auditions once on top of the pre-commit strike")
        let overridden = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(overridden?.voiceIsOverride, true)

        kit.state.restorePadSounds()

        let restored = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(restored?.pad, 3)
        XCTAssertEqual(restored?.voiceIsOverride, false)
        XCTAssertEqual(restored?.gain, before?.gain,
                       "the restored strike must render at the kit-default gain path")
    }

    /// A restore on a session with no recordings changes nothing observable:
    /// subsequent strikes behave identically to before the call.
    func testRestorePadSoundsWithoutRecordingsChangesNothing() throws {
        let kit = try makeKit()
        let before = kit.state.feed(note: 4, velocity: 100)

        kit.state.restorePadSounds()

        let after = kit.state.feed(note: 4, velocity: 100)
        XCTAssertEqual(after?.pad, before?.pad)
        XCTAssertEqual(after?.gain, before?.gain)
        XCTAssertEqual(after?.note, before?.note)
        XCTAssertEqual(after?.voiceIsOverride, before?.voiceIsOverride)
        XCTAssertEqual(after?.voiceIsOverride, false)
        XCTAssertTrue(kit.audio.replaceCalls.isEmpty)
    }

    /// A restore leaves remap bindings, master volume, and flash state
    /// intact: a remapped pad still routes to its remapped pad, strikes still
    /// render at the session's volume, and the struck pad is still flashing.
    func testRestorePadSoundsPreservesRemapVolumeAndFlash() throws {
        let kit = try makeKit()
        kit.state.startLearning(pad: 1)
        XCTAssertNil(kit.state.feed(note: 100, velocity: 100),
                     "the learn strike binds and is consumed")
        let unit = kit.state.feed(note: 100, velocity: 100)
        XCTAssertEqual(unit?.pad, 1)
        kit.state.setMasterVolume(0.5)
        let halved = kit.state.feed(note: 100, velocity: 100)
        XCTAssertEqual(halved?.gain, unit!.gain * 0.5)

        kit.state.restorePadSounds()

        XCTAssertTrue(kit.state.flashingPads.contains(1),
                      "the strike's flash must survive the restore")
        let after = kit.state.feed(note: 100, velocity: 100)
        XCTAssertEqual(after?.pad, 1, "the remap binding must survive the restore")
        XCTAssertEqual(after?.voiceIsOverride, false)
        XCTAssertEqual(after?.gain, halved!.gain,
                       "the master volume must survive the restore")
    }

    /// A restore that reverts at least one recording announces
    /// "Pad sounds restored" through the accessibility seam — exactly once,
    /// on top of the gesture's own arm/commit announcements — and empties
    /// the `recordedPads` mirror. A second consecutive restore reverts
    /// nothing and stays silent.
    func testRestorePadSoundsAnnouncesWhenRecordingsRevert() async throws {
        let (kit, announcer) = try makeAnnouncingKit()

        await longPress(kit)
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.state.recordedPads, [3])
        // The gesture already announced arm + commit on top of discovery's
        // connection flip; only the delta from here is the restore's.
        let beforeRestore = announcer.announcements.count

        kit.state.restorePadSounds()

        XCTAssertEqual(Array(announcer.announcements.dropFirst(beforeRestore)),
                       ["Pad sounds restored"],
                       "the restore must announce exactly once")
        XCTAssertEqual(kit.state.recordedPads, [])

        kit.state.restorePadSounds()

        XCTAssertEqual(Array(announcer.announcements.dropFirst(beforeRestore)),
                       ["Pad sounds restored"],
                       "a repeat restore reverts nothing and must stay silent")
    }

    /// A restore on a session with no recordings announces nothing — the
    /// no-op-paths-announce-nothing contract of the seam.
    func testRestorePadSoundsWithoutRecordingsAnnouncesNothing() throws {
        let (kit, announcer) = try makeAnnouncingKit()
        // Discovery's feeds already flipped the connection once and
        // completed auto-map once.
        XCTAssertEqual(announcer.announcements, harnessBaselineAnnouncements)

        kit.state.restorePadSounds()

        XCTAssertEqual(announcer.announcements, harnessBaselineAnnouncements,
                       "the no-recordings restore must add no announcement")
    }

    // MARK: - Recorded-pads mirror + Recordings-section wording

    /// The override-commit callback refreshes `recordedPads` the moment a
    /// recording lands — no further strike required — and `restorePadSounds()`
    /// empties it again. A freshly constructed state starts empty (nothing is
    /// persisted on this path).
    func testRecordedPadsMirrorFollowsCommitsAndRestore() async throws {
        let fresh = try makeState(clock: Clock())
        XCTAssertEqual(fresh.recordedPads, [], "a fresh state starts with no recordings")

        let kit = try makeKit()
        XCTAssertEqual(kit.state.recordedPads, [])

        await longPress(kit)
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.state.recordedPads, [3],
                       "the commit callback must refresh the mirror without a strike")

        // One more recording on another pad joins the list, still ascending.
        kit.clock.time = 0
        await kit.state.recordPress(pad: 0)
        kit.clock.time = 0.6
        await kit.state.tickRecordGesture()
        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.state.recordedPads, [0, 3])

        kit.state.restorePadSounds()
        XCTAssertEqual(kit.state.recordedPads, [])
    }

    /// The Recordings section's row wording is pinned to its static helper:
    /// recorded pads show as 1-based numbers matching the grid's 1…16 labels,
    /// and an empty list shows the no-recordings wording.
    func testRecordedPadsRowWording() {
        XCTAssertEqual(GrownUpsSheet.recordedPadsRow([2, 6]),
                       "Recorded this session: 3, 7")
        XCTAssertEqual(GrownUpsSheet.recordedPadsRow([0]),
                       "Recorded this session: 1")
        XCTAssertEqual(GrownUpsSheet.recordedPadsRow([]),
                       "No recordings yet — pads play their kit sounds.")
    }

    // MARK: - Countdown read-out mirror

    func testCountdownMirrorTracksRemainingSecondsAndStopsRepublishingWhenIdle() async throws {
        let kit = try makeKit()
        // A freshly constructed AppState reports no countdown.
        XCTAssertNil(kit.state.recordingSecondsRemaining)

        // Count every published value to pin "assign only when changed":
        // idle ticks must not add publications.
        var published: [Double?] = []
        let cancellable = kit.state.$recordingSecondsRemaining.sink { published.append($0) }
        // The sink publishes the current value once: nil.
        XCTAssertEqual(published.count, 1)
        XCTAssertNil(published[0])

        await longPress(kit)  // arms at the long-press threshold
        XCTAssertEqual(kit.state.recordingSecondsRemaining, 8.0)

        kit.clock.time = 2.6  // 2.0 s into the 8 s cap
        await kit.state.tickRecordGesture()
        XCTAssertEqual(try XCTUnwrap(kit.state.recordingSecondsRemaining), 6.0, accuracy: 1e-9)

        kit.clock.time = 7.6  // 7.0 s into the cap
        await kit.state.tickRecordGesture()
        XCTAssertEqual(try XCTUnwrap(kit.state.recordingSecondsRemaining), 1.0, accuracy: 1e-9)

        kit.clock.time = 8.6  // exactly 8.0 s of recording: the auto-cap tick
        await kit.state.tickRecordGesture()
        XCTAssertNil(kit.state.recordingSecondsRemaining)

        // Idle ticks after the cap: the mirror stays nil and does not
        // republish — the publication count is unchanged.
        kit.clock.time = 9.0
        await kit.state.tickRecordGesture()
        kit.clock.time = 9.4
        await kit.state.tickRecordGesture()
        XCTAssertEqual(published.count, 5)  // nil, 8, 6, 1, nil
        XCTAssertNil(published[4])
        cancellable.cancel()
    }

    // MARK: - Record gesture mutes playback output

    /// "While a record gesture is armed, playback output is silenced … and
    /// output returns the moment the gesture ends": arming past the threshold
    /// mutes exactly once with the mirror showing the pad; the release ends
    /// with a single un-mute, and the commit audition still plays after it
    /// (one `play` call at master volume — the un-mute is the last mute call,
    /// and the commit's audition runs after the gesture ends).
    func testRecordGestureMutesOutputWhileArmedAndUnmutesOnRelease() async throws {
        let kit = try makeKit()

        await longPress(kit)
        XCTAssertEqual(kit.state.recordingPad, 3)
        XCTAssertEqual(kit.audio.muteCalls, [true],
                       "arming past the threshold mutes output exactly once")

        await releasePastMinimumDuration(kit)
        XCTAssertEqual(kit.audio.muteCalls.first, true,
                       "arming past the threshold mutes output")
        XCTAssert(kit.audio.muteCalls.dropFirst().allSatisfy { !$0 },
                  "after the arm mute, every republished gesture state (release, "
                      + "post-commit nil) un-mutes — never another mute")
        XCTAssertEqual(kit.audio.calls.count, 1,
                       "the commit audition still plays after the un-mute")
        XCTAssertEqual(kit.audio.calls.first?.pad, 3)
        XCTAssertEqual(kit.audio.calls.first?.gain, kit.state.masterVolume)
    }

    /// "Output returns the moment the gesture ends" on the failure path:
    /// a capture that fails to start ends the gesture immediately, the last
    /// mute call is the un-mute, and `lastCaptureFailed` still reports the
    /// loss.
    func testCaptureStartFailureEndsGestureWithOutputUnmuted() async throws {
        let clock = Clock()
        let mic = FakeMic()
        mic.startError = NSError(domain: "drumpadapp-tests", code: 1)
        let audio = RecordingAudio()
        let state = try makeState(clock: clock, audio: audio, mic: mic)
        discover(with: state)

        clock.time = 0
        await state.recordPress(pad: 3)
        clock.time = 0.6
        await state.tickRecordGesture()

        XCTAssertNil(state.recordingPad, "the failed start ends the gesture")
        XCTAssertEqual(audio.muteCalls, [true, false],
                       "the failed start mutes on arm, then un-mutes as it ends")
        XCTAssertTrue(state.lastCaptureFailed,
                      "the failed start still reports the capture loss")
    }

    /// "Strikes with no recording armed never call `setOutputMuted`": the
    /// mute belongs to the record gesture alone — a plain strike leaves the
    /// output untouched.
    func testPlainStrikesNeverMuteOutput() async throws {
        let kit = try makeKit()
        XCTAssertNotNil(kit.state.feed(note: 4, velocity: 100))
        XCTAssertNotNil(kit.state.feed(note: 8, velocity: 64))
        XCTAssertTrue(kit.audio.muteCalls.isEmpty,
                      "a strike with no recording armed must not touch the mute")
    }
}
