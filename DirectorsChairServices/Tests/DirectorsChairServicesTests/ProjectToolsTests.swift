// DC-0172: the project itself as agent tools.

import DirectorsChairCore
import XCTest
@testable import DirectorsChairServices

@MainActor
final class ProjectToolsTests: XCTestCase {

    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-project-tools-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder.appendingPathComponent("assets/audio/dialogues"), withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func fixture() -> Project {
        var project = Project(name: "Fixture", basePath: "/kept/in/memory")
        project.characters = [Character(characterId: "c-mara", name: "Mara", gender: "female", voice: "Kore", age: 34),
                              Character(characterId: "c-ilya", name: "Ilya", gender: "neutral", age: 61)]
        project.locations = [Location(name: "The Jetty")]
        var shot = Shot(uuid: "sh1", shotId: 1, description: "Mara at the rail.")
        shot.linkedDialogueIds = ["d1"]
        project.sequences = [
            Sequence(uuid: "q1", name: "Act 1", scenes: [
                Scene(uuid: "s1", name: "Opening", description: "Rain.", dialogues: [
                    Dialogue(uuid: "d1", character: "Mara", text: "Run.", chronologyNumber: 1),
                    Dialogue(uuid: "d2", character: "Ilya", text: "Where, exactly?", chronologyNumber: 3)
                ], actions: [Action(uuid: "a1", description: "She runs.", chronologyNumber: 2)], shots: [shot], location: "INT. JETTY - NIGHT")
            ]),
            Sequence(uuid: "q2", name: "Act 2", scenes: [Scene(uuid: "s2", name: "Later", description: "d")])
        ]
        return project
    }

    private func host(_ bridge: FakeBridge) -> EditorToolHost {
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        host.sound = bridge
        return host
    }

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue = .object([:])) async throws -> EditValue {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw SoundDesk.Problem(outcome.text) }
        return try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8))
    }

    private func refusal(_ host: EditorToolHost, _ tool: String, _ args: EditValue) async -> String {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        XCTAssertTrue(outcome.isError, "\(tool) should have refused: \(outcome.text)")
        return outcome.text
    }

    func testTheCatalogueIsOfferedAndTheProjectRoundTrips() throws {
        XCTAssertEqual(ProjectTools.ids.count, ProjectTools.specs.count, "no id is used twice")
        XCTAssertTrue(ProjectTools.ids.isSubset(of: Set(EditorToolHost.hostSpecs.map(\.id))))
        XCTAssertEqual(ProjectTools.specs.filter(\.readOnly).map(\.id).sorted(),
                       ["assistant_tools", "project_check", "project_get", "project_list", "project_overview", "project_timing"])
        XCTAssertEqual(Set(ProjectTools.kinds.map(\.name)).count, ProjectTools.kinds.count)
        // The stored form reads back as the same project: nothing is lost by going through it.
        let project = fixture()
        let back = try ProjectTools.project(from: ProjectTools.tree(of: project), keeping: project, tool: "test")
        XCTAssertEqual(back, project)
        XCTAssertEqual(back.basePath, "/kept/in/memory", "what is not stored in the file is kept")
    }

    func testAnAgentReadsTheProject() async throws {
        let bridge = FakeBridge(project: fixture(), folder: folder)     // the host holds its bridge weakly
        let host = host(bridge)
        let overview = try await call(host, "project_overview")
        XCTAssertEqual(overview["project"]?.stringValue, "Fixture")
        XCTAssertEqual(overview["folder"]?.stringValue, folder.standardizedFileURL.path, "which copy of the project is open")
        XCTAssertEqual(overview["counts"]?["lines"]?.intValue, 2)
        XCTAssertEqual(overview["sequences"]?.arrayValue?.first?["scenes"]?.arrayValue?.first?["id"]?.stringValue, "s1")
        XCTAssertEqual(overview["characters"]?.arrayValue?.map { $0["name"]?.stringValue }, ["Mara", "Ilya"])

        let lines = try await call(host, "project_list", ["kind": "dialogue", "scene": "Opening"])
        XCTAssertEqual(lines["items"]?.arrayValue?.map { $0["id"]?.stringValue }, ["d1", "d2"])
        XCTAssertEqual(lines["items"]?.arrayValue?.first?["scene"]?.stringValue, "Opening")
        let actTwo = try await call(host, "project_list", ["kind": "scene", "sequence": "Act 2"])
        XCTAssertEqual(actTwo["total"]?.intValue, 1)

        let mara = try await call(host, "project_get", ["kind": "character", "id": "mara"])
        XCTAssertEqual(mara["character_id"]?.stringValue, "c-mara", "an item is found by its name when the name is unique")
        XCTAssertEqual(mara["age"]?.intValue, 34)
        let scene = try await call(host, "project_get", ["kind": "scene", "id": "s1"])
        XCTAssertEqual(scene["dialogues"]?.stringValue?.hasPrefix("2 "), true, "what is inside comes as a count")
        let whole = try await call(host, "project_get", ["kind": "scene", "id": "s1", "full": true])
        XCTAssertEqual(whole["dialogues"]?.arrayValue?.count, 2)
        let own = try await call(host, "project_get", ["kind": "project"])
        XCTAssertEqual(own["name"]?.stringValue, "Fixture")
        XCTAssertNil(own["characters"], "the project's own fields, not its lists")
        let byNumber = try await call(host, "project_get", ["kind": "shot", "id": "1"])
        XCTAssertEqual(byNumber["uuid"]?.stringValue, "sh1", "a shot is also found by its number")

        _ = await refusal(host, "project_get", ["kind": "character", "id": "nobody"])
        let unknown = await refusal(host, "project_list", ["kind": "spaceship"])
        XCTAssertTrue(unknown.contains("character"), "the refusal lists the kinds there are")
        let nothingOpen = EditorToolHost(session: EditSession(projectFolder: folder))
        let closed = await nothingOpen.call("project_overview", arguments: .object([:]), actor: "test")
        XCTAssertTrue(closed.isError)
    }

    func testAnAgentChangesAndCreates() async throws {
        let bridge = FakeBridge(project: fixture(), folder: folder)
        let host = host(bridge)

        // Fields are merged: what is left out is untouched, null clears.
        _ = try await call(host, "project_put", ["kind": "character", "id": "c-ilya",
                                                 "value": ["gender": "male", "hair_color": "grey", "voice": .null]])
        XCTAssertEqual(bridge.project?.characters[1].gender, "male")
        XCTAssertEqual(bridge.project?.characters[1].hairColor, "grey")
        XCTAssertEqual(bridge.project?.characters[1].age, 61, "a field left out is untouched")
        XCTAssertNil(bridge.project?.characters[1].voice)

        // A new line goes at the end of its scene, after the action too.
        let made = try await call(host, "project_put", ["kind": "dialogue", "scene": "s1",
                                                        "value": ["character": "Mara", "text": "The far shore.", "delivery": "flat, certain"]])
        let id = try XCTUnwrap(made["results"]?.arrayValue?.first?["id"]?.stringValue)
        let line = try XCTUnwrap(bridge.project?.sequences[0].scenes[0].dialogues.first { $0.uuid == id })
        XCTAssertEqual(line.chronologyNumber, 4)
        XCTAssertEqual(line.delivery, "flat, certain")

        // Several at once, in order: a scene, then a shot in it with the next shot number.
        let batch = try await call(host, "project_put", ["items": [
            ["kind": "location", "value": ["name": "Houseboat", "description": "Low ceiling, one lamp."]],
            ["kind": "scene", "sequence": "Act 2", "index": 0, "value": ["uuid": "s3", "name": "The Table", "location": "Houseboat", "time_of_day": "Night"]],
            ["kind": "shot", "scene": "s3", "value": ["description": "Wide: the table.", "shot_type": "Wide Shot", "characters": ["Mara"], "duration": 6]]
        ]])
        XCTAssertEqual(batch["results"]?.arrayValue?.count, 3)
        XCTAssertEqual(bridge.project?.sequences[1].scenes.map(\.name), ["The Table", "Later"])
        XCTAssertEqual(bridge.project?.sequences[1].scenes[0].shots.first?.shotId, 2, "the next shot number in the project")
        XCTAssertEqual(bridge.project?.sequences[1].scenes[0].shots.first?.characters, ["Mara"])
        XCTAssertEqual(bridge.project?.locations.map(\.name), ["The Jetty", "Houseboat"])

        // The project's own fields.
        _ = try await call(host, "project_put", ["kind": "project", "value": ["genre": "Science fiction", "reading_speed_wpm": 130]])
        XCTAssertEqual(bridge.project?.genre, "Science fiction")
        XCTAssertEqual(bridge.project?.readingSpeedWPM, 130)
        XCTAssertEqual(bridge.project?.basePath, "/kept/in/memory")

        // Refusals change nothing.
        let before = bridge.project
        let wrongType = await refusal(host, "project_put", ["kind": "character", "id": "c-mara", "value": ["age": "old"]])
        XCTAssertTrue(wrongType.contains("age"), wrongType)
        let unknownField = await refusal(host, "project_put", ["kind": "character", "id": "c-mara", "value": ["hair_colour": "red"]])
        XCTAssertTrue(unknownField.contains("“hair_colour” is not a field"), unknownField)
        _ = await refusal(host, "project_put", ["kind": "project", "value": ["characters": []]])
        _ = await refusal(host, "project_put", ["kind": "dialogue", "value": ["text": "Nowhere to put it."]])
        _ = await refusal(host, "project_put", ["kind": "scene", "value": ["uuid": "s1", "name": "A second s1"], "sequence": "Act 1"])
        let half = await refusal(host, "project_put", ["items": [
            ["kind": "prop", "value": ["name": "Lamp"]],
            ["kind": "dialogue", "scene": "no such scene", "value": ["text": "x"]]
        ]])
        XCTAssertTrue(half.contains("change 2 of 2"), half)
        XCTAssertEqual(bridge.project, before, "all or none")
    }

    func testAnAgentMovesDeletesAndSaves() async throws {
        let bridge = FakeBridge(project: fixture(), folder: folder)
        let host = host(bridge)
        _ = try await call(host, "project_move", ["kind": "dialogue", "id": "d2", "index": 0])
        XCTAssertEqual(bridge.project?.sequences[0].scenes[0].dialogues.map(\.uuid), ["d2", "d1"])
        _ = try await call(host, "project_move", ["kind": "shot", "id": "sh1", "scene": "Later"])
        XCTAssertEqual(bridge.project?.sequences[1].scenes[0].shots.map(\.uuid), ["sh1"])
        XCTAssertEqual(bridge.project?.sequences[0].scenes[0].shots.count, 0)
        _ = try await call(host, "project_move", ["kind": "scene", "id": "s1", "sequence": "Act 2", "index": 0])
        XCTAssertEqual(bridge.project?.sequences.map { $0.scenes.map(\.uuid) }, [[], ["s1", "s2"]])

        let gone = try await call(host, "project_delete", ["kind": "action", "id": "a1"])
        XCTAssertEqual(gone["was"]?.stringValue, "She runs.")
        XCTAssertEqual(bridge.project?.sequences[1].scenes[0].actions.count, 0)
        _ = await refusal(host, "project_delete", ["kind": "action", "id": "a1"])

        _ = try await call(host, "project_save")
        XCTAssertEqual(bridge.saves, 1)
    }

    func testTheCheckNamesWhatWouldSpoilPicturesSoundAndTiming() async throws {
        var project = fixture()
        project.sequences[0].scenes[0].shots.append(Shot(uuid: "sh2", shotId: 2, description: "Somebody unnamed."))
        let bridge = FakeBridge(project: project, folder: folder)
        let host = host(bridge)
        let check = try await call(host, "project_check")
        let problems = (check["items"]?.arrayValue ?? []).map { "\($0["about"]?.stringValue ?? ""): \($0["where"]?.stringValue ?? ""): \($0["problem"]?.stringValue ?? "")" }
        func has(_ text: String) -> Bool { problems.contains { $0.contains(text) } }
        XCTAssertTrue(has("scene: Opening: location “INT. JETTY - NIGHT” matches no location's name"), problems.joined(separator: "\n"))
        XCTAssertTrue(has("character: Ilya: gender is “neutral”"))
        XCTAssertTrue(has("character: Ilya: no voice chosen"))
        XCTAssertTrue(has("character: Mara: no reference picture"))
        XCTAssertTrue(has("location: The Jetty: no picture"))
        XCTAssertTrue(has("Mara: “Run.”: no emotion"))
        XCTAssertTrue(has("Mara: “Run.”: not voiced"))
        XCTAssertTrue(has("shot 2: linked to no line or action"))
        XCTAssertTrue(has("shot 1: lists nobody in characters"))
        XCTAssertTrue(has("shot 1: no picture"))
        XCTAssertTrue(has("scene: Later: no shots"))
        XCTAssertFalse(has("shot 1: linked to no line"))
        XCTAssertGreaterThan(check["findings"]?.intValue ?? 0, 10)
        let one = try await call(host, "project_check", ["scene": "Later"])
        XCTAssertEqual(one["items"]?.arrayValue?.allSatisfy { $0["where"]?.stringValue?.hasPrefix("Later") ?? false }, true)
    }

    func testTimingIsReportedByTheOneClock() async throws {
        var project = fixture()
        let samples = (0..<Int(4 * 24_000)).map { sin(Float($0) * 0.05) * 0.4 }
        try LocalVoiceSound.wav(samples: samples, sampleRate: 24_000).write(to: folder.appendingPathComponent("assets/audio/dialogues/d1.wav"))
        project.sequences[0].scenes[0].dialogues[0].audioFilePath = "assets/audio/dialogues/d1.wav"
        let bridge = FakeBridge(project: project, folder: folder)
        let host = host(bridge)

        let film = try await call(host, "project_timing")
        let opening = try XCTUnwrap(film["scenes"]?.arrayValue?.first)
        XCTAssertEqual(opening["linesByTake"]?.intValue, 1)
        XCTAssertEqual(opening["linesByWords"]?.intValue, 1)
        // The take and its breath, the shortest action, then two words and a question mark.
        let second = FilmClock.spokenSeconds(of: "Where, exactly?", wpm: FilmClock.standardWPM)
        XCTAssertEqual(opening["seconds"]?.doubleValue ?? 0, 4 + FilmClock.takeTail + FilmClock.standardActionSeconds + second, accuracy: 0.02)

        let scene = try await call(host, "project_timing", ["scene": "Opening"])
        let items = try XCTUnwrap(scene["items"]?.arrayValue)
        XCTAssertEqual(items.map { $0["kind"]?.stringValue }, ["dialogue", "action", "dialogue"], "in story order")
        XCTAssertEqual(items[0]["by"]?.stringValue, "take")
        XCTAssertEqual(items[0]["takeSeconds"]?.doubleValue ?? 0, 4, accuracy: 0.01)
        XCTAssertEqual(items[1]["start"]?.doubleValue ?? 0, 4 + FilmClock.takeTail, accuracy: 0.02)
        let shot = try XCTUnwrap(scene["shots"]?.arrayValue?.first)
        XCTAssertEqual(shot["start"]?.doubleValue ?? -1, 0, accuracy: 0.01, "the shot is on screen with the line it is linked to")
        XCTAssertEqual(shot["seconds"]?.doubleValue ?? 0, 4 + FilmClock.takeTail, accuracy: 0.02)
        _ = await refusal(host, "project_timing", ["scene": "nowhere"])
    }

    func testShotPicturesAreMadeForTheShotsThatHaveNone() async throws {
        var project = fixture()
        project.sequences[0].scenes[0].shots.append(Shot(uuid: "sh2", shotId: 2, description: "The far shore."))
        project.sequences[1].scenes[0].shots = [Shot(uuid: "sh3", shotId: 3, description: "Later.")]
        let bridge = FakeBridge(project: project, folder: folder)
        let host = host(bridge)

        let scene = try await call(host, "project_shot_pictures", ["scene": "Opening", "limit": 1])
        XCTAssertEqual(bridge.pictured, ["sh1"], "in shot order, no more than the limit")
        XCTAssertEqual(scene["remaining"]?.intValue, 1)
        XCTAssertEqual(scene["made"]?.arrayValue?.first?["picture"]?.stringValue, "assets/shots/sh1/latest.png")
        XCTAssertEqual(bridge.project?.sequences[0].scenes[0].shots[0].previewImage, "assets/shots/sh1/latest.png")

        // The picture's file is not on disk here, so it still counts as missing; a shot by number.
        bridge.pictured = []
        _ = try await call(host, "project_shot_pictures", ["shots": [3]])
        XCTAssertEqual(bridge.pictured, ["sh3"])

        // A failure is reported for its shot and the others go on.
        bridge.pictureProblem = "The picture model is not downloaded."
        let failed = try await call(host, "project_shot_pictures", ["scene": "Opening"])
        XCTAssertEqual(failed["made"]?.arrayValue?.count, 0)
        XCTAssertEqual(failed["failed"]?.arrayValue?.count, 2)
        XCTAssertEqual(failed["failed"]?.arrayValue?.first?["problem"]?.stringValue, "The picture model is not downloaded.")
        _ = await refusal(host, "project_shot_pictures", ["scene": "nowhere"])
    }

    // DC-0174: the reference pictures a project lacks, made in the order they depend on each other.
    func testReferencePicturesAreListedAndMadeInOrder() async throws {
        let bridge = FakeBridge(project: fixture(), folder: folder)
        bridge.wanted = [ReferencePictureJob(kind: "character", owner: "c1", name: "Iris"),
                         ReferencePictureJob(kind: "location", owner: "l1", item: "primary", name: "Clinic: primary"),
                         ReferencePictureJob(kind: "costume", owner: "c1", item: "k1", name: "Iris: Audit Whites"),
                         ReferencePictureJob(kind: "prop", owner: "p1", name: "Broken"),
                         ReferencePictureJob(kind: "angle", owner: "l1", item: "a1", name: "Clinic: From the door")]
        bridge.everyReference = bridge.wanted + [ReferencePictureJob(kind: "character", owner: "c2", name: "Teo")]
        let host = host(bridge)

        let listed = try await call(host, "project_reference_pictures", ["list": true])
        XCTAssertEqual(listed["count"]?.intValue, 5)
        XCTAssertEqual(listed["wanted"]?.arrayValue?.first?["of"]?.stringValue, "Iris")
        XCTAssertTrue(bridge.referencesMade.isEmpty, "list makes nothing")

        let first = try await call(host, "project_reference_pictures", ["limit": 2])
        XCTAssertEqual(bridge.referencesMade.map(\.kind), ["character", "location"], "in the order given, no more than the limit")
        XCTAssertEqual(first["remaining"]?.intValue, 3)
        XCTAssertEqual(first["made"]?.arrayValue?.first?["picture"]?.stringValue, "assets/character/Iris.png")

        // A character's name covers their costumes; one that fails is reported and the rest go on.
        let iris = try await call(host, "project_reference_pictures", ["names": ["iris"]])
        XCTAssertEqual(iris["made"]?.arrayValue?.first?["of"]?.stringValue, "Iris: Audit Whites")
        let rest = try await call(host, "project_reference_pictures", [:])
        XCTAssertEqual(rest["failed"]?.arrayValue?.first?["problem"]?.stringValue, "Make the character's picture first.")
        XCTAssertEqual(rest["made"]?.arrayValue?.first?["kind"]?.stringValue, "angle")

        // One that fails does not use up the limit: the picture after it is still made.
        bridge.wanted = [ReferencePictureJob(kind: "prop", owner: "p1", name: "Broken"),
                         ReferencePictureJob(kind: "prop", owner: "p2", name: "Lamp")]
        let past = try await call(host, "project_reference_pictures", ["limit": 1])
        XCTAssertEqual(past["made"]?.arrayValue?.first?["of"]?.stringValue, "Lamp")
        XCTAssertEqual(past["failed"]?.arrayValue?.count, 1)
        XCTAssertEqual(past["remaining"]?.intValue, 0)

        // Making pictures again has to say which.
        _ = await refusal(host, "project_reference_pictures", ["regenerate": true])
        _ = await refusal(host, "project_reference_pictures", ["kinds": ["poster"]])
        bridge.referencesMade = []
        _ = try await call(host, "project_reference_pictures", ["regenerate": true, "kinds": ["character"]])
        XCTAssertEqual(bridge.referencesMade.map(\.name), ["Iris", "Teo"])
    }

    func testTheAssistantsToolsCanBeListedAndRun() async throws {
        let bridge = FakeBridge(project: fixture(), folder: folder)
        let host = host(bridge)
        let tools = try await call(host, "assistant_tools")
        XCTAssertEqual(tools["tools"]?.arrayValue?.first?["name"]?.stringValue, "generate_character_images")
        XCTAssertEqual(tools["tools"]?.arrayValue?.first?["does"]?.stringValue, "spends")

        let ran = try await call(host, "assistant_run", ["tool": "generate_character_images", "arguments": ["character": "Mara"]])
        XCTAssertEqual(ran["result"]?["status"]?.stringValue, "applied")
        XCTAssertEqual(bridge.ran.first?.tool, "generate_character_images")
        XCTAssertEqual(bridge.ran.first?.arguments.contains("Mara"), true)

        let unknown = await refusal(host, "assistant_run", ["tool": "make_coffee"])
        XCTAssertTrue(unknown.contains("assistant_tools"))
        let refused = await refusal(host, "assistant_run", ["tool": "generate_character_images", "arguments": ["character": "Nobody"]])
        XCTAssertTrue(refused.contains("no character named Nobody"), refused)
    }
}
