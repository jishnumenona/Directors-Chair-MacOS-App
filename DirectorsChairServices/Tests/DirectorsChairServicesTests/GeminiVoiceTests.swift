// DC-0195: Google's Gemini 3.8 voice models. A line travels in three
// parts (the words, the direction beside them, momentary sounds marked in
// the words), the takes can be written out as plain files, and an agent
// can speak any text into a file.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class GeminiVoiceTests: XCTestCase {
    private var folder: URL!
    private var outside: URL!
    private var defaults: UserDefaults!
    private var savedDefaults: UserDefaults!
    private var savedSpeak: (@Sendable (SpeechGenerationRequest) async throws -> Data)!
    private var savedModels: (@Sendable (URL, URLSession) async -> [String: [String]]?)!
    private var open: FakeBridge?

    private let malayalam = "നീ എവിടെ പോകുന്നു? എനിക്ക് അറിയണം."

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-gemini-voice-\(UUID().uuidString)")
        outside = FileManager.default.temporaryDirectory.appendingPathComponent("dc-gemini-voice-out-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: "dc-gemini-voice-\(UUID().uuidString)")!
        savedDefaults = SoundTools.voiceDefaults
        savedSpeak = SoundTools.speak
        savedModels = AIServiceClient.speechModels
        SoundTools.voiceDefaults = defaults
        OnlineVoiceModel.learn([:])
    }

    override func tearDown() {
        SoundTools.voiceDefaults = savedDefaults
        SoundTools.speak = savedSpeak
        AIServiceClient.speechModels = savedModels
        OnlineVoiceModel.learn([:])
        open = nil
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: outside)
    }

    // MARK: - Sounds marked in a line

    func testASoundIsMarkedInsideTheLinesOwnWords() {
        let line = "I'll come. Tomorrow."
        XCTAssertEqual(InlineSounds.sounds(in: "I'll come. <sigh> Tomorrow. <short pause>"), ["sigh", "short pause"])
        XCTAssertEqual(InlineSounds.words(of: "I'll come. <sigh> Tomorrow."), "I'll come. Tomorrow.")
        XCTAssertNil(InlineSounds.problem(with: "I'll come. <sigh> Tomorrow.", for: line))
        XCTAssertNil(InlineSounds.problem(with: "<laugh>I'll come.<long pause>Tomorrow.", for: line), "a tag may touch the words")
        // The script's rich text counts as its plain words.
        XCTAssertNil(InlineSounds.problem(with: "Run. <gasp> Now.", for: "<p>Run. <b>Now.</b></p>"))
        // A line in another language keeps its own script; the tags stay English.
        XCTAssertNil(InlineSounds.problem(with: "നീ എവിടെ പോകുന്നു? <sigh> എനിക്ക് അറിയണം.", for: malayalam))
    }

    func testAMarkedTextThatWouldChangeTheLineIsRefused() {
        let line = "I'll come. Tomorrow."
        let changed = InlineSounds.problem(with: "I will come. <sigh> Tomorrow.", for: line)
        XCTAssertTrue(changed?.contains("not the line's own words") ?? false, changed ?? "")
        let dropped = InlineSounds.problem(with: "I'll come. <sigh>", for: line)
        XCTAssertTrue(dropped?.contains("not the line's own words") ?? false, dropped ?? "")
        // An emotion is a direction, not a sound: the model would read it aloud.
        let emotion = InlineSounds.problem(with: "I'll come. <sadly> Tomorrow.", for: line)
        XCTAssertTrue(emotion?.contains("<sadly> is not a sound the voice model knows") ?? false, emotion ?? "")
        XCTAssertTrue(emotion?.contains("belongs in its direction") ?? false, emotion ?? "")
        let none = InlineSounds.problem(with: line, for: line)
        XCTAssertTrue(none?.contains("no sound marked") ?? false, none ?? "")
        let open = InlineSounds.problem(with: "I'll come. <sigh> Tomorrow. <", for: line)
        XCTAssertTrue(open?.contains("not closed") ?? false, open ?? "")
        // Every sound of Google's list is known, in any case.
        for sound in InlineSounds.known {
            XCTAssertNil(InlineSounds.problem(with: "I'll come. <\(sound.uppercased())> Tomorrow.", for: line), sound)
        }
        XCTAssertEqual(InlineSounds.known.count, Set(InlineSounds.known).count)
    }

    func testALineEditedAfterItWasMarkedIsSpokenAsWritten() {
        XCTAssertEqual(InlineSounds.current("Go. <sigh> Now.", for: "Go. Now."), "Go. <sigh> Now.")
        XCTAssertNil(InlineSounds.current("Go. <sigh> Now.", for: "Go. Right now."))
        XCTAssertNil(InlineSounds.current("  ", for: "Go. Now."))
        XCTAssertNil(InlineSounds.current(nil, for: "Go. Now."))
        // Only a model that reads the tags is given them.
        XCTAssertEqual(InlineSounds.transcript(of: "Go. Now.", marked: "Go. <sigh> Now.", model: OnlineVoiceModel.flash), "Go. <sigh> Now.")
        XCTAssertEqual(InlineSounds.transcript(of: "Go. Now.", marked: "Go. <sigh> Now.", model: OnlineVoiceModel.flashLite), "Go. <sigh> Now.")
        XCTAssertEqual(InlineSounds.transcript(of: "Go. Now.", marked: "Go. <sigh> Now.", model: nil), "Go. Now.")
        XCTAssertEqual(InlineSounds.transcript(of: "Go. Now.", marked: "Go. <sigh> Now.", model: OnlineVoiceModel.preview), "Go. Now.")
        XCTAssertEqual(InlineSounds.transcript(of: "Go. Right now.", marked: "Go. <sigh> Now.", model: OnlineVoiceModel.flash), "Go. Right now.")
    }

    func testTheMarkedTextIsKeptInTheProjectFile() throws {
        var line = Dialogue(character: "Mara", text: "Go. Now.")
        XCTAssertNil(line.markedText)
        // A project saved before this has no such key, and one without marks writes none.
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(line), as: UTF8.self).contains("marked_text"))
        line.markedText = "Go. <sigh> Now."
        let data = try JSONEncoder().encode(line)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"marked_text\":\"Go. <sigh> Now.\""))
        let back = try JSONDecoder().decode(Dialogue.self, from: data)
        XCTAssertEqual(back.markedText, "Go. <sigh> Now.")
        XCTAssertEqual(back.text, "Go. Now.", "the script's words are not changed")
    }

    // MARK: - What the server is sent

    private func mara() -> Character {
        var mara = Character(characterId: "c-mara", name: "Mara", gender: "female", voice: "kore", age: 41)
        mara.voiceTone = "Warm"
        mara.voicePace = "Slow"
        return mara
    }

    func testAGemini38ModelGetsTheWordsTheDirectionAndTheSoundsApart() {
        let request = SpeechGenerationRequest.line(
            text: malayalam, characterName: "Mara", character: mara(), tags: ["sad"], delivery: "sad and quiet",
            marked: "നീ എവിടെ പോകുന്നു? <sigh> എനിക്ക് അറിയണം.", provider: .google, model: OnlineVoiceModel.flash, projectFolder: nil)
        let wire = request.wireFields
        XCTAssertEqual(wire["model"], "gemini-3.8-flash-tts")
        XCTAssertEqual(wire["text"], "നീ എവിടെ പോകുന്നു? <sigh> എനിക്ക് അറിയണം.", "the words exactly, with the sound where it happens")
        // This line's direction first, then who is speaking. Nothing of it is in the words.
        XCTAssertEqual(wire["style"], "sad and quiet. Speaker: a 41-year-old woman, warm tone, slow pace")
        XCTAssertEqual(wire["voice_name"]?.lowercased(), "kore")
        XCTAssertEqual(wire["provider"], "google")
        XCTAssertNotNil(wire["emotion"], "a server without the model still gets the one instruction")
    }

    func testTheServersOwnModelGetsTheLineAsBefore() {
        let request = SpeechGenerationRequest.line(
            text: "Go. Now.", characterName: "Mara", character: mara(), delivery: "sad and quiet",
            marked: "Go. <sigh> Now.", provider: .google, model: "", projectFolder: nil)
        let wire = request.wireFields
        XCTAssertNil(wire["model"])
        XCTAssertNil(wire["style"])
        XCTAssertEqual(wire["text"], "Go. Now.", "a model that would read a tag aloud is never given one")
        XCTAssertNotNil(wire["emotion"])
    }

    func testOtherServicesNeverGetAMarkedLineOrAGoogleModel() {
        defaults.set(OnlineVoiceModel.flash, forKey: AIProviderSelection.modelKey(function: .speech, wireId: "google"))
        for provider in [AIProvider.elevenlabs, .onDevice] {
            let request = SpeechGenerationRequest.line(
                text: "Go. Now.", characterName: "Mara", character: mara(), delivery: "sad",
                marked: "Go. <sigh> Now.", provider: provider, model: OnlineVoiceModel.flash, projectFolder: nil)
            XCTAssertEqual(request.text, "Go. Now.", provider.rawValue)
            XCTAssertNil(request.model, provider.rawValue)
            XCTAssertNil(request.wireFields["model"], provider.rawValue)
            XCTAssertNil(request.wireFields["style"], provider.rawValue)
        }
    }

    func testADirectionWithNoCharacterIsTheDirectionAlone() {
        let request = SpeechGenerationRequest(text: "Hello.", provider: .google, voiceName: "Kore", emotion: "angry, fast")
            .spoken(by: OnlineVoiceModel.flash)
        XCTAssertEqual(request.wireFields["style"], "angry, fast")
        XCTAssertNil(SpeechGenerationRequest(text: "Hello.", provider: .google).spoken(by: OnlineVoiceModel.flash).wireFields["style"])
    }

    func testTheModelChosenInSettingsIsTheOneAskedFor() {
        XCTAssertNil(OnlineVoiceModel.chosen(for: .google, in: defaults))
        defaults.set(OnlineVoiceModel.flashLite, forKey: AIProviderSelection.modelKey(function: .speech, wireId: "google"))
        XCTAssertEqual(OnlineVoiceModel.chosen(for: .google, in: defaults), "gemini-3.8-flash-lite-tts")
        XCTAssertNil(OnlineVoiceModel.chosen(for: .elevenlabs, in: defaults))
        XCTAssertNil(OnlineVoiceModel.chosen(for: .onDevice, in: defaults))
        defaults.set("", forKey: AIProviderSelection.modelKey(function: .speech, wireId: "google"))
        XCTAssertNil(OnlineVoiceModel.chosen(for: .google, in: defaults), "Server default is no model by name")

        // Settings offers them for Google's dialogue voices and for nothing else.
        let offered = AIModelCatalog.options(for: .speech, wireId: "google")
        XCTAssertEqual(offered.map(\.id), ["", "gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts"])
        XCTAssertEqual(offered.map(\.displayName).dropFirst(), ["Gemini 3.8 Flash TTS", "Gemini 3.8 Flash-Lite TTS"])
        XCTAssertTrue(AIModelCatalog.options(for: .speech, wireId: "elevenlabs").isEmpty)
        XCTAssertTrue(AIModelCatalog.options(for: .speech, wireId: "device").isEmpty)
    }

    func testWhichModelsReadInlineSounds() {
        XCTAssertTrue(OnlineVoiceModel.readsInlineSounds("gemini-3.8-flash-tts"))
        XCTAssertTrue(OnlineVoiceModel.readsInlineSounds("gemini-3.8-flash-lite-tts"))
        XCTAssertFalse(OnlineVoiceModel.readsInlineSounds("gemini-2.5-flash-preview-tts"))
        XCTAssertFalse(OnlineVoiceModel.readsInlineSounds("gemini-3.8-flash"))
        XCTAssertFalse(OnlineVoiceModel.readsInlineSounds(nil))
    }

    func testThePriceIsByTheSecondAndDoublesIn2027() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let lastDay = try XCTUnwrap(utc.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23)))
        let newYear = try XCTUnwrap(utc.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 1)))
        // 25 audio tokens a second at $9 a million: $0.00225 for ten seconds.
        XCTAssertEqual(try XCTUnwrap(OnlineVoiceModel.dollars(perSecondOf: OnlineVoiceModel.flash, on: lastDay)) * 10, 0.00225, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(OnlineVoiceModel.dollars(perSecondOf: OnlineVoiceModel.flash, on: newYear)) * 10, 0.0045, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(OnlineVoiceModel.dollars(perSecondOf: OnlineVoiceModel.flashLite, on: lastDay)) * 10, 0.0015, accuracy: 1e-9)
        XCTAssertNil(OnlineVoiceModel.dollars(perSecondOf: nil))
        XCTAssertNil(OnlineVoiceModel.dollars(perSecondOf: OnlineVoiceModel.preview))
        // About ten characters a second: 100 characters is ten seconds.
        XCTAssertEqual(try XCTUnwrap(OnlineVoiceModel.estimate(characters: 100, model: OnlineVoiceModel.flash, on: lastDay)), 0.00225, accuracy: 1e-9)

        let line = SoundDesk.Line(uuid: "d", sceneUUID: "s", sceneName: "One", character: "Mara",
                                  text: String(repeating: "a", count: 1000), tags: [], delivery: "", take: "")
        XCTAssertEqual(SoundDesk.voicingCost(of: [line], model: nil), 0.30, accuracy: 1e-9, "the server's own model: by the character")
        XCTAssertLessThan(SoundDesk.voicingCost(of: [line], model: OnlineVoiceModel.flash), 0.05)
    }

    // MARK: - The server must have the model

    func testTheServersHealthAnswerSaysWhichModelsItHas() {
        XCTAssertEqual(OnlineVoiceModel.speaking(nil), OnlineVoiceModel.preview, "until the server has been asked")
        OnlineVoiceModel.learn(["google": ["gemini-3.8-flash-tts", "gemini-2.5-flash-preview-tts"]])
        XCTAssertEqual(OnlineVoiceModel.onTheServer.first, "gemini-3.8-flash-tts")
        XCTAssertEqual(OnlineVoiceModel.speaking(nil), "gemini-3.8-flash-tts", "the server's own model is the first it lists")
        XCTAssertEqual(OnlineVoiceModel.speaking(OnlineVoiceModel.flashLite), "gemini-3.8-flash-lite-tts")
        let health = AIProviderHealth(providers: ["google": true], speechModels: ["google": ["gemini-3.8-flash-tts"]], checkedAt: Date())
        XCTAssertTrue(health.speaks("gemini-3.8-flash-tts"))
        XCTAssertFalse(health.speaks("gemini-3.8-flash-lite-tts"))
        XCTAssertFalse(AIProviderHealth(providers: ["google": true], checkedAt: Date()).speaks("gemini-3.8-flash-tts"))
    }

    func testALineForAGemini38ModelIsNotSentToAServerWithoutIt() async {
        let client = AIServiceClient(baseURL: "http://127.0.0.1:9", timeout: 1)
        let request = SpeechGenerationRequest(text: "Go. <sigh> Now.", provider: .google, voiceName: "Kore")
            .spoken(by: OnlineVoiceModel.flash)

        // A server that speaks with one fixed model lists none.
        AIServiceClient.speechModels = { _, _ in [:] }
        do {
            _ = try await client.generateSpeech(request)
            XCTFail("the older model would read the tag aloud")
        } catch {
            let said = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            XCTAssertTrue(said.contains("The server cannot speak with Gemini 3.8 Flash TTS yet"), said)
            XCTAssertTrue(said.contains("Server default"), said)
        }

        // A server that lists the model is sent the line (nothing answers at this address).
        AIServiceClient.speechModels = { _, _ in ["google": ["gemini-2.5-flash-preview-tts", "gemini-3.8-flash-tts"]] }
        do {
            _ = try await client.generateSpeech(request)
            XCTFail("nothing listens at this address")
        } catch {
            let said = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            XCTAssertFalse(said.contains("cannot speak with"), said)
        }

        // A server that could not be asked answers for itself.
        AIServiceClient.speechModels = { _, _ in nil }
        do {
            _ = try await client.generateSpeech(request)
            XCTFail("nothing listens at this address")
        } catch {
            let said = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            XCTAssertFalse(said.contains("cannot speak with"), said)
        }
    }

    // MARK: - Over MCP

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue = .object([:])) async throws -> EditValue {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw SoundDesk.Problem(outcome.text) }
        return try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8))
    }

    private func refused(_ host: EditorToolHost, _ tool: String, _ args: EditValue, saying: String,
                         file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await call(host, tool, args)
            XCTFail("\(tool) should have refused", file: file, line: line)
        } catch {
            let said = (error as? SoundDesk.Problem)?.message ?? String(describing: error)
            XCTAssertTrue(said.contains(saying), said, file: file, line: line)
        }
    }

    /// A tone of some seconds as a WAV file's bytes.
    private func tone(_ seconds: Double, rate: Int = 24_000) -> Data {
        let samples = (0..<Int(seconds * Double(rate))).map { 0.3 * sin(Float($0) * 2 * .pi * 220 / Float(rate)) }
        return LocalVoiceSound.wav(samples: samples, sampleRate: rate)
    }

    /// Two scenes: Mara and Ilya speak in the first (one line in Malayalam), Mara in the second.
    private func film() throws -> (bridge: FakeBridge, host: EditorToolHost) {
        var project = Project(name: "Film")
        project.characters = [mara(), Character(characterId: "c-ilya", name: "Ilya", gender: "male", voice: "charon", age: 61)]
        var first = Dialogue(uuid: "d1", character: "Mara", text: "I'll come. Tomorrow.", chronologyNumber: 1)
        first.delivery = "tired, giving in"
        first.audioFilePath = "assets/audio/dialogues/d1.wav"
        var second = Dialogue(uuid: "d2", character: "Ilya", text: malayalam, tags: ["worried"], chronologyNumber: 2)
        second.audioFilePath = "assets/audio/dialogues/d2.wav"
        let third = Dialogue(uuid: "d3", character: "Mara", text: "Then go.", chronologyNumber: 3)
        var fourth = Dialogue(uuid: "d4", character: "Mara", text: "It is done.", chronologyNumber: 1)
        fourth.audioFilePath = "assets/audio/dialogues/d4.wav"
        var fifth = Dialogue(uuid: "d5", character: "Mara", text: "Is it?", chronologyNumber: 2)
        fifth.audioFilePath = "assets/audio/dialogues/lost.wav"
        project.sequences = [Sequence(name: "A", scenes: [
            Scene(uuid: "s1", name: "The Shore: Night", description: "", dialogues: [first, second, third]),
            Scene(uuid: "s2", name: "After", description: "", dialogues: [fourth, fifth])
        ])]
        let takes = folder.appendingPathComponent("assets/audio/dialogues")
        try FileManager.default.createDirectory(at: takes, withIntermediateDirectories: true)
        try tone(1.0).write(to: takes.appendingPathComponent("d1.wav"))
        // A take made on this Mac at another rate.
        try tone(2.0, rate: 44_100).write(to: takes.appendingPathComponent("d2.wav"))
        try tone(0.5).write(to: takes.appendingPathComponent("d4.wav"))
        let bridge = FakeBridge(project: project, folder: folder)
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        host.sound = bridge
        open = bridge   // the host does not keep its bridge alive
        return (bridge, host)
    }

    func testTheToolCatalogueHasTheNewTools() {
        for id in ["sound_takes_export", "sound_speak"] {
            XCTAssertTrue(SoundTools.ids.contains(id), id)
            XCTAssertTrue(EditorToolHost.hostSpecs.contains { $0.id == id }, id)
        }
        let direct = SoundTools.specs.first { $0.id == "sound_line_direct" }
        XCTAssertEqual(direct?.params.map(\.name), ["line", "direction", "marked"])
        XCTAssertEqual(direct?.params.filter(\.required).map(\.name), ["line"])
        let engine = SoundTools.specs.first { $0.id == "sound_voice_engine_set" }
        XCTAssertEqual(engine?.params.first { $0.name == "model" }?.options, ["default", "gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts"])
    }

    func testAnAgentChoosesGooglesModel() async throws {
        let (_, host) = try film()
        var state = try await call(host, "sound_voice_engine")
        XCTAssertEqual(state["googleModel"]?.stringValue, "default")
        XCTAssertEqual(state["googleModels"]?.arrayValue?.compactMap(\.stringValue), ["default", "gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts"])

        state = try await call(host, "sound_voice_engine_set", ["service": "google", "model": "gemini-3.8-flash-tts"])
        XCTAssertEqual(state["googleModel"]?.stringValue, "gemini-3.8-flash-tts")
        XCTAssertEqual(defaults.string(forKey: "pref.ai.model.speech.google"), "gemini-3.8-flash-tts")
        let note = state["note"]?.stringValue ?? ""
        XCTAssertTrue(note.contains("by Gemini 3.8 Flash TTS"), note)
        XCTAssertTrue(note.contains("reads inline sounds"), note)

        state = try await call(host, "sound_voice_engine_set", ["model": "default"])
        XCTAssertEqual(state["googleModel"]?.stringValue, "default")
        XCTAssertNil(OnlineVoiceModel.chosen(for: .google, in: defaults))
        await refused(host, "sound_voice_engine_set", .object([:]), saying: "give service, preferred or model")
    }

    func testAnAgentMarksSoundsInALine() async throws {
        let (bridge, host) = try film()
        _ = try await call(host, "sound_voice_engine_set", ["service": "google", "model": "gemini-3.8-flash-tts"])

        let marked = try await call(host, "sound_line_direct", ["line": "d1", "marked": "I'll come. <sigh> Tomorrow."])
        XCTAssertEqual(marked["marked"]?.stringValue, "I'll come. <sigh> Tomorrow.")
        XCTAssertEqual(marked["sounds"]?.arrayValue?.compactMap(\.stringValue), ["<sigh>"])
        XCTAssertEqual(marked["note"]?.stringValue, "Sounds marked")
        XCTAssertNil(marked["direction"], "the direction was not given and is not touched")
        let line = try XCTUnwrap(bridge.project?.sequences[0].scenes[0].dialogues[0])
        XCTAssertEqual(line.markedText, "I'll come. <sigh> Tomorrow.")
        XCTAssertEqual(line.text, "I'll come. Tomorrow.", "the script is as it was")
        XCTAssertEqual(line.delivery, "tired, giving in")

        // Both at once, on the Malayalam line.
        let both = try await call(host, "sound_line_direct", [
            "line": "d2", "direction": "sad and quiet", "marked": "നീ എവിടെ പോകുന്നു? <short pause> എനിക്ക് അറിയണം."])
        XCTAssertEqual(both["note"]?.stringValue, "Direction written. Sounds marked")

        // The list of lines shows the marks.
        let rows = try await call(host, "sound_lines_list")
        let listed = rows["lines"]?.arrayValue ?? []
        XCTAssertEqual(listed.first { $0["id"]?.stringValue == "d1" }?["marked"]?.stringValue, "I'll come. <sigh> Tomorrow.")
        XCTAssertEqual(listed.first { $0["id"]?.stringValue == "d3" }?["marked"]?.stringValue, "")

        // What Google will be given.
        let plan = try await call(host, "sound_line_voice_plan", ["line": "d2"])
        XCTAssertEqual(plan["model"]?.stringValue, "Gemini 3.8 Flash TTS")
        XCTAssertEqual(plan["told"]?["transcript"]?.stringValue, "നീ എവിടെ പോകുന്നു? <short pause> എനിക്ക് അറിയണം.")
        XCTAssertEqual(plan["told"]?["direction"]?.stringValue, "sad and quiet. Speaker: a 61-year-old man")
        XCTAssertEqual(plan["told"]?["sounds"]?.arrayValue?.compactMap(\.stringValue), ["<short pause>"])
        XCTAssertEqual(plan["told"]?["voice"]?.stringValue?.lowercased(), "charon")

        // Refusals change nothing: neither the marks nor a direction given with them.
        let edits = bridge.edits
        await refused(host, "sound_line_direct", ["line": "d1", "direction": "furious", "marked": "I will come. <sigh> Tomorrow."],
                      saying: "not the line's own words")
        await refused(host, "sound_line_direct", ["line": "d1", "marked": "I'll come. <furious> Tomorrow."],
                      saying: "<furious> is not a sound the voice model knows")
        await refused(host, "sound_line_direct", ["line": "d1"], saying: "give direction, marked, or both")
        await refused(host, "sound_line_direct", ["line": "nobody", "marked": "Hi. <sigh>"], saying: "no line with the id")
        XCTAssertEqual(bridge.edits, edits)
        XCTAssertEqual(bridge.project?.sequences[0].scenes[0].dialogues[0].delivery, "tired, giving in")

        // An empty text clears the marks.
        let cleared = try await call(host, "sound_line_direct", ["line": "d1", "marked": ""])
        XCTAssertEqual(cleared["note"]?.stringValue, "Marks cleared")
        XCTAssertNil(bridge.project?.sequences[0].scenes[0].dialogues[0].markedText)
    }

    func testTheServersOwnModelIsNotGivenTheMarks() async throws {
        let (_, host) = try film()
        let marked = try await call(host, "sound_line_direct", ["line": "d1", "marked": "I'll come. <sigh> Tomorrow."])
        let note = marked["note"]?.stringValue ?? ""
        XCTAssertTrue(note.contains("read only when dialogue is voiced by google with a Gemini 3.8 model"), note)

        let plan = try await call(host, "sound_line_voice_plan", ["line": "d1"])
        XCTAssertEqual(plan["model"]?.stringValue, "Gemini 2.5 Flash TTS")
        let instruction = plan["told"]?["instruction"]?.stringValue ?? ""
        XCTAssertTrue(instruction.hasPrefix("Say in a "), instruction)
        XCTAssertTrue(instruction.hasSuffix(" voice: I'll come. Tomorrow."), instruction)
        XCTAssertFalse(instruction.contains("<sigh>"))
        XCTAssertTrue(plan["warning"]?.stringValue?.contains("this model does not read") ?? false)
    }

    func testALineChangedInTheScriptLosesItsMarks() async throws {
        let (bridge, host) = try film()
        _ = try await call(host, "sound_line_direct", ["line": "d1", "marked": "I'll come. <sigh> Tomorrow."])
        try bridge.edit { $0.sequences[0].scenes[0].dialogues[0].text = "I'll come. On Friday." }
        let rows = try await call(host, "sound_lines_list")
        XCTAssertEqual(rows["lines"]?.arrayValue?.first?["marked"]?.stringValue, "", "old marks are not spoken over new words")
    }

    func testTheTakesAreWrittenOneFileALine() async throws {
        let (bridge, host) = try film()
        _ = try await call(host, "sound_line_direct", ["line": "d1", "marked": "I'll come. <sigh> Tomorrow."])
        let edits = bridge.edits

        let answer = try await call(host, "sound_takes_export")
        let out = folder.appendingPathComponent("audio_out")
        XCTAssertEqual(answer["folder"]?.stringValue, out.path)
        XCTAssertEqual(answer["lines"]?.intValue, 5)
        XCTAssertEqual(answer["exported"]?.intValue, 3)
        XCTAssertEqual(answer["files"]?.intValue, 3)
        XCTAssertEqual(answer["withoutTake"]?.intValue, 2)
        XCTAssertEqual(answer["note"]?.stringValue, "3 of 5 lines written as 3 files; 2 have no take to write")
        XCTAssertEqual(answer["notExported"]?.arrayValue?.compactMap { $0["status"]?.stringValue }, ["no take", "take file missing"])

        let written = try FileManager.default.contentsOfDirectory(atPath: out.path).sorted()
        XCTAssertEqual(written, ["01-The-Shore-Night_001_Mara.wav", "01-The-Shore-Night_002_Ilya.wav", "02-After_004_Mara.wav", "lines.csv"])
        // Every file is 24 kHz mono, whatever rate the take was made at.
        for (name, seconds) in [("01-The-Shore-Night_001_Mara.wav", 1.0), ("01-The-Shore-Night_002_Ilya.wav", 2.0), ("02-After_004_Mara.wav", 0.5)] {
            let sound = try LocalVoiceSound.read(out.appendingPathComponent(name))
            XCTAssertEqual(sound.sampleRate, 24_000, name)
            XCTAssertEqual(Double(sound.samples.count) / 24_000, seconds, accuracy: 0.01, name)
            let header = try Data(contentsOf: out.appendingPathComponent(name)).prefix(44)
            XCTAssertEqual(header[22], 1, "mono: \(name)")
            XCTAssertEqual(header[34], 16, "16-bit: \(name)")
        }

        let list = try String(contentsOf: out.appendingPathComponent("lines.csv"), encoding: .utf8).split(separator: "\n").map(String.init)
        XCTAssertEqual(list.count, 6)
        XCTAssertEqual(list[0], "#,Line id,Scene,Speaker,Text,Marked text,Direction,Voice,File,Starts at (s),Ends at (s),Status")
        XCTAssertEqual(list[1], "1,d1,The Shore: Night,Mara,I'll come. Tomorrow.,I'll come. <sigh> Tomorrow.,\"tired, giving in\",kore,01-The-Shore-Night_001_Mara.wav,0.00,1.00,exported")
        XCTAssertTrue(list[2].hasPrefix("2,d2,The Shore: Night,Ilya,\(malayalam),,worried,charon,01-The-Shore-Night_002_Ilya.wav,0.00,2.00"), list[2])
        XCTAssertTrue(list[3].hasSuffix(",,,,no take"), list[3])
        XCTAssertTrue(list[5].hasSuffix(",,,,take file missing"), list[5])

        XCTAssertEqual(bridge.edits, edits, "the project is not changed")
        XCTAssertEqual(bridge.saves, 0)
    }

    func testTheTakesAreWrittenOneFileAScene() async throws {
        let (_, host) = try film()
        let answer = try await call(host, "sound_takes_export", ["by": "scene", "folder": .string(outside.appendingPathComponent("scenes").path)])
        let out = outside.appendingPathComponent("scenes")
        XCTAssertEqual(answer["files"]?.intValue, 2)
        XCTAssertEqual(answer["exported"]?.intValue, 3)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: out.path).sorted(),
                       ["01-The-Shore-Night.wav", "02-After.wav", "lines.csv"])
        // The scene's lines in order, with the gap between them: 1 s + 0.4 s + 2 s.
        let first = try LocalVoiceSound.read(out.appendingPathComponent("01-The-Shore-Night.wav"))
        XCTAssertEqual(first.sampleRate, 24_000)
        XCTAssertEqual(Double(first.samples.count) / 24_000, 3.4, accuracy: 0.01)
        let list = try String(contentsOf: out.appendingPathComponent("lines.csv"), encoding: .utf8).split(separator: "\n").map(String.init)
        XCTAssertTrue(list[1].contains(",01-The-Shore-Night.wav,0.00,1.00,exported"), list[1])
        XCTAssertTrue(list[2].contains(",01-The-Shore-Night.wav,1.40,3.40,exported"), list[2])
        XCTAssertTrue(list[4].contains(",02-After.wav,0.00,0.50,exported"), list[4])

        // One scene, one character, into a folder named inside the project.
        let some = try await call(host, "sound_takes_export", ["scene": "After", "character": "Mara", "folder": "handover/voices"])
        XCTAssertEqual(some["folder"]?.stringValue, folder.appendingPathComponent("handover/voices").path)
        XCTAssertEqual(some["lines"]?.intValue, 2)
        XCTAssertEqual(some["files"]?.intValue, 1)
        await refused(host, "sound_takes_export", ["scene": "Nowhere"], saying: "there is no scene called “Nowhere”")
    }

    func testAFileNameIsSafeInAnyScript() {
        XCTAssertEqual(TakeExport.safe("The Shore: Night", fallback: "x"), "The-Shore-Night")
        XCTAssertEqual(TakeExport.safe("വനദേവത", fallback: "x"), "വനദേവത")
        XCTAssertEqual(TakeExport.safe("a/b\\c?d", fallback: "x"), "a-b-c-d")
        XCTAssertEqual(TakeExport.safe("  ..  ", fallback: "speaker"), "speaker")
        XCTAssertEqual(TakeExport.safe("", fallback: "scene"), "scene")
        XCTAssertEqual(TakeExport.safe(String(repeating: "n", count: 200), fallback: "x").count, 60)
    }

    // MARK: - Any text into a file

    private final class Spoken: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: [SpeechGenerationRequest] = []
        func add(_ request: SpeechGenerationRequest) { lock.lock(); kept.append(request); lock.unlock() }
        var requests: [SpeechGenerationRequest] { lock.lock(); defer { lock.unlock() }; return kept }
    }

    func testAnAgentSpeaksAnyTextIntoAFile() async throws {
        // No project is open.
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        let spoken = Spoken()
        // The service answers at another rate; the file is 24 kHz all the same.
        let answerSound = tone(2.0, rate: 48_000)
        SoundTools.speak = { request in
            spoken.add(request)
            return answerSound
        }
        let file = outside.appendingPathComponent("job/sc01_L003_Amma.wav")

        let answer = try await call(host, "sound_speak", [
            "text": "നീ എവിടെ പോകുന്നു? <sigh> എനിക്ക് അറിയണം.", "path": .string(file.path),
            "voice": "Leda", "direction": "sad and quiet"])
        XCTAssertEqual(answer["spoken"]?.boolValue, true)
        XCTAssertEqual(answer["path"]?.stringValue, file.path)
        XCTAssertEqual(answer["model"]?.stringValue, "gemini-3.8-flash-tts", "the newest model unless another is chosen")
        XCTAssertEqual(answer["voice"]?.stringValue, "Leda")
        XCTAssertEqual(answer["seconds"]?.doubleValue ?? 0, 2.0, accuracy: 0.01)
        XCTAssertEqual(answer["sounds"]?.arrayValue?.compactMap(\.stringValue), ["<sigh>"])
        XCTAssertGreaterThan(answer["estimatedCost"]?.doubleValue ?? 0, 0)
        XCTAssertLessThan(answer["estimatedCost"]?.doubleValue ?? 1, 0.002)

        let sound = try LocalVoiceSound.read(file)
        XCTAssertEqual(sound.sampleRate, 24_000)
        XCTAssertEqual(Double(sound.samples.count) / 24_000, 2.0, accuracy: 0.01)

        let sent = try XCTUnwrap(spoken.requests.first).wireFields
        XCTAssertEqual(sent["text"], "നീ എവിടെ പോകുന്നു? <sigh> എനിക്ക് അറിയണം.", "the words exactly as given")
        XCTAssertEqual(sent["style"], "sad and quiet")
        XCTAssertEqual(sent["voice_name"], "Leda")
        XCTAssertEqual(sent["model"], "gemini-3.8-flash-tts")
        XCTAssertEqual(sent["provider"], "google")

        // A file already there is kept and nothing is spent: a list of lines can be run again.
        let again = try await call(host, "sound_speak", ["text": "Something else.", "path": .string(file.path)])
        XCTAssertEqual(again["spoken"]?.boolValue, false)
        XCTAssertEqual(again["estimatedCost"]?.doubleValue, 0)
        XCTAssertEqual(spoken.requests.count, 1)
        let over = try await call(host, "sound_speak", ["text": "Something else.", "path": .string(file.path), "overwrite": true,
                                                         "model": "gemini-3.8-flash-lite-tts"])
        XCTAssertEqual(over["spoken"]?.boolValue, true)
        XCTAssertEqual(over["model"]?.stringValue, "gemini-3.8-flash-lite-tts")
        XCTAssertEqual(over["voice"]?.stringValue, "Kore")
        XCTAssertEqual(spoken.requests.count, 2)
        XCTAssertNil(spoken.requests[1].wireFields["style"], "no direction was given")
    }

    func testSpeakingRefusesWhatWouldBeReadAloudOrCannotBeWritten() async throws {
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        let spoken = Spoken()
        SoundTools.speak = { request in
            spoken.add(request)
            throw AIClientError.requestFailed("The server cannot speak with Gemini 3.8 Flash TTS yet.")
        }
        let file = outside.appendingPathComponent("line.wav")
        await refused(host, "sound_speak", ["text": "Go. <sadly> Now.", "path": .string(file.path)],
                      saying: "<sadly> is not a sound the voice model knows")
        await refused(host, "sound_speak", ["text": "Go.", "path": .string(outside.appendingPathComponent("line.mp3").path)],
                      saying: "path must end in .wav")
        await refused(host, "sound_speak", ["text": "   ", "path": .string(file.path)], saying: "text is empty")
        XCTAssertTrue(spoken.requests.isEmpty, "nothing was sent for a refused request")

        // What the service says is passed on, and no file is left behind.
        await refused(host, "sound_speak", ["text": "Go.", "path": .string(file.path)],
                      saying: "the Directors Chair server does not offer Gemini 3.8 Flash TTS yet, so nothing was spoken and nothing was spent")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }
}
