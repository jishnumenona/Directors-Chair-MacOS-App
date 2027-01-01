// DC-0199: the tool that puts a sound on the take a line plays, as an agent
// calls it. A film of the test's own in a folder of its own; the effects
// are the real ones.

import DirectorsChairCore
import XCTest
@testable import DirectorsChairServices

@MainActor
final class SoundLineEffectsToolTests: XCTestCase {

    private var folder: URL!

    override func setUp() {
        folder = VoiceFX.temporaryFolder()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func film() -> Project {
        var project = Project(name: "Film")
        project.characters = [Character(name: "Teo", gender: "male")]
        let lines = [
            Dialogue(uuid: "t1", character: "Teo", text: "I am coming.", chronologyNumber: 1),
            Dialogue(uuid: "t2", character: "Teo", text: "Wait for me by the gate.", chronologyNumber: 2),
        ]
        project.sequences = [Sequence(name: "A", scenes: [Scene(name: "One", description: "", dialogues: lines)])]
        return project
    }

    private func voice(_ uuid: String, in project: inout Project, seed: UInt64) throws {
        let path = "\(SoundDesk.takeFolder)/\(uuid).wav"
        let url = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try VoiceFX.write([VoiceFX.voiceLike(seconds: 2, sampleRate: 24_000, seed: seed)], sampleRate: 24_000, to: url)
        try SoundDesk.setTake(path, line: uuid, in: &project)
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

    private func refused(_ host: EditorToolHost, _ args: EditValue, saying said: String,
                         file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await call(host, "sound_line_effects", args)
            XCTFail("should have been refused: \(said)", file: file, line: line)
        } catch {
            let message = (error as? SoundDesk.Problem)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(said), message, file: file, line: line)
        }
    }

    func testAnAgentPutsASoundOnALinesTakeChangesItAndTakesItOff() async throws {
        var project = film()
        try voice("t1", in: &project, seed: 21)
        let path = "assets/audio/dialogues/t1.wav"
        let voiced = try Data(contentsOf: folder.appendingPathComponent(path))
        let maker = TakeMaker(service: "google", model: "Gemini 3.8 Flash TTS", modelId: OnlineVoiceModel.flash, voice: "Kore",
                              online: true, made: "2026-12-30T10:00:00Z")
        TakeMakers.remember(maker, for: voiced)
        TakeMakers.record(soundAt: path, line: "t1", projectFolder: folder)
        let bridge = FakeBridge(project: project, folder: folder)
        let host = host(bridge)

        // What is refused changes nothing.
        await refused(host, ["line": "zzz"], saying: "no line has the id zzz")
        await refused(host, ["line": "t2"], saying: "This line has no take to put a sound on. Nothing was changed.")
        await refused(host, ["line": "t1", "sound": "As recorded"], saying: "This take has no sound on it to take off. Nothing was changed.")
        await refused(host, ["line": "t1", "sound": "Stadium"], saying: "there is no sound called \"Stadium\"")
        await refused(host, ["line": "t1", "settings": ["reverb": ["on": true]]], saying: "reverb")
        XCTAssertEqual(bridge.changed, [])
        XCTAssertTrue(SoundTakes.book(line: "t1", projectFolder: folder).takes.isEmpty)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(path)), voiced)

        // A one-click sound.
        let hall = try await call(host, "sound_line_effects", ["line": "t1", "sound": "Large hall"])
        XCTAssertEqual(hall["ok"]?.boolValue, true)
        XCTAssertEqual([hall["path"]?.stringValue, hall["take"]?.stringValue, hall["madeFrom"]?.stringValue, hall["kept"]?.stringValue,
                        hall["sound"]?.stringValue],
                       [path, "take-2", "take-1", "take-1", "Large hall"])
        let rings = try XCTUnwrap(hall["ringsOnSeconds"]?.doubleValue)
        XCTAssertGreaterThan(rings, 1)
        XCTAssertEqual(hall["seconds"]?.doubleValue ?? 0, 2 + rings, accuracy: 0.05)
        XCTAssertEqual(hall["loudness"]?.doubleValue ?? 0, -16, accuracy: 1)
        XCTAssertTrue(hall["madeBy"]?.stringValue?.hasPrefix("Made by Gemini 3.8 Flash TTS (Google, online), voice Kore, on ") ?? false)
        XCTAssertTrue(hall["madeBy"]?.stringValue?.hasSuffix(", with the sound “Large hall” on it.") ?? false)
        XCTAssertTrue(hall["note"]?.stringValue?.hasPrefix("“Large hall” is on this line's take now (") ?? false)
        XCTAssertTrue(hall["note"]?.stringValue?.hasSuffix("The take as it was is kept as take-1: call this again with As recorded, or sound_take_use, to put it back. Nobody has listened to it in the film yet.") ?? false)
        XCTAssertEqual(bridge.changed, [path])
        XCTAssertNotEqual(try Data(contentsOf: folder.appendingPathComponent(path)), voiced)

        // Settings of the agent's own, on the take as it was: not on top of the hall.
        let echo = try await call(host, "sound_line_effects",
                                  ["line": "t1", "sound": "Clean voice", "settings": ["echo": ["on": true, "timeSeconds": 0.4], "name": "Canyon"]])
        XCTAssertEqual([echo["take"]?.stringValue, echo["madeFrom"]?.stringValue, echo["sound"]?.stringValue], ["take-3", "take-1", "Canyon"])

        // The line's takes say what each is.
        let takes = try await call(host, "sound_takes_list", ["line": "t1"])
        let list = try XCTUnwrap(takes["takes"]?.arrayValue)
        XCTAssertEqual(list.map { $0["kind"]?.stringValue }, ["voiced", "shaped", "shaped"])
        XCTAssertEqual(list.map { $0["sound"]?.stringValue }, [nil, "Large hall", "Canyon"])
        XCTAssertEqual(list.map { $0["madeFrom"]?.stringValue }, [nil, "take-1", "take-1"])
        XCTAssertEqual(list.map { $0["maker"]?["model"]?.stringValue }, Array(repeating: "Gemini 3.8 Flash TTS", count: 3))
        XCTAssertEqual(takes["inUse"]?.stringValue, "take-3")
        XCTAssertTrue(takes["inUseMadeBy"]?.stringValue?.hasSuffix("with the sound “Canyon” on it.") ?? false)
        let rows = try await call(host, "sound_lines_list")
        XCTAssertTrue(rows["lines"]?.arrayValue?.first?["madeBy"]?.stringValue?.contains("with the sound “Canyon” on it") ?? false)

        // Taken off again: the take as it was, byte for byte.
        let off = try await call(host, "sound_line_effects", ["line": "t1", "sound": "As recorded"])
        XCTAssertEqual([off["take"]?.stringValue, off["sound"]?.stringValue], ["take-1", "As recorded"])
        XCTAssertNil(off["madeFrom"])
        XCTAssertEqual(off["note"]?.stringValue,
                       "The sound was taken off: the line plays the take as it was (take-1). The shaped takes stay among its takes. Nobody has listened to it in the film yet.")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(path)), voiced)
        XCTAssertEqual(SoundTakes.book(line: "t1", projectFolder: folder).takes.count, 3)
    }

    // DC-0202: what a sitting at the recording screen leaves with the line.
    func testTakesLeftOverFromASittingAreKeptWithTheLineAndAnAgentSeesThem() async throws {
        var project = film()
        try voice("t1", in: &project, seed: 5)
        let bridge = FakeBridge(project: project, folder: folder)
        let host = host(bridge)
        let path = "\(SoundDesk.takeFolder)/t1.wav"
        let film = try Data(contentsOf: folder.appendingPathComponent(path))
        let outside = VoiceFX.temporaryFolder()
        defer { try? FileManager.default.removeItem(at: outside) }
        let first = try VoiceFX.write([VoiceFX.voiceLike(seconds: 1, sampleRate: 48_000, seed: 8)], sampleRate: 48_000,
                                      to: outside.appendingPathComponent("take-1.wav"))
        let second = try VoiceFX.write([VoiceFX.voiceLike(seconds: 1, sampleRate: 48_000, seed: 9)], sampleRate: 48_000,
                                       to: outside.appendingPathComponent("take-2.wav"))

        let settled = try LineSoundRun.settle(.init(keep: [.init(file: first, microphone: "Studio Microphone"),
                                                           .init(file: second, microphone: "Studio Microphone")]),
                                              line: "t1", bridge: bridge)
        XCTAssertEqual(settled.kept.map(\.id), ["take-2", "take-3"])
        XCTAssertEqual(settled.removed, [])
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(path)), film, "the film plays what it played")
        XCTAssertEqual(bridge.changed, [], "so nothing is told to play the line again")

        var takes = try await call(host, "sound_takes_list", ["line": "t1"])
        var list = try XCTUnwrap(takes["takes"]?.arrayValue)
        XCTAssertEqual(list.map { $0["kind"]?.stringValue }, ["voiced", "recorded", "recorded"])
        XCTAssertEqual(list.map { $0["spare"]?.boolValue }, [nil, true, true])
        XCTAssertEqual(takes["inUse"]?.stringValue, "take-1")

        // An agent makes one of them the take in use: it is no spare any more.
        _ = try await call(host, "sound_take_use", ["line": "t1", "take": "take-2"])
        takes = try await call(host, "sound_takes_list", ["line": "t1"])
        list = try XCTUnwrap(takes["takes"]?.arrayValue)
        XCTAssertEqual(list.map { $0["spare"]?.boolValue }, [nil, nil, true])
        XCTAssertEqual(takes["inUse"]?.stringValue, "take-2")

        // At the next sitting the other is rejected. Only a spare can be let go.
        let again = try LineSoundRun.settle(.init(remove: ["take-1", "take-2", "take-3"]), line: "t1", bridge: bridge)
        XCTAssertEqual(again.removed, ["take-3"])
        XCTAssertEqual(SoundTakes.book(line: "t1", projectFolder: folder).takes.map(\.id), ["take-1", "take-2"])

        XCTAssertThrowsError(try LineSoundRun.settle(.init(remove: ["take-1"]), line: "nobody", bridge: bridge))
    }

    func testOneSoundOnManyLinesKeepsEveryTakeAndSaysWhatBecameOfEach() async throws {
        var project = film()
        try voice("t1", in: &project, seed: 5)
        try voice("t2", in: &project, seed: 6)
        project.sequences[0].scenes[0].dialogues.append(Dialogue(uuid: "t3", character: "Teo", text: "Not yet.", chronologyNumber: 3))
        let bridge = FakeBridge(project: project, folder: folder)
        let before = try ["t1", "t2"].map { try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/\($0).wav")) }

        var heard: [[Int]] = []
        let first = await LineSoundRun.shape(lines: ["t1", "t2", "t3", "zzz"], sound: .warmNarrator, bridge: bridge) { heard.append([$0, $1]) }
        XCTAssertEqual(first.changed, ["t1", "t2"])
        XCTAssertEqual(first.already, [])
        XCTAssertEqual(first.failed, [.init(line: "t3", why: "This line has no take to put a sound on."),
                                      .init(line: "zzz", why: "There is no line with the id “zzz”.")])
        XCTAssertEqual(first.notReached, 0)
        XCTAssertEqual(heard, [[1, 4], [2, 4], [3, 4], [4, 4]])
        XCTAssertEqual(bridge.changed, ["assets/audio/dialogues/t1.wav", "assets/audio/dialogues/t2.wav"])
        for uuid in ["t1", "t2"] {
            let book = SoundTakes.book(line: uuid, projectFolder: folder)
            XCTAssertEqual(book.takes.map(\.kind), ["voiced", "shaped"], uuid)
            XCTAssertEqual(book.takes.last?.sound, .warmNarrator, uuid)
        }

        // The same sound again makes no second copy.
        let again = await LineSoundRun.shape(lines: ["t1", "t2"], sound: .warmNarrator, bridge: bridge)
        XCTAssertEqual([again.changed, again.already], [[], ["t1", "t2"]])
        XCTAssertEqual(SoundTakes.book(line: "t1", projectFolder: folder).takes.count, 2)

        // Stopped after the first line.
        var asked = 0
        let stopped = await LineSoundRun.shape(lines: ["t1", "t2"], sound: .largeHall, bridge: bridge, goOn: { asked += 1; return asked == 1 })
        XCTAssertEqual([stopped.changed, stopped.already], [["t1"], []])
        XCTAssertEqual(stopped.notReached, 1)

        // Taken off every line: each plays its take as it was, byte for byte.
        let off = await LineSoundRun.shape(lines: ["t1", "t2"], sound: .asRecorded, bridge: bridge)
        XCTAssertEqual(off.changed, ["t1", "t2"])
        let after = try ["t1", "t2"].map { try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/\($0).wav")) }
        XCTAssertEqual(after, before)
        let nothing = await LineSoundRun.shape(lines: ["t1", "t2"], sound: .asRecorded, bridge: bridge)
        XCTAssertEqual([nothing.changed, nothing.already], [[], ["t1", "t2"]])
        XCTAssertTrue(nothing.failed.isEmpty)
    }

    func testWhatIsAskedAndSaidForACharactersOtherLines() {
        let ask = SoundForLines.question(sound: .warmNarrator, character: "Dana", voiced: 13, unvoiced: 2)
        XCTAssertEqual(ask.title, "Put “Warm narrator” on Dana’s other 13 lines?")
        XCTAssertEqual(ask.message, "Each line keeps the take it has now, so the sound can be taken off again, one line at a time or all at once. 2 lines of Dana’s have no take yet and are left alone. This line gets the sound when you choose Use This Take.")
        XCTAssertEqual(ask.go, "Put It On 13 Lines")
        let one = SoundForLines.question(sound: .echo, character: "Teo", voiced: 1, unvoiced: 1)
        XCTAssertEqual(one.title, "Put “Echo” on Teo’s other line?")
        XCTAssertTrue(one.message.contains("1 line of Teo’s has no take yet and is left alone."))
        XCTAssertEqual(one.go, "Put It On 1 Line")
        let off = SoundForLines.question(sound: .asRecorded, character: "Dana", voiced: 4, unvoiced: 0)
        XCTAssertEqual(off.title, "Take the sound off Dana’s other 4 lines?")
        XCTAssertEqual(off.message, "Each line goes back to the take as it was before a sound was put on it. The takes with a sound on them stay in each line's takes. This line is not changed: choose As Recorded and Use This Take for it.")
        XCTAssertEqual(off.go, "Take It Off")

        XCTAssertEqual(SoundForLines.progress(sound: .warmNarrator, character: "Dana", done: 4, all: 13),
                       "Putting “Warm narrator” on Dana’s other lines: 4 of 13…")
        XCTAssertEqual(SoundForLines.progress(sound: .asRecorded, character: "Dana", done: 1, all: 4),
                       "Taking the sound off Dana’s other lines: 1 of 4…")

        var many = LineSoundRun.Many()
        XCTAssertEqual(SoundForLines.result(many, sound: .warmNarrator, character: "Dana"), "No line was changed.")
        many.changed = ["a", "b", "c"]
        many.already = ["d"]
        many.failed = [.init(line: "e", why: "The take's sound file is not in the project.")]
        many.notReached = 2
        XCTAssertEqual(SoundForLines.result(many, sound: .warmNarrator, character: "Dana"),
                       "“Warm narrator” is on 3 lines of Dana’s. Each kept the take it had. 1 line already had this sound. 1 line could not be done: The take's sound file is not in the project. Stopped with 2 lines to go. Nobody has listened to them in the film yet.")
        many = LineSoundRun.Many()
        many.changed = ["a"]
        many.already = ["b", "c"]
        XCTAssertEqual(SoundForLines.result(many, sound: .asRecorded, character: "Dana"),
                       "The sound is off 1 line of Dana’s. 2 lines had no sound on. Nobody has listened to them in the film yet.")
    }

    func testTheToolIsInTheCatalogueAndTheGuide() throws {
        let spec = try XCTUnwrap(SoundTools.specs.first { $0.id == "sound_line_effects" })
        XCTAssertFalse(spec.readOnly)
        XCTAssertEqual(spec.params.map(\.name), ["line", "sound", "settings"])
        XCTAssertEqual(spec.params.filter(\.required).map(\.name), ["line"])
        XCTAssertEqual(SoundTools.specs.count, 47)
        XCTAssertEqual(EditCatalog.operations.count + EditorToolHost.hostSpecs.count, 145)
        XCTAssertEqual(EditorToolHost.hostSpecs.filter(\.readOnly).count + EditCatalog.operations.filter(\.readOnly).count, 38,
                       "it changes a line, so it is not a read-only tool")
        XCTAssertTrue(EditorGuide.full.contains("sound_line_effects"))
        XCTAssertTrue(EditorGuide.full.contains("Record a Take…"))
        XCTAssertLessThan(EditorGuide.instructions.count, 4096)
    }
}
