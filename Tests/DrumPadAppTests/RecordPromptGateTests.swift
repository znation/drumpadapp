// RecordPromptGateTests.swift — Pins the first-launch mic pre-prompt's press
// routing, especially the orphaned-press fix: a press deferred behind the
// permission alert must be discarded when the drag that triggered it ends, so
// answering the alert can never arm a recording on a pad the child is no
// longer touching.

import XCTest
@testable import DrumPadApp

final class RecordPromptGateTests: XCTestCase {
    /// The orphaned-press regression: the drag ends before the alert is
    /// answered, so the deferred press is discarded and `answer` returns nil.
    /// Without the fix (dragEnded a no-op) the pending pad survives and this
    /// fails — exactly the unattended-recording defect.
    func testDragEndingBeforeTheAnswerDiscardsTheDeferredPress() {
        var gate = RecordPromptGate()
        XCTAssertEqual(gate.beginPress(pad: 3, permission: .notDetermined),
                       .showPrompt(3))
        gate.dragEnded(pad: 3)          // finger lifted while the alert shows
        XCTAssertNil(gate.answer(granted: true),
                     "an orphaned press must not arm a recording")
    }

    /// A drag ending on a DIFFERENT pad must not discard the pending press
    /// (the gate guards on `pendingPad == pad`). Catches a plausible bug where
    /// dragEnded clears unconditionally, ignoring which pad ended.
    func testDragEndedOnAnotherPadKeepsThePendingPress() {
        var gate = RecordPromptGate()
        XCTAssertEqual(gate.beginPress(pad: 3, permission: .notDetermined),
                       .showPrompt(3))
        gate.dragEnded(pad: 9)          // an unrelated pad's drag ends
        XCTAssertEqual(gate.answer(granted: true), 3,
                       "a different pad's drag-end must not orphan this press")
    }

    /// A press whose drag is still live when the alert is answered presses
    /// for real (the normal granted path is unchanged).
    func testAnswerWithLiveDragPressesThePendingPad() {
        var gate = RecordPromptGate()
        XCTAssertEqual(gate.beginPress(pad: 5, permission: .notDetermined),
                       .showPrompt(5))
        // no dragEnded — the finger is still down
        XCTAssertEqual(gate.answer(granted: true), 5)
    }

    /// A denied answer never presses, even with a live drag.
    func testDeniedAnswerPressesNothing() {
        var gate = RecordPromptGate()
        _ = gate.beginPress(pad: 2, permission: .notDetermined)
        XCTAssertNil(gate.answer(granted: false))
    }

    /// The pending press is consumed by the answer: a second answer presses
    /// nothing (the gate does not re-arm a stale pad).
    func testAnswerConsumesThePendingPress() {
        var gate = RecordPromptGate()
        _ = gate.beginPress(pad: 7, permission: .notDetermined)
        XCTAssertEqual(gate.answer(granted: true), 7)
        XCTAssertNil(gate.answer(granted: true))
    }

    /// A granted press presses immediately and never shows the prompt.
    func testGrantedPressPressesNowWithoutPrompt() {
        var gate = RecordPromptGate()
        XCTAssertEqual(gate.beginPress(pad: 9, permission: .granted), .pressNow(9))
        XCTAssertFalse(gate.promptShown)
    }

    /// The pre-prompt shows only on the first notDetermined press; a second
    /// notDetermined press is ignored (never re-prompts).
    func testPromptShowsOnlyOnce() {
        var gate = RecordPromptGate()
        XCTAssertEqual(gate.beginPress(pad: 1, permission: .notDetermined),
                       .showPrompt(1))
        XCTAssertEqual(gate.beginPress(pad: 4, permission: .notDetermined),
                       .ignore)
        XCTAssertTrue(gate.promptShown)
    }

    /// A denied press is ignored and never becomes pending.
    func testDeniedPressIsIgnored() {
        var gate = RecordPromptGate()
        XCTAssertEqual(gate.beginPress(pad: 6, permission: .denied), .ignore)
        XCTAssertNil(gate.answer(granted: true))
    }
}
