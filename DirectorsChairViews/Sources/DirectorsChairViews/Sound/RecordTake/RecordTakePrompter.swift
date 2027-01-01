// DirectorsChairViews/Sound/RecordTake/RecordTakePrompter.swift
//
// DC-0202: the line to say. While recording it takes the room over the
// waveforms, large enough to read from where the microphone is, with the
// line before it and the next one around it so the speaker knows where the
// line sits. While a take is being shaped it is one row over the waveforms.
//
// The line to say is never cut off. When the room is short the next line
// goes first, then the line before, then the line itself is written smaller
// until it fits (RecordTakePrompter.tries says in what order).

import DirectorsChairServices
import SwiftUI

// MARK: - While recording

struct RTPrompter: View, Equatable {
    let before: RecordTakeState.Neighbour?
    let after: RecordTakeState.Neighbour?
    let text: String
    let delivery: String
    let lengthNote: String
    let wordsSize: Int
    /// A take is being recorded or counted in: the red edge the waveform under it has.
    let isLive: Bool
    let actions: RecordTakeActions

    init(state: RecordTakeState, actions: RecordTakeActions) {
        before = state.before
        after = state.after
        text = state.text
        delivery = state.delivery
        lengthNote = state.lengthNote
        wordsSize = state.wordsSize
        isLive = state.isRecording || state.countdown != nil
        self.actions = actions
    }

    nonisolated static func == (lhs: RTPrompter, rhs: RTPrompter) -> Bool {
        lhs.before == rhs.before && lhs.after == rhs.after && lhs.text == rhs.text && lhs.delivery == rhs.delivery
            && lhs.lengthNote == rhs.lengthNote && lhs.wordsSize == rhs.wordsSize && lhs.isLive == rhs.isLive
    }

    /// The margin each side of the words: as drawn where there is room.
    static func side(width: CGFloat) -> CGFloat { width >= 560 ? 46 : 20 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        GeometryReader { room in
            let width = room.size.width, side = Self.side(width: width)
            VStack(alignment: .leading, spacing: 0) {
                top
                words(points: RecordTakeWordsSize.points(step: wordsSize, width: width),
                      cue: RecordTakeWordsSize.cuePoints(width: width), width: max(40, width - side * 2))
                    // In the middle of the room that is left, from the left edge.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .padding(.horizontal, side)
                if !lengthNote.isEmpty {
                    Text(RTLook.rich(lengthNote, bold: RTLook.light))
                        .font(.system(size: 10)).foregroundColor(RTLook.dim).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(EdgeInsets(top: 6, leading: 16, bottom: 11, trailing: 16))
                }
            }
        }
        .background(RTLook.prompter)
        .clipShape(shape)
        .overlay(shape.stroke(isLive ? RTLook.red.opacity(0.35) : RTLook.line(0.07), lineWidth: 1))
    }

    private var top: some View {
        HStack(alignment: .top, spacing: 8) {
            RTLook.cap("THE LINE TO SAY", color: RTLook.dim).padding(.leading, 16).padding(.top, 12)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                size(points: 11, step: -1, isOn: RecordTakeWordsSize.canShrink(wordsSize),
                     help: "Smaller words (⌘−)", identifier: "record-take-words-smaller")
                size(points: 15, step: 1, isOn: RecordTakeWordsSize.canGrow(wordsSize),
                     help: "Larger words (⌘+)", identifier: "record-take-words-larger")
            }
            .padding(.trailing, 12)
            .padding(.top, 9)
        }
    }

    private func size(points: CGFloat, step: Int, isOn: Bool, help: String, identifier: String) -> some View {
        Button { actions.resizeWords(step) } label: {
            Text("A")
                .font(.system(size: points, weight: .semibold))
                .foregroundColor(RTLook.light)
                .frame(width: 28, height: 24)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(RTLook.line(0.14), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        .opacity(isOn ? 1 : 0.35)
        .help(help)
        .accessibilityLabel(step > 0 ? "Larger words" : "Smaller words")
        .accessibilityIdentifier(identifier)
    }

    /// The words, laid out the first way that fits the height there is. Not
    /// private, so a test can ask how much room they take in a given one.
    func words(points: CGFloat, cue: CGFloat, width: CGFloat) -> some View {
        let tries = RecordTakePrompter.tries(points: points, hasBefore: before != nil, hasAfter: after != nil)
        return ViewThatFits(in: .vertical) {
            ForEach(tries, id: \.self) { way in
                page(way, cue: cue).frame(width: width, alignment: .leading)
            }
            // Less room than the line takes at its smallest: it scrolls.
            ScrollView(.vertical, showsIndicators: false) {
                page(tries[tries.count - 1], cue: cue).frame(width: width, alignment: .leading)
            }
        }
    }

    private func page(_ way: RecordTakePrompter.Try, cue: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if way.showsBefore, let before {
                neighbour(before, what: "THE LINE BEFORE", points: cue)
                    .padding(.bottom, max(12, way.points * 0.56))
            }
            Text(text)
                .font(RTLook.serif(way.points)).foregroundColor(RTLook.words).lineSpacing(way.points * 0.2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("record-take-line")
            if !delivery.isEmpty {
                Text("How it is spoken: \(delivery)")
                    .font(.system(size: max(11, min(14, way.points * 0.3)))).foregroundColor(RTLook.amber).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, max(6, way.points * 0.26))
            }
            if way.showsAfter, let after {
                neighbour(after, what: "NEXT", points: cue)
                    .padding(.top, max(14, way.points * 0.65))
            }
        }
    }

    /// "NARRATOR · THE LINE BEFORE" over the line, dim: it is there to be
    /// glanced at, not read out.
    private func neighbour(_ line: RecordTakeState.Neighbour, what: String, points: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Self.cueLabel(speaker: line.speaker, what: what))
                .font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundColor(RTLook.faint).lineLimit(1)
            Text(line.text)
                .font(RTLook.serif(points)).foregroundColor(RTLook.dim).lineSpacing(points * 0.2)
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }
    }

    static func cueLabel(speaker: String, what: String) -> String {
        speaker.isEmpty ? what : "\(speaker.uppercased()) · \(what)"
    }
}

// MARK: - While shaping

/// The line in one row: what the chosen take is a take of. "Open in the
/// Editor" stands at its right when the take can be opened there.
struct RTLineRow: View, Equatable {
    let text: String
    let lengthNote: String
    let canOpenInEditor: Bool
    let actions: RecordTakeActions

    static let height: CGFloat = 104

    init(state: RecordTakeState, actions: RecordTakeActions) {
        text = state.text
        lengthNote = state.lengthNote
        canOpenInEditor = RecordTakeFaces.groups(for: state).openInEditor
        self.actions = actions
    }

    nonisolated static func == (lhs: RTLineRow, rhs: RTLineRow) -> Bool {
        lhs.text == rhs.text && lhs.lengthNote == rhs.lengthNote && lhs.canOpenInEditor == rhs.canOpenInEditor
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                RTLook.cap("THE LINE", color: RTLook.dim)
                // Two lines at most; a longer line is written smaller, then cut short with its end in the tip.
                Text(text)
                    .font(RTLook.serif(24)).foregroundColor(RTLook.words)
                    .lineLimit(2).minimumScaleFactor(0.6).truncationMode(.tail)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .help(text)
                    .accessibilityIdentifier("record-take-line")
                if !lengthNote.isEmpty {
                    Text(RTLook.rich(lengthNote, bold: RTLook.light))
                        .font(.system(size: 10)).foregroundColor(RTLook.dim).lineLimit(1).minimumScaleFactor(0.85)
                }
            }
            if canOpenInEditor {
                Button("Open in the Editor") { actions.openInEditor() }
                    .buttonStyle(RTButtonStyle())
                    .help("Open this take in the waveform editor, to trim it or mend a word")
                    .accessibilityIdentifier("record-take-open-editor")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 11)
        .padding(.bottom, 9)
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .background(RTLook.prompter)
        .clipShape(shape)
        .overlay(shape.stroke(RTLook.line(0.07), lineWidth: 1))
    }
}
