// DC-0146: the scene brief the text model is given to direct dialogue,
// and how its answer is read.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

final class DialogueDeliveryDirectorTests: XCTestCase {
    private func scene() -> DirectorsChairCore.Scene {
        var scene = DirectorsChairCore.Scene(name: "The Clearing")
        scene.description = "Mara finds the lamp broken."
        scene.location = "Forest clearing"
        scene.timeOfDay = "Night"
        scene.dialogues = [
            Dialogue(uuid: "d2", character: "Ilya", text: "<p>It was <b>already</b> broken.</p>", chronologyNumber: 3),
            Dialogue(uuid: "d1", character: "Mara", text: "Who did this?", tags: ["furious"], chronologyNumber: 1),
            Dialogue(uuid: "d3", character: "Mara", text: "   ", chronologyNumber: 4),
        ]
        scene.actions = [Action(description: "Ilya steps back into the dark.", chronologyNumber: 2)]
        return scene
    }

    private var cast: [Character] {
        var mara = Character(name: "Mara")
        mara.gender = "female"
        mara.voiceTone = "Warm"
        mara.voiceStyle = "calm and authoritative"
        return [mara, Character(name: "Nobody In This Scene")]
    }

    func testTheBriefLaysTheSceneOutInOrderWithALabelPerSpokenLine() throws {
        let brief = try XCTUnwrap(DialogueDeliveryDirector.brief(scene: scene(), characters: cast,
                                                                 projectName: "Keeper's Light", genre: "Drama"))
        XCTAssertEqual(brief.lines, [.init(label: "L1", uuid: "d1"), .init(label: "L2", uuid: "d2")],
                       "the empty line is not asked about")
        let prompt = brief.prompt
        XCTAssertTrue(prompt.contains("Film: Keeper's Light"))
        XCTAssertTrue(prompt.contains("Place: Forest clearing"))
        XCTAssertTrue(prompt.contains("Time: Night"))
        XCTAssertTrue(prompt.contains("What happens: Mara finds the lamp broken."))
        XCTAssertTrue(prompt.contains("[L1] MARA: Who did this?  (tags: furious)"))
        XCTAssertTrue(prompt.contains("[L2] ILYA: It was already broken."), "script HTML is stripped")
        XCTAssertTrue(prompt.contains("- Mara: female, Warm, calm and authoritative"))
        XCTAssertFalse(prompt.contains("Nobody In This Scene"))
        let first = try XCTUnwrap(prompt.range(of: "[L1]")), action = try XCTUnwrap(prompt.range(of: "(action)"))
        let second = try XCTUnwrap(prompt.range(of: "[L2]"))
        XCTAssertTrue(first.lowerBound < action.lowerBound && action.lowerBound < second.lowerBound)
        XCTAssertTrue(prompt.hasSuffix("Write a delivery direction for each of: L1, L2."))
    }

    func testOnlySomeLinesCanBeAskedForWhileTheRestStayAsContext() throws {
        let brief = try XCTUnwrap(DialogueDeliveryDirector.brief(scene: scene(), characters: [], only: ["d2"]))
        XCTAssertEqual(brief.lines, [.init(label: "L1", uuid: "d2")])
        XCTAssertTrue(brief.prompt.contains("\nMARA: Who did this?"))
        XCTAssertTrue(brief.prompt.contains("[L1] ILYA:"))
    }

    func testASceneWithNothingSpokenHasNoBrief() {
        var silent = scene()
        silent.dialogues = []
        XCTAssertNil(DialogueDeliveryDirector.brief(scene: silent, characters: []))
        XCTAssertNil(DialogueDeliveryDirector.brief(scene: scene(), characters: [], only: ["missing"]))
    }

    func testDirectionsAreReadFromTheAnswerByLine() throws {
        let brief = try XCTUnwrap(DialogueDeliveryDirector.brief(scene: scene(), characters: []))
        let answer = """
        Here you go:
        ```json
        {"L1": "\\"Sharp and loud, the anger breaking through.\\"", "L2": "  ", "L9": "ignored", "L3": 4}
        ```
        """
        XCTAssertEqual(DialogueDeliveryDirector.directions(in: answer, for: brief),
                       ["d1": "Sharp and loud, the anger breaking through"])
        XCTAssertTrue(DialogueDeliveryDirector.directions(in: "I cannot help with that.", for: brief).isEmpty)
    }

    func testADirectionIsKeptToOneShortLine() {
        XCTAssertEqual(DialogueDeliveryDirector.tidy("soft,\nalmost a whisper..."), "soft, almost a whisper")
        XCTAssertEqual(DialogueDeliveryDirector.tidy(String(repeating: "a", count: 400)).count, 200)
    }

    func testTheRequestCarriesTheDirectorsRulesAndRoomForEveryLine() throws {
        let brief = try XCTUnwrap(DialogueDeliveryDirector.brief(scene: scene(), characters: []))
        let request = DialogueDeliveryDirector.request(for: brief, provider: .google)
        XCTAssertEqual(request.systemPrompt, DialogueDeliveryDirector.systemPrompt)
        XCTAssertEqual(request.prompt, brief.prompt)
        XCTAssertEqual(request.maxTokens, 420)
        XCTAssertEqual(request.provider, .google)
    }

    // MARK: DC-0147 — the project's own context, and the instruction on the wire

    func testTheBriefCarriesTheStoryTheLanguageTheSceneBeforeAndWhoEachSpeakerIs() throws {
        var mara = cast[0]
        mara.role = "Protagonist"
        mara.age = 34
        mara.about = "Keeper of the light, raised on the island."
        mara.traits = ["Courage": 90, "Patience": 20]
        var lit = scene()
        lit.notes = "Play it almost silent."
        lit.sceneEmotionalAnalysis = ["dread": 0.9, "hope": 0.1, "anger": 0.6]
        let context = DialogueDeliveryDirector.Context(
            projectName: "Keeper's Light", genre: "Drama", logline: "A keeper guards the last lamp.",
            languages: ["Malayalam"], before: "The Storm: The boat is lost.")
        let prompt = try XCTUnwrap(DialogueDeliveryDirector.brief(scene: lit, characters: [mara], context: context)).prompt
        XCTAssertTrue(prompt.contains("Story: A keeper guards the last lamp."))
        XCTAssertTrue(prompt.contains("Dialogue language: Malayalam"))
        XCTAssertTrue(prompt.contains("Just before this scene — The Storm: The boat is lost."))
        XCTAssertTrue(prompt.contains("Director's notes: Play it almost silent."))
        XCTAssertTrue(prompt.contains("Feeling of the scene: dread, anger, hope"))
        let line = prompt.components(separatedBy: "\n").first { $0.hasPrefix("- Mara") }
        XCTAssertEqual(line, "- Mara: female, Warm, calm and authoritative. Protagonist. 34 years old. strongly courage. Keeper of the light, raised on the island.")
        XCTAssertTrue(DialogueDeliveryDirector.systemPrompt.contains("Write every direction in English"))
    }

    func testContextIsReadFromTheProjectIncludingTheSceneBefore() {
        var first = DirectorsChairCore.Scene(name: "The Storm")
        first.description = "The boat is lost."
        let second = scene()
        var project = Project(name: "Keeper's Light")
        project.genre = "Drama"
        project.overviewLogline = "A keeper guards the last lamp."
        project.languages = ["Malayalam"]
        project.sequences = [Sequence(name: "One", scenes: [first, second])]
        let context = DialogueDeliveryDirector.Context(project: project, sceneUUID: second.uuid)
        XCTAssertEqual(context, .init(projectName: "Keeper's Light", genre: "Drama",
                                      logline: "A keeper guards the last lamp.", languages: ["Malayalam"],
                                      before: "The Storm: The boat is lost."))
        XCTAssertEqual(DialogueDeliveryDirector.Context(project: project, sceneUUID: first.uuid).before, "")
    }

    func testTheLinesDirectionTravelsInTheOneInstructionAndNoSeparateVoiceFieldIsSent() {
        let request = SpeechGenerationRequest(
            text: "Who did this?", provider: .google, voiceName: "Kore",
            emotion: "Say calm and authoritative, low and shaking, stress on the last word",
            characterName: "Mara", voiceTone: "Warm", voicePersonality: "Confident", voicePace: "Normal",
            voiceAccent: "Irish", voiceAge: "Middle-aged")
        XCTAssertEqual(request.styleInstruction,
                       "middle-aged, warm tone, confident, Irish accent, calm and authoritative, low and shaking, stress on the last word")
        XCTAssertEqual(request.wireFields, [
            "text": "Who did this?", "provider": "google", "voice_name": "Kore", "character_name": "Mara",
            "emotion": "middle-aged, warm tone, confident, Irish accent, calm and authoritative, low and shaking, stress on the last word",
        ])
        let plain = SpeechGenerationRequest(text: "Hello")
        XCTAssertNil(plain.styleInstruction)
        XCTAssertEqual(plain.wireFields, ["text": "Hello", "provider": "google"])
    }

    func testADirectionKeepsAQuotedWordAtItsEnd() {
        XCTAssertEqual(DialogueDeliveryDirector.tidy("heavy, a short pause before 'hate'"), "heavy, a short pause before 'hate'")
        XCTAssertEqual(DialogueDeliveryDirector.tidy("'low and flat'"), "low and flat")
    }

    func testADirectionHandedToThreeLinesIsNotUsed() throws {
        var crowded = scene()
        crowded.dialogues = (1...4).map { Dialogue(uuid: "d\($0)", character: "Mara", text: "Line \($0)", chronologyNumber: $0) }
        let brief = try XCTUnwrap(DialogueDeliveryDirector.brief(scene: crowded, characters: []))
        let answer = #"{"L1": "bright and teasing", "L2": "Bright and teasing", "L3": "bright and teasing", "L4": "low, tired"}"#
        XCTAssertEqual(DialogueDeliveryDirector.directions(in: answer, for: brief), ["d4": "low, tired"])
        XCTAssertEqual(DialogueDeliveryDirector.directions(in: #"{"L1": "<how L1 is spoken>"}"#, for: brief), [:])
        XCTAssertFalse(DialogueDeliveryDirector.systemPrompt.contains("bright and teasing"), "no example to copy")
    }

    func testAnErrorAnswerFromTheVoiceServiceIsNotAudio() {
        let failure = Data(#"{"success":false,"error":"google TTS returned no audio"}"#.utf8)
        XCTAssertEqual(AIServiceClient.speechFailure(in: failure, contentType: "application/json"), "google TTS returned no audio")
        XCTAssertEqual(AIServiceClient.speechFailure(in: failure, contentType: "audio/wav"), "google TTS returned no audio")
        XCTAssertNil(AIServiceClient.speechFailure(in: Data("RIFF....WAVE".utf8), contentType: "audio/wav"))
        XCTAssertNotNil(AIServiceClient.speechFailure(in: Data(), contentType: "audio/wav"))
    }

    func testVoiceFieldsThatSayNothingAreLeftOut() {
        let request = SpeechGenerationRequest(text: "Hi", emotion: "Say quietly", voiceTone: "Serious",
                                              voicePace: "Normal", voiceAccent: "None")
        XCTAssertEqual(request.styleInstruction, "serious tone, quietly")
    }
}
