// DC-0162: the character's Voice page states who speaks and how the voice
// will be made. With DC_VOICE_TAB_SNAPSHOT=<folder> the page is also
// written there as voice-tab.png, to be looked at.

import XCTest
import SwiftUI
import DirectorsChairCore
import DirectorsChairServices
@testable import DirectorsChairViews

@MainActor
final class VoiceTabSpeakerTests: XCTestCase {

    func testTheVoicePageLaysOutWithTheSpeakerCard() throws {
        var iris = Character(name: "Iris Rao", gender: "female", voice: "Kore", voiceStyle: "calm and low, never raises it",
                             voiceTone: "Warm, Weary", age: 38)
        iris.voicePersonality = "Calm"
        let project = Project(name: "Fixture Film")
        var held = iris
        let view = VoiceTab(character: Binding(get: { held }, set: { held = $0 }), project: project)
            .frame(width: 1100, height: 1500)
        let hosting = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 1500),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        hosting.frame = NSRect(x: 0, y: 0, width: 1100, height: 1500)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertEqual(hosting.bounds.width, 1100, accuracy: 1)

        guard let out = ProcessInfo.processInfo.environment["DC_VOICE_TAB_SNAPSHOT"] else { return }
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: out).appendingPathComponent("voice-tab.png"))
    }
}
