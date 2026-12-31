// DirectorsChairViews/Sound/RecordTake/RecordTakeKeys.swift
//
// DC-0199: the three keys of the Record-a-take screen. R records or stops,
// Shift-R stops and records again, Option-R plays the line before and then
// records.
//
// They are heard in the window the screen is in and nowhere else, and never
// while something is being typed: in a text field the R is a letter. The
// space bar is not answered here; the app reads it before any view.

import AppKit
import DirectorsChairServices
import SwiftUI

/// What a key asks for on the Record-a-take screen.
enum RecordTakeKey: Equatable {
    case record, recordAgain, hearLineThenRecord

    /// The place of the R key on the keyboard, for keyboards whose letters
    /// are not Latin ones.
    static let keyCodeOfR: UInt16 = 15

    /// `characters` is what the key types with Option left out. Command and
    /// Control belong to the app's menus: a key held with either is not ours.
    static func asked(by characters: String?, keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> RecordTakeKey? {
        let typed = (characters ?? "").lowercased()
        let isLatin = !typed.isEmpty && typed.unicodeScalars.allSatisfy(\.isASCII)
        guard typed == "r" || (!isLatin && keyCode == keyCodeOfR) else { return nil }
        let held = modifiers.intersection([.shift, .option, .command, .control])
        if held.isEmpty { return .record }
        if held == .shift { return .recordAgain }
        if held == .option { return .hearLineThenRecord }
        return nil
    }
}

/// Puts the listener in the screen. It draws nothing.
struct RTKeys: NSViewRepresentable {
    /// Off while there is no microphone to record from.
    let isOn: Bool
    let canHearLineBefore: Bool
    let actions: RecordTakeActions

    func makeNSView(context: Context) -> RTKeyCatcher { RTKeyCatcher() }

    func updateNSView(_ view: RTKeyCatcher, context: Context) {
        view.isOn = isOn
        view.canHearLineBefore = canHearLineBefore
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
    /// else should hear it. A key that is held down is ours but asks only once.
    func answers(characters: String?, keyCode: UInt16, modifiers: NSEvent.ModifierFlags, isRepeat: Bool,
                 in pressedIn: NSWindow?) -> Bool {
        guard isOn, let window, pressedIn === window, !isHiddenOrHasHiddenAncestor else { return false }
        // Something is being typed: a text field or a text view has the keys.
        guard !(window.firstResponder is NSText) else { return false }
        guard let key = RecordTakeKey.asked(by: characters, keyCode: keyCode, modifiers: modifiers) else { return false }
        if key == .hearLineThenRecord && !canHearLineBefore { return false }
        if isRepeat { return true }
        switch key {
        case .record: actions.record()
        case .recordAgain: actions.recordAgain()
        case .hearLineThenRecord: actions.hearLineThenRecord()
        }
        return true
    }
}
