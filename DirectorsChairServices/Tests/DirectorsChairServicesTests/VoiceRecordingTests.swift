// DC-0191: a recording of someone speaking (an actor) becomes a
// character's voice, and every later line voiced on this Mac copies it.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class VoiceRecordingTests: XCTestCase {
    private var folder: URL!
    private var outside: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-voice-recording-\(UUID().uuidString)")
        outside = FileManager.default.temporaryDirectory.appendingPathComponent("dc-voice-recording-files-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    }

    override func tearDown() {
        VoiceChoice.setOpenProjectFolder(nil)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: outside)
    }

    private func mara() -> Character {
        var mara = Character(name: "Mara", gender: "female")
        mara.age = 41
        mara.voiceTone = "Warm"
        return mara
    }

    /// A sound file outside the project: stretches of a tone ("speech") and of silence, in seconds.
    private func recording(_ name: String, _ parts: [(seconds: Double, speech: Bool)], rate: Int = 44_100) throws -> URL {
        var samples: [Float] = []
        for part in parts {
            let count = Int(part.seconds * Double(rate))
            let start = samples.count
            samples += (0..<count).map { part.speech ? 0.3 * sin(Float(start + $0) * 2 * .pi * 180 / Float(rate)) : 0 }
        }
        let file = outside.appendingPathComponent(name)
        try LocalVoiceSound.wav(samples: samples, sampleRate: rate).write(to: file)
        return file
    }

    func testARecordingBecomesTheCharactersVoice() throws {
        var person = mara()
        let file = try recording("Anita audition.wav", [(0.6, false), (3, true), (0.3, false), (4, true), (0.8, false)])
        let kept = try VoiceChoice.use(recording: file, words: "Good evening. This is how I speak.", for: &person, projectFolder: folder)

        // The silence at both ends is gone; the pause inside stays.
        XCTAssertEqual(kept.seconds, 7.4, accuracy: 0.15)
        XCTAssertEqual(kept.fileSeconds, 8.7, accuracy: 0.01)
        XCTAssertFalse(kept.wasCut)

        XCTAssertEqual(person.voiceReference, "assets/audio/voices/\(person.characterId)/voice.wav")
        XCTAssertEqual(person.voiceReferenceText, "Good evening. This is how I speak.")
        XCTAssertEqual(person.voiceReferenceRecording, "Anita audition.wav")
        XCTAssertNil(person.voiceReferenceDescription, "a recording is not made from the description")
        XCTAssertTrue(VoiceChoice.isRecording(person))

        // What is in the project is a mono sound file of the kept part, at the recording's own rate.
        let saved = try LocalVoiceSound.read(folder.appendingPathComponent(person.voiceReference!))
        XCTAssertEqual(saved.sampleRate, 44_100)
        XCTAssertEqual(Double(saved.samples.count) / 44_100, kept.seconds, accuracy: 0.01)

        // Every line of hers voiced on this Mac now copies it.
        XCTAssertEqual(VoiceChoice.state(of: person, projectFolder: folder, copies: true), .chosen)
        XCTAssertEqual(VoiceChoice.state(of: person, projectFolder: folder, copies: false), .chosenWithoutModel)
        let line = SpeechGenerationRequest.line(text: "Get out of my booth.", characterName: "Mara", character: person,
                                                delivery: "furious", provider: .onDevice, projectFolder: folder)
        XCTAssertEqual(line.voiceReference?.file.lastPathComponent, "voice.wav")
        XCTAssertEqual(line.voiceReference?.text, "Good evening. This is how I speak.")
        XCTAssertTrue(VoiceChoice.isCopied(person, text: "Get out of my booth.", projectFolder: folder, copies: true))
        XCTAssertFalse(VoiceChoice.isCopied(person, text: "നീ എവിടെ പോകുന്നു", projectFolder: folder, copies: true),
                       "a line in an Indian script goes to the model that speaks it")

        // Changing the description afterwards raises no "choose again": the voice is the actor's.
        person.age = 70
        person.voiceTone = "Cold"
        XCTAssertFalse(VoiceChoice.descriptionChanged(for: person))
        let plan = CharacterVoicePlan.of(person, service: "device", preferred: LocalVoiceCatalog.qwen,
                                         downloaded: [LocalVoiceCatalog.qwen.id], projectFolder: folder, copies: true)
        XCTAssertEqual(plan.model, LocalVoiceCatalog.qwenCopy.displayName)
        XCTAssertEqual(plan.told?.contains("copies the recording “Anita audition.wav”"), true)
        XCTAssertNil(plan.warning)

        // The file going missing is said in the recording's words.
        try FileManager.default.removeItem(at: folder.appendingPathComponent(person.voiceReference!))
        let lost = CharacterVoicePlan.of(person, service: "device", preferred: LocalVoiceCatalog.qwen,
                                         downloaded: [LocalVoiceCatalog.qwen.id], projectFolder: folder, copies: true)
        XCTAssertEqual(lost.warning, "Mara's recording is missing from the project's files. Use the recording again.")
    }

    func testALongRecordingIsCutAtAPauseBeforeFifteenSeconds() throws {
        // Speech to 6 s, a pause, speech to 13 s, a pause, speech to 20 s.
        let file = try recording("long.wav", [(6, true), (0.4, false), (6.6, true), (0.5, false), (6.5, true)], rate: 24_000)
        let kept = try VoiceChoice.prepared(recording: file)
        XCTAssertTrue(kept.wasCut)
        XCTAssertEqual(kept.fileSeconds, 20, accuracy: 0.01)
        XCTAssertEqual(kept.seconds, 13.1, accuracy: 0.12, "cut inside the pause that starts at 13 s")
        XCTAssertLessThanOrEqual(kept.seconds, LocalVoiceReference.longestSeconds)

        // With no pause to cut at, it is cut at fifteen seconds and faded so it does not click.
        let unbroken = try VoiceChoice.prepared(recording: try recording("unbroken.wav", [(20, true)], rate: 24_000))
        XCTAssertTrue(unbroken.wasCut)
        XCTAssertEqual(unbroken.seconds, 15, accuracy: 0.001)
        XCTAssertEqual(unbroken.samples.last ?? 1, 0, accuracy: 0.001)

        // A pause in the first five seconds is not where it is cut: that would keep too little.
        let early = try VoiceChoice.prepared(recording: try recording("early.wav", [(2, true), (0.5, false), (18, true)], rate: 24_000))
        XCTAssertEqual(early.seconds, 15, accuracy: 0.001)
    }

    func testWhatCannotBeCopiedIsRefusedAndChangesNothing() throws {
        var person = mara()
        let before = person

        let brief = try recording("brief.wav", [(1, false), (1.2, true), (1, false)])
        XCTAssertThrowsError(try VoiceChoice.use(recording: brief, words: "Hello.", for: &person, projectFolder: folder)) {
            XCTAssertEqual(($0 as? VoiceChoice.Problem)?.message,
                           "“brief.wav” holds 1.3 seconds of speech. Use a recording with 3 to 15 seconds of the actor speaking.")
        }
        let silent = try recording("silent.wav", [(4, false)])
        XCTAssertThrowsError(try VoiceChoice.use(recording: silent, words: "Hello.", for: &person, projectFolder: folder)) {
            XCTAssertEqual(($0 as? VoiceChoice.Problem)?.message, "“silent.wav” is silent.")
        }
        let notes = outside.appendingPathComponent("notes.txt")
        try "not a sound".write(to: notes, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try VoiceChoice.use(recording: notes, words: "Hello.", for: &person, projectFolder: folder)) {
            XCTAssertEqual(($0 as? VoiceChoice.Problem)?.message, "“notes.txt” cannot be read as sound. Use a WAV, AIFF, MP3 or M4A file.")
        }
        let good = try recording("good.wav", [(5, true)])
        XCTAssertThrowsError(try VoiceChoice.use(recording: good, words: "   ", for: &person, projectFolder: folder)) {
            XCTAssertEqual(($0 as? VoiceChoice.Problem)?.message.hasPrefix("Type the words spoken in the recording."), true)
        }

        XCTAssertEqual(person, before)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(VoiceChoice.chosenPath(of: person)).path))
    }

    func testAMadeVoiceAndARecordingReplaceEachOther() async throws {
        var person = mara()
        let file = try recording("actor.wav", [(5, true)])
        try VoiceChoice.use(recording: file, words: "Five seconds of me.", for: &person, projectFolder: folder)
        XCTAssertTrue(VoiceChoice.isRecording(person))

        // Choosing one of the made takes afterwards: the voice is no longer a recording.
        let takes = try await VoiceChoice.makeCandidates(for: person, line: "A line to hear a voice in.", projectFolder: folder, speak: { _ in
            LocalVoiceSound.wav(samples: [Float](repeating: 0.2, count: 48_000), sampleRate: 24_000)
        })
        try VoiceChoice.choose(takes[0], line: "A line to hear a voice in.", for: &person, projectFolder: folder)
        XCTAssertFalse(VoiceChoice.isRecording(person))
        XCTAssertNil(person.voiceReferenceRecording)
        XCTAssertNotNil(person.voiceReferenceDescription)

        // And a recording replaces the made take, in the same file.
        try VoiceChoice.use(recording: file, words: "Five seconds of me.", for: &person, projectFolder: folder)
        XCTAssertTrue(VoiceChoice.isRecording(person))
        XCTAssertEqual(try LocalVoiceSound.read(folder.appendingPathComponent(person.voiceReference!)).sampleRate, 44_100)

        VoiceChoice.letGo(of: &person)
        XCTAssertNil(person.voiceReference)
        XCTAssertNil(person.voiceReferenceRecording)
        XCTAssertFalse(VoiceChoice.isRecording(person))
    }

    func testLinesInAnIndianScriptAreCountedBecauseTheyAreNotCopied() {
        var project = Project(name: "Two languages")
        project.characters = [mara()]
        let scene = Scene(name: "One", description: "", dialogues: [
            Dialogue(character: "Mara", text: "Where are you going?"),
            Dialogue(character: "mara", text: "നീ എവിടെ പോകുന്നു എന്ന് എനിക്ക് അറിയണം"),
            Dialogue(character: "Mara", text: "तुम कहाँ जा रहे हो?"),
            Dialogue(character: "Teo", text: "ഞാൻ വരുന്നു")
        ])
        project.sequences = [Sequence(name: "A", scenes: [scene])]
        let lines = VoiceChoice.lines(of: project.characters[0], in: project)
        XCTAssertEqual(lines.all, 3)
        XCTAssertEqual(lines.indianScript, 2)
    }

    func testWordsInAnIndianScriptCarryACaution() {
        XCTAssertNil(VoiceChoice.wordsCaution("Good evening. This is how I speak."))
        XCTAssertEqual(VoiceChoice.wordsCaution("വനത്തിൽ വേരുറപ്പിച്ച ആ ജനതയെ")?.hasPrefix("These words are in Malayalam script"), true)
    }

    func testTheRecordingIsSavedWithTheProject() throws {
        var person = mara()
        person.voiceReference = "assets/audio/voices/x/voice.wav"
        person.voiceReferenceText = "Words."
        person.voiceReferenceRecording = "Anita audition.m4a"
        let data = try JSONEncoder().encode(person)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"voice_reference_recording\":\"Anita audition.m4a\""))
        XCTAssertEqual(try JSONDecoder().decode(Character.self, from: data).voiceReferenceRecording, "Anita audition.m4a")
        // A project saved before this has no such key.
        XCTAssertNil(try JSONDecoder().decode(Character.self, from: try JSONEncoder().encode(mara())).voiceReferenceRecording)
    }

    // MARK: - Over MCP

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue) async throws -> EditValue {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw SoundDesk.Problem(outcome.text) }
        return try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8))
    }

    func testAnAgentGivesACharacterARecordedVoice() async throws {
        var project = Project(name: "Film")
        project.characters = [mara(), Character(name: "Teo", gender: "male")]
        let scene = Scene(name: "One", description: "", dialogues: [
            Dialogue(character: "Mara", text: "Where are you going?"),
            Dialogue(character: "Mara", text: "നീ എവിടെ പോകുന്നു എന്ന് എനിക്ക് അറിയണം")
        ])
        project.sequences = [Sequence(name: "A", scenes: [scene])]
        let bridge = FakeBridge(project: project, folder: folder)
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        host.sound = bridge
        let file = try recording("Anita audition.wav", [(6, true), (0.4, false), (6.6, true), (0.5, false), (6.5, true)])

        let answer = try await call(host, "sound_voice_sample", ["character": "Mara", "path": .string(file.path),
                                                                  "words": "Good evening. This is how I speak."])
        XCTAssertEqual(answer["character"]?.stringValue, "Mara")
        XCTAssertEqual(answer["recording"]?.stringValue, "Anita audition.wav")
        XCTAssertEqual(answer["cut"]?.boolValue, true)
        XCTAssertEqual(answer["fileSeconds"]?.doubleValue ?? 0, 20, accuracy: 0.01)
        XCTAssertEqual(answer["seconds"]?.doubleValue ?? 0, 13.1, accuracy: 0.12)
        XCTAssertEqual(answer["lines"]?.intValue, 2)
        XCTAssertEqual(answer["linesInAnIndianScript"]?.intValue, 1)
        let note = answer["note"]?.stringValue ?? ""
        XCTAssertTrue(note.contains("its first 13."), note)
        XCTAssertTrue(note.contains("1 of Mara's 2 lines are in an Indian script"), note)

        let now = try XCTUnwrap(bridge.project?.characters.first)
        XCTAssertTrue(VoiceChoice.isRecording(now))
        XCTAssertEqual(now.voiceReferenceText, "Good evening. This is how I speak.")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(now.voiceReference!).path))

        // The cast list says whose voice is a recording.
        let cast = try await call(host, "sound_voices_list", .object([:]))
        let rows = cast["characters"]?.arrayValue ?? []
        XCTAssertEqual(rows.first?["chosenVoiceFrom"]?.stringValue, "recording")
        XCTAssertEqual(rows.first?["recording"]?.stringValue, "Anita audition.wav")
        XCTAssertEqual(rows.last?["chosenVoiceFrom"]?.stringValue, "")

        // Refusals change nothing.
        let edits = bridge.edits
        for (args, said) in [
            (["character": "Nobody", "path": .string(file.path), "words": "Hello."] as EditValue, "there is no character called “Nobody”"),
            (["character": "Teo", "path": "/nowhere/at/all.wav", "words": "Hello."], "there is no file at /nowhere/at/all.wav"),
            (["character": "Teo", "path": .string(file.path), "words": " "], "Type the words spoken in the recording")
        ] {
            do {
                _ = try await call(host, "sound_voice_sample", args)
                XCTFail("should have been refused: \(said)")
            } catch {
                XCTAssertTrue("\(error)".contains(said), "\(error)")
            }
        }
        XCTAssertNil(bridge.project?.characters.last?.voiceReference)
        XCTAssertEqual(bridge.edits, edits, "a refusal is not an edit")

        // Letting go works for a recording as for a made take.
        _ = try await call(host, "sound_voice_release", ["character": "Mara"])
        XCTAssertNil(bridge.project?.characters.first?.voiceReferenceRecording)
    }
}
