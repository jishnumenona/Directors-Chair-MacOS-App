// DC-0199: the keys of the Record-a-take screen. R, Shift-R and Option-R ask
// for the three ways of recording; they are heard only in the screen's own
// window and never while something is being typed.
//
// DC-0202: A approves and Delete rejects the take being listened to, the
// arrows move to the take above and below, Command-plus and Command-minus
// size the line to say.

import AppKit
import XCTest
@testable import DirectorsChairServices
@testable import DirectorsChairViews

@MainActor
final class RecordTakeKeysTests: XCTestCase {
    func testRShiftRAndOptionRAskForTheThreeWaysOfRecording() {
        XCTAssertEqual(RecordTakeKey.asked(by: "r", keyCode: 15, modifiers: []), .record)
        XCTAssertEqual(RecordTakeKey.asked(by: "R", keyCode: 15, modifiers: [.shift]), .recordAgain)
        XCTAssertEqual(RecordTakeKey.asked(by: "r", keyCode: 15, modifiers: [.option]), .hearLineThenRecord)
        // Caps lock on is still the plain key.
        XCTAssertEqual(RecordTakeKey.asked(by: "R", keyCode: 15, modifiers: [.capsLock]), .record)
    }

    func testOtherKeysAndTheMenusOwnKeysAreLeftAlone() {
        XCTAssertNil(RecordTakeKey.asked(by: "r", keyCode: 15, modifiers: [.command]), "Command-R is the app's")
        XCTAssertNil(RecordTakeKey.asked(by: "r", keyCode: 15, modifiers: [.control]))
        XCTAssertNil(RecordTakeKey.asked(by: "r", keyCode: 15, modifiers: [.shift, .option]))
        XCTAssertNil(RecordTakeKey.asked(by: " ", keyCode: 49, modifiers: []), "the space bar is the app's")
        XCTAssertNil(RecordTakeKey.asked(by: "t", keyCode: 17, modifiers: []))
        // On a Latin keyboard laid out differently, the key in R's place types another letter.
        XCTAssertNil(RecordTakeKey.asked(by: "p", keyCode: 15, modifiers: []))
        // On a keyboard whose letters are not Latin, the key in R's place is the one.
        XCTAssertEqual(RecordTakeKey.asked(by: "ര", keyCode: 15, modifiers: []), .record)
        XCTAssertNil(RecordTakeKey.asked(by: "ര", keyCode: 17, modifiers: []))
    }

    func testAApprovesDeleteRejectsAndTheArrowsMoveThroughTheTakes() {
        XCTAssertEqual(RecordTakeKey.asked(by: "a", keyCode: 0, modifiers: []), .approve)
        XCTAssertEqual(RecordTakeKey.asked(by: "A", keyCode: 0, modifiers: [.capsLock]), .approve)
        XCTAssertNil(RecordTakeKey.asked(by: "A", keyCode: 0, modifiers: [.shift]))
        XCTAssertNil(RecordTakeKey.asked(by: "a", keyCode: 0, modifiers: [.command]), "Command-A is the app's")
        // On a keyboard whose letters are not Latin, the key in A's place is the one.
        XCTAssertEqual(RecordTakeKey.asked(by: "ോ", keyCode: 0, modifiers: []), .approve)
        XCTAssertNil(RecordTakeKey.asked(by: "q", keyCode: 0, modifiers: []), "a Latin keyboard laid out differently")

        XCTAssertEqual(RecordTakeKey.asked(by: "\u{7F}", keyCode: 51, modifiers: []), .reject, "Delete")
        XCTAssertEqual(RecordTakeKey.asked(by: "\u{F728}", keyCode: 117, modifiers: [.function]), .reject, "forward Delete")
        XCTAssertNil(RecordTakeKey.asked(by: "\u{7F}", keyCode: 51, modifiers: [.command]), "Command-Delete is the app's")
        XCTAssertNil(RecordTakeKey.asked(by: "\u{7F}", keyCode: 51, modifiers: [.option]))

        // The arrows carry two flags of their own; they are not modifiers held.
        XCTAssertEqual(RecordTakeKey.asked(by: "\u{F700}", keyCode: 126, modifiers: [.numericPad, .function]), .takeAbove)
        XCTAssertEqual(RecordTakeKey.asked(by: "\u{F701}", keyCode: 125, modifiers: [.numericPad, .function]), .takeBelow)
        XCTAssertNil(RecordTakeKey.asked(by: "\u{F700}", keyCode: 126, modifiers: [.shift, .numericPad, .function]))
        XCTAssertNil(RecordTakeKey.asked(by: "\u{F702}", keyCode: 123, modifiers: [.numericPad, .function]), "left is not ours")
        XCTAssertNil(RecordTakeKey.asked(by: "\u{F703}", keyCode: 124, modifiers: [.numericPad, .function]))
    }

    func testCommandPlusAndMinusSizeTheLineToSay() {
        XCTAssertEqual(RecordTakeKey.asked(by: "=", keyCode: 24, modifiers: [.command]), .largerWords, "the key plus is on")
        XCTAssertEqual(RecordTakeKey.asked(by: "+", keyCode: 24, modifiers: [.command, .shift]), .largerWords)
        XCTAssertEqual(RecordTakeKey.asked(by: "+", keyCode: 69, modifiers: [.command, .numericPad]), .largerWords, "the keypad's")
        XCTAssertEqual(RecordTakeKey.asked(by: "-", keyCode: 27, modifiers: [.command]), .smallerWords)
        XCTAssertEqual(RecordTakeKey.asked(by: "-", keyCode: 78, modifiers: [.command, .numericPad]), .smallerWords)
        // Without Command they are characters, and with more held they are the app's.
        XCTAssertNil(RecordTakeKey.asked(by: "=", keyCode: 24, modifiers: []))
        XCTAssertNil(RecordTakeKey.asked(by: "-", keyCode: 27, modifiers: []))
        XCTAssertNil(RecordTakeKey.asked(by: "=", keyCode: 24, modifiers: [.command, .option]))
        XCTAssertNil(RecordTakeKey.asked(by: "-", keyCode: 27, modifiers: [.command, .control]))
        XCTAssertNil(RecordTakeKey.asked(by: "0", keyCode: 29, modifiers: [.command]))
    }

    /// A window with the listener in it, and what the keys asked for.
    private func desk(isOn: Bool = true, canHearLineBefore: Bool = true, isBusy: Bool = false)
        -> (window: NSWindow, catcher: RTKeyCatcher, asked: () -> [String]) {
        final class Heard { var all: [String] = [] }
        let heard = Heard()
        var actions = RecordTakeActions()
        actions.record = { heard.all.append("record") }
        actions.recordAgain = { heard.all.append("again") }
        actions.hearLineThenRecord = { heard.all.append("line first") }
        actions.approveChosen = { heard.all.append("approve") }
        actions.rejectChosen = { heard.all.append("reject") }
        actions.chooseNeighbour = { heard.all.append($0 < 0 ? "up" : "down") }
        actions.resizeWords = { heard.all.append($0 > 0 ? "larger" : "smaller") }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let catcher = RTKeyCatcher()
        catcher.isOn = isOn
        catcher.canHearLineBefore = canHearLineBefore
        catcher.isBusy = isBusy
        catcher.actions = actions
        window.contentView?.addSubview(catcher)
        return (window, catcher, { heard.all })
    }

    func testTheKeysAskOnceEachInTheScreensOwnWindow() {
        let desk = desk()
        defer { desk.catcher.removeFromSuperview() }
        XCTAssertTrue(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: desk.window))
        XCTAssertTrue(desk.catcher.answers(characters: "R", keyCode: 15, modifiers: [.shift], isRepeat: false, in: desk.window))
        XCTAssertTrue(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [.option], isRepeat: false, in: desk.window))
        XCTAssertEqual(desk.asked(), ["record", "again", "line first"])

        // Held down, the key is still ours (it types nothing) but asks nothing more.
        XCTAssertTrue(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: true, in: desk.window))
        XCTAssertEqual(desk.asked().count, 3)

        // Pressed in another window (a menu's list, a sheet), it is not ours.
        let other = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        other.isReleasedWhenClosed = false
        XCTAssertFalse(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: other))
        XCTAssertFalse(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: nil))
        XCTAssertFalse(desk.catcher.answers(characters: "t", keyCode: 17, modifiers: [], isRepeat: false, in: desk.window))
        XCTAssertEqual(desk.asked().count, 3)
    }

    /// One press of each of the keys that choose, judge and size, in order.
    private func pressTheOtherKeys(_ desk: (window: NSWindow, catcher: RTKeyCatcher, asked: () -> [String]),
                                   isRepeat: Bool = false) -> [Bool] {
        let arrow: NSEvent.ModifierFlags = [.numericPad, .function]
        return [
            desk.catcher.answers(characters: "a", keyCode: 0, modifiers: [], isRepeat: isRepeat, in: desk.window),
            desk.catcher.answers(characters: "\u{7F}", keyCode: 51, modifiers: [], isRepeat: isRepeat, in: desk.window),
            desk.catcher.answers(characters: "\u{F700}", keyCode: 126, modifiers: arrow, isRepeat: isRepeat, in: desk.window),
            desk.catcher.answers(characters: "\u{F701}", keyCode: 125, modifiers: arrow, isRepeat: isRepeat, in: desk.window),
            desk.catcher.answers(characters: "=", keyCode: 24, modifiers: [.command], isRepeat: isRepeat, in: desk.window),
            desk.catcher.answers(characters: "-", keyCode: 27, modifiers: [.command], isRepeat: isRepeat, in: desk.window)
        ]
    }

    func testTheKeysThatChooseJudgeAndSizeAskInTheScreensOwnWindow() {
        let desk = desk()
        defer { desk.catcher.removeFromSuperview() }
        XCTAssertEqual(pressTheOtherKeys(desk), Array(repeating: true, count: 6))
        XCTAssertEqual(desk.asked(), ["approve", "reject", "up", "down", "larger", "smaller"])

        // Held down: the arrows go on through the takes and the words go on
        // growing; a take is approved or rejected once.
        XCTAssertEqual(pressTheOtherKeys(desk, isRepeat: true), Array(repeating: true, count: 6), "still ours: they type nothing")
        XCTAssertEqual(Array(desk.asked().dropFirst(6)), ["up", "down", "larger", "smaller"])

        // Pressed in another window, none is ours.
        let other = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        other.isReleasedWhenClosed = false
        XCTAssertFalse(desk.catcher.answers(characters: "a", keyCode: 0, modifiers: [], isRepeat: false, in: other))
        XCTAssertFalse(desk.catcher.answers(characters: "=", keyCode: 24, modifiers: [.command], isRepeat: false, in: other))
        XCTAssertEqual(desk.asked().count, 10)
    }

    func testWhileATakeIsBeingRecordedNothingIsChosenOrJudged() {
        let desk = desk(isBusy: true)
        defer { desk.catcher.removeFromSuperview() }
        // The keys are still the screen's (the Mac does not sound its "no"), but only the size is changed.
        XCTAssertEqual(pressTheOtherKeys(desk), Array(repeating: true, count: 6))
        XCTAssertEqual(desk.asked(), ["larger", "smaller"])
        // R still stops the take.
        XCTAssertTrue(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: desk.window))
        XCTAssertEqual(desk.asked().last, "record")
    }

    func testWithoutAMicrophoneATakeCanStillBeChosenAndJudged() {
        // A line whose takes are there already is shaped without the microphone.
        let desk = desk(isOn: false)
        defer { desk.catcher.removeFromSuperview() }
        XCTAssertFalse(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: desk.window))
        XCTAssertEqual(pressTheOtherKeys(desk), Array(repeating: true, count: 6))
        XCTAssertEqual(desk.asked(), ["approve", "reject", "up", "down", "larger", "smaller"])
    }

    func testWhileSomethingIsBeingTypedTheRIsALetter() throws {
        let desk = desk()
        defer { desk.catcher.removeFromSuperview() }
        let field = NSTextField(frame: NSRect(x: 10, y: 10, width: 200, height: 24))
        desk.window.contentView?.addSubview(field)
        XCTAssertTrue(desk.window.makeFirstResponder(field))
        XCTAssertTrue(desk.window.firstResponder is NSText, "the field is being typed in")
        XCTAssertFalse(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: desk.window))
        XCTAssertFalse(desk.catcher.answers(characters: "R", keyCode: 15, modifiers: [.shift], isRepeat: false, in: desk.window))
        // The A is a letter too, Delete takes a letter away, the arrows move through the words.
        XCTAssertEqual(pressTheOtherKeys(desk), Array(repeating: false, count: 6))
        XCTAssertEqual(desk.asked(), [])

        // Out of the field, the keys are the recorder's again.
        XCTAssertTrue(desk.window.makeFirstResponder(nil))
        XCTAssertTrue(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: desk.window))
        XCTAssertEqual(desk.asked(), ["record"])
    }

    func testWithoutAMicrophoneOrALineToHearTheKeysAreNotAnswered() {
        let off = desk(isOn: false)
        defer { off.catcher.removeFromSuperview() }
        XCTAssertFalse(off.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: off.window))
        XCTAssertEqual(off.asked(), [])

        let noLine = desk(canHearLineBefore: false)
        defer { noLine.catcher.removeFromSuperview() }
        XCTAssertFalse(noLine.catcher.answers(characters: "r", keyCode: 15, modifiers: [.option], isRepeat: false, in: noLine.window))
        XCTAssertTrue(noLine.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: noLine.window))
        XCTAssertEqual(noLine.asked(), ["record"])
    }

    func testOutOfItsWindowTheListenerHearsNothing() {
        let desk = desk()
        desk.catcher.removeFromSuperview()
        XCTAssertFalse(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: desk.window))
        XCTAssertEqual(desk.asked(), [])
    }
}
