// DC-0165: a chosen voice for a character: a few are made from the
// description, one is chosen, and every later line carries it.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

final class VoiceChoiceTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-voice-choice-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        VoiceChoice.setOpenProjectFolder(nil)
        try? FileManager.default.removeItem(at: folder)
    }

    private func iris() -> Character {
        var iris = Character(name: "Iris", gender: "female")
        iris.age = 38
        iris.voiceTone = "Warm"
        return iris
    }

    private func project(with people: [Character], lines: [(String, String)] = []) -> Project {
        var project = Project(name: "Voices")
        project.characters = people
        let scene = Scene(name: "One", description: "", dialogues: lines.map { Dialogue(character: $0.0, text: $0.1) })
        project.sequences = [Sequence(name: "A", scenes: [scene])]
        return project
    }

    private func sound(seconds: Double) -> Data {
        LocalVoiceSound.wav(samples: [Float](repeating: 0.2, count: Int(seconds * 24_000)), sampleRate: 24_000)
    }

    func testTheLineTheVoicesSpeakIsOneOfTheCharactersOwn() {
        let made = project(with: [iris()], lines: [
            ("Iris", "No."),
            ("Iris", "You sleep here again and the union bills me for a hotel, do you hear me?"),
            ("Iris", "നീ എവിടെ പോകുന്നു എന്ന് എനിക്ക് അറിയണം ഇന്ന് തന്നെ പറയണം"),
            ("Teo", "I am not Iris and this line is long enough to be chosen for a voice.")
        ])
        XCTAssertEqual(VoiceChoice.line(for: iris(), in: made),
                       "You sleep here again and the union bills me for a hotel, do you hear me?")
        XCTAssertEqual(VoiceChoice.line(for: iris(), in: project(with: [iris()], lines: [("Iris", "No.")])), VoiceChoice.standardLine,
                       "a character with only short lines speaks a standard sentence")
    }

    func testVoicesToChooseFromAreDifferentVoicesFromOneDescription() async throws {
        var asked: [SpeechGenerationRequest] = []
        let iris = iris()
        var steps: [Int] = []
        let takes = try await VoiceChoice.makeCandidates(for: iris, line: "A line to hear a voice in.", projectFolder: folder,
                                                         progress: { _ in }) { request in
            asked.append(request)
            steps.append(asked.count)
            return self.sound(seconds: 2)
        }
        XCTAssertEqual(takes, (1...3).map { "assets/audio/voices/\(iris.characterId)/candidate-\($0).wav" }.map { $0 })
        XCTAssertEqual(Set(asked.map(\.voiceSeed)).count, 3, "each starts somewhere else")
        XCTAssertEqual(Set(asked.map { LocalVoicePrompt.qwenInstruct(for: $0) }).count, 1, "from the same description")
        XCTAssertTrue(asked.allSatisfy { $0.localVoiceModel == LocalVoiceCatalog.qwen.id && $0.voiceReference == nil })
        XCTAssertTrue(LocalVoicePrompt.qwenInstruct(for: asked[0]).contains("38"))
        XCTAssertEqual(VoiceChoice.candidates(for: iris, projectFolder: folder), takes)
        XCTAssertEqual(VoiceChoice.spoken(in: takes[1], projectFolder: folder), "A line to hear a voice in.")

        // Another round gives other voices; the older takes are replaced.
        let before = Set(asked.map(\.voiceSeed))
        let again = try await VoiceChoice.makeCandidates(for: iris, line: "A line to hear a voice in.", count: 2, projectFolder: folder,
                                                         round: 1) { request in
            asked.append(request)
            return self.sound(seconds: 2)
        }
        XCTAssertEqual(again.count, 2)
        XCTAssertTrue(before.isDisjoint(with: Set(asked.suffix(2).map(\.voiceSeed))))
        XCTAssertEqual(VoiceChoice.candidates(for: iris, projectFolder: folder).count, 2)
    }

    func testALineInAnIndianScriptCannotBeTheChoosingLine() async {
        do {
            _ = try await VoiceChoice.makeCandidates(for: iris(), line: "നീ എവിടെ പോകുന്നു", projectFolder: folder) { _ in Data() }
            XCTFail("made voices with a line the describing model does not speak")
        } catch let problem as VoiceChoice.Problem {
            XCTAssertTrue(problem.message.contains("svara-TTS"))
        } catch { XCTFail("\(error)") }
    }

    func testAChosenVoiceTravelsWithEveryLineOfThatCharacter() async throws {
        var film = project(with: [iris(), Character(name: "Teo", gender: "male")])
        let person = film.characters[0]
        let takes = try await VoiceChoice.makeCandidates(for: person, line: "A line to hear a voice in.", projectFolder: folder) { _ in
            self.sound(seconds: 2)
        }
        XCTAssertEqual(VoiceChoice.state(of: person, projectFolder: folder, copies: true), .described)

        try VoiceChoice.choose(takes[1], line: "A line to hear a voice in.", for: person.characterId, in: &film, projectFolder: folder)
        let chosen = film.characters[0]
        XCTAssertEqual(chosen.voiceReference, "assets/audio/voices/\(person.characterId)/voice.wav")
        XCTAssertEqual(chosen.voiceReferenceText, "A line to hear a voice in.")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(chosen.voiceReference!).path))
        XCTAssertEqual(VoiceChoice.state(of: chosen, projectFolder: folder, copies: true), .chosen)
        XCTAssertEqual(VoiceChoice.state(of: chosen, projectFolder: folder, copies: false), .chosenWithoutModel)

        // Every line of hers now carries it; nobody else's does.
        let hers = SpeechGenerationRequest.line(text: "Get out.", characterName: "Iris", character: chosen, delivery: "furious",
                                                provider: .onDevice, projectFolder: folder)
        XCTAssertEqual(hers.voiceReference?.file.lastPathComponent, "voice.wav")
        XCTAssertEqual(hers.voiceReference?.text, "A line to hear a voice in.")
        let his = SpeechGenerationRequest.line(text: "No.", characterName: "Teo", character: film.characters[1],
                                               provider: .onDevice, projectFolder: folder)
        XCTAssertNil(his.voiceReference)

        // Callers that do not say where the project is get it from the open project.
        XCTAssertNil(SpeechGenerationRequest.line(text: "Get out.", characterName: "Iris", character: chosen, provider: .onDevice).voiceReference)
        VoiceChoice.setOpenProjectFolder(folder)
        XCTAssertNotNil(SpeechGenerationRequest.line(text: "Get out.", characterName: "Iris", character: chosen, provider: .onDevice).voiceReference)

        // Making more takes to choose from does not disturb the chosen one.
        let kept = try Data(contentsOf: folder.appendingPathComponent(chosen.voiceReference!))
        _ = try await VoiceChoice.makeCandidates(for: chosen, line: "Another line to hear voices in.", projectFolder: folder, round: 1) { _ in
            self.sound(seconds: 3)
        }
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(chosen.voiceReference!)), kept)

        // The description changing afterwards is noticed; the voice stays until chosen again.
        XCTAssertFalse(VoiceChoice.descriptionChanged(for: chosen))
        var older = chosen
        older.age = 70
        XCTAssertTrue(VoiceChoice.descriptionChanged(for: older))
        let plan = CharacterVoicePlan.of(older, service: "device", preferred: LocalVoiceCatalog.qwen,
                                         downloaded: [LocalVoiceCatalog.qwen.id], projectFolder: folder, copies: true)
        XCTAssertEqual(plan.model, LocalVoiceCatalog.qwenCopy.displayName)
        XCTAssertEqual(plan.warning?.contains("changed since this voice was chosen"), true)
        let without = CharacterVoicePlan.of(chosen, service: "device", preferred: LocalVoiceCatalog.qwen,
                                            downloaded: [LocalVoiceCatalog.qwen.id], projectFolder: folder, copies: false)
        XCTAssertEqual(without.model, LocalVoiceCatalog.qwen.displayName)
        XCTAssertEqual(without.warning?.contains("is not downloaded"), true)

        // A missing file is said, and the line is voiced from the description.
        try FileManager.default.removeItem(at: folder.appendingPathComponent(chosen.voiceReference!))
        XCTAssertEqual(VoiceChoice.state(of: chosen, projectFolder: folder, copies: true), .fileMissing)
        XCTAssertNil(VoiceChoice.reference(for: chosen, projectFolder: folder))

        try VoiceChoice.letGo(of: person.characterId, in: &film)
        XCTAssertNil(film.characters[0].voiceReference)
        XCTAssertNil(film.characters[0].voiceReferenceText)
    }

    func testATakeTooLongToCopyIsRefused() async throws {
        var film = project(with: [iris()])
        let person = film.characters[0]
        let takes = try await VoiceChoice.makeCandidates(for: person, line: "A line to hear a voice in.", count: 1, projectFolder: folder) { _ in
            self.sound(seconds: 16)
        }
        XCTAssertThrowsError(try VoiceChoice.choose(takes[0], line: "x", for: person.characterId, in: &film, projectFolder: folder)) { error in
            XCTAssertEqual((error as? VoiceChoice.Problem)?.message.contains("at most 15"), true)
        }
        XCTAssertNil(film.characters[0].voiceReference)
    }

    /// Found by the real-model check: a character's standing style was
    /// said twice, the second time as the line's emotion.
    func testAStandingStyleIsNotRepeatedAsTheLinesEmotion() {
        var person = iris()
        person.voiceStyle = "calm and low, never raises it"
        let plain = SpeechGenerationRequest.line(text: "Bring it up.", characterName: "Iris", character: person, provider: .onDevice)
        XCTAssertNil(LocalVoicePrompt.emotion(for: plain))
        XCTAssertFalse(LocalVoicePrompt.qwenInstruct(for: plain).contains("This line is spoken"))
        XCTAssertTrue(LocalVoicePrompt.qwenInstruct(for: plain).contains("calm and low, never raises it"))
        XCTAssertFalse(VoiceChoice.description(of: person).contains("This line is spoken"))
        let angry = SpeechGenerationRequest.line(text: "Get out.", characterName: "Iris", character: person, delivery: "furious",
                                                 provider: .onDevice)
        XCTAssertEqual(LocalVoicePrompt.emotion(for: angry), "furious")
        // A caller that gives only `emotion` (older callers) is still heard.
        let older = SpeechGenerationRequest(text: "Run.", provider: .onDevice, emotion: "Say urgently", characterName: "Iris")
        XCTAssertEqual(LocalVoicePrompt.emotion(for: older), "urgently")
    }

    func testTheChosenVoiceIsSavedWithTheProject() throws {
        var person = iris()
        person.voiceReference = "assets/audio/voices/x/voice.wav"
        person.voiceReferenceText = "Hello there."
        person.voiceReferenceDescription = "A woman."
        let back = try JSONDecoder().decode(Character.self, from: JSONEncoder().encode(person))
        XCTAssertEqual(back.voiceReference, "assets/audio/voices/x/voice.wav")
        XCTAssertEqual(back.voiceReferenceText, "Hello there.")
        XCTAssertEqual(back.voiceReferenceDescription, "A woman.")
        let json = String(data: try JSONEncoder().encode(person), encoding: .utf8) ?? ""
        XCTAssertTrue(json.contains("\"voice_reference\""))
    }
}
