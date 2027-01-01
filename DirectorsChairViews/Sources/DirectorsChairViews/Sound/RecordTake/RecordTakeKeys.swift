// DirectorsChairViews/Sound/RecordTake/RecordTakeKeys.swift
//
// DC-0199: the keys of the Record-a-take screen. R records or stops,
// Shift-R stops and records again, Option-R plays the line before and then
// records.
//
// DC-0202: A approves the take being listened to and Delete rejects it; the
// up and down arrows move to the take above and below; Command-plus and
// Command-minus make the line to say larger and smaller.
//
// They are heard in the window the screen is in and nowhere else, and never
// while something is being typed: in a text field the R is a letter, Delete
// takes a letter away and the arrows move through the words. The space bar
// is not answered here; the app reads it before any view.

import AppKit
import DirectorsChairServices
import SwiftUI

/// What a key asks for on the Record-a-take screen.
enum RecordTakeKey: Equatable {
    case record, recordAgain, hearLineThenRecord
    case approve, reject, takeAbove, takeBelow
    case largerWords, smallerWords

    /// The places of the R and the A key on the keyboard, for keyboards
    /// whose letters are not Latin ones.
    static let keyCodeOfR: UInt16 = 15
    static let keyCodeOfA: UInt16 = 0
    /// Delete (backspace) and the forward Delete of a long keyboard.
    static let keyCodesOfDelete: Set<UInt16> = [51, 117]
    static let keyCodeOfUp: UInt16 = 126
    static let keyCodeOfDown: UInt16 = 125

    /// `characters` is what the key types with Option left out. Control
    /// belongs to the app's menus, and so does Command, but for the two
    /// keys that size the words: a key held with either is otherwise not ours.
    static func asked(by characters: String?, keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> RecordTakeKey? {
        let typed = (characters ?? "").lowercased()
        let held = modifiers.intersection([.shift, .option, .command, .control])

        // Plus is the shifted equals key on most keyboards: both are "larger".
        if held == .command || held == [.command, .shift] {
            if typed == "+" || typed == "=" { return .largerWords }
            if typed == "-", held == .command { return .smallerWords }
            return nil
        }
        if held.isEmpty {
            if keyCode == keyCodeOfUp { return .takeAbove }
            if keyCode == keyCodeOfDown { return .takeBelow }
            if keyCodesOfDelete.contains(keyCode) { return .reject }
        }

        let isLatin = !typed.isEmpty && typed.unicodeScalars.allSatisfy(\.isASCII)
        if typed == "a" || (!isLatin && keyCode == keyCodeOfA) { return held.isEmpty ? .approve : nil }
        guard typed == "r" || (!isLatin && keyCode == keyCodeOfR) else { return nil }
        if held.isEmpty { return .record }
        if held == .shift { return .recordAgain }
        if held == .option { return .hearLineThenRecord }
        return nil
    }

    /// The three keys that record need a microphone; the others do not.
    var records: Bool { self == .record || self == .recordAgain || self == .hearLineThenRecord }

    /// A key that is held down asks again and again only where that is
    /// wanted: moving through the takes, sizing the words.
    var repeats: Bool {
        self == .takeAbove || self == .takeBelow || self == .largerWords || self == .smallerWords
    }

    /// The keys that choose among the takes and judge them. They wait while
    /// a take is being recorded, as the buttons of the rows do.
    var judges: Bool { self == .approve || self == .reject || self == .takeAbove || self == .takeBelow }
}

/// Puts the listener in the screen. It draws nothing.
struct RTKeys: NSViewRepresentable {
    /// Off while there is no microphone to record from: the keys that
    /// record are not answered. The others still are.
    let isOn: Bool
    let canHearLineBefore: Bool
    /// A take is being recorded, or counted in.
    var isBusy = false
    let actions: RecordTakeActions

    func makeNSView(context: Context) -> RTKeyCatcher { RTKeyCatcher() }

    func updateNSView(_ view: RTKeyCatcher, context: Context) {
        view.isOn = isOn
        view.canHearLineBefore = canHearLineBefore
        view.isBusy = isBusy
        view.actions = actions
    }

    static func dismantleNSView(_ view: RTKeyCatcher, coordinator: ()) {
        view.stopListening()
    }
}

/// Listens for the keys for as long as it is in a window.
final class RTKeyCatcher: NSView {
    var isOn = false
    var canHearLineBefore = false
    var isBusy = false
    var actions = RecordTakeActions()
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopListening()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let ours = self.answers(characters: event.charactersIgnoringModifiers, keyCode: event.keyCode,
                                    modifiers: event.modifierFlags, isRepeat: event.isARepeat, in: event.window)
            return ours ? nil : event
        }
    }

    func stopListening() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// True when the key was one of ours and has been dealt with, so nothing
    /// else should hear it. A key that is held down is ours but asks only
    /// once, unless it is one that moves or sizes.
    func answers(characters: String?, keyCode: UInt16, modifiers: NSEvent.ModifierFlags, isRepeat: Bool,
                 in pressedIn: NSWindow?) -> Bool {
        guard let window, pressedIn === window, !isHiddenOrHasHiddenAncestor else { return false }
        // Something is being typed: a text field or a text view has the keys.
        guard !(window.firstResponder is NSText) else { return false }
        guard let key = RecordTakeKey.asked(by: characters, keyCode: keyCode, modifiers: modifiers) else { return false }
        if key.records && !isOn { return false }
        if key == .hearLineThenRecord && !canHearLineBefore { return false }
        if isRepeat && !key.repeats { return true }
        // While a take is being recorded nothing is chosen or judged; the
        // key is still ours, so it does not sound the Mac's "no" either.
        if key.judges && isBusy { return true }
        switch key {
        case .record: actions.record()
        case .recordAgain: actions.recordAgain()
        case .hearLineThenRecord: actions.hearLineThenRecord()
        case .approve: actions.approveChosen()
        case .reject: actions.rejectChosen()
        case .takeAbove: actions.chooseNeighbour(-1)
        case .takeBelow: actions.chooseNeighbour(1)
        case .largerWords: actions.resizeWords(1)
        case .smallerWords: actions.resizeWords(-1)
        }
        return true
    }
}
