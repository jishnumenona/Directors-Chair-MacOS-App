// DirectorsChair-DesktopTests/DialogueDeliveryTests.swift
//
// DC-0146: a delivery direction per dialogue line, written from the scene
// and used when the line is voiced.

import XCTest
@testable import DirectorsChair_Desktop
@testable import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class DialogueDeliveryTests: XCTestCase {

    private var projectVM: ProjectViewModel!
    private var tempDir: URL!
    private let asked = Box<TextGenerationRequest>()
    private let spoken = Box<SpeechGenerationRequest>()

    private final class Box<Item>: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [Item] = []
        func record(_ item: Item) { lock.lock(); items.append(item); lock.unlock() }
        var all: [Item] { lock.lock(); defer { lock.unlock() }; return items }
    }

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("dc-delivery-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        var mara = Character(name: "Mara")
        mara.voiceStyle = "calm and low"
        var project = Project(name: "Fixture Film")
        project.characters = [mara, Character(name: "Ilya")]
        project.sequences = [
            Sequence(name: "Act 1", scenes: [
                Scene(name: "Opening", description: "They must leave.", dialogues: [
                    Dialogue(uuid: "d1", character: "Mara", text: "Run. Now.", tags: ["urgent"], chronologyNumber: 1),
                    Dialogue(uuid: "d2", character: "Ilya", text: "Where?", delivery: "typed by hand", chronologyNumber: 2),
                ]),
                Scene(name: "Later", description: "Safe.", dialogues: [
                    Dialogue(uuid: "d3", character: "Mara", text: "We made it.", chronologyNumber: 1),
                ]),
            ]),
        ]
        projectVM = ProjectViewModel(project: project)
        projectVM.projectPath = tempDir.appendingPathComponent("project.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        projectVM = nil
        super.tearDown()
    }

    private func line(_ uuid: String) throws -> Dialogue {
        let at = try XCTUnwrap(DialogueVoicingBatch.locate(uuid: uuid, in: projectVM.project))
        return projectVM.project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue]
    }

    /// Answers every asked label with "direction for <label> in <scene>".
    private func writer(failingScene: String? = nil) -> DialogueDeliveryRunner.Write {
        let asked = self.asked
        return { request in
            asked.record(request)
            if let failingScene, request.prompt.contains("Scene: \(failingScene)") {
                throw AIClientError.invalidResponse("text service said no")
            }
            let scene = request.prompt.contains("Scene: Later") ? "Later" : "Opening"
            let labels = request.prompt.components(separatedBy: "for each of: ").last?
                .trimmingCharacters(in: CharacterSet(charactersIn: ". \n")).components(separatedBy: ", ") ?? []
            let pairs = labels.map { "\"\($0)\": \"direction for \($0) in \(scene)\"" }
            return "{" + pairs.joined(separator: ", ") + "}"
        }
    }

    // MARK: - The voicer

    func testADeliveryDirectionStandsInForTheTags() {
        let mara = DialogueVoicer.character(named: "Mara", in: projectVM.project)
        XCTAssertEqual(DialogueVoicer.emotion(for: mara, tags: ["urgent"], delivery: "low, breathless, clipped"),
                       "Say calm and low, low, breathless, clipped")
        XCTAssertEqual(DialogueVoicer.emotion(for: mara, tags: ["urgent"], delivery: "   "), "Say calm and low, urgent")
        XCTAssertEqual(DialogueVoicer.emotion(for: nil, tags: [], delivery: "flat and tired"), "Say flat and tired")
        let request = DialogueVoicer.request(text: "Run.", characterName: "Mara", tags: ["urgent"],
                                             delivery: "low, breathless", character: mara, provider: .google)
        XCTAssertEqual(request.emotion, "Say calm and low, low, breathless")
    }

    func testTheDirectionTravelsInTheProjectFile() throws {
        let saved = try JSONEncoder().encode(Dialogue(uuid: "x", character: "Mara", text: "Hi", delivery: "warm"))
        XCTAssertEqual(try JSONDecoder().decode(Dialogue.self, from: saved).delivery, "warm")
        let old = Data(#"{"uuid":"y","character":"Mara","text":"Hi"}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(Dialogue.self, from: old).delivery, "older files still open")
    }

    // MARK: - The runner

    func testEachSceneIsAskedOnceAndHandWrittenDirectionsAreKept() async throws {
        let outcome = await DialogueDeliveryRunner.direct(lines: ["d1", "d2", "d3"], in: projectVM,
                                                          provider: .google, write: writer())
        XCTAssertEqual(outcome, .init(written: 2, scenes: 2, firstError: nil))
        XCTAssertEqual(asked.all.count, 2, "one request per scene")
        XCTAssertEqual(try line("d1").delivery, "direction for L1 in Opening")
        XCTAssertEqual(try line("d2").delivery, "typed by hand")
        XCTAssertEqual(try line("d3").delivery, "direction for L1 in Later")
        XCTAssertTrue(asked.all[0].prompt.contains("ILYA: Where?"), "the other line is still context")
        XCTAssertFalse(asked.all[0].prompt.contains("] ILYA"), "but is not asked about")
    }

    func testReplacingRewritesEveryLineAskedFor() async throws {
        await DialogueDeliveryRunner.direct(lines: ["d2"], in: projectVM, provider: .google,
                                            replacing: true, write: writer())
        XCTAssertEqual(try line("d2").delivery, "direction for L1 in Opening")
        XCTAssertNil(try line("d1").delivery, "a line not asked for is left alone")
    }

    func testAFailedSceneIsReportedAndTheOthersAreStillDirected() async throws {
        let outcome = await DialogueDeliveryRunner.direct(lines: ["d1", "d3"], in: projectVM, provider: .google,
                                                          write: writer(failingScene: "Opening"))
        XCTAssertEqual(outcome.written, 1)
        XCTAssertNotNil(outcome.firstError)
        XCTAssertNil(try line("d1").delivery)
        XCTAssertEqual(try line("d3").delivery, "direction for L1 in Later")
    }

    func testNothingIsAskedWhenEveryLineAlreadyHasADirection() async {
        let outcome = await DialogueDeliveryRunner.direct(lines: ["d2"], in: projectVM, provider: .google, write: writer())
        XCTAssertEqual(outcome, .init())
        XCTAssertTrue(asked.all.isEmpty)
    }

    // MARK: - Voice all dialogue

    func testTheBatchDirectsFirstAndVoicesWithTheDirections() async throws {
        let batch = DialogueVoicingBatch()
        let plan = DialogueVoicingPlan.timeline(in: projectVM.project, onlyUnvoiced: true)
        let spoken = self.spoken
        let summary = await batch.run(plan: plan, projectViewModel: projectVM, provider: .google,
                                      direction: (provider: .google, write: writer())) { request in
            spoken.record(request)
            return Data("RIFF".utf8)
        }
        XCTAssertEqual(summary.generated, 3)
        XCTAssertEqual(summary.directed, 2)
        XCTAssertNil(summary.directionProblem)
        XCTAssertEqual(spoken.all.map(\.emotion), [
            "Say calm and low, direction for L1 in Opening",
            "Say typed by hand",
            "Say calm and low, direction for L1 in Later",
        ])
    }

    func testAFailedDirectionDoesNotStopTheVoicing() async throws {
        let batch = DialogueVoicingBatch()
        let plan = DialogueVoicingPlan.timeline(in: projectVM.project, onlyUnvoiced: true)
        let spoken = self.spoken
        let summary = await batch.run(plan: plan, projectViewModel: projectVM, provider: .google,
                                      direction: (provider: .google, write: { _ in
                                          throw AIClientError.invalidResponse("offline")
                                      })) { request in
            spoken.record(request)
            return Data("RIFF".utf8)
        }
        XCTAssertEqual(summary.generated, 3)
        XCTAssertEqual(summary.directed, 0)
        XCTAssertNotNil(summary.directionProblem)
        XCTAssertEqual(spoken.all.first?.emotion, "Say calm and low, urgent", "voiced from the tags")
    }

    func testScreenplayMarksAreNotSentAsHowALineSounds() {
        XCTAssertEqual(DialogueVoicer.emotion(for: nil, tags: ["O.S.", "beat", "urgent", "V.O.", "CONT'D"]), "Say urgent")
        XCTAssertNil(DialogueVoicer.emotion(for: nil, tags: ["O.S."]))
    }
}
