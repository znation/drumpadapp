// PadSessionEndpointTests.swift — Multi-port routing, endpoint lifecycle, and the disconnect panic.

import XCTest
@testable import DrumPadCore

final class PadSessionEndpointTests: XCTestCase {
    // MARK: - Multi-port

    func testMultiPortOnlySelectedTrigger() throws {
        let (session, clock) = try makeMappedSession()

        // 3 notes from endpoint B (doesn't qualify, so A is selected).
        session.handle(PadEvent(note: 50, velocity: 100), from: endpointB)
        session.handle(PadEvent(note: 51, velocity: 100), from: endpointB)
        session.handle(PadEvent(note: 52, velocity: 100), from: endpointB)

        // Events from B should NOT trigger (B is not selected).
        clock.time = 1.0
        let outcomeB = session.handle(PadEvent(note: 50, velocity: 100), from: endpointB)
        XCTAssertNil(outcomeB)

        // Events from A should still trigger normally.
        clock.time = 1.0
        let outcomeA = session.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcomeA)
        XCTAssertEqual(outcomeA?.pad, 4)
    }

    func testMergedFallbackMultiPort() throws {
        let (session, clock) = try makeSession()

        // 5 notes from A, 7 from B — neither qualifies (need 16), so merged fallback.
        for note in 1...5 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        for note in 100...106 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        // Total: 12 distinct notes — still not 16, so not mapped yet.
        XCTAssertFalse(session.isMapped)

        // Add 4 more from A to reach 16 total distinct.
        for note in 6...9 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpoint)
        }
        // Now 16 distinct notes total — should be mapped.
        XCTAssertTrue(session.isMapped)

        // All notes from both endpoints should now route (merged fallback since
        // no single endpoint has 16). Note 1 is first ascending → pad 0.
        clock.time = 1.0
        let outcomeA = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcomeA)
        XCTAssertEqual(outcomeA?.pad, 0)

        // Note 100 is 6th ascending (after 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16 — wait,
        // notes are 1-9 from A and 100-106 from B. Sorted: 1,2,3,4,5,6,7,8,9,100,101,...,106.
        // Note 100 is index 9 → pad 9.
        let outcomeB = session.handle(PadEvent(note: 100, velocity: 100), from: endpointB)
        XCTAssertNotNil(outcomeB)
        XCTAssertEqual(outcomeB?.pad, 9)
    }

    func testEndpointCrossingQualificationAfterMappingJoinsGate()
    throws {
        // Discovery: 16 distinct notes arrive split across two endpoints —
        // notes 1–9 from A, notes 100–106 from B. Neither endpoint qualifies
        // alone (needs 16 distinct notes), so the mapper auto-maps on the
        // merged fallback and B's collector starts with only 7 notes.
        let (session, _) = try makeSession()
        autoMapMergedFallback(session)

        // A strike from B routes now: with no qualifier, the merged fallback
        // is the gate set. Note 100 is 10th ascending → pad 9.
        let mergedStrike = session.handle(PadEvent(note: 100, velocity: 100), from: endpointB)
        XCTAssertNotNil(mergedStrike)
        XCTAssertEqual(mergedStrike?.pad, 9)

        // After mapping, B keeps collecting until it crosses the 16-distinct
        // qualification threshold (its 16th distinct note arrives in the
        // loop above; the extra junk-range note 99 keeps arrival counts honest
        // while staying in range).
        for note in 107...115 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        session.handle(PadEvent(note: 99, velocity: 100), from: endpointB)

        // Now B qualifies alone, so A is no longer selected: a fresh strike
        // of a mapped A note must NOT trigger (the gate is the current
        // selection's notes, not the pre-crossing set).
        let staleStrike = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNil(staleStrike)

        // B's mapped notes still route through the freshly rebuilt gate set.
        let bStrike = session.handle(PadEvent(note: 100, velocity: 100), from: endpointB)
        XCTAssertNotNil(bStrike)
        XCTAssertEqual(bStrike?.pad, 9)
    }

    func testEndpointWithOutOfRangeNotesNeverQualifies()
    throws {
        // Steady state: notes 1–16 auto-mapped from A; the pad-note range
        // anchors at 1 (1–16) and A qualifies alone.
        let (session, clock) = try makeMappedSession()
        XCTAssertNotNil(session.handle(PadEvent(note: 1, velocity: 100), from: endpoint))

        // Register B first (endpoint registration is lifecycle-driven, not
        // event-driven; without it the tracker still reports disconnected).
        XCTAssertTrue(session.endpointAppeared(endpointB))

        // B accumulates 16 distinct notes post-map (64…79), but none lies
        // inside the derived range 1–16, so B never joins the selection —
        // even though its raw distinct-note count would satisfy the old
        // count-only rule.
        for note in 64...79 {
            session.handle(PadEvent(note: note, velocity: 100), from: endpointB)
        }
        clock.time = 1.0
        // B's strikes return nil: note 70 is not in the selection's gate
        // set, and neither is any of B's out-of-range notes.
        XCTAssertNil(session.handle(PadEvent(note: 70, velocity: 100), from: endpointB))
        XCTAssertNil(session.handle(PadEvent(note: 64, velocity: 100), from: endpointB))
        XCTAssertTrue(session.isMapped)

        // A keeps serving: its mapped strikes route normally while B
        // accumulates out-of-range notes.
        clock.time = 2.0
        let aOutcome = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(aOutcome)
        XCTAssertEqual(aOutcome?.pad, 0)

        // The session stays connected; B's presence is purely a selection
        // matter, not a lifecycle one.
        XCTAssertEqual(session.connectionStatus, .connected)
    }

    // MARK: - Endpoint lifecycle

    func testConnectionStatusFlipsOnEndpointLifecycle() throws {
        let (session, _) = try makeSession()

        // A fresh session reports disconnected.
        XCTAssertEqual(session.connectionStatus, .disconnected)

        // The first endpoint flips the status to connected.
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertEqual(session.connectionStatus, .connected)

        // A second endpoint does not change the status.
        XCTAssertFalse(session.endpointAppeared(endpointB))
        XCTAssertEqual(session.connectionStatus, .connected)

        // Removing one of two endpoints leaves it connected.
        XCTAssertFalse(session.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(session.connectionStatus, .connected)

        // Removing the last endpoint flips back to disconnected.
        XCTAssertTrue(session.endpointDisappeared(id: endpointB.id))
        XCTAssertEqual(session.connectionStatus, .disconnected)
    }

    func testUnknownEndpointDisappearanceIsNoOp() throws {
        let (session, _) = try makeSession()

        // An unknown id changes nothing and leaves the status disconnected.
        XCTAssertFalse(session.endpointDisappeared(id: "never-seen"))
        XCTAssertEqual(session.connectionStatus, .disconnected)

        // After a real registration, an unknown-id removal is still a no-op.
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertFalse(session.endpointDisappeared(id: "never-seen"))
        XCTAssertEqual(session.connectionStatus, .connected)

        // A following strike still routes normally (discovery unaffected).
        autoMap(session)
        let outcome = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 0)
    }

    func testDiscoveryHistorySurvivesTransientDisconnect() throws {
        // Never-disconnected session: notes 1–16 from `endpoint`, then struck.
        let (steady, _) = try makeMappedSession()
        let steadyOutcome = steady.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        XCTAssertNotNil(steadyOutcome)

        // Transient-disconnect session: same discovery, then the endpoint
        // disappears and re-appears before the strike.
        let (reconnect, _) = try makeMappedSession()
        XCTAssertTrue(reconnect.endpointAppeared(endpoint))
        XCTAssertTrue(reconnect.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(reconnect.connectionStatus, .disconnected)
        XCTAssertTrue(reconnect.endpointAppeared(endpoint))
        XCTAssertEqual(reconnect.connectionStatus, .connected)

        // The discovery history survived: the strike still returns an
        // outcome identical to the never-disconnected session's.
        let outcome = reconnect.handle(PadEvent(note: 5, velocity: 100), from: endpoint)
        assertOutcomesEqual(outcome, steadyOutcome)
    }

    func testEndpointDisappearanceDropsItsCollectorFromSelection() throws {
        // Endpoint A auto-maps alone (notes 1–16): A qualifies on its own
        // (16 distinct notes inside the derived range 1–16). Endpoint B then
        // appears and strikes a note that is mapped — note 5 — without
        // reaching 16 distinct notes, so B never joins the selection; its
        // note-5 strike routes through A's gate because note 5 is among A's
        // notes.
        let (session, clock) = try makeMappedSession()
        let bInfo = MIDIEndpointInfo(id: "C", name: "GhostSource", isSource: true)
        XCTAssertTrue(session.endpointAppeared(bInfo))
        clock.time = 1.0
        let routed = session.handle(PadEvent(note: 5, velocity: 100), from: bInfo)
        XCTAssertNotNil(routed, "precondition: B's note 5 routes while B is live")
        XCTAssertEqual(routed?.pad, 4)

        // B disappears for good: its notes leave the strike gate (its
        // collector goes dormant), so the gate is rebuilt from A's notes
        // only and B's stale note can no longer route.
        XCTAssertTrue(session.endpointDisappeared(id: bInfo.id))
        clock.time = 2.0
        // A's own strikes still route: B's collector only went dormant.
        let aOutcome = session.handle(PadEvent(note: 6, velocity: 100), from: endpoint)
        XCTAssertNotNil(aOutcome)
        XCTAssertEqual(aOutcome?.pad, 5)
    }

    func testRepeatedEndpointCyclesKeepSelectionBounded() throws {
        // Each disconnect/reconnect cycle of a cycling endpoint would append
        // a live collector if disappearance never marked it dormant, so the
        // gate would keep every stale note. With dormancy, the selection
        // after the cycles holds only the live endpoint plus the mapped one —
        // the last cycle's stale note can no longer pass the gate.
        let (session, clock) = try makeMappedSession()
        for cycle in 0..<5 {
            let cycling = MIDIEndpointInfo(id: "cycle-\(cycle)", name: "Cycling", isSource: true)
            session.endpointAppeared(cycling)
            session.handle(PadEvent(note: 5, velocity: 100), from: cycling)
            session.endpointDisappeared(id: cycling.id)
        }

        // One cycle survives: the cycling endpoint strikes mapped note 5
        // while live, then disappears for good — its notes go dormant, so its
        // stale note no longer passes the gate.
        let last = MIDIEndpointInfo(id: "last", name: "LastCycle", isSource: true)
        session.endpointAppeared(last)
        clock.time = 1.0
        XCTAssertNotNil(session.handle(PadEvent(note: 5, velocity: 100), from: last))
        XCTAssertTrue(session.endpointDisappeared(id: last.id))
        clock.time = 2.0
        // A's own strikes still route: only the vanished endpoints went
        // dormant.
        let aOutcome = session.handle(PadEvent(note: 6, velocity: 100), from: endpoint)
        XCTAssertNotNil(aOutcome)
        XCTAssertEqual(aOutcome?.pad, 5)
    }

    func testDisappearedEndpointStopsTriggeringUntilItReappears() throws {
        // Merged-fallback discovery: A holds notes 1–9, B holds 100–106; the
        // 16-distinct union completes auto-map (mapped on B's last strike).
        // Neither endpoint qualifies alone (16 is the qualification bar).
        let (session, _) = try makeSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertFalse(session.endpointAppeared(endpointB))
        autoMapMergedFallback(session)

        // A strike routed normally just before any lifecycle event.
        let before = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(before)
        XCTAssertEqual(before?.pad, 0)

        // B (a non-last endpoint) disappears: A's strikes still route.
        XCTAssertFalse(session.endpointDisappeared(id: endpointB.id))
        let after = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(after)
        XCTAssertEqual(after?.pad, 0)

        // A (the last endpoint) disappears: the grid panics — flashes are
        // cleared at once — and A's triggering goes off with it: a strike
        // from A returns nil and flashes nothing until A reappears.
        XCTAssertTrue(session.endpointDisappeared(id: endpoint.id))
        XCTAssertTrue(session.flashingPads.isEmpty)
        let afterDisconnect = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNil(afterDisconnect)
        XCTAssertFalse(session.isFlashing(pad: 0))

        // A reappears: its stored notes re-arm the gate without feeding the
        // mapper again — the same strike routes again, mapping intact.
        XCTAssertTrue(session.endpointAppeared(endpoint))
        let rearmed = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        XCTAssertNotNil(rearmed)
        XCTAssertEqual(rearmed?.pad, 0)
        XCTAssertTrue(session.isMapped)
    }

    // MARK: - Disconnect panic

    func testDisconnectPanicsGridImmediately() throws {
        let (session, clock) = try makeMappedSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertFalse(session.endpointAppeared(endpointB))

        // Strike notes 1 and 4 → pads 0 and 3 flash.
        clock.time = 1.0
        _ = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        _ = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertEqual(session.flashingPads, [0, 3])

        // Removing the non-last endpoint keeps the session connected and the
        // flashes untouched; the panic fires only on the flip to disconnected.
        XCTAssertFalse(session.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(session.connectionStatus, .connected)
        XCTAssertEqual(session.flashingPads, [0, 3])

        // Disappearing the last endpoint flips to disconnected and panics the
        // grid at once — no `advance(to:)` needed, even though the flash
        // expiry (1.2) still lies in the future.
        XCTAssertTrue(session.endpointDisappeared(id: endpointB.id))
        XCTAssertEqual(session.connectionStatus, .disconnected)
        XCTAssertEqual(session.flashingPads, [])
        XCTAssertFalse(session.isFlashing(pad: 0))
        XCTAssertFalse(session.isFlashing(pad: 3))
    }

    func testReconnectDoesNotReFlashAfterPanic() throws {
        let (session, clock) = try makeMappedSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))

        clock.time = 1.0
        _ = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        _ = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertTrue(session.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(session.flashingPads, [])

        // A new endpoint appears: status flips to connected, but the grid
        // stays empty — no re-flash on reconnect.
        let newEndpoint = MIDIEndpointInfo(id: "C", name: "ThirdCtrl", isSource: true)
        XCTAssertTrue(session.endpointAppeared(newEndpoint))
        XCTAssertEqual(session.connectionStatus, .connected)
        XCTAssertEqual(session.flashingPads, [])

        // The next struck mapped note flashes only its own pad.
        clock.time = 2.0
        let outcome = session.handle(PadEvent(note: 5, velocity: 100), from: newEndpoint)
        XCTAssertNotNil(outcome)
        XCTAssertEqual(outcome?.pad, 4)
        XCTAssertEqual(session.flashingPads, [4])
    }

    func testNonLastEndpointDisappearanceDoesNotPanic() throws {
        let (session, clock) = try makeMappedSession()
        XCTAssertTrue(session.endpointAppeared(endpoint))
        XCTAssertFalse(session.endpointAppeared(endpointB))

        clock.time = 1.0
        _ = session.handle(PadEvent(note: 1, velocity: 100), from: endpoint)
        _ = session.handle(PadEvent(note: 4, velocity: 100), from: endpoint)
        XCTAssertEqual(session.flashingPads, [0, 3])

        // Disappearing the first of two endpoints does not disconnect, and
        // the flashes survive.
        XCTAssertFalse(session.endpointDisappeared(id: endpoint.id))
        XCTAssertEqual(session.connectionStatus, .connected)
        XCTAssertEqual(session.flashingPads, [0, 3])
    }
}
