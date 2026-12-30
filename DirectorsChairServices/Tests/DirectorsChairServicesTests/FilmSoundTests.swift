// DC-0190: one rule for when every sound of the film is heard (FilmSound),
// the placing of a sound (SoundDesk.place, addEffect) and the tools an
// agent places sound with, against a fake project bridge.
//
// The fixture film, every length set by hand so the clock is exact:
//   "Opening"  0…9    d1 Mara 0…4 · a1 action 4…6 · d2 Ilya 6…9
//   "Later"    9…15   d3 Mara 9…14 · n1 narration 14…15

import DirectorsChairCore
import XCTest
@testable import DirectorsChairServices

@MainActor
final class FilmSoundTests: XCTestCase {

    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-filmsound-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("assets/audio/sound"), withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: - Fixture

    private func film(notes opening: [SoundNote] = [], later: [SoundNote] = [], tracks: [SoundtrackTrack] = []) -> Project {
        var project = Project(name: "Fixture")
        project.characters = [Character(characterId: "c-mara", name: "Mara"), Character(characterId: "c-ilya", name: "Ilya")]
        project.sequences = [
            Sequence(name: "Act 1", scenes: [
                Scene(uuid: "s1", name: "Opening", description: "",
                      dialogues: [Dialogue(uuid: "d1", character: "Mara", text: "Who is at the door?", chronologyNumber: 1, manualDuration: 4),
                                  Dialogue(uuid: "d2", character: "Ilya", text: "Nobody you know.", chronologyNumber: 3, manualDuration: 3)],
                      actions: [Action(uuid: "a1", description: "The door opens.", chronologyNumber: 2, manualDuration: 2)],
                      soundNotes: opening,
                      shots: [Shot(uuid: "sh1", shotId: 1, linkedDialogueIds: ["d1"]), Shot(uuid: "sh2", shotId: 2, linkedDialogueIds: ["d2"])]),
            ]),
            Sequence(name: "Act 2", scenes: [
                Scene(uuid: "s2", name: "Later", description: "",
                      dialogues: [Dialogue(uuid: "d3", character: "Mara", text: "It is done.", chronologyNumber: 1, manualDuration: 5)],
                      narrations: [Narration(uuid: "n1", text: "Night.", chronologyNumber: 2, manualDuration: 1)],
                      soundNotes: later),
            ]),
        ]
        project.soundtracks = tracks
        return project
    }

    /// Writes a tone of that many seconds into the project and returns its path in the project.
    @discardableResult
    private func tone(_ name: String, seconds: Double, in subfolder: String = "assets/audio/sound") throws -> String {
        let rate = 8_000.0
        let samples = (0..<Int(seconds * rate)).map { sin(Float($0) * 0.05) * 0.4 }
        let path = "\(subfolder)/\(name).wav"
        try FileManager.default.createDirectory(at: folder.appendingPathComponent(subfolder), withIntermediateDirectories: true)
        try SoundBuffer(sampleRate: rate, channels: [samples]).write(to: folder.appendingPathComponent(path))
        return path
    }

    private func sound(_ id: String, in project: Project) throws -> FilmSound.Sound {
        try XCTUnwrap(FilmSound.sounds(of: project, folder: folder).first { $0.id == id })
    }

    private func host(_ bridge: FakeBridge) -> EditorToolHost {
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        host.sound = bridge
        return host
    }

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue = .object([:])) async throws -> EditValue {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw SoundDesk.Problem(outcome.text) }
        return try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8))
    }

    private func refused(_ host: EditorToolHost, _ tool: String, _ args: EditValue, saying expected: String,
                         file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await call(host, tool, args)
            XCTFail("expected a refusal: \(expected)", file: file, line: line)
        } catch { XCTAssertTrue("\(error)".contains(expected), "\(error)", file: file, line: line) }
    }

    // MARK: - The film on its clock

    func testTheLayoutIsTheClockEveryScreenUses() throws {
        let project = film()
        let layout = FilmSound.layout(of: project, folder: folder)
        XCTAssertEqual(layout.total, 15)
        XCTAssertEqual(layout.scenes.map(\.span), [.init(start: 0, duration: 9), .init(start: 9, duration: 6)])
        XCTAssertEqual(layout.items.map(\.id), ["d1", "a1", "d2", "d3", "n1"])
        XCTAssertEqual(layout.items.map(\.span.start), [0, 4, 6, 9, 14])
        XCTAssertEqual(layout.items.map(\.kind), ["dialogue", "action", "dialogue", "dialogue", "narration"])

        // The same numbers project_timing gives.
        let timing = try ProjectTools.timing(of: project, folder: folder, scene: nil, tool: "project_timing")
        XCTAssertEqual(timing["filmSeconds"]?.doubleValue, layout.total)
        XCTAssertEqual(timing["scenes"]?.arrayValue?.compactMap { $0["start"]?.doubleValue }, layout.scenes.map(\.span.start))

        XCTAssertEqual(layout.scene(at: 8.9)?.id, "s1")
        XCTAssertEqual(layout.scene(at: 9)?.id, "s2")
        XCTAssertEqual(layout.scene(at: 400)?.id, "s2", "after the end: the last scene")
        XCTAssertEqual(layout.item(at: 4.5)?.id, "a1")
        XCTAssertEqual(layout.shot(at: 1)?.number, 1)
    }

    func testASceneWithNothingInItLastsFiveSeconds() {
        var project = film()
        project.sequences[1].scenes.append(Scene(uuid: "s3", name: "Empty", description: ""))
        let layout = FilmSound.layout(of: project, folder: folder)
        XCTAssertEqual(layout.scene("s3")?.span, .init(start: 15, duration: FilmClock.minSceneSeconds))
        XCTAssertEqual(layout.total, 15 + FilmClock.minSceneSeconds)
    }

    // MARK: - Where a sound note sits

    func testAnEffectWithNoPlaceOfItsOwnSitsAtItsPlaceInTheScene() throws {
        let project = film(notes: [
            SoundNote(uuid: "first", description: "Knock", soundType: "effects", chronologyNumber: 1),
            SoundNote(uuid: "middle", description: "Hinge", soundType: "effects", chronologyNumber: 2),
            SoundNote(uuid: "last", description: "Slam", soundType: "effects", chronologyNumber: 9),
        ])
        XCTAssertEqual(try sound("first", in: project).span, .init(start: 0, duration: FilmClock.soundNoteSeconds))
        XCTAssertEqual(try sound("middle", in: project).span.start, 4, "the action at its place starts at 4")
        XCTAssertEqual(try sound("last", in: project).span.start, 9, "after everything: the scene's end")
        XCTAssertEqual(try sound("last", in: project).placed, .order)
    }

    func testAnEffectWithAFileLastsAsLongAsItsFile() throws {
        var note = SoundNote(uuid: "slam", description: "Slam", soundType: "effects", chronologyNumber: 2)
        note.audioFilePath = try tone("slam", seconds: 1.5)
        let found = try sound("slam", in: film(notes: [note]))
        XCTAssertEqual(found.span.start, 4)
        XCTAssertEqual(found.span.duration, 1.5, accuracy: 0.01)
        XCTAssertEqual(found.heard, 1.5, accuracy: 0.01)
        XCTAssertTrue(found.isHeard)
    }

    func testAnAmbienceRunsUnderItsWholeScene() throws {
        let silent = SoundNote(uuid: "rain", description: "Rain", soundType: "ambient", chronologyNumber: 7)
        let found = try sound("rain", in: film(later: [silent]))
        XCTAssertEqual(found.span, .init(start: 9, duration: 6))
        XCTAssertEqual(found.placed, .scene)
        XCTAssertEqual(found.heard, 0, "no file, no sound")
        XCTAssertFalse(found.isHeard)
    }

    func testAnAmbienceShorterThanItsSceneStopsUnlessItLoops() throws {
        var rain = SoundNote(uuid: "rain", description: "Rain", soundType: "ambient", chronologyNumber: 7)
        rain.audioFilePath = try tone("rain", seconds: 2)
        let once = try sound("rain", in: film(later: [rain]))
        XCTAssertEqual(once.span.start, 9)
        XCTAssertEqual(once.span.duration, 2, accuracy: 0.01, "once through its file")

        rain.loop = true
        let looping = try sound("rain", in: film(later: [rain]))
        XCTAssertEqual(looping.span, .init(start: 9, duration: 6))
        XCTAssertEqual(looping.heard, 6)
    }

    func testASoundAttachedToALineStartsWithTheLine() throws {
        var attached = SoundNote(uuid: "phone", description: "Through a phone", soundType: "dialogue_sfx", chronologyNumber: 9)
        attached.parentDialogueId = "d2"
        let found = try sound("phone", in: film(notes: [attached]))
        XCTAssertEqual(found.span, .init(start: 6, duration: 3), "the line's own start and length")
        XCTAssertEqual(found.placed, .line)

        // Times of its own do not pull it off its line (as the Timeline has always drawn it).
        (attached.startTime, attached.endTime) = (1, 2)
        XCTAssertEqual(try sound("phone", in: film(notes: [attached])).span, .init(start: 6, duration: 3))
        // The line is deleted: its own times place it.
        attached.parentDialogueId = "gone"
        XCTAssertEqual(try sound("phone", in: film(notes: [attached])).span, .init(start: 1, duration: 1))
        XCTAssertEqual(try sound("phone", in: film(notes: [attached])).placed, .ownTimes)
    }

    func testOwnTimesAndAHandSetLength() throws {
        let timed = SoundNote(uuid: "timed", description: "Bell", soundType: "effects", chronologyNumber: 1, startTime: 2, endTime: 3.5)
        XCTAssertEqual(try sound("timed", in: film(notes: [timed])).span, .init(start: 2, duration: 1.5))
        XCTAssertEqual(try sound("timed", in: film(notes: [timed])).placed, .ownTimes)

        var trimmed = SoundNote(uuid: "trimmed", description: "Bell", soundType: "effects", chronologyNumber: 1)
        trimmed.audioFilePath = try tone("bell", seconds: 4)
        trimmed.manualDuration = 1.25
        let found = try sound("trimmed", in: film(notes: [trimmed]))
        XCTAssertEqual(found.span.duration, 1.25, "a length set by hand wins over the file's")
        XCTAssertEqual(found.heard, 1.25, "and the file is cut there")
    }

    func testAnAnchoredSoundMovesWithWhatItIsPlacedAgainst() throws {
        var slam = SoundNote(uuid: "slam", description: "Slam", soundType: "effects", chronologyNumber: 9)
        (slam.anchorId, slam.anchorEdge, slam.anchorOffset) = ("a1", "end", -0.4)
        var project = film(notes: [slam])
        XCTAssertEqual(try sound("slam", in: project).span.start, 5.6, accuracy: 0.0001, "0.4 s before the action ends at 6")
        XCTAssertEqual(try sound("slam", in: project).placed, .anchor)

        // The first line is voiced again and now lasts 7 s: the action, and the slam, move 3 s later.
        project.sequences[0].scenes[0].dialogues[0].manualDuration = 7
        XCTAssertEqual(try sound("slam", in: project).span.start, 8.6, accuracy: 0.0001)
    }

    func testAnAnchorOnTheSceneAndAnAnchorThatIsGone() throws {
        var bed = SoundNote(uuid: "hum", description: "Hum", soundType: "effects", chronologyNumber: 2)
        (bed.anchorId, bed.anchorOffset) = ("s2", 1.5)
        XCTAssertEqual(try sound("hum", in: film(later: [bed])).span.start, 10.5, "1.5 s into the scene that starts at 9")

        var orphan = SoundNote(uuid: "orphan", description: "Hum", soundType: "effects", chronologyNumber: 2)
        (orphan.anchorId, orphan.anchorOffset) = ("deleted-line", 1)
        let found = try sound("orphan", in: film(notes: [orphan]))
        XCTAssertEqual(found.placed, .order, "what it was placed against is gone: back to its place in the scene")
        XCTAssertEqual(found.span.start, 4)
    }

    func testASecondSetByHandWinsOverEverything() throws {
        var pinned = SoundNote(uuid: "pin", description: "Bell", soundType: "ambient", chronologyNumber: 1, startTime: 2, endTime: 3)
        (pinned.anchorId, pinned.manualStartTime) = ("a1", 12.25)
        let found = try sound("pin", in: film(notes: [pinned]))
        XCTAssertEqual(found.span.start, 12.25)
        XCTAssertEqual(found.placed, .second)
    }

    // MARK: - Every sound, and what comes out

    func testEverySoundOfTheFilmInTheOrderItStarts() throws {
        var project = film(
            notes: [SoundNote(uuid: "knock", description: "Knock", soundType: "effects", chronologyNumber: 3)],
            later: [SoundNote(uuid: "rain", description: "Rain", soundType: "ambient", chronologyNumber: 5)],
            tracks: [SoundtrackTrack(id: "t1", name: "Theme", audioFilePath: try tone("theme", seconds: 10, in: "assets/audio/soundtracks"),
                                     startTimeOffset: 2, duration: 10, volume: 0.3, fadeIn: 1, fadeOut: 2)])
        project.sequences[0].scenes[0].dialogues[0].audioFilePath = try tone("d1", seconds: 3.5, in: "assets/audio/dialogues")
        project.sequences[0].scenes[0].dialogues[0].manualDuration = nil

        let sounds = FilmSound.sounds(of: project, folder: folder)
        XCTAssertEqual(sounds.map(\.id), ["d1", "t1", "knock", "rain"])
        XCTAssertEqual(sounds.map(\.kind), [.voice, .music, .effect, .ambience])
        XCTAssertEqual(sounds[0].span.duration, 3.5 + FilmClock.takeTail, accuracy: 0.01, "a voiced line lasts its take and a breath")
        XCTAssertEqual(sounds[1].level, 0.3)
        XCTAssertEqual(sounds[1].placed, .track)
        XCTAssertEqual(sounds[1].heard, 10, accuracy: 0.01)
        XCTAssertEqual(sounds[2].sceneName, "Opening")
    }

    func testLevelFadesAndTheEndOfASound() {
        let sound = FilmSound.Sound(id: "x", kind: .music, name: "", scene: "", sceneName: "", file: "a.wav", fileSeconds: 10,
                                    span: .init(start: 20, duration: 10), level: 0.5, loop: false, fadeIn: 2, fadeOut: 4, muted: false,
                                    placed: .track, anchor: "", anchorEdge: "", anchorOffset: 0)
        XCTAssertEqual(FilmSound.gain(of: sound, at: 19.9), 0)
        XCTAssertEqual(FilmSound.gain(of: sound, at: 20), 0, "a fade in starts from silence")
        XCTAssertEqual(FilmSound.gain(of: sound, at: 21), 0.25, accuracy: 0.0001)
        XCTAssertEqual(FilmSound.gain(of: sound, at: 23), 0.5, accuracy: 0.0001)
        XCTAssertEqual(FilmSound.gain(of: sound, at: 28), 0.25, accuracy: 0.0001, "2 s from the end of a 4 s fade out")
        XCTAssertEqual(FilmSound.gain(of: sound, at: 30), 0)
        XCTAssertEqual(FilmSound.filePosition(of: sound, at: 23.5), 3.5)
        XCTAssertNil(FilmSound.filePosition(of: sound, at: 30))
    }

    func testALoopStartsItsFileAgainAndAShortFileGoesSilent() {
        var sound = FilmSound.Sound(id: "x", kind: .ambience, name: "", scene: "s", sceneName: "S", file: "a.wav", fileSeconds: 4,
                                    span: .init(start: 0, duration: 10), level: 1, loop: true, fadeIn: 0, fadeOut: 0, muted: false,
                                    placed: .scene, anchor: "", anchorEdge: "", anchorOffset: 0)
        XCTAssertEqual(sound.heard, 10)
        XCTAssertEqual(try XCTUnwrap(FilmSound.filePosition(of: sound, at: 9)), 1, accuracy: 0.0001)
        XCTAssertEqual(FilmSound.gain(of: sound, at: 9), 1)

        sound.loop = false
        XCTAssertEqual(sound.heard, 4)
        XCTAssertNil(FilmSound.filePosition(of: sound, at: 5))
        XCTAssertEqual(FilmSound.gain(of: sound, at: 5), 0)

        sound.fileSeconds = nil
        XCTAssertEqual(sound.heard, 0)
        XCTAssertFalse(sound.isHeard)
    }

    // MARK: - Anchors

    func testTheAnchorForASecondOfTheFilm() {
        let layout = FilmSound.layout(of: film(), folder: folder)
        XCTAssertEqual(FilmSound.anchor(at: 4.5, in: layout), .init(scene: "s1", id: "a1", edge: "start", offset: 0.5))
        XCTAssertEqual(FilmSound.anchor(at: 14.25, in: layout), .init(scene: "s2", id: "n1", edge: "start", offset: 0.25))
        XCTAssertEqual(FilmSound.anchor(at: 20, in: layout), .init(scene: "s2", id: "s2", edge: "start", offset: 11),
                       "after the last line: the last scene, and how far into it")
        for second in [0, 3.99, 4, 8.5, 9, 14.9, 15, 31.5] {
            let anchor = FilmSound.anchor(at: second, in: layout)!
            XCTAssertEqual(FilmSound.second(of: anchor, in: layout)!, second, accuracy: 0.0001, "an anchor made from a second gives it back")
        }
    }

    func testAnAnchorOnALineASceneOrAShot() {
        let layout = FilmSound.layout(of: film(), folder: folder)
        XCTAssertEqual(FilmSound.anchor(on: "d2", edge: "end", offset: -0.25, in: layout), .init(scene: "s1", id: "d2", edge: "end", offset: -0.25))
        XCTAssertEqual(FilmSound.anchor(on: "later", edge: "start", offset: 2, in: layout), .init(scene: "s2", id: "s2", edge: "start", offset: 2),
                       "a scene by its name")
        // Shot 2 is on screen from the end of shot 1's line: a shot is stored as what plays at that moment.
        let shot = layout.shot("sh2")!
        let onShot = FilmSound.anchor(on: "sh2", edge: "start", offset: 0.5, in: layout)!
        XCTAssertEqual(FilmSound.second(of: onShot, in: layout)!, shot.span.start + 0.5, accuracy: 0.0001)
        XCTAssertNotEqual(onShot.id, "sh2")
        XCTAssertNil(FilmSound.anchor(on: "nothing", edge: "start", offset: 0, in: layout))
    }

    func testAMomentInWords() {
        let layout = FilmSound.layout(of: film(), folder: folder)
        XCTAssertEqual(FilmSound.clock(62.345), "1:02.35")
        XCTAssertEqual(FilmSound.describe(6.4, in: layout), "0:06.40, in “Opening”, 0.40 s into Ilya: “Nobody you know.”, shot 2 on screen")
        XCTAssertEqual(FilmSound.describe(4.5, in: layout).contains("the action “The door opens.”"), true)
        XCTAssertTrue(FilmSound.describe(30, in: layout).contains("after the film's last line"))
    }

    // MARK: - Placing a note

    func testPinningAnchoringAndClearingAPlace() throws {
        var project = film(notes: [SoundNote(uuid: "slam", description: "Slam", soundType: "effects", chronologyNumber: 9, manualDuration: 2)])
        try SoundDesk.place(note: "slam", .init(anchor: .init(scene: "s1", id: "a1", edge: "end", offset: -0.4)), in: &project)
        var note = project.sequences[0].scenes[0].soundNotes[0]
        XCTAssertEqual([note.anchorId, note.anchorEdge], ["a1", "end"])
        XCTAssertEqual(note.anchorOffset, -0.4)

        try SoundDesk.place(note: "slam", .init(second: 7.5, length: 0), in: &project)
        note = project.sequences[0].scenes[0].soundNotes[0]
        XCTAssertEqual(note.manualStartTime, 7.5)
        XCTAssertNil(note.anchorId, "a pin replaces an anchor")
        XCTAssertNil(note.manualDuration, "a length of 0 takes the hand-set length away")

        try SoundDesk.place(note: "slam", .init(anchor: .init(scene: "s1", id: "d1")), in: &project)
        XCTAssertNil(project.sequences[0].scenes[0].soundNotes[0].manualStartTime, "an anchor replaces a pin")

        try SoundDesk.place(note: "slam", .init(clears: true), in: &project)
        note = project.sequences[0].scenes[0].soundNotes[0]
        XCTAssertNil(note.anchorId)
        XCTAssertNil(note.manualStartTime)
        XCTAssertThrowsError(try SoundDesk.place(note: "nothing", .init(second: 1), in: &project))
    }

    func testANotePlacedInAnotherSceneMovesThereAndKeepsItsId() throws {
        var attached = SoundNote(uuid: "slam", description: "Slam", soundType: "effects", chronologyNumber: 2)
        attached.parentDialogueId = "d1"
        var project = film(notes: [attached])
        try SoundDesk.place(note: "slam", .init(anchor: .init(scene: "s2", id: "d3", offset: 1)), in: &project)
        XCTAssertTrue(project.sequences[0].scenes[0].soundNotes.isEmpty)
        let moved = try XCTUnwrap(project.sequences[1].scenes[0].soundNotes.first)
        XCTAssertEqual(moved.uuid, "slam")
        XCTAssertNil(moved.parentDialogueId, "the line it was attached to stays behind")
        XCTAssertEqual(try sound("slam", in: project).span.start, 10)
        XCTAssertEqual(try sound("slam", in: project).sceneName, "Later")
    }

    func testASoundFilePutOnTheTimelineBecomesAnEffectThatStaysWithItsMoment() throws {
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("door_slam-\(UUID().uuidString).wav")
        try SoundBuffer(sampleRate: 8_000, channels: [[Float](repeating: 0.2, count: 8_000)]).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }

        var project = film()
        let id = try SoundDesk.addEffect(file: outside, at: 5.2, in: &project, projectFolder: folder)
        let note = try XCTUnwrap(project.sequences[0].scenes[0].soundNotes.first)
        XCTAssertEqual(note.uuid, id)
        XCTAssertEqual(note.soundType, "effects")
        XCTAssertTrue(note.description.hasPrefix("door slam"), note.description)
        XCTAssertEqual(note.audioFilePath, "assets/audio/sound/\(id).wav")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("assets/audio/sound/\(id).wav").path))
        XCTAssertEqual(note.anchorId, "a1", "the action playing at 5.2")

        let placed = try sound(id, in: project)
        XCTAssertEqual(placed.span.start, 5.2, accuracy: 0.0001, "exactly where it was put")
        XCTAssertEqual(placed.span.duration, 1, accuracy: 0.01, "as long as its file")
        XCTAssertTrue(placed.isHeard)

        // Earlier lines get longer: it stays 1.2 s into the action.
        project.sequences[0].scenes[0].dialogues[0].manualDuration = 6
        XCTAssertEqual(try sound(id, in: project).span.start, 7.2, accuracy: 0.0001)

        var empty = Project(name: "Empty")
        XCTAssertThrowsError(try SoundDesk.addEffect(file: outside, at: 1, in: &empty, projectFolder: folder))
    }

    func testAFileThatIsNotSoundIsRefusedBeforeAnythingIsWritten() throws {
        let notes = FileManager.default.temporaryDirectory.appendingPathComponent("notes-\(UUID().uuidString).wav")
        try Data("not a sound".utf8).write(to: notes)
        defer { try? FileManager.default.removeItem(at: notes) }

        var project = film()
        let before = project
        XCTAssertThrowsError(try SoundDesk.addEffect(file: notes, at: 5, in: &project, projectFolder: folder)) { error in
            XCTAssertTrue("\(error)".contains("cannot be read as sound"), "\(error)")
        }
        XCTAssertEqual(project, before, "the project is as it was")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("assets/audio/sound").path), [],
                       "and nothing was copied in")
    }

    func testWhatWouldStopASoundBeingHeardIsSaid() throws {
        var short = SoundNote(uuid: "rain", description: "Rain", soundType: "effects", chronologyNumber: 1, manualDuration: 8)
        short.audioFilePath = try tone("rain", seconds: 2)
        var cut = SoundNote(uuid: "song", description: "Song", soundType: "music", chronologyNumber: 1, manualDuration: 1)
        cut.audioFilePath = try tone("song", seconds: 5)
        var late = SoundNote(uuid: "late", description: "Late", soundType: "effects", chronologyNumber: 1, manualStartTime: 40)
        late.audioFilePath = try tone("late", seconds: 1)
        var gone = SoundNote(uuid: "gone", description: "Gone", soundType: "effects", chronologyNumber: 1)
        gone.audioFilePath = "assets/audio/sound/not-there.wav"
        let project = film(notes: [short, cut, late, gone, SoundNote(uuid: "silent", description: "Silent", soundType: "effects", chronologyNumber: 1)])

        func problems(_ id: String) throws -> String { SoundDesk.problems(of: try sound(id, in: project), filmSeconds: 15).joined(separator: " | ") }
        for (id, expected) in [("rain", "silent from 0:02.00"), ("song", "cut after 1.00 s, with no fade out"),
                               ("late", "after the film ends"), ("gone", "missing or cannot be read"),
                               ("silent", "No sound file")] {
            let said = try problems(id)
            XCTAssertTrue(said.contains(expected), "\(id): \(said)")
        }

        var fine = SoundNote(uuid: "fine", description: "Fine", soundType: "effects", chronologyNumber: 1)
        fine.audioFilePath = try tone("fine", seconds: 1)
        XCTAssertEqual(SoundDesk.problems(of: try sound("fine", in: film(notes: [fine])), filmSeconds: 15), [])
    }

    func testAVoiceLineLongerThanItsTakeIsNotAProblemAndAShortAmbienceIs() throws {
        // A line set by hand to 4 s over a 1 s take: that is how lines are, not a fault.
        var project = film()
        project.sequences[0].scenes[0].dialogues[0].audioFilePath = try tone("d1", seconds: 1, in: "assets/audio/dialogues")
        XCTAssertEqual(SoundDesk.problems(of: try sound("d1", in: project), filmSeconds: 15, sceneEnd: 9), [])

        // Rain that stops 2 s into a 6 s scene is flagged; looping clears it.
        var rain = SoundNote(uuid: "rain", description: "Rain", soundType: "ambient", chronologyNumber: 7)
        rain.audioFilePath = try tone("rain", seconds: 2)
        let once = SoundDesk.problems(of: try sound("rain", in: film(later: [rain])), filmSeconds: 15, sceneEnd: 15)
        XCTAssertEqual(once.count, 1)
        XCTAssertTrue(once[0].contains("the ambience stops at 0:11.00. Set loop"), once[0])
        rain.loop = true
        XCTAssertEqual(SoundDesk.problems(of: try sound("rain", in: film(later: [rain])), filmSeconds: 15, sceneEnd: 15), [])
    }

    // MARK: - The tools

    func testAnAgentPlacesAnEffectAgainstALineAndReadsBackWhereItLanded() async throws {
        let bridge = FakeBridge(project: film(), folder: folder)
        let host = host(bridge)
        let file = folder.appendingPathComponent(try tone("slam", seconds: 1.5, in: "incoming")).path

        // No scene given: the anchor names it.
        let added = try await call(host, "sound_note_add", ["description": "Door slams shut", "kind": "effects", "file": .string(file),
                                                            "anchor": "a1", "edge": "end", "offset": -0.5, "level": 80])
        let id = try XCTUnwrap(added["note_id"]?.stringValue)
        let heard = try XCTUnwrap(added["heard"])
        XCTAssertEqual(heard["start"]?.doubleValue, 5.5)
        XCTAssertEqual(heard["end"]?.doubleValue, 7)
        XCTAssertEqual(heard["heardSeconds"]?.doubleValue, 1.5)
        XCTAssertEqual(heard["placed"]?.stringValue, "anchor")
        XCTAssertEqual(heard["movesWithTheStory"]?.boolValue, true)
        XCTAssertEqual(heard["anchor"]?["kind"]?.stringValue, "action")
        XCTAssertEqual(heard["level"]?.doubleValue, 0.8)
        XCTAssertTrue(heard["startsDuring"]?.stringValue?.contains("1.50 s into the action “The door opens.”") == true,
                      heard["startsDuring"]?.stringValue ?? "")
        XCTAssertNil(heard["problems"])
        XCTAssertEqual(bridge.project?.sequences[0].scenes[0].soundNotes.first?.uuid, id)

        // Pinned at a second of another scene: it moves to that scene and stops following.
        let pinned = try await call(host, "sound_note_update", ["note": .string(id), "at": 12.25, "length": 0.75, "fadeOut": 0.25])
        XCTAssertEqual(pinned["heard"]?["start"]?.doubleValue, 12.25)
        XCTAssertEqual(pinned["heard"]?["end"]?.doubleValue, 13)
        XCTAssertEqual(pinned["heard"]?["scene"]?.stringValue, "Later")
        XCTAssertEqual(pinned["heard"]?["movesWithTheStory"]?.boolValue, false)
        XCTAssertEqual(bridge.project?.sequences[1].scenes[0].soundNotes.first?.uuid, id)

        // Against a shot: stored as what plays then.
        let onShot = try await call(host, "sound_note_update", ["note": .string(id), "anchor": "sh2", "length": 0])
        XCTAssertEqual(onShot["heard"]?["scene"]?.stringValue, "Opening")
        XCTAssertEqual(onShot["heard"]?["placed"]?.stringValue, "anchor")

        let unplaced = try await call(host, "sound_note_update", ["note": .string(id), "unplace": true])
        XCTAssertEqual(unplaced["heard"]?["placed"]?.stringValue, "order")

        let listed = try await call(host, "sound_notes_list", ["scene": "Opening"])
        XCTAssertEqual(listed["notes"]?.arrayValue?.first?["start"]?.doubleValue, 9, "no place of its own, written last: the scene's end")
        XCTAssertEqual(listed["notes"]?.arrayValue?.first?["placed"]?.stringValue, "order")
    }

    func testAnAmbienceAndAPinNeedNoAnchor() async throws {
        let bridge = FakeBridge(project: film(), folder: folder)
        let host = host(bridge)
        let rain = try await call(host, "sound_note_add", ["scene": "Later", "description": "Rain on the roof", "loop": true, "level": 25])
        XCTAssertEqual(rain["heard"]?["start"]?.doubleValue, 9)
        XCTAssertEqual(rain["heard"]?["end"]?.doubleValue, 15)
        XCTAssertEqual(rain["heard"]?["kind"]?.stringValue, "ambience")
        XCTAssertEqual(rain["heard"]?["problems"]?.arrayValue?.first?.stringValue?.hasPrefix("No sound file"), true)

        let bell = try await call(host, "sound_note_add", ["description": "Bell", "kind": "effects", "at": 3])
        XCTAssertEqual(bell["heard"]?["start"]?.doubleValue, 3)
        XCTAssertEqual(bell["heard"]?["scene"]?.stringValue, "Opening", "the scene playing at that second")
        XCTAssertEqual(bell["heard"]?["placed"]?.stringValue, "second")
    }

    func testPlacementsThatMakeNoSenseAreRefusedWithTheWayOut() async throws {
        let bridge = FakeBridge(project: film(), folder: folder)
        let host = host(bridge)
        await refused(host, "sound_note_add", ["description": "Bell"], saying: "give scene, or anchor, or at")
        await refused(host, "sound_note_add", ["description": "Bell", "anchor": "a1", "at": 3], saying: "anchor or at, not both")
        await refused(host, "sound_note_add", ["description": "Bell", "anchor": "zz"], saying: "project_timing")
        await refused(host, "sound_note_add", ["description": "Bell", "scene": "Later", "offset": 2], saying: "offset and edge go with anchor")
        await refused(host, "sound_note_add", ["description": "Bell", "anchor": "a1", "edge": "middle"], saying: "edge is start or end")
        XCTAssertEqual(bridge.project.map { SoundDesk.notes(in: $0).count }, 0, "a refusal adds nothing")

        let bell = try await call(host, "sound_note_add", ["description": "Bell", "kind": "effects", "at": 3])
        let id = try XCTUnwrap(bell["note_id"]?.stringValue)
        await refused(host, "sound_note_update", ["note": .string(id), "unplace": true, "at": 4], saying: "unplace takes a pin or an anchor away")
        await refused(host, "sound_note_update", ["note": .string(id)], saying: "at least one thing")
    }

    func testAnAgentLaysAScoreWithFadesAndListsWhatIsHeard() async throws {
        var slam = SoundNote(uuid: "slam", description: "Slam", soundType: "effects", chronologyNumber: 2)
        slam.audioFilePath = try tone("slam", seconds: 1)
        let bridge = FakeBridge(project: film(notes: [slam, SoundNote(uuid: "wind", description: "Wind", soundType: "ambient", chronologyNumber: 5)]),
                                folder: folder)
        let host = host(bridge)
        let song = folder.appendingPathComponent("Theme.mp3")
        try Data([0]).write(to: song)

        let added = try await call(host, "sound_music_add", ["path": .string(song.path), "anchor": "Later", "offset": -1,
                                                             "level": 0.25, "fadeIn": 2, "fadeOut": 4])
        let track = try XCTUnwrap(bridge.project?.soundtracks.last)
        XCTAssertEqual(track.startTimeOffset, 8, "one second before the scene that starts at 9, as a second of the film")
        XCTAssertEqual([track.volume, track.fadeIn, track.fadeOut], [0.25, 2, 4])
        XCTAssertEqual(added["track"]?["fadeOut"]?.doubleValue, 4)

        _ = try await call(host, "sound_music_update", ["track": "Theme", "start": 1, "fadeIn": 0.5])
        XCTAssertEqual(bridge.project?.soundtracks.last?.startTimeOffset, 1)
        XCTAssertEqual(bridge.project?.soundtracks.last?.fadeIn, 0.5)
        XCTAssertEqual(bridge.project?.soundtracks.last?.fadeOut, 4, "what was not given is left alone")
        await refused(host, "sound_music_update", ["track": "Theme", "start": 1, "anchor": "d1"], saying: "anchor or start, not both")

        let mix = try await call(host, "sound_film_mix")
        XCTAssertEqual(mix["filmSeconds"]?.doubleValue, 15)
        XCTAssertEqual(mix["sounds"]?.arrayValue?.compactMap { $0["id"]?.stringValue }, ["wind", track.id, "slam"])
        XCTAssertEqual(mix["heard"]?.intValue, 1, "the slam: the wind has no file and the fake song cannot be read")
        XCTAssertEqual(mix["silent"]?.intValue, 2)

        let opening = try await call(host, "sound_film_mix", ["scene": "Later"])
        XCTAssertEqual(opening["sounds"]?.arrayValue?.compactMap { $0["id"]?.stringValue }, [track.id],
                       "a music track counts in a scene it plays during")
        let effects = try await call(host, "sound_film_mix", ["kind": "effect", "from": 4, "to": 6])
        XCTAssertEqual(effects["sounds"]?.arrayValue?.compactMap { $0["id"]?.stringValue }, ["slam"])
        let wrong = try await call(host, "sound_film_mix", ["problems": true])
        XCTAssertEqual(Set(wrong["sounds"]?.arrayValue?.compactMap { $0["id"]?.stringValue } ?? []), ["wind", track.id])
        await refused(host, "sound_film_mix", ["kind": "noise"], saying: "kind is one of")
        await refused(host, "sound_film_mix", ["scene": "Nowhere"], saying: "no scene called")
    }

    func testTheCatalogueHasTheMixAndThePlacementArguments() {
        let specs = Dictionary(uniqueKeysWithValues: SoundTools.specs.map { ($0.id, $0) })
        XCTAssertEqual(specs["sound_film_mix"]?.readOnly, true)
        for tool in ["sound_note_add", "sound_note_update", "sound_music_add", "sound_music_update"] {
            let names = Set(specs[tool]?.params.map(\.name) ?? [])
            XCTAssertTrue(names.isSuperset(of: ["anchor", "edge", "offset"]), tool)
        }
        XCTAssertTrue(Set(specs["sound_note_add"]?.params.map(\.name) ?? []).isSuperset(of: ["at", "length"]))
        XCTAssertEqual(specs["sound_note_add"]?.params.first { $0.name == "scene" }?.required, false, "an anchor or a second names the scene")
        XCTAssertTrue(Set(specs["sound_music_add"]?.params.map(\.name) ?? []).isSuperset(of: ["fadeIn", "fadeOut"]))
    }

    // MARK: - The project file

    func testOlderProjectFilesReadAndTheNewFieldsRoundTrip() throws {
        let old = #"{"uuid":"n","description":"Rain","sound_type":"ambient","chronology_number":1,"volume":50,"loop":true}"#
        let note = try JSONDecoder().decode(SoundNote.self, from: Data(old.utf8))
        XCTAssertNil(note.anchorId)
        XCTAssertNil(note.anchorOffset)

        var anchored = note
        (anchored.anchorId, anchored.anchorEdge, anchored.anchorOffset) = ("d1", "end", -0.5)
        let again = try JSONDecoder().decode(SoundNote.self, from: JSONEncoder().encode(anchored))
        XCTAssertEqual(again, anchored)
        XCTAssertTrue(String(decoding: try JSONEncoder().encode(anchored), as: UTF8.self).contains("\"anchor_id\":\"d1\""))

        let track = try JSONDecoder().decode(SoundtrackTrack.self, from: Data(#"{"id":"t","name":"Theme","duration":10}"#.utf8))
        XCTAssertEqual([track.fadeIn, track.fadeOut], [0, 0])
        var faded = track
        (faded.fadeIn, faded.fadeOut) = (1.5, 3)
        XCTAssertEqual(try JSONDecoder().decode(SoundtrackTrack.self, from: JSONEncoder().encode(faded)), faded)
        XCTAssertEqual(try JSONDecoder().decode(SoundtrackTrack.self, from: Data(#"{"id":"t","fade_in":"long","fade_out":-2}"#.utf8)).fadeOut, 0)
    }
}
