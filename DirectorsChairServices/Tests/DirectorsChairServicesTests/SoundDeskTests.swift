// DC-0148: the Sound section's rules (SoundDesk) and the agent tools built
// on them (SoundTools), against a fake project bridge.

import DirectorsChairCore
import XCTest
@testable import DirectorsChairServices

@MainActor
final class FakeBridge: SoundProjectBridge {
    var project: Project?
    var projectFolder: URL?
    var edits = 0
    var saves = 0
    func save() async throws { saves += 1 }
    var pictured: [String] = []
    var pictureProblem: String?
    func makeShotPicture(_ shot: String) async throws -> String {
        if let pictureProblem { throw SoundDesk.Problem(pictureProblem) }
        pictured.append(shot)
        let path = "assets/shots/\(shot)/latest.png"
        try edit { project in
            for s in project.sequences.indices {
                for c in project.sequences[s].scenes.indices {
                    for i in project.sequences[s].scenes[c].shots.indices where project.sequences[s].scenes[c].shots[i].uuid == shot {
                        project.sequences[s].scenes[c].shots[i].previewImage = path
                    }
                }
            }
        }
        return path
    }
    var wanted: [ReferencePictureJob] = []
    var everyReference: [ReferencePictureJob] = []
    var referencesMade: [ReferencePictureJob] = []
    func referencePictures(all: Bool) -> [ReferencePictureJob] { all ? everyReference : wanted }
    func makeReferencePicture(_ job: ReferencePictureJob) async throws -> String {
        if job.name == "Broken" { throw SoundDesk.Problem("Make the character's picture first.") }
        referencesMade.append(job)
        wanted.removeAll { $0 == job }
        return "assets/\(job.kind)/\(job.name).png"
    }
    var ran: [(tool: String, arguments: String)] = []
    func assistantTools() -> [AssistantToolInfo] {
        [AssistantToolInfo(name: "generate_character_images", summary: "Draw a character's reference pictures.", does: "spends", plan: "creator",
                           parameters: ["type": "object", "properties": ["character": ["type": "string"]]])]
    }
    func runAssistantTool(_ name: String, arguments: Data) async throws -> String {
        ran.append((name, String(decoding: arguments, as: UTF8.self)))
        if String(decoding: arguments, as: UTF8.self).contains("Nobody") { throw ActionError("no character named Nobody") }
        return #"{"status": "applied", "images": 1}"#
    }
    var directed: [Set<String>] = []
    var voiced: [[String]] = []

    init(project: Project, folder: URL?) { self.project = project; self.projectFolder = folder }

    func edit(_ change: (inout Project) throws -> Void) throws {
        guard var copy = project else { return }
        try change(&copy)
        project = copy
        edits += 1
    }

    func importMusic(from file: URL) throws -> SoundtrackTrack {
        SoundtrackTrack(name: file.deletingPathExtension().lastPathComponent,
                        audioFilePath: "assets/audio/soundtracks/\(file.lastPathComponent)", duration: 90)
    }

    func direct(lines: Set<String>, replacing: Bool) async -> SoundDirectingResult {
        directed.append(lines)
        return SoundDirectingResult(written: lines.count, scenes: 1)
    }

    var performed: [(line: String, phrase: String?, direction: String, count: Int)] = []
    func perform(line: String, phrase: String?, direction: String, count: Int) async throws -> [SoundTake] {
        guard let folder = projectFolder else { throw SoundDesk.Problem("No folder") }
        if let phrase, let text = project.flatMap({ SoundDesk.lines(in: $0).first { $0.uuid == line }?.text }),
           SoundWords.find(phrase, in: text) == nil { throw SoundDesk.Problem("The words “\(phrase)” are not in that line.") }
        performed.append((line, phrase, direction, count))
        let source = folder.appendingPathComponent("assets/audio/dialogues/\(line).wav")
        return try (0..<count).map { _ in
            try SoundTakes.keep(source, line: line, kind: "answer", direction: direction, note: phrase ?? "", inUse: false, projectFolder: folder)
        }
    }

    func useTake(_ take: String, line: String, phrase: String?) throws -> String {
        guard let folder = projectFolder else { throw SoundDesk.Problem("No folder") }
        return try SoundTakes.use(take, line: line, projectFolder: folder)
    }

    var changed: [String] = []
    func soundChanged(_ path: String) { changed.append(path) }

    func voice(lines: [String]) async -> SoundVoicingResult {
        voiced.append(lines)
        try? edit { project in
            for uuid in lines {
                guard let at = SoundDesk.locate(line: uuid, in: project) else { continue }
                project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue].audioFilePath = "assets/audio/dialogues/\(uuid).wav"
            }
        }
        return SoundVoicingResult(voiced: lines.count, failed: 0, skipped: 0)
    }
}

@MainActor
final class SoundDeskTests: XCTestCase {

    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-sound-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func fixture() -> Project {
        let mara = Character(characterId: "c-mara", name: "Mara", role: "Lead", gender: "female", voice: "kore", age: 34)
        let ilya = Character(characterId: "c-ilya", name: "Ilya", gender: "male", age: 61)
        let extra = Character(characterId: "c-extra", name: "Guard", gender: "male", age: 30)
        var voiced = Dialogue(uuid: "d1", character: "Mara", text: "<p>Run. <b>Now.</b></p>", tags: ["urgent"], chronologyNumber: 1)
        voiced.audioFilePath = "assets/audio/dialogues/d1.wav"
        voiced.delivery = "urgent whisper"
        let plain = Dialogue(uuid: "d2", character: "Ilya", text: "Where, exactly?", chronologyNumber: 2)
        let empty = Dialogue(uuid: "d3", character: "Ilya", text: "<p></p>", chronologyNumber: 3)
        let later = Dialogue(uuid: "d4", character: "Mara", text: "It is done.", chronologyNumber: 1)
        var rain = SoundNote(uuid: "n1", description: "Rain on a tin roof", soundType: "ambient", chronologyNumber: 5, volume: 60, loop: true)
        rain.audioFilePath = "assets/audio/sound/n1.wav"
        let cue = SoundNote(uuid: "n2", description: "Strings swell, then cut", soundType: "music", chronologyNumber: 4)

        var project = Project(name: "Fixture")
        project.characters = [mara, ilya, extra]
        project.sequences = [
            Sequence(name: "Act 1", scenes: [
                Scene(uuid: "s1", name: "Opening", description: "d", dialogues: [plain, voiced, empty], soundNotes: [rain, cue]),
            ]),
            Sequence(name: "Act 2", scenes: [Scene(uuid: "s2", name: "Later", description: "d", dialogues: [later])]),
        ]
        project.soundtracks = [SoundtrackTrack(id: "t1", name: "Theme", duration: 125, sortOrder: 0),
                               SoundtrackTrack(id: "t2", name: "End", startTimeOffset: 60, duration: 62, volume: 0.5, sortOrder: 1)]
        return project
    }

    // MARK: - The rules

    func testOverviewCountsAndNamesWhatIsMissing() {
        let overview = SoundDesk.overview(of: fixture())
        XCTAssertEqual(overview.lines, 3, "a line with nothing to say is not counted")
        XCTAssertEqual(overview.voiced, 1)
        XCTAssertEqual(overview.directed, 1)
        XCTAssertEqual(overview.characters, 3)
        XCTAssertEqual(overview.speakingCharacters, 2)
        XCTAssertEqual(overview.charactersWithVoice, 1)
        XCTAssertEqual(overview.musicTracks, 2)
        XCTAssertEqual(overview.musicSeconds, 187)
        XCTAssertEqual(overview.soundNotes, 2)
        XCTAssertEqual(overview.soundNotesWithFile, 1)
        XCTAssertEqual(overview.musicCues, 1)
        XCTAssertEqual(overview.scenes.map(\.name), ["Opening", "Later"])
        XCTAssertEqual(overview.scenes[0].lines, 2)
        XCTAssertEqual(overview.scenes[0].sequence, "Act 1")
        XCTAssertEqual(overview.gaps.map(\.kind), [.cast, .direct, .voice, .attach])
        XCTAssertEqual(overview.gaps.first?.text, "2 characters have no voice")
    }

    func testNothingMissingMeansNoGaps() {
        var project = Project(name: "Empty")
        project.sequences = [Sequence(name: "A", scenes: [Scene(name: "S", description: "d")])]
        XCTAssertTrue(SoundDesk.overview(of: project).gaps.isEmpty)
    }

    func testLinesAreInStoryOrderAndFilter() {
        let project = fixture()
        XCTAssertEqual(SoundDesk.lines(in: project).map(\.uuid), ["d1", "d2", "d4"])
        XCTAssertEqual(SoundDesk.lines(in: project).first?.text, "Run. Now.")
        XCTAssertEqual(SoundDesk.lines(in: project, filter: .unvoiced).map(\.uuid), ["d2", "d4"])
        XCTAssertEqual(SoundDesk.lines(in: project, filter: .undirected).map(\.uuid), ["d2", "d4"])
        XCTAssertEqual(SoundDesk.lines(in: project, scene: "later").map(\.uuid), ["d4"])
        XCTAssertEqual(SoundDesk.lines(in: project, scene: "s1", character: "ILYA").map(\.uuid), ["d2"])
        XCTAssertEqual(SoundDesk.lineCounts(in: project), ["mara": 2, "ilya": 1])
    }

    func testVoiceChangesSetAndClearFields() throws {
        var project = fixture()
        try SoundDesk.setVoice(.init(voice: "algenib", tone: "Gravelly", accent: " Kerala "), of: "ilya", in: &project)
        XCTAssertEqual(project.characters[1].voice, "Algenib", "the catalog's spelling is stored")
        XCTAssertEqual(project.characters[1].voiceTone, "Gravelly")
        XCTAssertEqual(project.characters[1].voiceAccent, "Kerala")
        try SoundDesk.setVoice(.init(voice: "", tone: ""), of: "c-ilya", in: &project)
        XCTAssertNil(project.characters[1].voice)
        XCTAssertNil(project.characters[1].voiceTone)
        XCTAssertEqual(project.characters[1].voiceAccent, "Kerala", "a field not named is left alone")
        XCTAssertThrowsError(try SoundDesk.setVoice(.init(voice: "Kore"), of: "Nobody", in: &project))
    }

    // DC-0161
    func testAVoiceChangeSetsWhoSpeaksAndTheirAge() throws {
        var project = fixture()
        try SoundDesk.setVoice(.init(gender: "Woman", years: 41), of: "ilya", in: &project)
        XCTAssertEqual(project.characters[1].gender, "female")
        XCTAssertEqual(project.characters[1].age, 41)
        try SoundDesk.setVoice(.init(gender: ""), of: "ilya", in: &project)
        XCTAssertEqual(project.characters[1].gender, "neutral")
        XCTAssertEqual(project.characters[1].age, 41, "a field not named is left alone")
        XCTAssertThrowsError(try SoundDesk.setVoice(.init(gender: "robot"), of: "ilya", in: &project))
        XCTAssertThrowsError(try SoundDesk.setVoice(.init(years: 400), of: "ilya", in: &project))
    }

    func testALinesEmotionIsHowItIsSpokenElseItsTags() {
        var line = SoundDesk.Line(uuid: "x", sceneUUID: "s", sceneName: "S", character: "Mara", text: "Run.",
                                  tags: ["urgent", " afraid "], delivery: " a clipped whisper ", take: "")
        XCTAssertEqual(line.emotion, "a clipped whisper")
        line.delivery = ""
        XCTAssertEqual(line.emotion, "urgent, afraid")
        line.tags = []
        XCTAssertEqual(line.emotion, "")
    }

    func testDirectionsAndTakes() throws {
        var project = fixture()
        try SoundDesk.setDirection("  flat, tired  ", line: "d2", in: &project)
        XCTAssertEqual(SoundDesk.lines(in: project)[1].delivery, "flat, tired")
        try SoundDesk.setDirection("", line: "d1", in: &project)
        XCTAssertFalse(SoundDesk.lines(in: project)[0].hasDirection)
        try SoundDesk.clearTake(line: "d1", in: &project)
        XCTAssertFalse(SoundDesk.lines(in: project)[0].hasTake)
        XCTAssertThrowsError(try SoundDesk.setDirection("x", line: "nope", in: &project))
    }

    func testMusicChanges() throws {
        var project = fixture()
        try SoundDesk.updateMusic(.init(name: "Main Theme", level: 1.7, muted: true, start: -4), track: "theme", in: &project)
        XCTAssertEqual(project.soundtracks[0].name, "Main Theme")
        XCTAssertEqual(project.soundtracks[0].volume, 1)
        XCTAssertTrue(project.soundtracks[0].isMuted)
        XCTAssertEqual(project.soundtracks[0].startTimeOffset, 0)
        SoundDesk.addMusic(SoundtrackTrack(id: "t3", name: "Sting"), to: &project)
        XCTAssertEqual(project.soundtracks.last?.sortOrder, 2)
        try SoundDesk.removeMusic(track: "t1", from: &project)
        XCTAssertEqual(project.soundtracks.map(\.name), ["End", "Sting"])
        XCTAssertEqual(project.soundtracks.map(\.sortOrder), [0, 1])
        XCTAssertThrowsError(try SoundDesk.removeMusic(track: "Nope", from: &project))
    }

    func testSoundNotes() throws {
        var project = fixture()
        XCTAssertEqual(SoundDesk.notes(in: project).map(\.id), ["n2", "n1"], "by position in the scene")
        XCTAssertEqual(SoundDesk.notes(in: project, kind: "music").map(\.id), ["n2"])
        let id = try SoundDesk.addNote(.init(kind: "effects", description: "Door slams", level: 140), toScene: "Later", in: &project)
        let added = try XCTUnwrap(SoundDesk.notes(in: project, scene: "s2").first)
        XCTAssertEqual(added.id, id)
        XCTAssertEqual(added.level, 100, "level is kept within 0…100")
        XCTAssertEqual(SoundDesk.kindName(added.kind), "Effect")
        try SoundDesk.updateNote(.init(file: "assets/audio/sound/x.wav", loop: true, fadeOut: 2), note: id, in: &project)
        let changed = try XCTUnwrap(SoundDesk.notes(in: project, scene: "s2").first)
        XCTAssertTrue(changed.hasFile)
        XCTAssertTrue(changed.loop)
        XCTAssertEqual(changed.fadeOut, 2)
        XCTAssertEqual(changed.description, "Door slams")
        try SoundDesk.updateNote(.init(file: ""), note: id, in: &project)
        XCTAssertFalse(try XCTUnwrap(SoundDesk.notes(in: project, scene: "s2").first).hasFile)
        try SoundDesk.removeNote(id, from: &project)
        XCTAssertTrue(SoundDesk.notes(in: project, scene: "s2").isEmpty)
        XCTAssertThrowsError(try SoundDesk.addNote(.init(description: " "), toScene: "Later", in: &project))
        XCTAssertThrowsError(try SoundDesk.addNote(.init(kind: "boom", description: "x"), toScene: "Later", in: &project))
        XCTAssertThrowsError(try SoundDesk.addNote(.init(description: "x"), toScene: "Nowhere", in: &project))
    }

    func testReportsAreValidCSV() {
        let project = fixture()
        let dialogue = SoundDesk.report(.dialogue, for: project).split(separator: "\n")
        XCTAssertEqual(dialogue.count, 4)
        XCTAssertEqual(dialogue[0], "#,Scene,Character,Line,Direction,Tags,Voice take")
        XCTAssertEqual(dialogue[2], "2,Opening,Ilya,\"Where, exactly?\",,,")
        let voices = SoundDesk.report(.voices, for: project).split(separator: "\n")
        XCTAssertEqual(voices[1], "Mara,Lead,female,34,kore,,,,,,,2")
        let music = SoundDesk.report(.music, for: project).split(separator: "\n")
        XCTAssertEqual(music[2], "Track,End,1:00,1:02,50%,no,")
        XCTAssertEqual(music[3], "Cue,Opening,,,100%,,\"Strings swell, then cut\"")
        let sound = SoundDesk.report(.sound, for: project).split(separator: "\n")
        XCTAssertEqual(sound.count, 2, "music cues are on the music sheet, not here")
        XCTAssertEqual(sound[1], "Opening,Ambience,Rain on a tin roof,60%,yes,0.0 s,0.0 s,assets/audio/sound/n1.wav")
        XCTAssertEqual(SoundDesk.csv([["a \"b\"", "c\nd"]]), "\"a \"\"b\"\"\",\"c\nd\"\n")
    }

    func testBringingAFileIntoTheProject() throws {
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("dc-src-\(UUID().uuidString).WAV")
        try Data([1, 2, 3]).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        let path = try SoundDesk.bringIn(outside, named: "n9", folder: SoundDesk.noteFolder, projectFolder: folder)
        XCTAssertEqual(path, "assets/audio/sound/n9.wav")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path))
        let again = try SoundDesk.bringIn(folder.appendingPathComponent(path), named: "other", folder: "x", projectFolder: folder)
        XCTAssertEqual(again, path, "a file already in the project is used where it is")
        XCTAssertThrowsError(try SoundDesk.bringIn(folder.appendingPathComponent("missing.wav"), named: "a", folder: "x", projectFolder: folder))
    }

    // MARK: - The tools

    private func host(_ bridge: FakeBridge?) -> EditorToolHost {
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        host.sound = bridge
        return host
    }

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue = .object([:])) async throws -> EditValue {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw SoundDesk.Problem(outcome.text) }
        return try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8))
    }

    func testToolCatalogue() {
        XCTAssertEqual(SoundTools.specs.count, 46)
        XCTAssertEqual(SoundTools.ids.count, 46, "no id is used twice")
        for spec in SoundTools.specs {
            XCTAssertTrue(spec.id.hasPrefix("sound_"), spec.id)
            XCTAssertEqual(spec.category, "Project sound")
            XCTAssertTrue(EditorToolHost.hostSpecs.contains { $0.id == spec.id })
        }
        let readOnly = Set(SoundTools.specs.filter(\.readOnly).map(\.id))
        XCTAssertEqual(readOnly, ["sound_overview", "sound_voices_list", "sound_lines_list", "sound_music_list", "sound_notes_list", "sound_file_info", "sound_line_words", "sound_takes_list", "sound_voice_engine", "sound_line_voice_plan", "sound_film_mix", "sound_voice_changer", "sound_effects"])
        XCTAssertTrue(EditorGuide.full.contains("sound_overview"))
    }

    // MARK: - The voice engine tools (DC-0158)

    private actor QuietQwen: QwenVoiceRunning {
        func speak(text: String, language: String, instruct: String, seed: UInt64?, weightsDirectory: URL) async throws -> LocalVoiceAudio {
            LocalVoiceAudio(samples: [0.1], sampleRate: 24_000)
        }
        func unload() async {}
    }
    private actor QuietSvara: SvaraVoiceRunning {
        func speak(text: String, voice: String, seed: UInt64?, weightsDirectory: URL, codecDirectory: URL) async throws -> LocalVoiceAudio {
            LocalVoiceAudio(samples: [0.1], sampleRate: 24_000)
        }
        func unload() async {}
    }

    /// Points the voice tools at an engine and settings of the test's own, and puts back what was there.
    private func withVoiceEngine(downloaded: [LocalVoiceModel], _ body: (URL) async throws -> Void) async throws {
        let root = folder.appendingPathComponent("voice-models")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for model in downloaded {
            try Data().write(to: root.appendingPathComponent(".ready-" + model.id.replacingOccurrences(of: "/", with: "_")))
        }
        let defaults = UserDefaults(suiteName: "dc-voice-tools-\(UUID().uuidString)")!
        let saved = (SoundTools.voiceEngine, SoundTools.voiceDefaults, LocalVoiceEngine.qwenRunner, LocalVoiceEngine.svaraRunner)
        SoundTools.voiceEngine = LocalVoiceEngine(storageRoot: root, defaults: defaults)
        SoundTools.voiceDefaults = defaults
        LocalVoiceEngine.qwenRunner = QuietQwen()
        LocalVoiceEngine.svaraRunner = QuietSvara()
        defer {
            (SoundTools.voiceEngine, SoundTools.voiceDefaults, LocalVoiceEngine.qwenRunner, LocalVoiceEngine.svaraRunner) = saved
        }
        try await body(root)
    }

    #if arch(arm64)
    func testTheVoiceEngineIsReadAndSetWithNoProjectOpen() async throws {
        try await withVoiceEngine(downloaded: [LocalVoiceCatalog.qwen]) { _ in
            let host = host(nil)
            let state = try await call(host, "sound_voice_engine")
            XCTAssertEqual(state["service"]?.stringValue, "google", "the shipped default")
            XCTAssertEqual(state["onThisMac"]?.boolValue, false)
            let models = try XCTUnwrap(state["models"]?.arrayValue)
            XCTAssertEqual(models.map { $0["model"]?.stringValue }, ["qwen", "copy", "svara"])
            XCTAssertEqual(models.map { $0["state"]?.stringValue }, ["downloaded", "not downloaded", "not downloaded"])
            XCTAssertEqual(models.map { $0["preferred"]?.boolValue }, [true, false, false])

            let set = try await call(host, "sound_voice_engine_set", ["service": "device", "preferred": "svara"])
            XCTAssertEqual(set["service"]?.stringValue, "device")
            XCTAssertEqual(set["onThisMac"]?.boolValue, true)
            XCTAssertEqual(set["models"]?.arrayValue?.map { $0["preferred"]?.boolValue }, [false, false, true])
            XCTAssertEqual(SoundTools.voiceDefaults.string(forKey: "pref.ai.speechProvider"), "device",
                           "the same setting the app's settings write")

            let nothing = await host.call("sound_voice_engine_set", arguments: .object([:]), actor: "test")
            XCTAssertTrue(nothing.isError)
            let wrong = await host.call("sound_voice_engine_set", arguments: ["service": "siri"], actor: "test")
            XCTAssertTrue(wrong.isError)
        }
    }

    func testAVoiceModelIsRemovedAndADownloadedOneIsNotFetchedAgain() async throws {
        try await withVoiceEngine(downloaded: [LocalVoiceCatalog.qwen]) { root in
            let host = host(nil)
            let again = try await call(host, "sound_voice_model_download", ["model": "qwen"])
            XCTAssertEqual(again["note"]?.stringValue, "Qwen3-TTS Voice Design was already downloaded")
            let removed = try await call(host, "sound_voice_model_remove", ["model": "qwen"])
            XCTAssertEqual(removed["state"]?.stringValue, "not downloaded")
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(".ready-mlx-community_Qwen3-TTS-12Hz-1.7B-VoiceDesign-8bit").path))
            let absent = try await call(host, "sound_voice_model_remove", ["model": "svara"])
            XCTAssertEqual(absent["note"]?.stringValue, "svara-TTS was not downloaded")
            let unknown = await host.call("sound_voice_model_remove", arguments: ["model": "kokoro"], actor: "test")
            XCTAssertTrue(unknown.isError)
        }
    }

    func testALinesVoicePlanSaysWhatTheModelWillBeTold() async throws {
        try await withVoiceEngine(downloaded: [LocalVoiceCatalog.qwen]) { _ in
            var project = fixture()
            try SoundDesk.setDirection("flat, tired", line: "d2", in: &project)
            let bridge = FakeBridge(project: project, folder: folder)
            let host = host(bridge)

            let online = try await call(host, "sound_line_voice_plan", ["line": "d2"])
            XCTAssertEqual(online["service"]?.stringValue, "google")
            XCTAssertEqual(online["model"]?.stringValue, "Gemini 2.5 Flash TTS")
            XCTAssertEqual(online["free"]?.boolValue, false)
            // DC-0195: an online line says what Google is sent, too.
            XCTAssertEqual(online["told"]?["instruction"]?.stringValue, "Say in a 61-year-old man's, flat, tired voice: Where, exactly?")

            _ = try await call(host, "sound_voice_engine_set", ["service": "device"])
            let local = try await call(host, "sound_line_voice_plan", ["line": "d2"])
            XCTAssertEqual(local["model"]?.stringValue, "Qwen3-TTS Voice Design")
            XCTAssertEqual(local["free"]?.boolValue, true)
            XCTAssertEqual(local["emotion"]?.stringValue, "flat, tired")
            let told = try XCTUnwrap(local["told"]?["voiceAndDelivery"]?.stringValue)
            XCTAssertTrue(told.hasPrefix("A 61-year-old man"), told)
            XCTAssertTrue(told.contains("gravelly voice"), "the voice the app would cast him with: \(told)")
            XCTAssertTrue(told.hasSuffix("This line is spoken: flat, tired."), told)

            let missing = await host.call("sound_line_voice_plan", arguments: ["line": "nope"], actor: "test")
            XCTAssertTrue(missing.isError)
        }
    }
    #endif

    func testToolsRefuseWithoutAProject() async {
        let outcome = await host(nil).call("sound_overview", arguments: nil, actor: "test")
        XCTAssertTrue(outcome.isError)
        XCTAssertTrue(outcome.text.contains("no project is open"))
    }

    func testReadTools() async throws {
        let bridge = FakeBridge(project: fixture(), folder: folder)   // the host holds it weakly
        let host = host(bridge)
        let overview = try await call(host, "sound_overview")
        XCTAssertEqual(overview["lines"]?.intValue, 3)
        XCTAssertEqual(overview["missing"]?.arrayValue?.count, 4)
        XCTAssertEqual(overview["scenes"]?.arrayValue?.count, 2)
        let voices = try await call(host, "sound_voices_list")
        let cast = try XCTUnwrap(voices["characters"]?.arrayValue)
        XCTAssertEqual(cast[0]["voice"]?.stringValue, "Kore")
        XCTAssertEqual(cast[1]["voice"]?.stringValue, "")
        XCTAssertEqual(cast[1]["wouldGet"]?.stringValue, "Algenib", "61 years old: an older man's voice")
        XCTAssertEqual(voices["voices"]?["women"]?.arrayValue?.count, 13)
        let lines = try await call(host, "sound_lines_list", ["show": "unvoiced", "limit": 1])
        XCTAssertEqual(lines["total"]?.intValue, 2)
        XCTAssertEqual(lines["lines"]?.arrayValue?.count, 1)
        let music = try await call(host, "sound_music_list")
        XCTAssertEqual(music["tracks"]?.arrayValue?.count, 2)
        XCTAssertEqual(music["cues"]?.arrayValue?.count, 1)
        let notes = try await call(host, "sound_notes_list", ["kind": "ambient"])
        XCTAssertEqual(notes["notes"]?.arrayValue?.first?["id"]?.stringValue, "n1")
    }

    func testVoiceAndLineTools() async throws {
        let bridge = FakeBridge(project: fixture(), folder: folder)
        let host = host(bridge)
        _ = try await call(host, "sound_voice_set", ["character": "Ilya", "voice": "Orus", "pace": "Slow"])
        XCTAssertEqual(bridge.project?.characters[1].voice, "Orus")
        XCTAssertEqual(bridge.project?.characters[1].voicePace, "Slow")
        let cast = try await call(host, "sound_voices_cast")
        XCTAssertEqual(cast["cast"]?.intValue, 1)
        XCTAssertNotNil(bridge.project?.characters[2].voice)
        _ = try await call(host, "sound_line_direct", ["line": "d2", "direction": "wary, quiet"])
        XCTAssertEqual(SoundDesk.lines(in: bridge.project!)[1].delivery, "wary, quiet")

        do {
            _ = try await call(host, "sound_lines_voice")
            XCTFail("voicing with no scope is refused")
        } catch { XCTAssertTrue("\(error)".contains("name a scene")) }

        let voiced = try await call(host, "sound_lines_voice", ["scene": "Opening"])
        XCTAssertEqual(voiced["voiced"]?.intValue, 1, "only the line without a take")
        XCTAssertEqual(bridge.voiced, [["d2"]])
        XCTAssertEqual(bridge.directed, [["d2"]], "missing directions are written first")
        XCTAssertGreaterThan(voiced["estimatedCost"]?.doubleValue ?? 0, 0)
        let again = try await call(host, "sound_lines_voice", ["scene": "Opening"])
        XCTAssertEqual(again["voiced"]?.intValue, 0)
        let remade = try await call(host, "sound_lines_voice", ["lines": ["d1"], "regenerate": true, "direct": false])
        XCTAssertEqual(remade["voiced"]?.intValue, 1)
        XCTAssertEqual(bridge.directed.count, 1)

        _ = try await call(host, "sound_line_clear_take", ["line": "d1"])
        XCTAssertFalse(SoundDesk.lines(in: bridge.project!)[0].hasTake)
        let directed = try await call(host, "sound_lines_direct", ["scene": "Later", "replace": true])
        XCTAssertEqual(directed["written"]?.intValue, 1)
    }

    func testSoundFileTools() async throws {
        var project = fixture()
        let takes = folder.appendingPathComponent("assets/audio/dialogues")
        try FileManager.default.createDirectory(at: takes, withIntermediateDirectories: true)
        let rate = 8_000
        // A quarter of a second of silence at each end: long enough to count as a pause.
        let samples = (0..<rate).map { $0 > 2_000 && $0 < 6_000 ? 0.4 * sin(Float($0) * 0.3) : Float(0) }
        try SoundBuffer(sampleRate: Double(rate), channels: [samples]).write(to: takes.appendingPathComponent("d1.wav"))
        try SoundBuffer(sampleRate: Double(rate), channels: [samples]).write(to: folder.appendingPathComponent("theme.wav"))
        project.soundtracks[0].audioFilePath = "theme.wav"
        let bridge = FakeBridge(project: project, folder: folder)
        let host = host(bridge)

        let info = try await call(host, "sound_file_info", ["line": "d1"])
        XCTAssertEqual(info["seconds"]?.doubleValue, 1)
        XCTAssertEqual(info["pauses"]?.arrayValue?.count, 2, "the silence at each end")
        XCTAssertEqual(info["firstVersionKept"]?.boolValue, false)

        let edited = try await call(host, "sound_file_edit", ["line": "d1", "edits": [
            ["op": "trim_silence"], ["op": "fade_in", "from": 0, "to": 0.1], ["op": "gain", "db": 3]]])
        XCTAssertEqual(edited["steps"]?.arrayValue?.count, 3)
        XCTAssertLessThan(edited["seconds"]?.doubleValue ?? 9, 0.9)
        XCTAssertEqual(bridge.changed, ["assets/audio/dialogues/d1.wav"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: takes.appendingPathComponent("d1.original.wav").path))

        let music = try await call(host, "sound_file_edit", ["track": "Theme", "edits": [["op": "keep", "from": 0.25, "to": 0.75]]])
        XCTAssertEqual(music["seconds"]?.doubleValue, 0.5)
        XCTAssertEqual(bridge.project?.soundtracks[0].duration, 0.5, "the track's length follows its file")
        XCTAssertEqual(bridge.project?.soundtracks[0].waveformSamples.count, 2_048)

        let restored = try await call(host, "sound_file_restore", ["line": "d1"])
        XCTAssertEqual(restored["seconds"]?.doubleValue, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: takes.appendingPathComponent("d1.original.wav").path))

        // Directing: words, a performance of a phrase, and choosing an answer.
        let words = try await call(host, "sound_line_words", ["line": "d1"])
        XCTAssertEqual(words["words"]?.arrayValue?.compactMap { $0["word"]?.stringValue }, ["Run.", "Now."])
        XCTAssertEqual(words["words"]?.arrayValue?.first?["from"]?.doubleValue, 0.25, "the first word starts after the silence")
        let performed = try await call(host, "sound_line_perform", ["line": "d1", "phrase": "now", "direction": "a whisper", "count": 2])
        XCTAssertEqual(performed["answers"]?.arrayValue?.count, 2)
        XCTAssertEqual(bridge.performed.first?.phrase, "now")
        let kept = try await call(host, "sound_takes_list", ["line": "d1"])
        XCTAssertEqual(kept["takes"]?.arrayValue?.count, 2)
        XCTAssertEqual(kept["inUse"]?.stringValue, "", "an answer is not in use until chosen")
        let chosen = try await call(host, "sound_take_use", ["line": "d1", "take": "take-2"])
        XCTAssertEqual(chosen["path"]?.stringValue, "assets/audio/dialogues/d1.wav")
        do {
            _ = try await call(host, "sound_line_perform", ["line": "d1", "phrase": "the river", "direction": "x"])
            XCTFail("a phrase that is not in the line is refused")
        } catch { XCTAssertTrue("\(error)".contains("are not in that line")) }

        for (args, expected) in [
            (["line": "d2", "edits": [["op": "reverse"]]] as EditValue, "no voice take"),
            (["path": "../outside.wav", "edits": [["op": "reverse"]]], "outside the project"),
            (["line": "d1", "edits": [["op": "polish"]]], "is not an edit"),
            (["line": "d1", "edits": [["op": "delete", "from": 0.5, "to": 0.2]]], "must be after"),
            (["edits": [["op": "reverse"]]], "name the sound"),
        ] {
            do {
                _ = try await call(host, "sound_file_edit", args)
                XCTFail("expected a refusal: \(expected)")
            } catch { XCTAssertTrue("\(error)".contains(expected), "\(error)") }
        }
    }

    func testMusicNoteAndReportTools() async throws {
        let bridge = FakeBridge(project: fixture(), folder: folder)
        let host = host(bridge)
        let song = folder.appendingPathComponent("Finale.mp3")
        try Data([0]).write(to: song)
        let added = try await call(host, "sound_music_add", ["path": .string(song.path), "start": 30, "level": 0.4])
        XCTAssertEqual(added["track"]?["name"]?.stringValue, "Finale")
        XCTAssertEqual(bridge.project?.soundtracks.last?.startTimeOffset, 30)
        XCTAssertEqual(bridge.project?.soundtracks.last?.volume, 0.4)
        _ = try await call(host, "sound_music_update", ["track": "Finale", "muted": true])
        XCTAssertEqual(bridge.project?.soundtracks.last?.isMuted, true)
        _ = try await call(host, "sound_music_remove", ["track": "Theme"])
        XCTAssertEqual(bridge.project?.soundtracks.map(\.name), ["End", "Finale"])

        let effect = folder.appendingPathComponent("slam.wav")
        try Data([0]).write(to: effect)
        let note = try await call(host, "sound_note_add", ["scene": "Later", "description": "Door slams", "kind": "effects",
                                                           "file": .string(effect.path)])
        let id = try XCTUnwrap(note["note_id"]?.stringValue)
        XCTAssertEqual(SoundDesk.notes(in: bridge.project!, scene: "Later").first?.file, "slam.wav",
                       "a file already in the project folder is used where it is")
        _ = try await call(host, "sound_note_update", ["note": .string(id), "file": "", "loop": true])
        let changed = try XCTUnwrap(SoundDesk.notes(in: bridge.project!, scene: "Later").first)
        XCTAssertFalse(changed.hasFile)
        XCTAssertTrue(changed.loop)
        _ = try await call(host, "sound_note_remove", ["note": .string(id)])
        XCTAssertTrue(SoundDesk.notes(in: bridge.project!, scene: "Later").isEmpty)

        let report = try await call(host, "sound_report", ["kind": "dialogue"])
        XCTAssertEqual(report["rows"]?.intValue, 3)
        let path = try XCTUnwrap(report["path"]?.stringValue)
        XCTAssertTrue(path.hasSuffix("exports/dialogue-list.csv"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
    }
}
