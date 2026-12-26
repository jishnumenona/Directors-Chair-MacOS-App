// DC-0147: characters without a cast voice each get their own, by gender
// and age, and the directing step never runs on the model on this Mac.

import DirectorsChairCore
import XCTest
@testable import DirectorsChairServices

final class VoiceCastingTests: XCTestCase {

    private func person(_ name: String, _ gender: String, _ age: Int, voice: String? = nil,
                        voiceAge: String? = nil) -> Character {
        Character(characterId: name, name: name, gender: gender, voice: voice, voiceAge: voiceAge, age: age)
    }

    func testOneUncastCharacterKeepsTheOldDefault() {
        XCTAssertEqual(VoiceCasting.assignments(for: [person("A", "female", 35)]), ["A": "Kore"])
        XCTAssertEqual(VoiceCasting.assignments(for: [person("B", "male", 40)]), ["B": "Charon"])
        XCTAssertEqual(VoiceCasting.assignments(for: [person("C", "neutral", 40)]), ["C": "Charon"])
    }

    func testEveryoneGetsADifferentVoiceOfTheirGender() {
        let cast = (0..<13).map { person("W\($0)", "female", 20 + $0 * 5) }
            + (0..<15).map { person("M\($0)", "male", 20 + $0 * 4) }
        let chosen = VoiceCasting.assignments(for: cast)
        XCTAssertEqual(chosen.count, 28)
        XCTAssertEqual(Set(chosen.values).count, 28, "no voice is shared while one is free")
        let women = Set(VoiceCasting.female[.middle] ?? [])
        for (id, voice) in chosen { XCTAssertEqual(women.contains(voice), id.hasPrefix("W"), "\(id) got \(voice)") }
    }

    func testAgeChoosesTheVoice() {
        let chosen = VoiceCasting.assignments(for: [
            person("Girl", "female", 15), person("Elder", "female", 80),
            person("Boy", "male", 9), person("Chief", "male", 55),
            person("Said", "male", 30, voiceAge: "Elderly"),
        ])
        XCTAssertEqual(chosen["Girl"], "Leda")
        XCTAssertEqual(chosen["Elder"], "Sulafat")
        XCTAssertEqual(chosen["Boy"], "Puck")
        XCTAssertEqual(chosen["Chief"], "Algenib")
        XCTAssertEqual(chosen["Said"], "Charon", "the voice-age field wins over the age; Algenib is taken")
    }

    func testCastVoicesAreKeptAndAvoided() {
        var cast = [person("Lead", "female", 35, voice: "kore"), person("Other", "female", 35),
                    person("Blank", "male", 40, voice: "  ")]
        XCTAssertEqual(VoiceCasting.fill(&cast), 2)
        XCTAssertEqual(cast.map(\.voice), ["kore", "Erinome", "Charon"])
        XCTAssertEqual(VoiceCasting.fill(&cast), 0, "a second pass changes nothing")
    }

    func testVoicesAreSharedEvenlyOnceTheyRunOut() {
        let chosen = VoiceCasting.assignments(for: (0..<17).map { person("W\($0)", "female", 30) })
        let counts = Dictionary(grouping: chosen.values, by: { $0 }).mapValues(\.count)
        XCTAssertEqual(counts.count, 13)
        XCTAssertEqual(counts.values.max(), 2)
    }

    func testDirectionsAreNeverWrittenByTheModelOnThisMac() {
        XCTAssertEqual(DialogueDeliveryDirector.provider(chosen: .onDevice), .google)
        XCTAssertEqual(DialogueDeliveryDirector.provider(chosen: .anthropic), .anthropic)
        XCTAssertEqual(DialogueDeliveryDirector.provider(chosen: .google), .google)
    }
}
