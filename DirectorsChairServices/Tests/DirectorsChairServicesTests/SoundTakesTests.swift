// DC-0154, stage 2: takes that are kept, words placed in a take, and how a
// phrase is directed and joined in.

import XCTest
@testable import DirectorsChairServices

final class SoundTakesTests: XCTestCase {

    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-takes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent(SoundDesk.takeFolder), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    /// Two spoken stretches with a pause between, at 1 kHz: 0.4 s, 0.3 s of silence, 0.6 s.
    private func speech(level: Float = 0.5) -> SoundBuffer {
        let loud: (Int) -> [Float] = { count in (0..<count).map { level * sin(Float($0) * 0.9) + (level * 0.1) } }
        return SoundBuffer(sampleRate: 1_000, channels: [loud(400) + [Float](repeating: 0, count: 300) + loud(600)])
    }

    private func write(_ sound: SoundBuffer, _ name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try sound.write(to: url)
        return url
    }

    // MARK: - Takes

    func testEveryTakeIsKeptAndAnyCanBeUsed() throws {
        let line = SoundDesk.Line(uuid: "d1", sceneUUID: "s", sceneName: "S", character: "Mara", text: "Run now", tags: [],
                                  delivery: "urgent", take: "assets/audio/dialogues/d1.wav")
        try speech().write(to: folder.appendingPathComponent(line.take))
        XCTAssertTrue(SoundTakes.book(line: "d1", projectFolder: folder).takes.isEmpty)

        try SoundTakes.keepFirst(of: line, projectFolder: folder)
        try SoundTakes.keepFirst(of: line, projectFolder: folder)
        var book = SoundTakes.book(line: "d1", projectFolder: folder)
        XCTAssertEqual(book.takes.map(\.id), ["take-1"], "the take that was there is kept once")
        XCTAssertEqual(book.takes[0].direction, "urgent")
        XCTAssertEqual(book.current, "take-1")

        let quieter = try write(speech(level: 0.2), "new.wav")
        let answer = try SoundTakes.keep(quieter, line: "d1", kind: "answer", direction: "urgent; softer", note: "Softer",
                                         inUse: false, projectFolder: folder)
        XCTAssertEqual(answer.id, "take-2")
        XCTAssertEqual(SoundTakes.book(line: "d1", projectFolder: folder).current, "take-1", "an answer is not in use until chosen")

        let path = try SoundTakes.use("take-2", line: "d1", projectFolder: folder)
        XCTAssertEqual(path, "assets/audio/dialogues/d1.wav")
        XCTAssertEqual(try SoundBuffer(contentsOf: folder.appendingPathComponent(path)).peak(), speech(level: 0.2).peak(), accuracy: 0.01)
        book = SoundTakes.book(line: "d1", projectFolder: folder)
        XCTAssertEqual(book.current, "take-2")
        XCTAssertEqual(book.inUse?.kind, "voiced", "a chosen answer is a take like any other")

        _ = try SoundTakes.keep(quieter, line: "d1", kind: "answer", direction: "", note: "", inUse: false, projectFolder: folder)
        try SoundTakes.discardAnswers(line: "d1", projectFolder: folder)
        XCTAssertEqual(SoundTakes.book(line: "d1", projectFolder: folder).takes.map(\.id), ["take-1", "take-2"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(SoundTakes.folder(line: "d1"))/take-3.wav").path))
        XCTAssertThrowsError(try SoundTakes.use("take-9", line: "d1", projectFolder: folder))
    }

    // MARK: - Words

    func testWordsAreSpreadOverTheSpokenStretches() {
        let placed = SoundWords.place("aaaa bbbb cccc dddd eeee", in: speech())
        XCTAssertEqual(placed.map(\.text), ["aaaa", "bbbb", "cccc", "dddd", "eeee"])
        XCTAssertEqual(placed.first?.frames.lowerBound, 0)
        XCTAssertEqual(placed.last?.frames.upperBound, 1_300)
        // 1,000 spoken frames over five equal words: 200 each. The first two
        // fill the first stretch; the third starts after the pause.
        XCTAssertEqual(placed[1].frames.upperBound, 400)
        XCTAssertEqual(placed[2].frames.lowerBound, 700, "no word is laid over the pause")
        XCTAssertEqual(placed[2].frames.count, 200)
        XCTAssertTrue(SoundWords.place("", in: speech()).isEmpty)
        XCTAssertTrue(SoundWords.place("a b", in: SoundBuffer(sampleRate: 1_000, channels: [[]])).isEmpty)
    }

    func testChoosingWordsBySoundAndSoundByWords() {
        let placed = SoundWords.place("aaaa bbbb cccc dddd eeee", in: speech())
        XCTAssertEqual(SoundWords.words(in: 690..<1_120, of: placed), 2..<4, "the words more than half inside the selection")
        XCTAssertNil(SoundWords.words(in: 410..<690, of: placed), "a selection in the pause holds no word")
        XCTAssertEqual(SoundWords.frames(of: 2..<4, in: placed), 700..<1_100)
        XCTAssertNil(SoundWords.frames(of: 3..<9, in: placed))
    }

    func testFindingAPhraseIgnoresCapitalsAndPunctuation() {
        let text = "I was born under that tree. If the forest is not mine, then whose?"
        XCTAssertEqual(SoundWords.find("that tree", in: text), 4..<6)
        XCTAssertEqual(SoundWords.find("Not mine then WHOSE", in: text), 10..<14)
        XCTAssertNil(SoundWords.find("the river", in: text))
        XCTAssertEqual(SoundWords.text(of: 4..<6, in: text), "that tree.")
        XCTAssertEqual(SoundWords.find("കാടമ്മയുടെ മകളോ", in: "അവൾ കാടമ്മയുടെ മകളോ?"), 1..<3, "any script, not only English")
    }

    // MARK: - Directing

    func testADirectionForAPhraseIsOneSentenceTheVoiceCanFollow() {
        XCTAssertEqual(SoundDirecting.compose(base: "steady, holding her ground.", phrases: [
            SoundPhrase(words: "then whose is it", direction: "the voice breaking"),
            SoundPhrase(words: "", direction: "ignored"),
        ]), "steady, holding her ground; on the words “then whose is it”: the voice breaking")
        XCTAssertEqual(SoundDirecting.compose(base: "", phrases: [SoundPhrase(words: "now", direction: "whisper")]),
                       "on the words “now”: whisper")
        XCTAssertEqual(SoundDirecting.compose(base: "flat", phrases: []), "flat")
        XCTAssertEqual(SoundDirecting.direction(chips: ["Breaking", "Slower"], words: " she does not cry "),
                       "the voice breaking, close to tears but not crying, slower, each word weighed, she does not cry")
        XCTAssertEqual(SoundDirecting.note(chips: ["Softer"], words: "", phrase: "whose is it"), "Softer on “whose is it”")
        XCTAssertEqual(Set(SoundDirecting.chips.map(\.title)).count, SoundDirecting.chips.count, "no chip twice")
    }

    func testOnePhraseOfANewTakeIsJoinedIntoTheOld() throws {
        let text = "aaaa bbbb cccc dddd eeee"
        let old = speech(level: 0.5), new = speech(level: 0.2)
        let joined = try SoundDirecting.splice(words: 3..<5, from: new, into: old, text: text)
        XCTAssertEqual(joined.frames, old.frames, "the same words take the same time in both")
        XCTAssertEqual(joined.peak(in: 0..<400), old.peak(in: 0..<400), "the part not asked about is the old take")
        XCTAssertLessThan(joined.peak(in: 1_000..<1_250), 0.3, "the part asked about is the new take")
        XCTAssertThrowsError(try SoundDirecting.splice(words: 3..<9, from: new, into: old, text: text))
    }
}
