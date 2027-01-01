//
//  SoundDirectingViews.swift
//  DirectorsChair-Desktop
//
//  DC-0154, stage 2: directing a take inside the waveform editor. AI speech
//  is not edited like a sound file, it is directed like an actor: point at
//  the words, say what you want, hear a few answers, keep the right one.
//
//    SoundPerformanceLane  above the sound: how each part is played, in words
//    SoundWordsLane        under the sound: the line's words where they are
//                          spoken; click a word to select its sound
//    SoundDirectingDock    under that, part of the editor (not a pop-up): a
//                          direction row, then the answers as lanes on the
//                          same time scale as the take, the directed phrase
//                          lined up under the selection
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairServices

/// Frames ↔ points for anything drawn on the editor's time scale.
private struct SoundScale {
    let view: Range<Int>
    let width: CGFloat
    var perPoint: Double { Double(max(1, view.count)) / Double(max(1, width)) }
    func x(_ frame: Int) -> CGFloat { CGFloat(Double(frame - view.lowerBound) / perPoint) }
}

struct SoundPerformanceLane: View {
    @ObservedObject var editor: SoundEditorModel
    let book: SoundTakeBook
    let text: String

    private static let tints: [Color] = [Color(red: 0.16, green: 0.23, blue: 0.29), Color(red: 0.23, green: 0.21, blue: 0.31),
                                         Color(red: 0.35, green: 0.13, blue: 0.22), Color(red: 0.2, green: 0.27, blue: 0.2)]

    var body: some View {
        GeometryReader { space in
            let scale = SoundScale(view: editor.view, width: space.size.width)
            ZStack(alignment: .topLeading) {
                // The whole line's direction lies under the phrases.
                Text(book.base.isEmpty ? "No emotion for the line yet" : book.base)
                    .font(.system(size: 11)).lineLimit(1)
                    .foregroundColor(book.base.isEmpty ? SoundLook.dim : Color(red: 0.81, green: 0.88, blue: 0.94))
                    .padding(.horizontal, 12)
                    .frame(width: space.size.width, height: 24, alignment: .leading)
                    .background(Capsule().fill(Self.tints[0]))
                ForEach(Array(book.phrases.enumerated()), id: \.offset) { index, phrase in
                    if let words = SoundWords.find(phrase.words, in: text),
                       let frames = SoundWords.frames(of: words, in: editor.words) {
                        let left = max(0, scale.x(frames.lowerBound)), right = min(space.size.width, scale.x(frames.upperBound))
                        if right - left > 6 {
                            Text(phrase.direction)
                                .font(.system(size: 11)).lineLimit(1)
                                .foregroundColor(Color(red: 1, green: 0.84, blue: 0.9))
                                .padding(.horizontal, 10)
                                .frame(width: right - left, height: 24, alignment: .leading)
                                .background(Capsule().fill(Self.tints[1 + index % 3]))
                                .overlay(Capsule().stroke(SoundLook.stage, lineWidth: 2))
                                .contentShape(Capsule())
                                .onTapGesture { editor.select(words: words) }
                                .soundTip("“\(phrase.words)”: \(phrase.direction). Click to select these words.")
                                .offset(x: left)
                        }
                    }
                }
            }
        }
        .frame(height: 24)
        .accessibilityLabel("How the line is played")
    }
}

struct SoundWordsLane: View {
    @ObservedObject var editor: SoundEditorModel

    var body: some View {
        GeometryReader { space in
            let scale = SoundScale(view: editor.view, width: space.size.width)
            let chosen = editor.chosenWords
            ZStack(alignment: .topLeading) {
                ForEach(editor.words) { word in
                    let left = scale.x(word.frames.lowerBound), right = scale.x(word.frames.upperBound)
                    if right > 0, left < space.size.width {
                        let isChosen = chosen?.contains(word.index) ?? false
                        Text(word.text)
                            .font(.system(size: 14, weight: isChosen ? .semibold : .regular, design: .serif))
                            .foregroundColor(isChosen ? SoundLook.text : SoundLook.dim)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(width: max(8, right - left), height: 24)
                            .background(RoundedRectangle(cornerRadius: 5).fill(isChosen ? SoundLook.accent.opacity(0.16) : Color.clear))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                // Shift-click reaches from the words already chosen to this one.
                                if NSEvent.modifierFlags.contains(.shift), let chosen {
                                    editor.select(words: min(chosen.lowerBound, word.index)..<max(chosen.upperBound, word.index + 1))
                                } else {
                                    editor.select(words: word.index..<(word.index + 1))
                                }
                            }
                            .soundTip("Click to select this word's sound; Shift-click to reach to it")
                            .offset(x: left)
                    }
                }
            }
        }
        .frame(height: 24)
        .accessibilityLabel("The line's words")
    }
}

struct SoundDirectingDock: View {
    @ObservedObject var desk: SoundDeskModel
    @ObservedObject var editor: SoundEditorModel
    let line: SoundDesk.Line

    /// One answer to a request: a take not yet in use.
    private struct Answer: Identifiable {
        let take: SoundTake
        let sound: SoundBuffer
        let words: [SoundWords.Word]
        var id: String { take.id }
    }

    @State private var chips: [String] = []
    @State private var own = ""
    @State private var performing = false
    @State private var answers: [Answer] = []
    /// The words the answers were made for (nil = the whole line).
    @State private var asked: Range<Int>?
    @State private var problem: String?

    private var folder: URL { editor.folder }
    private var tint: Color { SoundLook.tint(editor.target.tint) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            directionRow
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundColor(SoundLook.amber)
                    .padding(.leading, 92)
                    .accessibilityIdentifier("sound-direct-problem")
            }
            if performing {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Performing three takes of the line…").font(.system(size: 11)).foregroundColor(SoundLook.soft)
                }
                .padding(.leading, 92).frame(height: 44)
            } else if answers.isEmpty {
                Text("The answers appear here as lanes under the take, on the same time scale, with the part you directed lined up under your selection.")
                    .font(.system(size: 11)).foregroundColor(SoundLook.dim)
                    .padding(.leading, 92).frame(height: 30)
            } else {
                ForEach(Array(answers.enumerated()), id: \.element.id) { index, answer in
                    lane(answer, letter: ["A", "B", "C", "D", "E"][min(index, 4)])
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(white: 0.075))
        .overlay(alignment: .top) { Rectangle().fill(SoundLook.accent.opacity(0.35)).frame(height: 1) }
        .accessibilityIdentifier("sound-direct-dock")
        .onAppear(perform: restore)
    }

    // MARK: - What is asked

    private var phrase: String {
        editor.chosenWords.map { SoundWords.text(of: $0, in: line.text) } ?? ""
    }

    private var directionRow: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(phrase.isEmpty ? "DIRECT THE WHOLE LINE" : "DIRECT THIS PART")
                    .font(.system(size: 9, weight: .semibold)).tracking(1.3).foregroundColor(SoundLook.accent)
                Text(phrase.isEmpty ? "Select words to direct only them" : "“\(phrase)”")
                    .font(.system(size: 14, design: .serif).italic())
                    .foregroundColor(phrase.isEmpty ? SoundLook.dim : SoundLook.text)
                    .lineLimit(2)
            }
            .frame(width: 230, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                SoundFlow(spacing: 6) {
                    ForEach(SoundDirecting.chips.map(\.title), id: \.self) { title in
                        SoundChip(title: title, isOn: chips.contains(title)) {
                            if let index = chips.firstIndex(of: title) { chips.remove(at: index) } else { chips.append(title) }
                        }
                    }
                }
                HStack(spacing: 10) {
                    TextField("In your own words: what should change, and why? “She has held it in all scene. Here it cracks.”", text: $own)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 9).fill(SoundLook.stage))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.1), lineWidth: 1))
                        .onSubmit(perform)
                        .accessibilityIdentifier("sound-direct-words")
                    Button("Perform 3 takes · \(SoundDesk.price(of: [line], takes: 3))", action: perform)
                        .buttonStyle(SoundButtonStyle(kind: .tinted))
                        .disabled(!canPerform)
                        .requiresTier(.creator, feature: "Voice all dialogue")
                        .soundTip(editor.editing.isChanged ? "Save your edits first: the answers are made from the saved take."
                              : "The voice is given the scene's direction for the line, plus this. \(SoundDesk.voicedOnThisMac ? "Three takes, spoken on this Mac." : "Three voice calls.")")
                        .accessibilityIdentifier("sound-direct-perform")
                }
            }
        }
    }

    private var canPerform: Bool {
        !performing && !editor.editing.isChanged
            && (!chips.isEmpty || !own.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    /// Answers made earlier and not yet chosen are still here when the row is opened again.
    private func restore() {
        guard answers.isEmpty else { return }
        let waiting = SoundTakes.book(line: line.uuid, projectFolder: folder).takes.filter { $0.kind == "answer" }
        answers = waiting.compactMap { take in
            guard let sound = try? SoundBuffer(contentsOf: folder.appendingPathComponent(take.file)) else { return nil }
            return Answer(take: take, sound: sound, words: SoundWords.place(line.text, in: sound))
        }
        asked = waiting.first?.phrase.flatMap { SoundWords.find($0.words, in: line.text) }
    }

    private func perform() {
        guard canPerform else { return }
        let words = editor.chosenWords
        let direction = SoundDirecting.direction(chips: chips, words: own)
        let note = SoundDirecting.note(chips: chips, words: own, phrase: phrase)
        editor.stop()
        performing = true
        problem = nil
        Task {
            do {
                let takes = try await SoundDirector.perform(line: line.uuid, words: words, direction: direction, note: note)
                asked = words
                answers = takes.compactMap { take in
                    guard let sound = try? SoundBuffer(contentsOf: folder.appendingPathComponent(take.file)) else { return nil }
                    return Answer(take: take, sound: sound, words: SoundWords.place(line.text, in: sound))
                }
                if answers.isEmpty { problem = "The voice service returned nothing that could be read as sound." }
            } catch {
                problem = error.localizedDescription
            }
            performing = false
        }
    }

    // MARK: - The answers

    /// How far an answer is shifted so its directed phrase starts where the
    /// selected phrase starts in the take.
    private func shift(_ answer: Answer) -> Int {
        guard let asked, let old = SoundWords.frames(of: asked, in: editor.words),
              let new = SoundWords.frames(of: asked, in: answer.words) else { return 0 }
        return old.lowerBound - new.lowerBound
    }

    private func lane(_ answer: Answer, letter: String) -> some View {
        let isPlaying = editor.auditioning == answer.id
        return HStack(spacing: 8) {
            HStack(spacing: 8) {
                Button { audition(answer) } label: {
                    Image(systemName: isPlaying ? "stop.fill" : "play.fill").font(.system(size: 10))
                        .foregroundColor(isPlaying ? SoundLook.stage : SoundLook.text)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(isPlaying ? SoundLook.text : Color.clear))
                        .overlay(Circle().stroke(Color.white.opacity(isPlaying ? 0 : 0.22), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .soundTip(asked == nil ? "Hear this take" : "Hear this part in the line: the words before, this, the words after")
                .accessibilityLabel("Play answer \(letter)")
                Text(letter).font(.system(size: 13, weight: .bold))
            }
            .frame(width: 84, alignment: .leading)

            GeometryReader { space in
                let scale = SoundScale(view: editor.view, width: space.size.width)
                let offset = shift(answer)
                let part = asked.flatMap { SoundWords.frames(of: $0, in: answer.words) }
                Canvas { context, size in
                    let buckets = max(1, Int(size.width / 3))
                    for index in 0..<buckets {
                        // The frame of the answer drawn at this point of the take's time scale.
                        let from = editor.view.lowerBound + Int(Double(index) * 3 * scale.perPoint) - offset
                        let to = from + max(1, Int(3 * scale.perPoint))
                        guard to > 0, from < answer.sound.frames else { continue }
                        let level = CGFloat(answer.sound.peak(in: max(0, from)..<min(answer.sound.frames, to)))
                        let height = max(2, level * size.height * 0.92)
                        let rect = CGRect(x: CGFloat(index) * 3, y: (size.height - height) / 2, width: 2, height: height)
                        let inPart = part.map { $0.contains(max(0, from)) } ?? true
                        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(tint.opacity(inPart ? 1 : 0.35)))
                    }
                }
                .background(RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.1)))
                .overlay(alignment: .trailing) {
                    HStack(spacing: 6) {
                        if asked != nil {
                            Button("Use this part") { use(answer, part: true) }.buttonStyle(SoundButtonStyle(kind: .solid))
                                .soundTip("Only the directed words are taken from this answer and joined into the take, with a short blend. The rest of the performance stays as it is.")
                        }
                        Button("Use the whole take") { use(answer, part: false) }.buttonStyle(SoundButtonStyle())
                            .soundTip("This answer replaces the take. The take in use now is kept in Takes.")
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .padding(.trailing, 6)
                }
            }
            .frame(height: 44)
            Color.clear.frame(width: 24, height: 1)
        }
        .frame(height: 44)
        .accessibilityIdentifier("sound-direct-answer-\(letter)")
    }

    private func audition(_ answer: Answer) {
        guard let asked, let old = SoundWords.frames(of: asked, in: editor.words),
              let new = SoundWords.frames(of: asked, in: answer.words),
              let joined = try? SoundDirecting.splice(words: asked, from: answer.sound, into: editor.sound, text: line.text) else {
            editor.audition(answer.sound, as: answer.id)
            return
        }
        // The part in the line: most of a second before it, the new part, most of a second after.
        let lead = Int(joined.sampleRate * 0.8)
        editor.audition(joined, (old.lowerBound - lead)..<(old.lowerBound + new.count + lead), as: answer.id)
    }

    private func use(_ answer: Answer, part: Bool) {
        editor.stop()
        do {
            try SoundDirector.use(take: answer.take.id, line: line.uuid, words: part ? asked : nil)
            desk.notice = part ? "Those words now come from the new take" : "The new take is in use"
            desk.reopen(line: line.uuid)
        } catch {
            problem = error.localizedDescription
        }
    }
}

/// Every performance of the line that has been kept.
struct SoundTakesList: View {
    @ObservedObject var desk: SoundDeskModel
    @ObservedObject var editor: SoundEditorModel
    let line: SoundDesk.Line

    var body: some View {
        let book = SoundTakes.book(line: line.uuid, projectFolder: editor.folder)
        VStack(alignment: .leading, spacing: 10) {
            Text("Takes of this line").font(.system(size: 12, weight: .semibold))
            if book.takes.isEmpty {
                Text("None kept yet. From now on every performance of this line is kept here, with what was asked for.")
                    .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(book.takes.reversed()) { take in
                HStack(spacing: 10) {
                    Button {
                        if let sound = try? SoundBuffer(contentsOf: editor.folder.appendingPathComponent(take.file)) {
                            editor.audition(sound, as: "take:" + take.id)
                        }
                    } label: {
                        Image(systemName: editor.auditioning == "take:" + take.id ? "stop.fill" : "play.fill").font(.system(size: 10))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Play take \(take.number)")
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Take \(take.number)" + (take.id == book.current ? " · in use" : ""))
                            .font(.system(size: 12, weight: take.id == book.current ? .semibold : .regular))
                        // DC-0202: a recording kept from the recording screen that has not been in the film.
                        Text((take.note.isEmpty ? take.kind.capitalized : take.note) + (take.spare == true ? " · not used in the film yet" : ""))
                            .font(.system(size: 11)).foregroundColor(.secondary).lineLimit(2)
                    }
                    Spacer()
                    Text(take.made, style: .time).font(.system(size: 10)).foregroundColor(.secondary)
                    if take.id != book.current {
                        Button("Use") {
                            editor.stop()
                            do {
                                try SoundDirector.use(take: take.id, line: line.uuid)
                                desk.reopen(line: line.uuid)
                            } catch {
                                editor.problem = error.localizedDescription
                            }
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 380, alignment: .leading)
    }
}
