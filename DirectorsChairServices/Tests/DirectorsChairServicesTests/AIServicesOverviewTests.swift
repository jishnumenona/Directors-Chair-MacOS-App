// DC-0140: the rules the AI Services pane is laid out from.

import XCTest
@testable import DirectorsChairServices

final class AIServicesOverviewTests: XCTestCase {
    func testEveryTaskHasAnOnlineSideAndAllButVideoHaveALocalOne() {
        var local: [AIFunction] = []
        for function in AIFunction.allCases {
            let options = AIProviderCatalog.options(for: function)
            XCTAssertTrue(options.contains { !$0.runsOnThisMac }, "\(function.rawValue) has no online service")
            if options.contains(where: \.runsOnThisMac) { local.append(function) }
            XCTAssertFalse(function.purpose.isEmpty)
        }
        XCTAssertEqual(local, [.chat, .text, .image, .speech, .voiceReplies])
    }

    func testEveryLocalChoiceHasAnEngineAndNoOnlineChoiceDoes() {
        for function in AIFunction.allCases {
            for option in AIProviderCatalog.options(for: function) {
                let engine = AILocalEngine.engine(for: function, wireId: option.wireId)
                XCTAssertEqual(engine != nil, option.runsOnThisMac, "\(function.rawValue)/\(option.wireId)")
            }
        }
        XCTAssertEqual(AILocalEngine.engine(for: .image, wireId: "comfyui"), .comfyUI)
        XCTAssertEqual(AILocalEngine.engine(for: .image, wireId: "device"), .storyboard)
        XCTAssertEqual(AILocalEngine.engine(for: .chat, wireId: "device"), .localText)
        XCTAssertEqual(AILocalEngine.engine(for: .voiceReplies, wireId: "device"), .systemVoice)
        // The speech task's "google" is a server, whatever voice replies calls its engines.
        XCTAssertNil(AILocalEngine.engine(for: .speech, wireId: "google"))
        XCTAssertEqual(AILocalEngine.engine(for: .speech, wireId: "device"), .localVoice)
    }

    func testAnEngineKnowsWhichTasksUseIt() {
        let chosen: [AIFunction: String] = [.chat: "google", .text: "device", .image: "comfyui",
                                            .video: "google_veo", .speech: "google", .voiceReplies: "gemini"]
        let selection: (AIFunction) -> String = { chosen[$0] ?? "" }
        XCTAssertEqual(AILocalEngine.localText.functionsInUse(selection: selection), [.text])
        XCTAssertEqual(AILocalEngine.comfyUI.functionsInUse(selection: selection), [.image])
        XCTAssertEqual(AILocalEngine.storyboard.functionsInUse(selection: selection), [])
        XCTAssertEqual(AILocalEngine.systemVoice.functionsInUse(selection: selection), [])
    }

    func testALocalChoiceIsAvailableOnlyWhenItsEngineIsReady() {
        let options = AIProviderCatalog.options(for: .image)
        let comfy = options.first { $0.wireId == "comfyui" }!
        let device = options.first { $0.wireId == "device" }!
        let imagen = options.first { $0.wireId == "google_imagen" }!
        let none = AILocalReadiness(localText: false, storyboard: false, comfyUI: false)
        let comfyOnly = AILocalReadiness(localText: false, storyboard: false, comfyUI: true)
        XCTAssertFalse(none.isAvailable(comfy, for: .image, health: nil))
        XCTAssertTrue(comfyOnly.isAvailable(comfy, for: .image, health: nil))
        XCTAssertFalse(comfyOnly.isAvailable(device, for: .image, health: nil))
        // Online: unknown health does not block; a checked server decides.
        XCTAssertTrue(none.isAvailable(imagen, for: .image, health: nil))
        let down = AIProviderHealth(providers: ["google": false], checkedAt: Date())
        XCTAssertFalse(none.isAvailable(imagen, for: .image, health: down))
        // The system voice needs nothing.
        let voice = AIProviderCatalog.options(for: .voiceReplies).first { $0.wireId == "device" }!
        XCTAssertTrue(none.isAvailable(voice, for: .voiceReplies, health: down))
    }

    func testUseThisMacMovesOnlyWhatALocalEngineCanDoNow() {
        let nothing = AIServicePreset.thisMac.choices(readiness: .init(localText: false, storyboard: false, comfyUI: false))
        XCTAssertEqual(nothing, [.voiceReplies: "device"])

        let all = AIServicePreset.thisMac.choices(readiness: .init(localText: true, storyboard: true, comfyUI: true))
        XCTAssertEqual(all, [.voiceReplies: "device", .text: "device", .image: "comfyui"],
                       "your ComfyUI comes before the built-in picture model")
        XCTAssertNil(all[.chat], "the assistant is never moved to a model that cannot act")

        let builtIn = AIServicePreset.thisMac.choices(readiness: .init(localText: false, storyboard: true, comfyUI: false))
        XCTAssertEqual(builtIn[.image], "device")
        XCTAssertNil(builtIn[.text])
    }

    func testUseOnlineSendsEveryTaskToAServer() {
        let choices = AIServicePreset.cloud.choices(readiness: .init(localText: true, storyboard: true, comfyUI: true))
        XCTAssertEqual(Set(choices.keys), Set(AIFunction.allCases))
        for (function, wireId) in choices {
            let option = AIProviderCatalog.options(for: function).first { $0.wireId == wireId }
            XCTAssertEqual(option?.runsOnThisMac, false, function.rawValue)
        }
        XCTAssertEqual(choices[.image], "google_imagen")
    }

    func testMacFactsReadAsOneLineAndJudgeRoom() {
        let facts = MacFacts(chip: "Apple M3 Max", memoryBytes: 36 * 1_073_741_824,
                             freeDiskBytes: 10_000_000_000, isAppleSilicon: true)
        XCTAssertTrue(facts.summary.hasPrefix("Apple M3 Max · 36 GB memory · "))
        XCTAssertTrue(facts.summary.hasSuffix(" free"))
        XCTAssertTrue(facts.hasRoom(for: 4_620_000_000))
        XCTAssertFalse(facts.hasRoom(for: 9_000_000_000), "a download needs working room beyond its size")
        let here = MacFacts.current
        XCTAssertFalse(here.chip.isEmpty)
        XCTAssertGreaterThan(here.memoryBytes, 0)
    }
}
