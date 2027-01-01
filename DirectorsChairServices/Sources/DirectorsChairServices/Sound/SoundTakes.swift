// DirectorsChairServices/Sound/SoundTakes.swift
//
// DC-0154, stage 2: directing a take. Three things, each pure enough to test:
//
//   SoundTakes     every performance of a line is kept, with what was asked
//                  for; any of them can be made the one in use.
//   SoundWords     where each word of a line falls in its take, so a phrase
//                  can be chosen by its words.
//   SoundDirecting how a direction for one phrase is put to the voice, and
//                  how one phrase of a new take is joined into the old one.
//
// The takes of a line live beside its sound, in
// assets/audio/dialogues/takes/<line id>/, with a small book (takes.json)
// listing them. The line's own file (Dialogue.audioFilePath) stays the take
// in use, so everything that already plays a line keeps working.

import DirectorsChairCore
import Foundation

public struct SoundTake: Codable, Equatable, Identifiable, Sendable {
    /// "take-3".
    public var id: String
    /// Project-relative path of its sound.
    public var file: String
    /// How it was to be spoken, as the voice was told.
    public var direction: String
    /// What the director asked for, in a few words ("breaking on 'whose is it'").
    public var note: String
    /// voiced, recorded, edited, answer (made for a request, not yet
    /// chosen), changed (another take in a reference voice, DC-0196), or
    /// shaped (another take with a sound on it, DC-0199).
    public var kind: String
    public var made: Date
    /// For a take made to answer a request: the phrase that was directed,
    /// and the direction of the whole line it was made with. Recorded on the
    /// line when the take is chosen.
    public var phrase: SoundPhrase? = nil
    public var base: String? = nil
    /// For a changed or shaped take: the id of the take it was made from,
    /// which is the one put back when the change is undone.
    public var source: String? = nil
    /// For a shaped take: the sound that was put on it, so it can be
    /// changed or taken off later.
    public var sound: VoiceSound? = nil
    /// For a changed take: a short mark of the reference recording it was
    /// changed to, so a take made with an earlier recording can be told apart.
    public var reference: String? = nil
    /// Who made this take (DC-0197): the service, model and voice, the
    /// file it came from, or the voice changer. nil = not recorded.
    public var maker: TakeMaker? = nil
    /// A recording kept with the line without having been in the film
    /// (DC-0202): it is offered as a take again the next time the line is
    /// recorded. nil for every other take, and once it has been used.
    public var spare: Bool? = nil

    public var number: Int { Int(id.dropFirst(5)) ?? 0 }
}

/// A direction for part of a line.
public struct SoundPhrase: Codable, Equatable, Sendable {
    /// The words it applies to, as written in the line.
    public var words: String
    public var direction: String

    public init(words: String, direction: String) {
        self.words = words
        self.direction = direction
    }
}

public struct SoundTakeBook: Codable, Equatable, Sendable {
    public var takes: [SoundTake] = []
    /// The take in use.
    public var current: String?
    /// How the whole line is spoken, before any phrase directions.
    public var base = ""
    public var phrases: [SoundPhrase] = []

    public init() {}

    public var inUse: SoundTake? { takes.first { $0.id == current } }
}

public enum SoundTakes {

    public static func folder(line uuid: String) -> String { "\(SoundDesk.takeFolder)/takes/\(uuid)" }

    private static func bookURL(line uuid: String, projectFolder: URL) -> URL {
        projectFolder.appendingPathComponent(folder(line: uuid)).appendingPathComponent("takes.json")
    }

    /// Whether two files hold the same sound, byte for byte.
    public static func sameSound(_ first: URL, _ second: URL) -> Bool {
        let files = FileManager.default
        guard let one = (try? files.attributesOfItem(atPath: first.path))?[.size] as? NSNumber,
              let other = (try? files.attributesOfItem(atPath: second.path))?[.size] as? NSNumber,
              one == other else { return false }
        return files.contentsEqual(atPath: first.path, andPath: second.path)
    }

    public static func book(line uuid: String, projectFolder: URL) -> SoundTakeBook {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: bookURL(line: uuid, projectFolder: projectFolder)),
              let book = try? decoder.decode(SoundTakeBook.self, from: data) else { return SoundTakeBook() }
        return book
    }

    public static func save(_ book: SoundTakeBook, line uuid: String, projectFolder: URL) throws {
        let url = bookURL(line: uuid, projectFolder: projectFolder)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(book).write(to: url, options: .atomic)
    }

    /// Keeps a sound as a new take of a line (a copy of the file is made).
    /// With `inUse` it becomes the take in use in the book; the caller puts
    /// it at the line's own path.
    ///
    /// Who made it is kept with it (DC-0197): `maker` when the caller
    /// knows (a file brought in, a changed voice, an edit), else what a
    /// voice service was seen making these very bytes this session. A
    /// sound nobody can vouch for is kept with no maker.
    @discardableResult
    public static func keep(_ sound: URL, line uuid: String, kind: String, direction: String, note: String,
                            inUse: Bool, projectFolder: URL, maker: TakeMaker? = nil, spare: Bool = false,
                            now: Date = Date()) throws -> SoundTake {
        var book = book(line: uuid, projectFolder: projectFolder)
        let number = (book.takes.map(\.number).max() ?? 0) + 1
        let relative = "\(folder(line: uuid))/take-\(number).\(sound.pathExtension.isEmpty ? "wav" : sound.pathExtension.lowercased())"
        let target = projectFolder.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: sound, to: target)
        var take = SoundTake(id: "take-\(number)", file: relative, direction: direction, note: note, kind: kind, made: now)
        if spare, !inUse { take.spare = true }
        if let seal = TakeMakers.fingerprint(of: target), var known = maker ?? TakeMakers.remembered(seal) {
            known.bytes = seal.bytes
            known.mark = seal.mark
            take.maker = known
        }
        book.takes.append(take)
        if inUse { book.current = take.id }
        try save(book, line: uuid, projectFolder: projectFolder)
        return take
    }

    /// Before the take in use is replaced: if it was never kept (it was made
    /// before takes were), keep it now so it is not lost.
    public static func keepFirst(of line: SoundDesk.Line, projectFolder: URL) throws {
        // "Never kept" is a book with no take in use: it may hold spare
        // recordings (DC-0202) and still not hold the take the line plays.
        guard line.hasTake, book(line: line.uuid, projectFolder: projectFolder).inUse == nil else { return }
        let current = projectFolder.appendingPathComponent(line.take)
        guard FileManager.default.fileExists(atPath: current.path) else { return }
        try keep(current, line: line.uuid, kind: "voiced", direction: line.delivery, note: "As it was",
                 inUse: true, projectFolder: projectFolder, maker: TakeMakers.maker(of: line, projectFolder: projectFolder))
    }

    /// Makes a kept take the one in use: its sound is copied to the line's
    /// own path, which is returned (project-relative).
    @discardableResult
    public static func use(_ takeID: String, line uuid: String, projectFolder: URL) throws -> String {
        var book = book(line: uuid, projectFolder: projectFolder)
        guard let take = book.takes.first(where: { $0.id == takeID }) else {
            throw SoundDesk.Problem("This line has no take called “\(takeID)”.")
        }
        let path = "\(SoundDesk.takeFolder)/\(uuid).wav"
        let target = projectFolder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: projectFolder.appendingPathComponent(take.file), to: target)
        book.current = take.id
        if let index = book.takes.firstIndex(where: { $0.id == takeID }) {
            if book.takes[index].kind == "answer" { book.takes[index].kind = "voiced" }
            // It is in the film now: no longer a spare.
            book.takes[index].spare = nil
        }
        try save(book, line: uuid, projectFolder: projectFolder)
        // The line's sound is this take now, and so is its maker (DC-0197).
        // A take with no maker leaves the record beside the sound as it
        // was: it describes another sound, so this one reads as not recorded.
        TakeMakers.record(take.maker, soundAt: path, line: uuid, projectFolder: projectFolder)
        return path
    }

    /// The recordings kept with a line that were never in the film
    /// (DC-0202), oldest first. One whose file is gone is left out.
    public static func spares(line uuid: String, projectFolder: URL) -> [SoundTake] {
        let book = book(line: uuid, projectFolder: projectFolder)
        return book.takes.filter {
            $0.spare == true && $0.id != book.current
                && FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent($0.file).path)
        }
    }

    /// Lets spare recordings go: their files are removed and they leave
    /// the line's takes. Only a take marked spare is ever removed, and
    /// never the take in use: every other id is passed over. Returns the
    /// ids that went.
    @discardableResult
    public static func discardSpares(_ ids: [String], line uuid: String, projectFolder: URL) throws -> [String] {
        var book = book(line: uuid, projectFolder: projectFolder)
        let going = book.takes.filter { ids.contains($0.id) && $0.spare == true && $0.id != book.current }
        guard !going.isEmpty else { return [] }
        for take in going { try? FileManager.default.removeItem(at: projectFolder.appendingPathComponent(take.file)) }
        book.takes.removeAll { take in going.contains { $0.id == take.id } }
        try save(book, line: uuid, projectFolder: projectFolder)
        return going.map(\.id)
    }

    /// Answers that were never chosen are let go; their files are removed.
    public static func discardAnswers(line uuid: String, projectFolder: URL) throws {
        var book = book(line: uuid, projectFolder: projectFolder)
        for take in book.takes where take.kind == "answer" && take.id != book.current {
            try? FileManager.default.removeItem(at: projectFolder.appendingPathComponent(take.file))
        }
        book.takes.removeAll { $0.kind == "answer" && $0.id != book.current }
        try save(book, line: uuid, projectFolder: projectFolder)
    }
}

public enum SoundWords {

    public struct Word: Equatable, Sendable, Identifiable {
        public var index: Int
        public var text: String
        /// Where it falls in the take.
        public var frames: Range<Int>
        public var id: Int { index }
    }

    /// A line's words, as written, split at spaces.
    public static func split(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).map(String.init)
    }

    /// Where each word falls in a take. This is an estimate, not a hearing:
    /// the pauses are found in the sound, and the words are spread over the
    /// spoken stretches between them in proportion to their length. It works
    /// in any language and needs no speech recognition; it is close enough to
    /// choose a phrase, not to cut on a syllable.
    public static func place(_ text: String, in sound: SoundBuffer) -> [Word] {
        let words = split(text)
        guard !words.isEmpty, sound.frames > 0 else { return [] }
        // The spoken stretches: everything that is not a pause.
        var spoken: [Range<Int>] = []
        var cursor = 0
        for pause in sound.quietStretches(below: -42, atLeast: 0.12) {
            if pause.lowerBound > cursor { spoken.append(cursor..<pause.lowerBound) }
            cursor = pause.upperBound
        }
        if cursor < sound.frames { spoken.append(cursor..<sound.frames) }
        if spoken.isEmpty { spoken = [0..<sound.frames] }
        let total = spoken.reduce(0) { $0 + $1.count }

        /// A position along the spoken sound → a frame in the take. A
        /// position exactly where a pause falls is the end of the stretch
        /// before it for a word that ends there, and the start of the stretch
        /// after it for a word that begins there: no word is laid over a pause.
        func frame(at along: Int, ending: Bool) -> Int {
            var left = along
            for stretch in spoken {
                if left < stretch.count || (ending && left == stretch.count) { return stretch.lowerBound + left }
                left -= stretch.count
            }
            return spoken.last?.upperBound ?? sound.frames
        }
        // A word takes time in proportion to its letters, plus a little for itself.
        let weights = words.map { Double($0.count) + 1.5 }
        let whole = weights.reduce(0, +)
        var placed: [Word] = []
        var sum = 0.0
        for (index, word) in words.enumerated() {
            let from = frame(at: Int((sum / whole * Double(total)).rounded()), ending: false)
            sum += weights[index]
            let to = index == words.count - 1 ? (spoken.last?.upperBound ?? sound.frames)
                                              : frame(at: Int((sum / whole * Double(total)).rounded()), ending: true)
            placed.append(Word(index: index, text: word, frames: from..<max(from + 1, to)))
        }
        return placed
    }

    /// The words whose sound a selection covers (those more than half inside it).
    public static func words(in selection: Range<Int>, of placed: [Word]) -> Range<Int>? {
        let inside = placed.filter { word in
            let overlap = min(word.frames.upperBound, selection.upperBound) - max(word.frames.lowerBound, selection.lowerBound)
            return overlap * 2 > word.frames.count
        }
        guard let first = inside.first, let last = inside.last else { return nil }
        return first.index..<(last.index + 1)
    }

    /// The sound of a run of words.
    public static func frames(of words: Range<Int>, in placed: [Word]) -> Range<Int>? {
        guard !words.isEmpty, words.lowerBound >= 0, words.upperBound <= placed.count else { return nil }
        return placed[words.lowerBound].frames.lowerBound..<placed[words.upperBound - 1].frames.upperBound
    }

    private static func plain(_ word: String) -> String {
        word.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Where a phrase sits in a line, as a run of word numbers. Capitals and
    /// punctuation are ignored.
    public static func find(_ phrase: String, in text: String) -> Range<Int>? {
        let wanted = split(phrase).map(plain).filter { !$0.isEmpty }
        let words = split(text).map(plain)
        guard !wanted.isEmpty, wanted.count <= words.count else { return nil }
        for start in 0...(words.count - wanted.count) where Array(words[start..<(start + wanted.count)]) == wanted {
            return start..<(start + wanted.count)
        }
        return nil
    }

    /// A run of words as they are written in the line.
    public static func text(of words: Range<Int>, in text: String) -> String {
        let all = split(text)
        guard words.lowerBound >= 0, words.upperBound <= all.count else { return "" }
        return all[words].joined(separator: " ")
    }
}

public enum SoundDirecting {

    /// The quick directions a director reaches for, and how each is put to the voice.
    public static let chips: [(title: String, wording: String)] = [
        ("Softer", "softer, pulling back"),
        ("Harder", "harder, with more force"),
        ("Breaking", "the voice breaking, close to tears but not crying"),
        ("Whisper", "dropping to a whisper"),
        ("Slower", "slower, each word weighed"),
        ("Faster", "faster, the words tumbling out"),
        ("A pause before", "after a clear pause"),
        ("Stress", "stressed, leaning on the words"),
        ("A breath", "after an audible breath"),
        ("Colder", "colder, the warmth gone out of it"),
        ("Warmer", "warmer, with affection"),
    ]

    /// The direction for a whole line once parts of it have their own: the
    /// line's direction first, then each phrase by its words. This is one
    /// sentence the voice can follow, and what is stored on the line so every
    /// other way of voicing it performs it the same.
    public static func compose(base: String, phrases: [SoundPhrase]) -> String {
        let whole = base.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".;"))
        let parts = phrases.compactMap { phrase -> String? in
            let direction = phrase.direction.trimmingCharacters(in: .whitespacesAndNewlines)
            let words = phrase.words.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !direction.isEmpty, !words.isEmpty else { return nil }
            return "on the words “\(words)”: \(direction)"
        }
        return ([whole] + parts).filter { !$0.isEmpty }.joined(separator: "; ")
    }

    /// What is asked of the voice for one phrase: the chips chosen and the
    /// director's own words.
    public static func direction(chips chosen: [String], words: String) -> String {
        let fromChips = chips.filter { chosen.contains($0.title) }.map(\.wording)
        let own = words.trimmingCharacters(in: .whitespacesAndNewlines)
        return (fromChips + (own.isEmpty ? [] : [own])).joined(separator: ", ")
    }

    /// A few words for the takes list: what this performance was for.
    public static func note(chips chosen: [String], words: String, phrase: String) -> String {
        let asked = (chosen + (words.trimmingCharacters(in: .whitespaces).isEmpty ? [] : [words])).joined(separator: ", ")
        return phrase.isEmpty ? asked : "\(asked) on “\(phrase)”"
    }

    /// Joins one phrase of a new take into the take in use: the same words
    /// are found in both, and the new sound replaces the old with a short
    /// blend at each join.
    public static func splice(words: Range<Int>, from answer: SoundBuffer, into take: SoundBuffer, text: String) throws -> SoundBuffer {
        guard let old = SoundWords.frames(of: words, in: SoundWords.place(text, in: take)),
              let new = SoundWords.frames(of: words, in: SoundWords.place(text, in: answer)) else {
            throw SoundDesk.Problem("Those words could not be found in both takes.")
        }
        var result = take
        try result.replace(old, with: answer.slice(new), blend: 0.03)
        return result
    }
}
