// DC-0153: a line voiced from Bubble is spoken with its direction; a line
// without one falls back to its tags.

import XCTest
@testable import DirectorsChairViews

final class BubbleVoiceEmotionTests: XCTestCase {
    func testTheDirectionStandsInForTheTags() {
        XCTAssertEqual(BubbleView.voiceEmotion(style: "calm and low", tags: ["urgent"], delivery: "breaking on the last words"),
                       "Say calm and low, breaking on the last words")
    }

    func testWithoutADirectionTheTagsAreUsed() {
        XCTAssertEqual(BubbleView.voiceEmotion(style: nil, tags: ["urgent", "quiet"], delivery: "  "), "Say urgent, quiet")
        XCTAssertEqual(BubbleView.voiceEmotion(style: "", tags: [], delivery: nil), nil)
    }

    func testTheBubbleShowsTheLinesEmotionInBrackets() {
        XCTAssertEqual(DialogueBubbleCard.directionLine("  low and shaken, slows on the last words "),
                       "(low and shaken, slows on the last words)")
        XCTAssertNil(DialogueBubbleCard.directionLine("   "))
        XCTAssertNil(DialogueBubbleCard.directionLine(nil))
    }
}
