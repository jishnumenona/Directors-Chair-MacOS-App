//
//  SoundDirector.swift
//  DirectorsChair-Desktop
//
//  DC-0154, stage 2: directing a take. The steps that need the app — a
//  voice call, the open project — over the tested rules in Services
//  (SoundTakes, SoundWords, SoundDirecting). The editor's direction row and
//  the agent's tools both come here, so a phrase directed on screen and one
//  directed over MCP are the same act.
//

import Foundation
import DirectorsChairCore
import DirectorsChairServices

@MainActor
enum SoundDirector {

    private static func context(_ uuid: String, _ bridge: AppSoundBridge) throws -> (line: SoundDesk.Line, project: Project, folder: URL) {
        guard let project = bridge.project, let folder = bridge.projectFolder else {
            throw SoundDesk.Problem("Save the project first, so its takes have somewhere to go.")
        }
        guard let line = SoundDesk.lines(in: project).first(where: { $0.uuid == uuid }) else {
            throw SoundDesk.Problem("There is no line with the id “\(uuid)”.")
        }
        return (line, project, folder)
    }

    /// The line's direction as its book holds it. A direction changed
    /// elsewhere (the Table Read, the script) since the book was written is
    /// the line's direction now, and the phrase directions are let go.
    static func book(of line: SoundDesk.Line, folder: URL) -> SoundTakeBook {
        var book = SoundTakes.book(line: line.uuid, projectFolder: folder)
        if SoundDirecting.compose(base: book.base, phrases: book.phrases) != line.delivery {
            book.base = line.delivery
            book.phrases = []
        }
        return book
    }

    /// What one "Perform" costs: `count` takes of the line.
    static func cost(of line: SoundDesk.Line, count: Int = 3) -> Double {
        SoundDesk.voicingCost(of: [line]) * Double(count)
    }

    /// Performs a line again with a direction for some of its words (or,
    /// with no words given, for the whole line) and keeps each answer as a
    /// take that is not yet in use.
    static func perform(line uuid: String, words: Range<Int>?, direction: String, note: String, count: Int = 3,
                        bridge: AppSoundBridge = .shared) async throws -> [SoundTake] {
        let (line, _, folder) = try context(uuid, bridge)
        let asked = direction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty else { throw SoundDesk.Problem("Say how it should be spoken.") }
        try SoundTakes.keepFirst(of: line, projectFolder: folder)
        try SoundTakes.discardAnswers(line: uuid, projectFolder: folder)

        var book = book(of: line, folder: folder)
        var phrase: SoundPhrase?
        if let words {
            let text = SoundWords.text(of: words, in: line.text)
            guard !text.isEmpty else { throw SoundDesk.Problem("Those words are not in the line.") }
            let made = SoundPhrase(words: text, direction: asked)
            book.phrases.removeAll { $0.words == text }
            book.phrases.append(made)
            phrase = made
        } else {
            book.base = asked
        }
        let composed = SoundDirecting.compose(base: book.base, phrases: book.phrases)

        if let pvm = bridge.voicingProject { DialogueVoicer.castVoices(in: pvm) }
        let project = bridge.project ?? Project(name: "")
        let request = DialogueVoicer.request(
            text: line.text, characterName: line.character, tags: line.tags, delivery: composed,
            marked: line.marked.isEmpty ? nil : line.marked,
            character: DialogueVoicer.character(named: line.character, in: project),
            provider: AIProviderSelection.shared.provider(for: .speech))

        var answers: [SoundTake] = []
        var failure: Error?
        for _ in 0..<max(1, count) {
            do {
                let data = try await bridge.generate(request)
                let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("dc-answer-\(UUID().uuidString).wav")
                try data.write(to: scratch)
                defer { try? FileManager.default.removeItem(at: scratch) }
                var take = try SoundTakes.keep(scratch, line: uuid, kind: "answer", direction: composed, note: note,
                                               inUse: false, projectFolder: folder)
                // Remember what was asked, so choosing the take can record it on the line.
                var kept = SoundTakes.book(line: uuid, projectFolder: folder)
                if let index = kept.takes.firstIndex(where: { $0.id == take.id }) {
                    kept.takes[index].phrase = phrase
                    kept.takes[index].base = book.base
                    take = kept.takes[index]
                    try SoundTakes.save(kept, line: uuid, projectFolder: folder)
                }
                answers.append(take)
            } catch {
                failure = error
            }
        }
        if answers.isEmpty, let failure { throw failure }
        return answers
    }

    /// Makes a kept take the one in use. With words given, only that phrase
    /// of the take is joined into the take in use; otherwise the whole take
    /// replaces it. Returns the line's sound path.
    @discardableResult
    static func use(take id: String, line uuid: String, words: Range<Int>? = nil,
                    bridge: AppSoundBridge = .shared) throws -> String {
        let (line, _, folder) = try context(uuid, bridge)
        var book = book(of: line, folder: folder)
        guard let take = SoundTakes.book(line: uuid, projectFolder: folder).takes.first(where: { $0.id == id }) else {
            throw SoundDesk.Problem("This line has no take called “\(id)”.")
        }
        var path: String
        if let words {
            guard line.hasTake else { throw SoundDesk.Problem("This line has no take to join a part into.") }
            let old = try SoundBuffer(contentsOf: folder.appendingPathComponent(line.take))
            let new = try SoundBuffer(contentsOf: folder.appendingPathComponent(take.file))
            let joined = try SoundDirecting.splice(words: words, from: new, into: old, text: line.text)
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("dc-joined-\(UUID().uuidString).wav")
            try joined.write(to: scratch)
            defer { try? FileManager.default.removeItem(at: scratch) }
            let phrase = SoundWords.text(of: words, in: line.text)
            // DC-0197: a joined take is the take in use with a phrase from another; both makers are named.
            let kept = try SoundTakes.keep(scratch, line: uuid, kind: "edited", direction: take.direction,
                                           note: "“\(phrase)” from take \(take.number)", inUse: true, projectFolder: folder,
                                           maker: TakeMakers.joined(TakeMakers.maker(of: line, projectFolder: folder), phraseFrom: take.maker))
            path = try SoundTakes.use(kept.id, line: uuid, projectFolder: folder)
        } else {
            path = try SoundTakes.use(id, line: uuid, projectFolder: folder)
        }
        // The line now carries the direction this take was made with.
        if let base = take.base { book.base = base }
        if let phrase = take.phrase {
            book.phrases.removeAll { $0.words == phrase.words }
            book.phrases.append(phrase)
        }
        var written = SoundTakes.book(line: uuid, projectFolder: folder)
        written.base = book.base
        written.phrases = book.phrases
        try SoundTakes.save(written, line: uuid, projectFolder: folder)
        try SoundTakes.discardAnswers(line: uuid, projectFolder: folder)

        let direction = SoundDirecting.compose(base: book.base, phrases: book.phrases)
        let sound = path
        try bridge.edit { project in
            try SoundDesk.setTake(sound, line: uuid, in: &project)
            if take.kind == "answer" || take.phrase != nil || take.base != nil {
                try SoundDesk.setDirection(direction, line: uuid, in: &project)
            }
        }
        bridge.soundChanged(path)
        return path
    }
}
