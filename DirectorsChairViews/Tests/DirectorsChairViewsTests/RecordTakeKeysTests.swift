// DC-0199: the keys of the Record-a-take screen. R, Shift-R and Option-R ask
// for the three ways of recording; they are heard only in the screen's own
// window and never while something is being typed.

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

    /// A window with the listener in it, and what the keys asked for.
    private func desk(isOn: Bool = true, canHearLineBefore: Bool = true)
        -> (window: NSWindow, catcher: RTKeyCatcher, asked: () -> [String]) {
        final class Heard { var all: [String] = [] }
        let heard = Heard()
        var actions = RecordTakeActions()
        actions.record = { heard.all.append("record") }
        actions.recordAgain = { heard.all.append("again") }
        actions.hearLineThenRecord = { heard.all.append("line first") }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let catcher = RTKeyCatcher()
        catcher.isOn = isOn
        catcher.canHearLineBefore = canHearLineBefore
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

    func testWhileSomethingIsBeingTypedTheRIsALetter() throws {
        let desk = desk()
        defer { desk.catcher.removeFromSuperview() }
        let field = NSTextField(frame: NSRect(x: 10, y: 10, width: 200, height: 24))
        desk.window.contentView?.addSubview(field)
        XCTAssertTrue(desk.window.makeFirstResponder(field))
        XCTAssertTrue(desk.window.firstResponder is NSText, "the field is being typed in")
        XCTAssertFalse(desk.catcher.answers(characters: "r", keyCode: 15, modifiers: [], isRepeat: false, in: desk.window))
        XCTAssertFalse(desk.catcher.answers(characters: "R", keyCode: 15, modifiers: [.shift], isRepeat: false, in: desk.window))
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
