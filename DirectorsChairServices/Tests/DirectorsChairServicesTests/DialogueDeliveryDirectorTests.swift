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
}
