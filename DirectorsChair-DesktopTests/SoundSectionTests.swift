// DC-0148: the Sound section in the app — the bridge that changes the open
// project for the tabs and for the agent's tools, the shared music
// importer, the narrator's voice, and the tabs themselves laid out.
//
// With TEST_RUNNER_DC_SOUND_SNAPSHOT=<folder> each view is also written
// there as sound-<view>.png, to be looked at; TEST_RUNNER_DC_SOUND_PROJECT=
// <project.json> draws a real project instead of the fixture.

import AppKit
import SwiftUI
import XCTest
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews
@testable import DirectorsChair_Desktop

@MainActor
final class SoundSectionTests: XCTestCase {

    private var folder: URL!
    private var projectVM: ProjectViewModel!
    private var timeline: TimelineViewModel!
    private let bridge = AppSoundBridge()

    private actor Requests {
        var all: [SpeechGenerationRequest] = []
        func add(_ request: SpeechGenerationRequest) { all.append(request) }
    }

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-sound-app-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var mara = Character(name: "Mara", role: "Lead")
        mara.gender = "female"
        mara.voice = "Kore"
        mara.voiceTone = "Warm"
        var ilya = Character(name: "Ilya")
        ilya.gender = "male"
        ilya.age = 61
        var voiced = Dialogue(uuid: "d1", character: "Mara", text: "Run. Now.", tags: ["urgent"], chronologyNumber: 1)
        voiced.audioFilePath = "assets/audio/dialogues/d1.wav"
        voiced.delivery = "urgent whisper, clipped, eyes on the door"
        var project = Project(name: "Fixture Film")
        project.characters = [mara, ilya]
        project.sequences = [
            Sequence(name: "Act 1", scenes: [
                Scene(uuid: "s1", name: "Opening", description: "d",
                      dialogues: [voiced, Dialogue(uuid: "d2", character: "Ilya", text: "Where, exactly?", chronologyNumber: 2)],
                      soundNotes: [SoundNote(uuid: "n1", description: "Rain on a tin roof, steady", soundType: "ambient", chronologyNumber: 3),
                                   SoundNote(uuid: "n2", description: "Strings swell, then cut", soundType: "music", chronologyNumber: 4)]),
            ]),
            Sequence(name: "Act 2", scenes: [
                Scene(uuid: "s2", name: "Later", description: "d",
                      dialogues: [Dialogue(uuid: "d3", character: "Mara", text: "It is done.", chronologyNumber: 1)]),
            ]),
        ]
        project.soundtracks = [SoundtrackTrack(id: "t1", name: "Theme", duration: 125)]
        projectVM = ProjectViewModel(project: project)
        projectVM.projectPath = folder.appendingPathComponent("project.json")
        // d1's take is a real sound: one second, loud in the middle, silent at both ends.
        let takes = folder.appendingPathComponent("assets/audio/dialogues")
        try FileManager.default.createDirectory(at: takes, withIntermediateDirectories: true)
        let rate = 8_000
        let samples = (0..<rate).map { $0 > 1_000 && $0 < 7_000 ? 0.5 * sin(Float($0) * 0.3) : Float(0) }
        try SoundBuffer(sampleRate: Double(rate), channels: [samples]).write(to: takes.appendingPathComponent("d1.wav"))
        timeline = TimelineViewModel()
        bridge.configure(projectViewModel: projectVM, timelineViewModel: timeline, coordinator: nil)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
        projectVM = nil
    }

    // MARK: - The bridge

    func testAnEditReachesTheProjectAndTheTimelinesMusic() throws {
        projectVM.isDirty = false
        try bridge.edit { try SoundDesk.updateMusic(.init(level: 0.3), track: "Theme", in: &$0) }
        XCTAssertEqual(projectVM.project.soundtracks.first?.volume, 0.3)
        XCTAssertEqual(timeline.soundtrackTracks.first?.volume, 0.3, "the Timeline draws the same tracks")
        XCTAssertTrue(projectVM.isDirty)
    }

    func testARefusedEditChangesNothing() {
        projectVM.isDirty = false
        XCTAssertThrowsError(try bridge.edit { try SoundDesk.setVoice(.init(voice: "Kore"), of: "Nobody", in: &$0) })
        XCTAssertFalse(projectVM.isDirty)
        XCTAssertNoThrow(try bridge.edit { _ in })
        XCTAssertFalse(projectVM.isDirty, "an edit that changes nothing does not mark the project")
    }

    func testVoicingThroughTheBridgeCastsSavesAndReports() async throws {
        let seen = Requests()
        bridge.generate = { request in
            await seen.add(request)
            return Data([1, 2, 3])
        }
        let result = await bridge.voice(lines: ["d2", "missing"])
        XCTAssertEqual(result, SoundVoicingResult(voiced: 1, failed: 0, skipped: 1))
        let requests = await seen.all
        XCTAssertEqual(requests.map(\.voiceName), ["Algenib"], "Ilya had no voice: an older man's voice is chosen and used")
        XCTAssertEqual(projectVM.project.characters[1].voice, "Algenib")
        XCTAssertEqual(SoundDesk.lines(in: projectVM.project)[1].take, "assets/audio/dialogues/d2.wav")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("assets/audio/dialogues/d2.wav").path))
    }

    func testDirectingThroughTheBridgeUsesTheScene() async {
        bridge.write = { request in
            XCTAssertNotEqual(request.provider, .onDevice, "directions are never written by the model on this Mac")
            XCTAssertTrue(request.prompt.contains("Where, exactly?"))
            return #"{"L1": "wary, almost a whisper", "L2": "wary, almost a whisper"}"#
        }
        let result = await bridge.direct(lines: ["d2"], replacing: false)
        XCTAssertEqual(result.written, 1)
        XCTAssertEqual(SoundDesk.lines(in: projectVM.project)[1].delivery, "wary, almost a whisper")
    }

    // MARK: - Emotion before voice (DC-0153)

    private actor Calls {
        var count = 0
        func add() { count += 1 }
    }

    func testALineWithoutADirectionGetsOneBeforeItIsVoiced() async {
        let saved = UserDefaults.standard.object(forKey: DialogueVoicer.directFirstKey)
        defer { UserDefaults.standard.set(saved, forKey: DialogueVoicer.directFirstKey) }
        UserDefaults.standard.removeObject(forKey: DialogueVoicer.directFirstKey)
        XCTAssertTrue(DialogueVoicer.directsFirst, "on unless turned off")

        let calls = Calls()
        bridge.write = { _ in
            await calls.add()
            return #"{"L1": "wary, almost a whisper", "L2": "wary, almost a whisper"}"#
        }
        let seen = Requests()
        bridge.generate = { request in
            await seen.add(request)
            return Data([1])
        }
        // d1 has a direction already; d2 has none.
        let first = await bridge.directMissing(lines: ["d1", "d2"])
        XCTAssertEqual(first?.written, 1, "only the line without a direction is written")
        XCTAssertEqual(SoundDesk.lines(in: projectVM.project)[0].delivery, "urgent whisper, clipped, eyes on the door",
                       "a direction already there is kept")
        _ = await bridge.voice(lines: ["d2"])
        let request = await seen.all.first
        XCTAssertEqual(request?.emotion, "Say wary, almost a whisper", "the voice is given the emotion just written")

        let again = await bridge.directMissing(lines: ["d1", "d2"])
        XCTAssertNil(again, "nothing is missing now")
        let asked = await calls.count
        XCTAssertEqual(asked, 1, "and no second text request is made")

        UserDefaults.standard.set(false, forKey: DialogueVoicer.directFirstKey)
        let off = await bridge.directMissing(lines: ["d3"])
        XCTAssertNil(off, "turned off: the line is voiced from its tags")
        XCTAssertFalse(SoundDesk.lines(in: projectVM.project)[2].hasDirection)
    }

    func testMusicImportCopiesTheFileIntoTheProject() throws {
        let source = folder.appendingPathComponent("Main Theme.wav")
        try PCMWAVWrapper.wrapIfNeeded(Data(count: 24_000 * 2), sampleRate: 24_000).write(to: source)
        let track = try bridge.importMusic(from: source)
        XCTAssertEqual(track.name, "Main Theme")
        XCTAssertEqual(track.duration, 1, accuracy: 0.05)
        XCTAssertEqual(track.sortOrder, 1)
        XCTAssertEqual(track.color, SoundtrackImporter.colors[1])
        XCTAssertTrue(track.audioFilePath.hasPrefix("assets/audio/soundtracks/"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(track.audioFilePath).path))
    }

    // MARK: - Settings and small rules

    func testTheNarratorVoiceIsTheStoredChoiceElseTheStandardOne() {
        let saved = UserDefaults.standard.string(forKey: StorytellerVoice.voiceKey)
        defer { UserDefaults.standard.set(saved, forKey: StorytellerVoice.voiceKey) }
        UserDefaults.standard.removeObject(forKey: StorytellerVoice.voiceKey)
        XCTAssertEqual(StorytellerVoice.voice, "Sulafat")
        UserDefaults.standard.set("Charon", forKey: StorytellerVoice.voiceKey)
        XCTAssertEqual(StorytellerVoice.voice, "Charon")
        UserDefaults.standard.set("  ", forKey: StorytellerVoice.voiceKey)
        XCTAssertEqual(StorytellerVoice.voice, "Sulafat")
    }

    func testServiceChoicesUseTheStoredKeysTheAppReads() {
        XCTAssertEqual(AIFunction.speech.preferenceKey, "pref.ai.speechProvider")
        XCTAssertEqual(AIFunction.voiceReplies.preferenceKey, "pref.ai.voiceReplyEngine")
    }

    func testStartTimesAreReadAsClockOrSeconds() {
        XCTAssertEqual(SoundScore.seconds("1:30"), 90)
        XCTAssertEqual(SoundScore.seconds("1:02:03"), 3723)
        XCTAssertEqual(SoundScore.seconds(" 45 "), 45)
        XCTAssertNil(SoundScore.seconds("soon"))
        XCTAssertNil(SoundScore.seconds(""))
    }

    func testTheThreeViews() {
        XCTAssertEqual(SoundMode.allCases.map(\.title), ["Score", "Cast", "Table Read"])
    }

    // MARK: - The Score's clock

    func testTheScoreKeepsPlaybacksClock() {
        // A manual length, an action between lines and an empty scene: every rule the clock has.
        projectVM.project.sequences[0].scenes[0].dialogues[0].manualDuration = 7.5
        projectVM.project.sequences[0].scenes[0].actions = [Action(description: "She runs.", chronologyNumber: 2)]
        projectVM.project.sequences[1].scenes.append(Scene(uuid: "s3", name: "Empty", description: "d"))
        let project = projectVM.project
        let score = SoundScore(project: project, folder: folder)
        let playback = PlaybackViewModel()
        playback.buildPlaylist(from: project, basePath: folder)

        XCTAssertEqual(score.scenes.map(\.name), playback.sceneBoundaries.map(\.name))
        for (scene, boundary) in zip(score.scenes, playback.sceneBoundaries) {
            XCTAssertEqual(scene.start, Double(boundary.time), accuracy: 0.001, scene.name)
        }
        XCTAssertEqual(score.clips.count, playback.subtitleCues.count)
        for (clip, cue) in zip(score.clips, playback.subtitleCues) {
            XCTAssertEqual(clip.start, Double(cue.startTime), accuracy: 0.001, clip.line.text)
            XCTAssertEqual(clip.duration, Double(cue.duration), accuracy: 0.001, clip.line.text)
            XCTAssertEqual(clip.line.character, cue.character)
        }
        XCTAssertEqual(score.clips[0].duration, 7.5, "a length set by hand on the timeline is kept")
        XCTAssertEqual(score.total, Double(playback.totalDuration), accuracy: 0.001)
        XCTAssertEqual(score.span, 125, "the Score runs as far as music that outlasts the film")
        XCTAssertEqual(score.scenes.last?.duration ?? 0, 5, accuracy: 0.001, "an empty scene still takes its moment")
    }

    // DC-0167: the line being spoken at a moment, for the side panel to follow playback.
    func testTheScoreKnowsWhichLineIsBeingSpoken() {
        let score = SoundScore(project: projectVM.project)
        XCTAssertGreaterThan(score.clips.count, 1)
        for clip in score.clips {
            XCTAssertEqual(score.clip(at: clip.start)?.id, clip.id, "at its first moment")
            XCTAssertEqual(score.clip(at: clip.start + clip.duration * 0.5)?.id, clip.id, "half way through")
            XCTAssertNotEqual(score.clip(at: clip.start + clip.duration)?.id, clip.id, "once it has ended")
        }
        XCTAssertNil(score.clip(at: -1))
        XCTAssertNil(score.clip(at: score.span + 100))
    }

    func testTheScorePlacesWrittenSounds() {
        let score = SoundScore(project: projectVM.project)
        XCTAssertEqual(score.beds.map(\.note.id), ["n1"])
        XCTAssertEqual(score.beds[0].start, score.scenes[0].start)
        XCTAssertEqual(score.beds[0].duration, score.scenes[0].duration, "an ambience runs for its whole scene")
        XCTAssertEqual(score.musicCues.map(\.note.id), ["n2"])
        XCTAssertEqual(score.musicCues[0].start, score.scenes[0].start + score.scenes[0].duration, accuracy: 0.001,
                       "a cue after the last line falls at the end of the scene")
        XCTAssertTrue(score.effects.isEmpty)
        XCTAssertEqual(score.scene(at: score.scenes[1].start + 0.1)?.name, "Later")
        XCTAssertEqual(score.scenes[0].voiced, 1)
        XCTAssertEqual(score.scenes[0].lines, 2)
    }

    func testALinesEmotionOnTheScoreRunsToTheNextLine() {
        let score = SoundScore(project: projectVM.project)
        let scene = score.scenes[0]
        let clips = score.content[scene.id]?.clips ?? []
        XCTAssertEqual(clips.map(\.line.emotion), ["urgent whisper, clipped, eyes on the door", ""])
        let room = SoundScoreView.emotionRoom(of: clips, sceneEnd: scene.start + scene.duration)
        XCTAssertEqual(room["d1"] ?? 0, clips[1].start - clips[0].start, accuracy: 0.001)
        XCTAssertEqual(room["d2"] ?? 0, scene.start + scene.duration - clips[1].start, accuracy: 0.001,
                       "the last line's emotion may run to the end of the scene")
    }

    func testARecordingBecomesTheLinesTake() throws {
        let recording = folder.appendingPathComponent("actor.wav")
        try PCMWAVWrapper.wrapIfNeeded(Data(count: 4_800), sampleRate: 24_000).write(to: recording)
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("dc-rec-\(UUID().uuidString).wav")
        try FileManager.default.copyItem(at: recording, to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        let path = try SoundDesk.bringIn(outside, named: "d2", folder: SoundDesk.takeFolder, projectFolder: folder)
        try bridge.edit { try SoundDesk.setTake(path, line: "d2", in: &$0) }
        XCTAssertEqual(SoundDesk.lines(in: projectVM.project)[1].take, "assets/audio/dialogues/d2.wav")
        XCTAssertEqual(path, DialogueVoicer.relativePath(for: "d2"), "the same place a voiced take goes")
    }

    // MARK: - The waveform editor (DC-0154)

    private func target() -> SoundEditTarget {
        SoundEditTarget(kind: .line("d1"), path: "assets/audio/dialogues/d1.wav", title: "Mara · “Run. Now.”",
                        subtitle: "Voice take · Opening", tint: "#F0457B")
    }

    func testTheEditorEditsInMemoryAndSavesWithTheFirstVersionKept() throws {
        let editor = try SoundEditorModel(target: target(), folder: folder)
        XCTAssertEqual(editor.sound.frames, 8_000)
        XCTAssertEqual(editor.view, 0..<8_000, "it opens showing the whole sound")
        editor.selection = 2_000..<4_000
        editor.copy()
        editor.cut()
        XCTAssertEqual(editor.sound.frames, 6_000)
        XCTAssertEqual(editor.playhead, 2_000, "the playhead goes to where the cut was")
        XCTAssertNil(editor.selection, "what was cut is no longer selected")
        editor.paste()
        XCTAssertEqual(editor.sound.frames, 8_000)
        XCTAssertEqual(editor.selection, 2_000..<4_000, "what was pasted is selected")
        editor.selection = nil
        editor.apply(.trimSilentEnds)
        XCTAssertLessThan(editor.sound.frames, 7_000)
        XCTAssertEqual(editor.editing.done.count, 3)
        editor.undo()
        XCTAssertEqual(editor.sound.frames, 8_000)
        editor.redo()

        let before = try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/d1.wav"))
        let path = try editor.save()
        XCTAssertEqual(path, "assets/audio/dialogues/d1.wav")
        XCTAssertFalse(editor.editing.isChanged)
        let kept = try XCTUnwrap(SoundDesk.original(of: path, projectFolder: folder))
        XCTAssertEqual(try Data(contentsOf: kept), before, "the sound as it first was is kept beside the file")
        XCTAssertEqual(try SoundBuffer(contentsOf: folder.appendingPathComponent(path)).frames, editor.sound.frames)

        editor.apply(.gain(decibels: -6, nil))
        _ = try editor.save()
        XCTAssertEqual(try Data(contentsOf: kept), before, "a second save does not write over the first version")
    }

    func testAnEditedSoundThatIsNotAWavIsWrittenBesideIt() throws {
        let music = folder.appendingPathComponent("assets/audio/soundtracks")
        try FileManager.default.createDirectory(at: music, withIntermediateDirectories: true)
        try Data([1, 2, 3]).write(to: music.appendingPathComponent("theme.mp3"))
        let sound = SoundBuffer(sampleRate: 8_000, channels: [[0.1, 0.2, 0.3]])
        let path = try SoundDesk.saveEdited(sound, over: "assets/audio/soundtracks/theme.mp3", projectFolder: folder)
        XCTAssertEqual(path, "assets/audio/soundtracks/theme.wav")
        XCTAssertEqual(try Data(contentsOf: music.appendingPathComponent("theme.mp3")), Data([1, 2, 3]), "the file that was opened is untouched")
    }

    func testTheEditorKeepsItsViewInsideTheSound() throws {
        let editor = try SoundEditorModel(target: target(), folder: folder)
        editor.zoom(by: 4, around: 4_000)
        XCTAssertEqual(editor.view.count, 2_000)
        XCTAssertTrue(editor.view.contains(4_000))
        editor.scroll(by: 1_000_000)
        XCTAssertEqual(editor.view, 6_000..<8_000)
        editor.selection = 100..<300
        editor.fitSelection()
        XCTAssertTrue(editor.view.lowerBound <= 100 && editor.view.upperBound >= 300)
        editor.apply(.keep(100..<300))
        XCTAssertEqual(editor.view, 0..<200, "after the sound got shorter the view is still inside it")
        XCTAssertEqual(SoundEditorModel.clock(62.5), "1:02.500")
    }

    func testTheKeyboardMovesThePlayheadAndGrowsTheSelection() throws {
        let editor = try SoundEditorModel(target: target(), folder: folder)   // 8 kHz, one second
        editor.nudge(0.1, extending: false)
        XCTAssertEqual(editor.playhead, 800)
        editor.nudge(0.1, extending: true)
        editor.nudge(0.1, extending: true)
        XCTAssertEqual(editor.selection, 800..<2_400, "Shift-arrow grows the selection from where it began")
        editor.nudge(-0.1, extending: true)
        XCTAssertEqual(editor.selection, 800..<1_600, "and shrinks it again")
        editor.nudge(-5, extending: false)
        XCTAssertEqual(editor.playhead, 0, "never past the start")
        XCTAssertNil(editor.selection, "a plain arrow lets the selection go")
        editor.seek(to: 4_000)
        editor.selectToEnd()
        XCTAssertEqual(editor.selection, 4_000..<8_000)
        editor.seek(to: 2_000)
        editor.selectToStart()
        XCTAssertEqual(editor.selection, 0..<2_000)
    }

    func testAToolsHoverLabelIsItsName() {
        XCTAssertEqual(SoundTip.name(in: "Select (S): drag to select, click to place the playhead"), "Select (S)")
        XCTAssertEqual(SoundTip.name(in: "Cut (⌘X)"), "Cut (⌘X)")
        XCTAssertEqual(SoundTip.name(in: "Level: louder or quieter, even out, fades."), "Level")
    }

    func testKeyPressesAreMatchedToTheirCommands() {
        XCTAssertTrue(SoundEditorView.isPress(of: .space, [], characters: " ", flags: []))
        XCTAssertFalse(SoundEditorView.isPress(of: .space, [], characters: " ", flags: .command))
        XCTAssertTrue(SoundEditorView.isPress(of: "z", [.command, .shift], characters: "Z", flags: [.command, .shift]),
                      "Shift gives a capital; it is the same key")
        XCTAssertFalse(SoundEditorView.isPress(of: "z", .command, characters: "z", flags: [.command, .shift]))
        XCTAssertTrue(SoundEditorView.isPress(of: .delete, [], characters: "\u{7F}", flags: []), "the Delete key")
        XCTAssertTrue(SoundEditorView.isPress(of: .leftArrow, .shift, characters: "\u{F702}", flags: [.shift, .numericPad, .function]),
                      "an arrow key's own flags do not count")
        XCTAssertFalse(SoundEditorView.isPress(of: "s", [], characters: "s", flags: .command), "S is a tool; ⌘S is Save")
    }

    // MARK: - Directing a take (DC-0154, stage 2)

    func testDirectingAPhraseKeepsAnswersUntilOneIsChosen() async throws {
        let seen = Requests()
        // Each answer is the take itself, quieter: a different sound of the same length.
        var quiet = try SoundBuffer(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/d1.wav"))
        quiet.gain(-12)
        let scratch = folder.appendingPathComponent("answer.wav")
        try quiet.write(to: scratch)
        let answer = try Data(contentsOf: scratch)
        bridge.generate = { request in
            await seen.add(request)
            return answer
        }
        XCTAssertEqual(SoundWords.find("now", in: "Run. Now."), 1..<2)
        let takes = try await SoundDirector.perform(line: "d1", words: 1..<2, direction: "dropping to a whisper",
                                                    note: "Whisper on “Now.”", count: 3, bridge: bridge)
        XCTAssertEqual(takes.map(\.id), ["take-2", "take-3", "take-4"], "take-1 is the take that was already there")
        let requests = await seen.all
        XCTAssertEqual(requests.count, 3)
        XCTAssertEqual(requests[0].emotion,
                       "Say urgent whisper, clipped, eyes on the door; on the words “Now.”: dropping to a whisper",
                       "the voice is given the line's direction and then the phrase's")
        var book = SoundTakes.book(line: "d1", projectFolder: folder)
        XCTAssertEqual(book.current, "take-1", "no answer is in use until one is chosen")
        XCTAssertEqual(SoundDesk.lines(in: projectVM.project)[0].delivery, "urgent whisper, clipped, eyes on the door",
                       "and the line's direction is not changed by asking")

        let before = try SoundBuffer(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/d1.wav"))
        try SoundDirector.use(take: "take-3", line: "d1", words: 1..<2, bridge: bridge)
        let after = try SoundBuffer(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/d1.wav"))
        XCTAssertEqual(after.frames, before.frames)
        XCTAssertEqual(after.peak(in: 1_200..<2_500), before.peak(in: 1_200..<2_500), accuracy: 0.02, "the first word is the old take")
        XCTAssertLessThan(after.peak(in: 5_000..<6_500), before.peak(in: 5_000..<6_500) * 0.5, "the directed word is the new one")
        book = SoundTakes.book(line: "d1", projectFolder: folder)
        XCTAssertEqual(book.inUse?.kind, "edited")
        XCTAssertEqual(book.phrases, [SoundPhrase(words: "Now.", direction: "dropping to a whisper")])
        XCTAssertFalse(book.takes.contains { $0.kind == "answer" }, "the answers not chosen are let go")
        XCTAssertEqual(SoundDesk.lines(in: projectVM.project)[0].delivery,
                       "urgent whisper, clipped, eyes on the door; on the words “Now.”: dropping to a whisper",
                       "the line now carries the direction it is performed with")
        XCTAssertTrue(projectVM.isDirty)

        // Going back to the first take.
        try SoundDirector.use(take: "take-1", line: "d1", bridge: bridge)
        XCTAssertEqual(try SoundBuffer(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/d1.wav")).peak(),
                       before.peak(), accuracy: 0.01)
    }

    func testDirectingRefusesWhatItCannotDo() async {
        do {
            _ = try await SoundDirector.perform(line: "d1", words: nil, direction: "  ", note: "", bridge: bridge)
            XCTFail("an empty direction is refused")
        } catch { XCTAssertTrue(error.localizedDescription.contains("how it should be spoken")) }
        XCTAssertThrowsError(try SoundDirector.use(take: "take-9", line: "d1", bridge: bridge))
        XCTAssertThrowsError(try SoundDirector.use(take: "take-1", line: "nope", bridge: bridge))
    }

    // MARK: - The line's emotion on its bubble (DC-0155)

    func testABubbleShowsItsLinesEmotion() throws {
        var line = Dialogue(uuid: "b1", character: "Mara", text: "I was born under that tree. If the forest is not mine to speak for, then whose is it?",
                            tags: ["defiant"], chronologyNumber: 7)
        line.delivery = "steady at first, then the voice breaking on the last words; she will not look at her father"
        var mara = Character(name: "Mara")
        mara.color = "#B0305A"
        let card = VStack(alignment: .leading, spacing: 14) {
            DialogueBubbleCard(dialogue: line, character: mara)
            DialogueBubbleCard(dialogue: Dialogue(uuid: "b2", character: "Mara", text: "Sit down, child.", chronologyNumber: 8), character: mara)
        }
        .padding(20).frame(width: 640, alignment: .leading).background(Color(white: 0.1))
        let hosting = NSHostingView(rootView: card)
        hosting.frame = NSRect(origin: .zero, size: hosting.fittingSize)
        hosting.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(hosting.fittingSize.height, 120)
        guard let out = ProcessInfo.processInfo.environment["DC_SOUND_SNAPSHOT"] else { return }
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: out).appendingPathComponent("bubble-emotion.png"))
    }

    /// The side panel shows a line's emotion, and offers to write one when there is none.
    func testTheSidePanelShowsALinesEmotionOrOffersOne() throws {
        AppSoundBridge.shared.configure(projectViewModel: projectVM, timelineViewModel: timeline, coordinator: nil)
        let score = SoundScore(project: projectVM.project)
        for (id, name) in [("d1", "emotion-shown"), ("d2", "emotion-missing")] {
            let desk = SoundDeskModel()
            desk.selection = .line(id)
            let panel = SoundInspector(desk: desk, project: projectVM.project, score: score, askToVoice: { _ in })
                .environmentObject(AppCoordinator())
                .frame(width: 330, height: 560)
                .preferredColorScheme(.dark)
            let hosting = NSHostingView(rootView: panel)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 330, height: 560),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = hosting
            hosting.frame = NSRect(x: 0, y: 0, width: 330, height: 560)
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            XCTAssertEqual(hosting.bounds.width, 330, accuracy: 1)
            guard let out = ProcessInfo.processInfo.environment["DC_SOUND_SNAPSHOT"] else { continue }
            let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
            hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
    }

    // MARK: - The voice changer (DC-0196)

    /// A voice changer that needs no program: the same length at 44.1 kHz, in another pitch.
    private actor FakeChanger: VoiceChanging {
        var loaded = false
        var changed = 0
        func status() -> VoiceChangerStatus { VoiceChangerStatus(state: .ready, folder: "/fake/seed-vc", loaded: loaded) }
        func change(source: URL, reference: URL, options: VoiceChangeOptions) throws -> VoiceChangeOutput {
            let take = try LocalVoiceSound.read(source)
            let count = Int(Double(take.samples.count) / Double(take.sampleRate) * 44_100)
            let step: Float = 2 * .pi * 320 / 44_100
            let samples: [Float] = (0..<count).map { (index: Int) -> Float in 0.6 * sinf(Float(index) * step) }
            let first = !loaded
            loaded = true
            changed += 1
            return VoiceChangeOutput(audio: LocalVoiceAudio(samples: samples, sampleRate: 44_100), workSeconds: 0.2, loadedModels: first)
        }
        func stop() { loaded = false }
    }

    /// The Cast tab as it stands, laid out; written as sound-<name>.png when a snapshot folder is given.
    private func layOutTheCast(_ name: String) async throws {
        let saved = UserDefaults.standard.string(forKey: "sound.mode")
        defer { UserDefaults.standard.set(saved, forKey: "sound.mode") }
        UserDefaults.standard.set(SoundMode.cast.rawValue, forKey: "sound.mode")
        let view = SoundView()
            .environmentObject(AppCoordinator())
            .environmentObject(projectVM)
            .frame(width: 1440, height: 900)
        let hosting = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        hosting.frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
        hosting.layoutSubtreeIfNeeded()
        // The takes are counted off the main thread.
        try await Task.sleep(nanoseconds: 900_000_000)
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(hosting.bounds.width, 1440, accuracy: 1, name)
        guard let out = ProcessInfo.processInfo.environment["DC_SOUND_SNAPSHOT"] else { return }
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: out).appendingPathComponent("sound-\(name).png"))
    }

    func testTheCastTabChangesTakesIntoARecordingAndPutsThemBack() async throws {
        let savedChanger = VoiceChanger.shared, savedRoom = VoiceChanger.makeRoom
        defer {
            VoiceChanger.shared = savedChanger
            VoiceChanger.makeRoom = savedRoom
        }
        let changer = FakeChanger()
        VoiceChanger.shared = changer
        VoiceChanger.makeRoom = {}
        AppSoundBridge.shared.configure(projectViewModel: projectVM, timelineViewModel: timeline, coordinator: nil)

        // Mara gets an actor's recording, kept without its words: for the voice changer alone.
        let recording = folder.appendingPathComponent("Anita audition.wav")
        let step: Float = 2 * .pi * 240 / 44_100
        let voice: [Float] = (0..<(44_100 * 5)).map { (index: Int) -> Float in 0.3 * sinf(Float(index) * step) }
        try LocalVoiceSound.wav(samples: voice, sampleRate: 44_100).write(to: recording)
        try VoiceChoice.use(recording: recording, words: "", for: projectVM.project.characters[0].characterId,
                            in: &projectVM.project, projectFolder: folder)
        let mara = projectVM.project.characters[0]
        XCTAssertEqual(VoiceChoice.state(of: mara, projectFolder: folder, copies: true), .recordingWithoutWords,
                       "without its words the recording is not copied, whatever is downloaded")
        let take = folder.appendingPathComponent("assets/audio/dialogues/d1.wav")
        let before = try Data(contentsOf: take)
        try await layOutTheCast("cast-to-change")

        let desk = SoundDeskModel()
        await desk.changeVoice(of: mara, in: projectVM.project)
        XCTAssertNil(desk.voiceChange, "the run is over")
        XCTAssertFalse(desk.isBusy)
        XCTAssertNil(desk.problem)
        XCTAssertEqual(desk.notice, "1 take changed to Mara's reference voice")
        let made = await changer.changed
        XCTAssertEqual(made, 1, "Mara has one take; her line without one is left alone")
        XCTAssertEqual(try LocalVoiceSound.read(take).sampleRate, 44_100)
        var standing = VoiceChangerTakes.standing(of: mara, in: projectVM.project, projectFolder: folder)
        XCTAssertEqual([standing.voiced, standing.changed, standing.toChange, standing.restorable], [1, 1, 0, 1])
        XCTAssertEqual(SoundTakes.book(line: "d1", projectFolder: folder).takes.map(\.kind), ["voiced", "changed"])
        try await layOutTheCast("cast-changed")

        // A second press has nothing to change, and says so.
        desk.notice = nil
        await desk.changeVoice(of: mara, in: projectVM.project)
        XCTAssertEqual(desk.notice, "Every take of Mara's is already in the reference voice.")
        let again = await changer.changed
        XCTAssertEqual(again, 1)

        // Putting the originals back: the take is what it was, byte for byte.
        desk.restoreVoice(of: mara, in: projectVM.project)
        XCTAssertNil(desk.problem)
        XCTAssertEqual(desk.notice, "1 take of Mara's put back as it was")
        XCTAssertEqual(try Data(contentsOf: take), before)
        standing = VoiceChangerTakes.standing(of: mara, in: projectVM.project, projectFolder: folder)
        XCTAssertEqual([standing.voiced, standing.changed, standing.toChange, standing.restorable], [1, 0, 1, 0])
        desk.restoreVoice(of: mara, in: projectVM.project)
        XCTAssertEqual(desk.notice, "None of Mara's lines plays a changed take.")
    }

    // MARK: - The views, laid out

    func testEveryViewLaysOut() throws {
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["DC_SOUND_PROJECT"] {
            // A real project, drawn from a copy: its pictures and sounds are
            // reached through links, so nothing in it can be written.
            let source = URL(fileURLWithPath: path).deletingLastPathComponent()
            let files = FileManager.default
            try? files.removeItem(at: folder.appendingPathComponent("assets"))
            // Links for everything except the voice takes, which are copied: directing writes takes.
            func link(_ relative: String, except copied: String?) throws {
                let here = folder.appendingPathComponent(relative), there = source.appendingPathComponent(relative)
                try files.createDirectory(at: here, withIntermediateDirectories: true)
                for name in try files.contentsOfDirectory(atPath: there.path) where !(relative.isEmpty && name == "project.json") {
                    if name == copied { continue }
                    try files.createSymbolicLink(at: here.appendingPathComponent(name), withDestinationURL: there.appendingPathComponent(name))
                }
            }
            try link("", except: "assets")
            try link("assets", except: "audio")
            try link("assets/audio", except: "dialogues")
            if files.fileExists(atPath: source.appendingPathComponent("assets/audio/dialogues").path) {
                try files.copyItem(at: source.appendingPathComponent("assets/audio/dialogues"),
                                   to: folder.appendingPathComponent("assets/audio/dialogues"))
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            projectVM.project = try decoder.decode(Project.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        }
        AppSoundBridge.shared.configure(projectViewModel: projectVM, timelineViewModel: timeline, coordinator: nil)
        let saved = UserDefaults.standard.string(forKey: "sound.mode")
        defer { UserDefaults.standard.set(saved, forKey: "sound.mode") }
        let coordinator = AppCoordinator()
        for mode in SoundMode.allCases {
            UserDefaults.standard.set(mode.rawValue, forKey: "sound.mode")
            let view = SoundView()
                .environmentObject(coordinator)
                .environmentObject(projectVM)
                .frame(width: 1440, height: 900)
            let hosting = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = hosting
            hosting.frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
            hosting.layoutSubtreeIfNeeded()
            // Pictures and waveforms are read in the background.
            RunLoop.main.run(until: Date().addingTimeInterval(environment["DC_SOUND_SNAPSHOT"] == nil ? 0.3 : 2.5))
            hosting.layoutSubtreeIfNeeded()
            XCTAssertEqual(hosting.bounds.width, 1440, accuracy: 1, mode.rawValue)

            guard let out = environment["DC_SOUND_SNAPSHOT"] else { continue }
            let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
            hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: URL(fileURLWithPath: out).appendingPathComponent("sound-\(mode.rawValue).png"))
        }

        // The waveform editor, on the first voiced line.
        guard let line = SoundDesk.lines(in: projectVM.project, filter: .voiced).first else { return }
        let desk = SoundDeskModel()
        desk.edit(line: line, in: projectVM.project)
        let editor = try XCTUnwrap(desk.editor, desk.problem ?? "the take did not open")
        editor.selection = (editor.sound.frames * 3 / 10)..<(editor.sound.frames / 2)
        editor.playhead = editor.sound.frames * 4 / 10
        editor.apply(.fadeIn(0..<(editor.sound.frames / 12)))
        let hosting = NSHostingView(rootView: SoundEditorView(desk: desk, editor: editor, project: projectVM.project)
            .frame(width: 1440, height: 900))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        hosting.frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(hosting.bounds.width, 1440, accuracy: 1)
        if let out = environment["DC_SOUND_SNAPSHOT"] {
            let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
            hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("sound-editor.png"))
        }

        // The same take being directed: a phrase chosen by its words, three answers under it.
        // (The answers here are the take itself, re-timed and re-levelled, not voice calls.)
        let words = SoundWords.split(line.text)
        guard words.count >= 4 else { return }
        let phrase = (words.count / 2)..<min(words.count, words.count / 2 + 4)
        let takeSound = try SoundBuffer(contentsOf: folder.appendingPathComponent(line.take))
        var made = 0
        let directing = AppSoundBridge()
        directing.configure(projectViewModel: projectVM, timelineViewModel: timeline, coordinator: nil)
        directing.generate = { _ in
            made += 1
            var variant = try takeSound.retimed(rate: [0.92, 1.0, 1.08][(made - 1) % 3], semitones: 0)
            variant.gain(Double(made) * -1.5)
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("dc-variant-\(UUID().uuidString).wav")
            try variant.write(to: scratch)
            defer { try? FileManager.default.removeItem(at: scratch) }
            return try Data(contentsOf: scratch)
        }
        let semaphore = expectation(description: "answers")
        Task { @MainActor in
            _ = try? await SoundDirector.perform(line: line.uuid, words: phrase, direction: "the voice breaking, slower",
                                                 note: "Breaking, Slower", bridge: directing)
            semaphore.fulfill()
        }
        wait(for: [semaphore], timeout: 30)
        let second = SoundDeskModel()
        second.edit(line: line, in: projectVM.project)
        let directed = try XCTUnwrap(second.editor)
        directed.select(words: phrase)
        let dockHost = NSHostingView(rootView: SoundEditorView(desk: second, editor: directed, project: projectVM.project, directing: true)
            .frame(width: 1440, height: 900))
        let dockWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
        dockWindow.appearance = NSAppearance(named: .darkAqua)
        dockWindow.contentView = dockHost
        dockHost.frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
        dockHost.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        dockHost.layoutSubtreeIfNeeded()
        XCTAssertEqual(dockHost.bounds.width, 1440, accuracy: 1)
        guard let out = environment["DC_SOUND_SNAPSHOT"] else { return }
        let dockBitmap = try XCTUnwrap(dockHost.bitmapImageRepForCachingDisplay(in: dockHost.bounds))
        dockHost.cacheDisplay(in: dockHost.bounds, to: dockBitmap)
        try XCTUnwrap(dockBitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: out).appendingPathComponent("sound-directing.png"))
    }
}
