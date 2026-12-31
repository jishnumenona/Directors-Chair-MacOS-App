// DC-0199: a recording as a line's take, and a sound on the take a line
// plays. Real files and the real effects renderer, in a project folder of
// the test's own; no microphone, no app, no project of the owner's.

import XCTest
@testable import DirectorsChairServices

final class LineSoundTests: XCTestCase {

    private var project: URL!
    private var outside: URL!
    private let uuid = "0F0E0D0C-0000-4000-8000-000000000001"

    override func setUp() {
        project = VoiceFX.temporaryFolder()
        outside = VoiceFX.temporaryFolder()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: project)
        try? FileManager.default.removeItem(at: outside)
    }

    private var takePath: String { "\(SoundDesk.takeFolder)/\(uuid).wav" }
    private var takeFile: URL { project.appendingPathComponent(takePath) }

    private func line(hasTake: Bool = true) -> SoundDesk.Line {
        SoundDesk.Line(uuid: uuid, sceneUUID: "scene-1", sceneName: "The darkroom", character: "Dana Okafor",
                       text: "There's film in it.", tags: [], delivery: "quiet", take: hasTake ? takePath : "")
    }

    /// A voiced take at the line's own path, as a voice model would leave it.
    private func voiceTheLine() throws {
        try FileManager.default.createDirectory(at: takeFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try VoiceFX.write([VoiceFX.voiceLike(seconds: 2, sampleRate: 24_000)], sampleRate: 24_000, to: takeFile)
    }

    /// A recording as the recorder leaves it: 48 kHz, 24-bit, one channel.
    private func recording(seconds: Double = 1.5) throws -> URL {
        try VoiceFX.write([VoiceFX.voiceLike(seconds: seconds, sampleRate: 48_000, seed: 3)], sampleRate: 48_000, bitDepth: 24,
                          to: outside.appendingPathComponent("take-1.wav"))
    }

    private func book() -> SoundTakeBook { SoundTakes.book(line: uuid, projectFolder: project) }
    private func file(_ take: SoundTake) -> URL { project.appendingPathComponent(take.file) }

    // MARK: A recording

    func testARecordingUsedAsItWasRecorded() throws {
        try voiceTheLine()
        let before = try Data(contentsOf: takeFile)
        let recorded = try recording()
        let used = try LineSound.use(recording: recorded, microphone: "Studio Microphone", sound: .asRecorded,
                                     for: line(), projectFolder: project)

        XCTAssertEqual(used.path, takePath)
        XCTAssertNil(used.sound)
        XCTAssertNil(used.original)
        XCTAssertEqual(used.seconds, 1.5, accuracy: 0.01)
        XCTAssertEqual(try Data(contentsOf: takeFile), try Data(contentsOf: recorded), "the line plays the recording itself, untouched")
        XCTAssertEqual(try VoiceFX.format(of: takeFile).bits, 24)

        let takes = book().takes
        XCTAssertEqual(takes.map(\.kind), ["voiced", "recorded"])
        XCTAssertEqual(takes[0].note, "As it was")
        XCTAssertEqual(try Data(contentsOf: file(takes[0])), before, "the take the line had is kept")
        XCTAssertEqual(used.kept?.id, takes[0].id)
        XCTAssertEqual(takes[1].note, "Recorded with Studio Microphone")
        XCTAssertEqual(book().current, takes[1].id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: recorded.path), "the recording handed over is only read")

        guard case .recorded(let maker) = TakeMakers.standing(of: line(), projectFolder: project) else {
            return XCTFail("who made the take was not written down")
        }
        XCTAssertEqual(maker.service, TakeMakers.microphoneService)
        XCTAssertEqual(maker.microphone, "Studio Microphone")
        XCTAssertNil(maker.sound)
        let words = TakeMakers.words(for: maker, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertEqual(words.title, "Recorded in the app")
        XCTAssertTrue(words.detail.hasPrefix("Studio Microphone · "))
        XCTAssertEqual(words.mark, "Recorded")
        XCTAssertTrue(words.sentence.hasPrefix("Recorded in the app with Studio Microphone, on "))
        XCTAssertEqual(TakeMakers.shortMark(of: maker), "Rec")
        XCTAssertEqual(TakeMakers.group(maker), "Your own recordings")
    }

    func testARecordingUsedWithASoundKeepsTheRecordingToo() throws {
        try voiceTheLine()
        let recorded = try recording()
        let used = try LineSound.use(recording: recorded, microphone: "Studio Microphone", sound: .warmNarrator,
                                     for: line(), projectFolder: project)

        let takes = book().takes
        XCTAssertEqual(takes.map(\.kind), ["voiced", "recorded", "shaped"])
        XCTAssertEqual(book().current, takes[2].id)
        XCTAssertEqual(takes[2].source, takes[1].id, "the shaped take remembers the recording it was made from")
        XCTAssertEqual(takes[2].sound, .warmNarrator)
        XCTAssertEqual(takes[2].note, "“Warm narrator” on take 2")
        XCTAssertEqual(try Data(contentsOf: file(takes[1])), try Data(contentsOf: recorded), "the recording is kept as it was recorded")
        XCTAssertEqual(used.original?.id, takes[1].id)
        XCTAssertEqual(used.sound?.name, "Warm narrator")
        XCTAssertEqual(used.tailSeconds, 0)
        XCTAssertEqual(used.loudness ?? 0, -16, accuracy: 1, "brought to the level of speech")

        // The line plays the shaped take: one channel, 16-bit, at the recording's own rate.
        XCTAssertTrue(SoundTakes.sameSound(takeFile, file(takes[2])))
        let format = try VoiceFX.format(of: takeFile)
        XCTAssertEqual(format.channels, 1)
        XCTAssertEqual(format.bits, 16)
        XCTAssertEqual(format.sampleRate, 48_000)

        guard case .recorded(let maker) = TakeMakers.standing(of: line(), projectFolder: project) else {
            return XCTFail("who made the take was not written down")
        }
        XCTAssertEqual(maker.service, TakeMakers.microphoneService)
        XCTAssertEqual(maker.sound, "Warm narrator")
        let words = TakeMakers.words(for: maker, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertTrue(words.sentence.hasSuffix(", with the sound “Warm narrator” on it."), words.sentence)
        XCTAssertTrue(words.detail.hasSuffix(" · with the sound “Warm narrator” on it"), words.detail)
    }

    func testARecordingForALineWithNoTake() throws {
        let used = try LineSound.use(recording: try recording(), microphone: "", sound: .asRecorded,
                                     for: line(hasTake: false), projectFolder: project)
        XCTAssertEqual(used.path, takePath)
        XCTAssertNil(used.kept)
        XCTAssertEqual(book().takes.map(\.note), ["Recorded in the app"])
    }

    func testARecordingThatIsGoneOrEmptyChangesNothing() throws {
        try voiceTheLine()
        let before = try Data(contentsOf: takeFile)
        XCTAssertThrowsError(try LineSound.use(recording: outside.appendingPathComponent("gone.wav"), microphone: "",
                                               sound: .cleanVoice, for: line(), projectFolder: project)) {
            XCTAssertEqual(($0 as? SoundDesk.Problem)?.message, "The recording is no longer there.")
        }
        let empty = try VoiceFX.write([[Float](repeating: 0, count: 100)], sampleRate: 48_000, to: outside.appendingPathComponent("empty.wav"))
        XCTAssertThrowsError(try LineSound.use(recording: empty, microphone: "", sound: .cleanVoice, for: line(), projectFolder: project))
        XCTAssertEqual(try Data(contentsOf: takeFile), before)
        XCTAssertTrue(book().takes.isEmpty, "nothing was kept, because nothing was done")
    }

    // MARK: A sound on the take in use

    func testASoundOnAVoicedTakeGoesOnTheTakeAsItWas() throws {
        try voiceTheLine()
        let voiced = try Data(contentsOf: takeFile)
        XCTAssertEqual(LineSound.standing(of: line(), projectFolder: project),
                       LineSound.Standing(original: takePath, sound: nil, originalID: nil), "a take never kept is its own original")

        let first = try LineSound.shape(line(), sound: .largeHall, projectFolder: project)
        var takes = book().takes
        XCTAssertEqual(takes.map(\.kind), ["voiced", "shaped"])
        XCTAssertEqual(try Data(contentsOf: file(takes[0])), voiced)
        XCTAssertEqual(takes[1].source, takes[0].id)
        XCTAssertGreaterThan(first.tailSeconds, 1, "a large hall rings on after the words")
        XCTAssertEqual(first.seconds, 2 + first.tailSeconds, accuracy: 0.05)
        XCTAssertEqual(LineSound.standing(of: line(), projectFolder: project),
                       LineSound.Standing(original: takes[0].file, sound: .largeHall, originalID: takes[0].id))

        // Changing the sound: the new one goes on the take as it was, never on top of the hall.
        let second = try LineSound.shape(line(), sound: .telephone, projectFolder: project)
        takes = book().takes
        XCTAssertEqual(takes.map(\.kind), ["voiced", "shaped", "shaped"])
        XCTAssertEqual(takes[2].source, takes[0].id)
        XCTAssertEqual(takes[2].sound?.name, "Telephone")
        XCTAssertEqual(second.tailSeconds, 0)
        XCTAssertEqual(second.seconds, 2, accuracy: 0.05, "no hall left in it")
        XCTAssertEqual(book().current, takes[2].id)

        // Taking the sound off puts the take as it was back.
        let off = try LineSound.shape(line(), sound: .asRecorded, projectFolder: project)
        XCTAssertEqual(try Data(contentsOf: takeFile), voiced)
        XCTAssertEqual(book().current, takes[0].id)
        XCTAssertNil(off.sound)
        XCTAssertEqual(book().takes.count, 3, "the shaped takes stay among the line's takes")
        XCTAssertNil(LineSound.standing(of: line(), projectFolder: project)?.sound)
    }

    func testThereIsNothingToTakeOffOrToShape() throws {
        XCTAssertThrowsError(try LineSound.shape(line(hasTake: false), sound: .cleanVoice, projectFolder: project)) {
            XCTAssertEqual(($0 as? SoundDesk.Problem)?.message, "This line has no take to put a sound on.")
        }
        XCTAssertThrowsError(try LineSound.shape(line(), sound: .cleanVoice, projectFolder: project)) {
            XCTAssertEqual(($0 as? SoundDesk.Problem)?.message, "The take's sound file is not in the project.")
        }
        try voiceTheLine()
        XCTAssertThrowsError(try LineSound.shape(line(), sound: .asRecorded, projectFolder: project)) {
            XCTAssertEqual(($0 as? SoundDesk.Problem)?.message, "This take has no sound on it to take off.")
        }
        XCTAssertTrue(book().takes.isEmpty, "a refusal keeps nothing and changes nothing")
    }

    func testASoundOnATakeNobodyRecordedStaysNotRecorded() throws {
        try voiceTheLine()
        _ = try LineSound.shape(line(), sound: .cleanVoice, projectFolder: project)
        guard case .notRecorded = TakeMakers.standing(of: line(), projectFolder: project) else {
            return XCTFail("a sound on a take of unknown making must not invent a maker")
        }
        XCTAssertNil(book().inUse?.maker)
    }

    func testASoundOnAFileBroughtInKeepsItsMaker() throws {
        try voiceTheLine()
        let mine = try VoiceFX.write([VoiceFX.voiceLike(seconds: 1, sampleRate: 44_100, seed: 5)], sampleRate: 44_100,
                                     to: outside.appendingPathComponent("My take.wav"))
        _ = try LineFile.use(mine, for: line(), projectFolder: project)
        _ = try LineSound.shape(line(), sound: .smallRoom, projectFolder: project)
        guard case .recorded(let maker) = TakeMakers.standing(of: line(), projectFolder: project) else {
            return XCTFail("the file's maker was lost")
        }
        XCTAssertEqual(maker.service, TakeMakers.fileService)
        XCTAssertEqual(maker.file, "My take.wav")
        XCTAssertEqual(maker.sound, "Small room")
        XCTAssertEqual(TakeMakers.words(for: maker).mark, "File")
        XCTAssertEqual(book().takes.map(\.kind), ["voiced", "recorded", "shaped"])
    }

    // MARK: The film's other lines

    func testTheLoudnessOfTheOtherLinesIsTheMiddleOne() throws {
        let folder = project.appendingPathComponent(SoundDesk.takeFolder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var lines = [line()]
        for (index, peak) in [-6.0, -12.0, -24.0].enumerated() {
            let path = "\(SoundDesk.takeFolder)/other-\(index).wav"
            try VoiceFX.write([VoiceFX.normalised(VoiceFX.voiceLike(seconds: 2, sampleRate: 24_000), peakDB: peak)],
                              sampleRate: 24_000, to: project.appendingPathComponent(path))
            lines.append(SoundDesk.Line(uuid: "other-\(index)", sceneUUID: "scene-1", sceneName: "", character: "Marcus",
                                        text: "", tags: [], delivery: "", take: path))
        }
        let loud = try XCTUnwrap(SoundMeasure.measure(file: project.appendingPathComponent(lines[1].take)).loudness)
        let middle = try XCTUnwrap(LineSound.loudnessOfOthers(than: line(), in: lines, projectFolder: project))
        XCTAssertEqual(middle, loud - 6, accuracy: 0.2, "the middle of three, six decibels under the loudest")

        XCTAssertNil(LineSound.loudnessOfOthers(than: line(), in: Array(lines.prefix(2)), projectFolder: project),
                     "one other line is too few to call a level")
        XCTAssertNil(LineSound.loudnessOfOthers(than: line(), in: [line()], projectFolder: project))
    }

    // MARK: The recorder's level check

    func testTheLevelCheckAndTheTakeShareOneOpenMicrophone() throws {
        let recorder = ScriptedTakeRecorder()
        var levels: [TakeReading] = []
        var taken: [TakeReading] = []
        recorder.onLevel = { levels.append(contentsOf: $0) }
        recorder.onReadings = { taken.append(contentsOf: $0) }
        try recorder.listen(deviceUID: "scripted-microphone", channel: 0)
        XCTAssertTrue(recorder.isListening)
        recorder.hear([VoiceFX.sine(440, seconds: 0.3, sampleRate: 48_000, level: 0.5)])
        XCTAssertGreaterThan(levels.count, 20)
        XCTAssertEqual(levels.last?.peakDB ?? 0, -6, accuracy: 0.1)
        XCTAssertTrue(taken.isEmpty, "listening writes and draws nothing")

        let file = outside.appendingPathComponent("recorded.wav")
        try recorder.start(deviceUID: "scripted-microphone", channel: 0, to: file)
        XCTAssertEqual(recorder.timesOpened, 1, "the take uses the microphone as it is, already open")
        let before = levels.count
        recorder.record([VoiceFX.sine(440, seconds: 0.5, sampleRate: 48_000, level: 0.5)])
        XCTAssertEqual(levels.count, before, "while a take is recorded its readings are the take's")
        XCTAssertGreaterThan(taken.count, 40)
        let take = try XCTUnwrap(recorder.stop())
        XCTAssertEqual(take.seconds, 0.5, accuracy: 0.01)
        XCTAssertTrue(recorder.isListening, "stopping a take leaves the level check running")

        // Another microphone has to be opened.
        XCTAssertThrowsError(try recorder.listen(deviceUID: "no-such-device", channel: 0)) {
            XCTAssertEqual($0 as? TakeRecorderError, .deviceMissing)
        }
        var ended: [String] = []
        recorder.onListeningEnded = { ended.append($0) }
        recorder.loseDevice()
        XCTAssertFalse(recorder.isListening)
        XCTAssertEqual(ended, [TakeEnd.deviceLost.sentence ?? ""])
        recorder.stopListening()
        XCTAssertFalse(recorder.isListening)
    }
}
