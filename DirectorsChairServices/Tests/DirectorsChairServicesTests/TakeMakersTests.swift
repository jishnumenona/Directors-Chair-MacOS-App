// DC-0197: who made a line's take. The record beside the sound and when it
// is believed, what the app says for every kind of maker, how a record
// follows a take through the takes book, an edit, the voice changer and
// back, which engine a film's lines would go to, the voice changer's row
// on a line, and the same over MCP.
//
// DC-0198: a sound file of the owner's own in place of a line's take.

import AVFoundation
import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class TakeMakersTests: XCTestCase {
    private var folder: URL!
    private var outside: URL!
    private var defaults: UserDefaults!
    private var suite = ""
    private let utc = TimeZone(identifier: "UTC")!
    private let stamp = "2026-12-30T14:05:00Z"
    private var saved: (LocalVoiceEngine, UserDefaults, (any QwenVoiceRunning)?, (any SvaraVoiceRunning)?)!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-makers-\(UUID().uuidString)")
        outside = FileManager.default.temporaryDirectory.appendingPathComponent("dc-makers-files-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        suite = "dc-makers-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        // What this Mac is set to, has downloaded or has learned from the server is not these tests' business.
        saved = (SoundTools.voiceEngine, SoundTools.voiceDefaults, LocalVoiceEngine.qwenRunner, LocalVoiceEngine.svaraRunner)
        SoundTools.voiceDefaults = defaults
        SoundTools.voiceEngine = LocalVoiceEngine(storageRoot: outside.appendingPathComponent("voice-models"), defaults: defaults)
        OnlineVoiceModel.learn([:])
        VoiceChangerInstall.defaults = defaults
        VoiceChanger.makeRoom = {}
        VoiceChangerDownload.shared = VoiceChangerDownload(root: outside.appendingPathComponent("no-download"))
    }

    override func tearDown() {
        (SoundTools.voiceEngine, SoundTools.voiceDefaults, LocalVoiceEngine.qwenRunner, LocalVoiceEngine.svaraRunner) = saved
        OnlineVoiceModel.learn([:])
        VoiceChangerDownload.shared = VoiceChangerDownload()
        VoiceChanger.shared = SeedVCWorker.shared
        VoiceChanger.makeRoom = { await LocalVoiceEngine.shared.release() }
        VoiceChangerInstall.defaults = .standard
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: outside)
    }

    // MARK: - Helpers

    private func tone(_ seconds: Double, hz: Float, level: Float = 0.3, rate: Int = 24_000) -> [Float] {
        let step: Float = 2 * .pi * hz / Float(rate)
        return (0..<Int(seconds * Double(rate))).map { (index: Int) -> Float in level * sinf(Float(index) * step) }
    }

    /// A sound like no other in this run: the makers a voice service was
    /// seen making are remembered by the bytes, across tests.
    private func sound(_ seconds: Double = 1, level: Float = 0.3, rate: Int = 24_000) -> Data {
        LocalVoiceSound.wav(samples: tone(seconds, hz: Float.random(in: 120...480), level: level, rate: rate), sampleRate: rate)
    }

    @discardableResult
    private func file(_ name: String, _ data: Data) throws -> URL {
        let url = outside.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    /// A film: Mara speaks Malayalam, Teo English.
    private func film() -> Project {
        var project = Project(name: "Film")
        project.characters = [Character(name: "Mara", gender: "female"), Character(name: "Teo", gender: "male")]
        let lines = [
            Dialogue(uuid: "m1", character: "Mara", text: "നീ എവിടെ പോകുന്നു", chronologyNumber: 1),
            Dialogue(uuid: "t1", character: "Teo", text: "I am coming.", chronologyNumber: 2),
            Dialogue(uuid: "t2", character: "Teo", text: "Wait for me by the gate.", chronologyNumber: 3),
        ]
        project.sequences = [Sequence(name: "A", scenes: [Scene(name: "One", description: "", dialogues: lines)])]
        return project
    }

    /// Gives a line a take: this sound at the line's own path.
    private func voice(_ uuid: String, in project: inout Project, _ data: Data, at path: String? = nil) throws {
        let path = path ?? "\(SoundDesk.takeFolder)/\(uuid).wav"
        let url = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        try SoundDesk.setTake(path, line: uuid, in: &project)
    }

    private func line(_ uuid: String, in project: Project?) throws -> SoundDesk.Line {
        try XCTUnwrap(project.flatMap { SoundDesk.lines(in: $0).first { $0.uuid == uuid } })
    }

    private func standing(_ uuid: String, in project: Project?) throws -> TakeMakers.Standing {
        TakeMakers.standing(of: try line(uuid, in: project), projectFolder: folder)
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path)
    }

    private var svara: TakeMaker {
        TakeMaker(service: "device", model: "svara-TTS", modelId: LocalVoiceCatalog.svara.id, voice: "Malayalam (Female)", online: false, made: stamp)
    }
    private var qwen: TakeMaker {
        TakeMaker(service: "device", model: "Qwen3-TTS Voice Design", modelId: LocalVoiceCatalog.qwen.id, voice: TakeMakers.describedVoice, online: false, made: stamp)
    }
    private var gemini: TakeMaker {
        TakeMaker(service: "google", model: "Gemini 3.8 Flash TTS", modelId: OnlineVoiceModel.flash, voice: "Kore", online: true, made: stamp)
    }

    private func words(_ maker: TakeMaker) -> TakeMakers.Words { TakeMakers.words(for: maker, timeZone: utc) }

    private func host(_ bridge: FakeBridge?) -> EditorToolHost {
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        host.sound = bridge
        return host
    }

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue = .object([:])) async throws -> EditValue {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw SoundDesk.Problem(outcome.text) }
        return try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8))
    }

    private func listed(_ host: EditorToolHost) async throws -> [EditValue] {
        let answer = try await call(host, "sound_lines_list")
        return try XCTUnwrap(answer["lines"]?.arrayValue)
    }

    private func refused(_ host: EditorToolHost, _ tool: String, _ args: EditValue, saying said: String,
                         file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await call(host, tool, args)
            XCTFail("should have been refused: \(said)", file: file, line: line)
        } catch {
            let message = (error as? SoundDesk.Problem)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(said), message, file: file, line: line)
        }
    }

    private func refuses(_ said: String, file: StaticString = #filePath, line: UInt = #line, _ body: () throws -> Void) {
        do {
            try body()
            XCTFail("should have been refused: \(said)", file: file, line: line)
        } catch {
            XCTAssertEqual((error as? SoundDesk.Problem)?.message ?? "\(error)", said, file: file, line: line)
        }
    }

    /// A sound file of another kind, written by the system's encoders.
    private func encoded(_ name: String, seconds: Double, settings: [String: Any]) throws -> URL {
        let url = outside.appendingPathComponent(name)
        let rate = 44_100.0
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let samples = tone(seconds, hz: 220, rate: Int(rate))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)))
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        var all = settings
        all[AVSampleRateKey] = rate
        all[AVNumberOfChannelsKey] = 1
        // The file is closed when the writer goes out of scope.
        try { try AVAudioFile(forWriting: url, settings: all).write(from: buffer) }()
        return url
    }

    // MARK: - The record beside the sound

    func testARecordIsBelievedOnlyWhileTheFileIsThatVerySound() throws {
        var project = film()
        let first = sound()
        try voice("m1", in: &project, first)
        let path = "assets/audio/dialogues/m1.wav"

        // A take made before the app kept this: it says so and guesses nothing.
        XCTAssertEqual(try standing("m1", in: project), .notRecorded(.before))
        let unknown = TakeMakers.words(for: .notRecorded(.before))
        XCTAssertEqual(unknown, TakeMakers.Words(title: "Not recorded", detail: "Made before the app kept this.", mark: "",
                                                 sentence: "Not recorded. Made before the app kept this."))
        // Nobody knows who made it, so nothing is written.
        XCTAssertNil(TakeMakers.record(soundAt: path, line: "m1", projectFolder: folder))
        XCTAssertFalse(exists("assets/audio/dialogues/m1.maker.json"))

        // A voice model was seen making these very bytes: whoever puts them in the project records it.
        TakeMakers.remember(svara, for: first)
        let recorded = try XCTUnwrap(TakeMakers.record(soundAt: path, line: "m1", projectFolder: folder))
        XCTAssertEqual(recorded.model, "svara-TTS")
        XCTAssertEqual(recorded.bytes, first.count)
        XCTAssertEqual(TakeMakers.recordPath(forSoundAt: path), "assets/audio/dialogues/m1.maker.json")
        XCTAssertTrue(exists("assets/audio/dialogues/m1.maker.json"), "beside the sound, where sync takes it with the sound")
        XCTAssertEqual(try standing("m1", in: project).maker?.voice, "Malayalam (Female)")

        // Another sound put at the path with no record: the record there is for the sound before.
        try sound(1.5).write(to: folder.appendingPathComponent(path))
        XCTAssertEqual(try standing("m1", in: project), .notRecorded(.replaced))
        XCTAssertEqual(TakeMakers.words(for: .notRecorded(.replaced)).detail, "The sound file was put here without a record.")
        XCTAssertNil(TakeMakers.record(soundAt: path, line: "m1", projectFolder: folder))
        XCTAssertEqual(try standing("m1", in: project), .notRecorded(.replaced), "still not known")

        // The file gone, and a line with no take.
        try FileManager.default.removeItem(at: folder.appendingPathComponent(path))
        XCTAssertEqual(try standing("m1", in: project), .notRecorded(.missing))
        XCTAssertEqual(TakeMakers.words(for: .notRecorded(.missing)).detail, "The take's sound file is not in the project.")
        XCTAssertEqual(try standing("t1", in: project), .noTake)
        XCTAssertEqual(TakeMakers.words(for: .noTake), TakeMakers.Words(title: "", detail: "", mark: "", sentence: "No take."))
    }

    func testARecordWrittenByAnotherVersionStillReads() throws {
        // Fields missing, of the wrong kind, and ones this version does not know.
        let odd = #"{"maker": {"service": "device", "model": "svara-TTS", "online": "no", "later": 7}, "more": true}"#
        let record = try JSONDecoder().decode(TakeRecord.self, from: Data(odd.utf8))
        XCTAssertEqual(record.maker.model, "svara-TTS")
        XCTAssertFalse(record.maker.online)
        XCTAssertEqual(record.maker.made, "")
        XCTAssertNil(record.first)
        // A date that cannot be read is left out, not made up.
        XCTAssertEqual(words(record.maker).detail, "On this Mac")
        XCTAssertEqual(words(record.maker).sentence, "Made by svara-TTS on this Mac.")

        // A takes book from before makers were kept opens, and its takes have none.
        let old = #"{"base": "", "current": "take-1", "phrases": [], "takes": [{"id": "take-1", "file": "x/take-1.wav", "direction": "", "note": "As it was", "kind": "voiced", "made": "2026-12-01T10:00:00Z"}]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let book = try decoder.decode(SoundTakeBook.self, from: Data(old.utf8))
        XCTAssertEqual(book.takes.count, 1)
        XCTAssertNil(book.takes[0].maker)
    }

    // MARK: - In words

    func testWhatTheAppSaysForEveryKindOfMaker() {
        XCTAssertEqual(words(gemini), TakeMakers.Words(
            title: "Gemini 3.8 Flash TTS", detail: "Google, online · voice Kore · 30 Dec 2026, 14:05", mark: "Gemini 3.8",
            sentence: "Made by Gemini 3.8 Flash TTS (Google, online), voice Kore, on 30 Dec 2026 at 14.05."))

        let lite = TakeMaker(service: "google", model: "Gemini 3.8 Flash-Lite TTS", modelId: OnlineVoiceModel.flashLite, voice: "Puck", online: true, made: stamp)
        XCTAssertEqual(words(lite).mark, "Gemini 3.8 Lite")
        let older = TakeMaker(service: "google", model: "Gemini 2.5 Flash TTS", modelId: OnlineVoiceModel.preview, voice: "Kore", online: true, made: stamp)
        XCTAssertEqual(words(older).title, "Gemini 2.5 Flash TTS")
        XCTAssertEqual(words(older).mark, "Gemini 2.5")

        // The server chose the model and did not say which: no model is named.
        let unnamed = TakeMaker(service: "google", model: "", voice: "Kore", online: true, made: stamp)
        XCTAssertEqual(words(unnamed), TakeMakers.Words(
            title: "A Google voice model",
            detail: "Google, online · the server chose the model and did not say which · voice Kore · 30 Dec 2026, 14:05", mark: "Google",
            sentence: "Made by A Google voice model (Google, online), the server chose the model and did not say which, voice Kore, on 30 Dec 2026 at 14.05."))

        XCTAssertEqual(words(TakeMaker(service: "elevenlabs", model: "", online: true, made: stamp)), TakeMakers.Words(
            title: "ElevenLabs", detail: "online · 30 Dec 2026, 14:05", mark: "ElevenLabs",
            sentence: "Made by ElevenLabs (online), on 30 Dec 2026 at 14.05."))

        var male = svara
        male.voice = "Malayalam (Male)"
        XCTAssertEqual(words(male), TakeMakers.Words(
            title: "svara-TTS", detail: "On this Mac · voice Malayalam (Male) · 30 Dec 2026, 14:05", mark: "svara",
            sentence: "Made by svara-TTS on this Mac, voice Malayalam (Male), on 30 Dec 2026 at 14.05."))
        XCTAssertEqual(words(qwen).detail, "On this Mac · a voice made from the character's description · 30 Dec 2026, 14:05")
        XCTAssertEqual(words(qwen).mark, "Qwen")
        let copy = TakeMaker(service: "device", model: "Qwen3-TTS Voice Copy", modelId: LocalVoiceCatalog.qwenCopy.id, voice: TakeMakers.chosenVoice, online: false, made: stamp)
        XCTAssertEqual(words(copy).title, "Qwen3-TTS Voice Copy")
        XCTAssertEqual(words(copy).detail, "On this Mac · the character's chosen voice · 30 Dec 2026, 14:05")
        XCTAssertEqual(words(copy).mark, "Copy")

        XCTAssertEqual(words(TakeMakers.broughtIn("Anita take 3.m4a", now: ISO8601DateFormatter().date(from: stamp)!)), TakeMakers.Words(
            title: "Your file: Anita take 3.m4a", detail: "Brought in 30 Dec 2026, 14:05", mark: "File",
            sentence: "Your file “Anita take 3.m4a”, brought in on 30 Dec 2026 at 14.05."))

        let now = ISO8601DateFormatter().date(from: stamp)!
        XCTAssertEqual(words(TakeMakers.changed(from: male, reference: "Anita audition.wav", now: now)), TakeMakers.Words(
            title: "Voice changed with Seed-VC to Anita audition.wav", detail: "from a svara-TTS take · on this Mac · 30 Dec 2026, 14:05", mark: "Seed-VC",
            sentence: "Voice changed with Seed-VC to Anita audition.wav, from a svara-TTS take, on this Mac, on 30 Dec 2026 at 14.05."))
        XCTAssertEqual(words(TakeMakers.changed(from: nil, reference: "Anita audition.wav", now: now)).detail,
                       "from a take whose maker was not recorded · on this Mac · 30 Dec 2026, 14:05")
        XCTAssertEqual(words(TakeMakers.changed(from: TakeMakers.broughtIn("set.wav"), reference: "Anita audition.wav", now: now)).detail,
                       "from your file “set.wav” · on this Mac · 30 Dec 2026, 14:05")
        XCTAssertEqual(words(TakeMakers.changed(from: TakeMaker(service: "elevenlabs", model: "", online: true, made: stamp), reference: "a.wav", now: now)).detail,
                       "from an ElevenLabs take · on this Mac · 30 Dec 2026, 14:05")

        // An edit, and a phrase joined in from a take made by another model.
        XCTAssertEqual(words(TakeMakers.edited(gemini)!).detail, "Google, online · voice Kore · 30 Dec 2026, 14:05 · edited in the app since")
        XCTAssertEqual(words(TakeMakers.joined(gemini, phraseFrom: male)!).detail,
                       "Google, online · voice Kore · 30 Dec 2026, 14:05 · with a phrase from a svara-TTS take · edited in the app since")
        XCTAssertNil(TakeMakers.joined(gemini, phraseFrom: gemini)?.joined, "a phrase from the same model is not another maker")
        XCTAssertNil(TakeMakers.edited(nil), "a take with no record has none after an edit")
        XCTAssertNil(TakeMakers.joined(nil, phraseFrom: male), "a take that is partly unknown is not recorded")
        XCTAssertNil(TakeMakers.joined(gemini, phraseFrom: nil))

        // A line too short on the Score for its mark carries the short form.
        XCTAssertEqual([gemini, lite, older, unnamed, male, qwen, copy, TakeMakers.broughtIn("a.wav"), TakeMakers.changed(from: nil, reference: "r.wav"),
                        TakeMaker(service: "elevenlabs", model: "", online: true, made: stamp)].map(TakeMakers.shortMark),
                       ["G3.8", "G3.8L", "G2.5", "G", "sv", "Qw", "Cp", "File", "VC", "EL"])

        // What a film's takes are counted under.
        XCTAssertEqual([gemini, unnamed, male, TakeMakers.broughtIn("a.wav"), TakeMakers.changed(from: nil, reference: "r.wav")].map(TakeMakers.group),
                       ["Gemini 3.8 Flash TTS", "A Google voice model", "svara-TTS", "Your own files", "Seed-VC"])
    }

    func testMakersAreBuiltFromWhatTheModelWasAsked() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: stamp))
        var malayalam = SpeechGenerationRequest(text: "നീ എവിടെ പോകുന്നു", provider: .onDevice)
        malayalam.voiceGender = "male"
        let spoken = TakeMakers.onThisMac(LocalVoiceCatalog.svara, request: malayalam, now: now)
        XCTAssertEqual(spoken, TakeMaker(service: "device", model: "svara-TTS", modelId: "mlx-community/svara-tts-v1-8bit",
                                         voice: "Malayalam (Male)", online: false, made: stamp))
        XCTAssertEqual(TakeMakers.onThisMac(LocalVoiceCatalog.qwen, request: malayalam, now: now).voice, TakeMakers.describedVoice)
        XCTAssertEqual(TakeMakers.onThisMac(LocalVoiceCatalog.qwenCopy, request: malayalam, now: now).voice, TakeMakers.chosenVoice)
        XCTAssertEqual(TakeMakers.onThisMac(LocalVoiceCatalog.qwenCopy, request: malayalam, now: now).model, "Qwen3-TTS Voice Copy")

        // Google asked for a model by name.
        var google = SpeechGenerationRequest(text: "Hello.", provider: .google, voiceName: "Kore")
        google.model = OnlineVoiceModel.flash
        XCTAssertEqual(TakeMakers.online(google, serverModels: nil, now: now),
                       TakeMaker(service: "google", model: "Gemini 3.8 Flash TTS", modelId: "gemini-3.8-flash-tts", voice: "Kore", online: true, made: stamp))
        // No model named: the server's own, which is named only when the server has said which that is.
        google.model = nil
        let listed = TakeMakers.online(google, serverModels: [OnlineVoiceModel.preview, OnlineVoiceModel.flash], now: now)
        XCTAssertEqual([listed.model, listed.modelId], ["Gemini 2.5 Flash TTS", "gemini-2.5-flash-preview-tts"])
        let unsaid = TakeMakers.online(google, serverModels: nil, now: now)
        XCTAssertEqual(unsaid.model, "")
        XCTAssertNil(unsaid.modelId, "never assumed")
        XCTAssertEqual(unsaid.voice, "Kore")

        let eleven = TakeMakers.online(SpeechGenerationRequest(text: "Hello.", provider: .elevenlabs), serverModels: [OnlineVoiceModel.flash], now: now)
        XCTAssertEqual(eleven, TakeMaker(service: "elevenlabs", model: "", online: true, made: stamp))
    }

    #if arch(arm64)
    private actor Runner: QwenVoiceRunning, SvaraVoiceRunning {
        let samples: [Float]
        init(samples: [Float]) { self.samples = samples }
        func speak(text: String, language: String, instruct: String, seed: UInt64?, weightsDirectory: URL) async throws -> LocalVoiceAudio {
            LocalVoiceAudio(samples: samples, sampleRate: 24_000)
        }
        func speak(text: String, voice: String, seed: UInt64?, weightsDirectory: URL, codecDirectory: URL) async throws -> LocalVoiceAudio {
            LocalVoiceAudio(samples: samples.reversed(), sampleRate: 24_000)
        }
        func unload() async {}
    }

    /// An engine with these models marked as downloaded, speaking through a stand-in.
    private func engine(with models: [LocalVoiceModel]) throws -> LocalVoiceEngine {
        let root = outside.appendingPathComponent("voice-models")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for model in models {
            try Data().write(to: root.appendingPathComponent(".ready-" + model.id.replacingOccurrences(of: "/", with: "_")))
        }
        let runner = Runner(samples: tone(0.5, hz: Float.random(in: 120...480)))
        LocalVoiceEngine.qwenRunner = runner
        LocalVoiceEngine.svaraRunner = runner
        let engine = LocalVoiceEngine(storageRoot: root, defaults: defaults)
        SoundTools.voiceEngine = engine
        return engine
    }

    func testAVoiceModelOnThisMacIsRememberedByTheSoundItMade() async throws {
        let engine = try engine(with: [LocalVoiceCatalog.qwen, LocalVoiceCatalog.svara])
        var malayalam = SpeechGenerationRequest(text: "നീ എവിടെ പോകുന്നു", provider: .onDevice)
        malayalam.voiceGender = "female"
        let indian = try await engine.speak(malayalam)
        let byIndian = try XCTUnwrap(TakeMakers.remembered(for: indian))
        XCTAssertEqual([byIndian.service, byIndian.model, byIndian.voice], ["device", "svara-TTS", "Malayalam (Female)"])
        XCTAssertFalse(byIndian.online)

        let english = try await engine.speak(SpeechGenerationRequest(text: "I am coming.", provider: .onDevice))
        let byEnglish = try XCTUnwrap(TakeMakers.remembered(for: english))
        XCTAssertEqual([byEnglish.model, byEnglish.modelId, byEnglish.voice],
                       ["Qwen3-TTS Voice Design", LocalVoiceCatalog.qwen.id, TakeMakers.describedVoice])

        // The bytes written as a line's take: the record is what the model was, not what the settings say now.
        var project = film()
        try voice("m1", in: &project, indian)
        defaults.set("google", forKey: AIFunction.speech.preferenceKey)
        XCTAssertEqual(TakeMakers.record(soundAt: "assets/audio/dialogues/m1.wav", line: "m1", projectFolder: folder)?.model, "svara-TTS")
        XCTAssertEqual(try standing("m1", in: project).maker?.model, "svara-TTS")
        XCTAssertNil(TakeMakers.remembered(for: sound()), "a sound nobody was seen making")
    }
    #endif

    // MARK: - Through the takes book

    func testKeptTakesCarryTheirMakerAndTheOneChosenIsTheLinesMaker() throws {
        var project = film()
        let first = sound()
        try voice("t1", in: &project, first)
        TakeMakers.remember(qwen, for: first)
        TakeMakers.record(soundAt: "assets/audio/dialogues/t1.wav", line: "t1", projectFolder: folder)

        // Before the take in use is replaced it is kept, with who made it.
        try SoundTakes.keepFirst(of: try line("t1", in: project), projectFolder: folder)
        let asItWas = try XCTUnwrap(SoundTakes.book(line: "t1", projectFolder: folder).takes.first)
        XCTAssertEqual(asItWas.maker?.model, "Qwen3-TTS Voice Design")

        // An answer a voice service was seen making, and one nobody can vouch for.
        let spoken = sound(1.2)
        TakeMakers.remember(gemini, for: spoken)
        let answer = try SoundTakes.keep(try file("answer.wav", spoken), line: "t1", kind: "answer", direction: "", note: "",
                                         inUse: false, projectFolder: folder)
        XCTAssertEqual(answer.maker?.model, "Gemini 3.8 Flash TTS")
        XCTAssertEqual(answer.maker?.bytes, spoken.count)
        let stray = try SoundTakes.keep(try file("stray.wav", sound(0.8)), line: "t1", kind: "answer", direction: "", note: "",
                                        inUse: false, projectFolder: folder)
        XCTAssertNil(stray.maker)

        try SoundTakes.use(answer.id, line: "t1", projectFolder: folder)
        XCTAssertEqual(try standing("t1", in: project).maker?.model, "Gemini 3.8 Flash TTS")
        try SoundTakes.use(stray.id, line: "t1", projectFolder: folder)
        XCTAssertEqual(try standing("t1", in: project), .notRecorded(.kept), "its maker was never known, and is not taken from the take before")
        XCTAssertEqual(TakeMakers.words(for: .notRecorded(.kept)).detail, "One of this line's kept takes. Who made it was not written down.")
        try SoundTakes.use(asItWas.id, line: "t1", projectFolder: folder)
        XCTAssertEqual(try standing("t1", in: project).maker?.model, "Qwen3-TTS Voice Design")

        // With the record beside the sound lost, a kept take with the same sound still says.
        try FileManager.default.removeItem(at: folder.appendingPathComponent("assets/audio/dialogues/t1.maker.json"))
        XCTAssertEqual(try standing("t1", in: project).maker?.model, "Qwen3-TTS Voice Design")
    }

    func testAnEditKeepsTheMakerAndPuttingTheFirstVersionBackPutsItsRecordBack() async throws {
        var project = film()
        let rate = 8_000
        func quietEnds() -> Data {
            let hz = Float.random(in: 0.2...0.4)
            let samples: [Float] = (0..<rate).map { (index: Int) -> Float in index > 2_000 && index < 6_000 ? 0.4 * sinf(Float(index) * hz) : 0 }
            return LocalVoiceSound.wav(samples: samples, sampleRate: rate)
        }
        let recorded = quietEnds()
        try voice("t1", in: &project, recorded)
        TakeMakers.remember(gemini, for: recorded)
        TakeMakers.record(soundAt: "assets/audio/dialogues/t1.wav", line: "t1", projectFolder: folder)
        try voice("t2", in: &project, quietEnds())
        let bridge = FakeBridge(project: project, folder: folder)
        let host = host(bridge)

        _ = try await call(host, "sound_file_edit", ["line": "t1", "edits": [["op": "trim_silence"]]])
        XCTAssertTrue(exists("assets/audio/dialogues/t1.original.wav"))
        let edited = try XCTUnwrap(try standing("t1", in: bridge.project).maker)
        XCTAssertEqual(edited.model, "Gemini 3.8 Flash TTS")
        XCTAssertEqual(edited.edited, true)
        XCTAssertTrue(words(edited).detail.hasSuffix(" · edited in the app since"))
        // Edited again: still the same maker, and the first version's record is kept.
        _ = try await call(host, "sound_file_edit", ["line": "t1", "edits": [["op": "gain", "db": -3]]])
        XCTAssertEqual(try standing("t1", in: bridge.project).maker?.edited, true)
        XCTAssertEqual(TakeMakers.firstMaker(ofSoundAt: "assets/audio/dialogues/t1.wav", projectFolder: folder)?.model, "Gemini 3.8 Flash TTS")
        XCTAssertNil(TakeMakers.firstMaker(ofSoundAt: "assets/audio/dialogues/t1.wav", projectFolder: folder)?.edited)

        _ = try await call(host, "sound_file_restore", ["line": "t1"])
        let back = try XCTUnwrap(try standing("t1", in: bridge.project).maker)
        XCTAssertEqual(back.model, "Gemini 3.8 Flash TTS")
        XCTAssertNil(back.edited, "the first version is not an edited one")

        // A take with no record has none after an edit, and none after it is put back.
        _ = try await call(host, "sound_file_edit", ["line": "t2", "edits": [["op": "trim_silence"]]])
        XCTAssertEqual(try standing("t2", in: bridge.project), .notRecorded(.before))
        _ = try await call(host, "sound_file_restore", ["line": "t2"])
        XCTAssertEqual(try standing("t2", in: bridge.project), .notRecorded(.before))
    }

    // MARK: - The voice changer

    func testAChangedTakeSaysWhatItWasChangedFromAndTo() async throws {
        VoiceChanger.shared = ScriptedChanger()
        var project = film()
        let spoken = sound(2)
        try voice("m1", in: &project, spoken)
        TakeMakers.remember(svara, for: spoken)
        TakeMakers.record(soundAt: "assets/audio/dialogues/m1.wav", line: "m1", projectFolder: folder)
        try voice("t1", in: &project, sound(2))
        for name in ["Mara", "Teo"] {
            let recording = try file("\(name) audition.wav", LocalVoiceSound.wav(samples: tone(5, hz: 240, rate: 44_100), sampleRate: 44_100))
            let index = try XCTUnwrap(SoundDesk.characterIndex(name, in: project))
            try VoiceChoice.use(recording: recording, words: "", for: &project.characters[index], projectFolder: folder)
        }
        let bridge = FakeBridge(project: project, folder: folder)
        let mara = try XCTUnwrap(bridge.project?.characters.first { $0.name == "Mara" })
        let teo = try XCTUnwrap(bridge.project?.characters.first { $0.name == "Teo" })

        let result = await VoiceChangeRun.change(lines: [try line("m1", in: bridge.project)], of: mara, bridge: bridge)
        XCTAssertEqual(result.changed, 1, result.problem ?? "")
        let changed = try XCTUnwrap(try standing("m1", in: bridge.project).maker)
        XCTAssertEqual([changed.service, changed.model, changed.reference, changed.from], ["changer", "Seed-VC", "Mara audition.wav", "a svara-TTS take"])
        XCTAssertFalse(changed.online)
        XCTAssertEqual(TakeMakers.words(for: changed).title, "Voice changed with Seed-VC to Mara audition.wav")
        XCTAssertTrue(TakeMakers.words(for: changed).detail.hasPrefix("from a svara-TTS take · on this Mac · "))
        // The take it was made from is kept with its own maker.
        let book = SoundTakes.book(line: "m1", projectFolder: folder)
        XCTAssertEqual(book.takes.map { $0.maker?.model }, ["svara-TTS", "Seed-VC"])

        // A take whose maker was not recorded: the changed take says so.
        _ = await VoiceChangeRun.change(lines: [try line("t1", in: bridge.project)], of: teo, bridge: bridge)
        let unknown = try XCTUnwrap(try standing("t1", in: bridge.project).maker)
        XCTAssertNil(unknown.from)
        XCTAssertTrue(TakeMakers.words(for: unknown).detail.hasPrefix("from a take whose maker was not recorded · on this Mac · "))

        // Put back: each line is what it was, recorded or not.
        XCTAssertEqual(VoiceChangeRun.restore(lines: [try line("m1", in: bridge.project), try line("t1", in: bridge.project)], bridge: bridge).restored, 2)
        XCTAssertEqual(try standing("m1", in: bridge.project).maker?.model, "svara-TTS")
        XCTAssertNil(try standing("t1", in: bridge.project).maker)
    }

    func testTheVoiceChangersRowOnALineInEachState() throws {
        func row(reference: String? = "Anita audition.wav", setUp: Bool? = true, hasTake: Bool = true, changed: Bool = false,
                 toThis: Bool = false, seconds: Double? = 4, loaded: Bool = true, running: Bool = false) -> TakeChangerRow {
            TakeChangerRow.of(character: "Mara", reference: reference, setUp: setUp, hasTake: hasTake, changed: changed,
                              toThisReference: toThis, seconds: seconds, loaded: loaded, running: running)
        }
        // No recording: one quiet line saying where to add it, and the way there.
        XCTAssertEqual(row(reference: nil), TakeChangerRow(
            text: "Mara has no actor's voice yet. Add a recording in Sound › Cast, under Actor's voice, and the voice changer can give this take that voice.",
            actions: [.openCast]))
        XCTAssertEqual(row(reference: nil, hasTake: false).text,
                       "Mara has no actor's voice yet. Add a recording in Sound › Cast, under Actor's voice, and once this line is voiced the voice changer can give its take that voice.")
        // A recording and the changer set up: the row names it and offers the change.
        let ready = row()
        XCTAssertEqual(ready.title, "Seed-VC, to Anita audition.wav")
        XCTAssertEqual(ready.text, "Gives this take that voice, with the same words and timing, in any language. It takes about 20 seconds, and the take as it is now is kept.")
        XCTAssertEqual(ready.actions, [.change])
        XCTAssertTrue(row(loaded: false).text.contains("It takes about "), "longer when its program has to start first")
        XCTAssertNotEqual(row(loaded: false).text, ready.text)
        // A changed take: the original can be put back.
        XCTAssertEqual(row(changed: true, toThis: true), TakeChangerRow(
            title: "Seed-VC, to Anita audition.wav", text: "This take is in that voice. The take it was made from is kept.", actions: [.putBack]))
        // Changed with a recording the character no longer has: both.
        XCTAssertEqual(row(changed: true, toThis: false).actions, [.change, .putBack])
        XCTAssertTrue(row(changed: true, toThis: false).text.hasPrefix("This take is in the voice of an earlier recording."))
        // Not set up, no take yet, working, and not yet known.
        XCTAssertEqual(row(setUp: false).text, "The voice changer is not set up on this Mac. Download Seed-VC, or choose its folder, in Settings › AI Services, under On this Mac.")
        XCTAssertTrue(row(setUp: false).actions.isEmpty)
        XCTAssertEqual(row(hasTake: false).text, "Voice this line first. The voice changer changes a take that is already made; it does not speak text.")
        XCTAssertTrue(row(hasTake: false).actions.isEmpty)
        XCTAssertEqual(row(running: true), TakeChangerRow(title: "Seed-VC, to Anita audition.wav", text: "Changing this take…", isRunning: true))
        XCTAssertEqual(row(setUp: nil), TakeChangerRow(title: "Seed-VC, to Anita audition.wav", text: ""))
        XCTAssertEqual([TakeChangerRow.Action.change, .putBack, .openCast].map(TakeChangerRow.label),
                       ["Change This Take", "Put the Original Back", "Open Cast"])
    }

    func testTheRowIsReadFromTheProjectsOwnFiles() async throws {
        VoiceChanger.shared = ScriptedChanger()
        var project = film()
        try voice("m1", in: &project, sound(2))
        let status = VoiceChangerStatus(state: .ready, folder: "/scripted", loaded: true)
        let before = try XCTUnwrap(project.characters.first { $0.name == "Mara" })
        XCTAssertEqual(VoiceChangerTakes.row(for: try line("m1", in: project), character: before, projectFolder: folder, status: status, running: false).actions,
                       [.openCast])

        let recording = try file("Anita audition.wav", LocalVoiceSound.wav(samples: tone(5, hz: 240, rate: 44_100), sampleRate: 44_100))
        try VoiceChoice.use(recording: recording, words: "", for: &project.characters[0], projectFolder: folder)
        let bridge = FakeBridge(project: project, folder: folder)
        let mara = try XCTUnwrap(bridge.project?.characters.first)
        var row = VoiceChangerTakes.row(for: try line("m1", in: bridge.project), character: mara, projectFolder: folder, status: status, running: false)
        XCTAssertEqual(row.title, "Seed-VC, to Anita audition.wav")
        XCTAssertEqual(row.actions, [.change])
        XCTAssertEqual(VoiceChangerTakes.row(for: try line("m1", in: bridge.project), character: mara, projectFolder: folder,
                                             status: VoiceChangerStatus(state: .notSetUp("no folder")), running: false).actions, [])

        _ = await VoiceChangeRun.change(lines: [try line("m1", in: bridge.project)], of: mara, bridge: bridge)
        row = VoiceChangerTakes.row(for: try line("m1", in: bridge.project), character: mara, projectFolder: folder, status: status, running: false)
        XCTAssertEqual(row.actions, [.putBack])
        XCTAssertEqual(row.text, "This take is in that voice. The take it was made from is kept.")
    }

    // MARK: - The engine in use for a film

    func testWhichEngineAFilmsLinesGoTo() {
        func source(_ model: String, problem: String? = nil) -> LocalVoiceSource { LocalVoiceSource(model: model, detail: "", problem: problem) }
        let both = [LocalVoiceCatalog.qwen, LocalVoiceCatalog.svara]

        // On this Mac it is counted from the film's own lines, most lines first.
        let counted = VoiceEngineInUse.of(sources: Array(repeating: source("svara-TTS"), count: 42) + Array(repeating: source("Qwen3-TTS Voice Design"), count: 3),
                                          service: "device", downloaded: both, online: nil, onTheServer: nil)
        XCTAssertEqual(counted.sentence, "Dialogue voices: On this Mac · 42 lines: svara-TTS · 3 lines: Qwen3-TTS Voice Design")
        XCTAssertEqual(counted.parts.map(\.lines), [42, 3])
        XCTAssertNil(counted.warning)
        let one = VoiceEngineInUse.of(sources: [source("Qwen3-TTS Voice Copy")], service: "device", downloaded: both, online: nil, onTheServer: nil)
        XCTAssertEqual(one.sentence, "Dialogue voices: On this Mac · 1 line: Qwen3-TTS Voice Copy")

        // A model the lines need and this Mac does not have.
        let needed = LocalVoiceError.needsModel(LocalVoiceCatalog.svara, forLanguage: "Malayalam").errorDescription
        let lacking = VoiceEngineInUse.of(sources: [source("svara-TTS", problem: needed), source("Qwen3-TTS Voice Design")],
                                          service: "device", downloaded: [LocalVoiceCatalog.qwen], online: nil, onTheServer: nil)
        XCTAssertEqual(lacking.detail, "1 line: svara-TTS, not downloaded · 1 line: Qwen3-TTS Voice Design")
        XCTAssertEqual(lacking.warning, "1 line needs svara-TTS, which is not downloaded. Download it in Settings › AI Services, under On this Mac.",
                       "said for the film, not for one line")
        XCTAssertEqual(VoiceEngineInUse.of(sources: Array(repeating: source("svara-TTS", problem: needed), count: 3), service: "device",
                                           downloaded: [LocalVoiceCatalog.qwen], online: nil, onTheServer: nil).warning,
                       "3 lines need svara-TTS, which is not downloaded. Download it in Settings › AI Services, under On this Mac.")
        XCTAssertEqual(VoiceEngineInUse.of(sources: [source("No voice model", problem: LocalVoiceError.noModel.errorDescription)], service: "device",
                                           downloaded: [], online: nil, onTheServer: nil).warning, LocalVoiceError.noModel.errorDescription)

        // A film with no lines yet: what would speak them.
        XCTAssertEqual(VoiceEngineInUse.of(sources: [], service: "device", downloaded: both, online: nil, onTheServer: nil).sentence,
                       "Dialogue voices: On this Mac · svara-TTS for lines in an Indian script, Qwen3-TTS Voice Design for the rest")
        XCTAssertEqual(VoiceEngineInUse.of(sources: [], service: "device", downloaded: [LocalVoiceCatalog.qwen], online: nil, onTheServer: nil).detail,
                       "Qwen3-TTS Voice Design")
        let nothing = VoiceEngineInUse.of(sources: [], service: "device", downloaded: [], online: nil, onTheServer: nil)
        XCTAssertEqual(nothing.detail, "no voice model downloaded")
        XCTAssertEqual(nothing.warning, LocalVoiceError.noModel.errorDescription)

        // Online.
        let lines = Array(repeating: source("x"), count: 5)
        let chosen = VoiceEngineInUse.of(sources: lines, service: "google", downloaded: [], online: OnlineVoiceModel.flash,
                                         onTheServer: [OnlineVoiceModel.preview, OnlineVoiceModel.flash])
        XCTAssertEqual(chosen.sentence, "Dialogue voices: Google, online · Gemini 3.8 Flash TTS")
        XCTAssertNil(chosen.warning)
        XCTAssertEqual(chosen.parts, [VoiceEngineInUse.Part(model: "Gemini 3.8 Flash TTS", lines: 5, problem: nil)])
        let absent = VoiceEngineInUse.of(sources: lines, service: "google", downloaded: [], online: OnlineVoiceModel.flash, onTheServer: [OnlineVoiceModel.preview])
        XCTAssertEqual(absent.warning, "The server cannot speak with Gemini 3.8 Flash TTS yet. Choose Server default under Change, or try again once the server has been updated.")
        XCTAssertNil(VoiceEngineInUse.of(sources: lines, service: "google", downloaded: [], online: OnlineVoiceModel.flash, onTheServer: nil).warning,
                     "a server that could not be asked is not accused")
        XCTAssertEqual(VoiceEngineInUse.of(sources: lines, service: "google", downloaded: [], online: nil, onTheServer: [OnlineVoiceModel.preview]).sentence,
                       "Dialogue voices: Google, online · Server default (Gemini 2.5 Flash TTS)")
        XCTAssertEqual(VoiceEngineInUse.of(sources: lines, service: "google", downloaded: [], online: nil, onTheServer: nil).sentence,
                       "Dialogue voices: Google, online · Server default", "the server has not said which model is its own")
        XCTAssertEqual(VoiceEngineInUse.of(sources: lines, service: "elevenlabs", downloaded: [], online: nil, onTheServer: nil).sentence,
                       "Dialogue voices: ElevenLabs, online")
    }

    // MARK: - A file of the owner's own (DC-0198)

    func testAFileThatCannotBeALinesTakeIsRefusedInPlainWords() throws {
        var project = film()
        try voice("t1", in: &project, sound())
        let line = try line("t1", in: project)
        let missing = outside.appendingPathComponent("nowhere.wav")
        refuses("There is no file at \(missing.path).") { _ = try LineFile.use(missing, for: line, projectFolder: folder) }
        let text = try file("notes.wav", Data("these are not samples".utf8))
        refuses("“notes.wav” cannot be read as sound. Use a WAV, AIFF, CAF, MP3 or M4A file.") { _ = try LineFile.use(text, for: line, projectFolder: folder) }
        let blip = try file("blip.wav", sound(0.02))
        refuses("“blip.wav” holds no sound.") { _ = try LineFile.use(blip, for: line, projectFolder: folder) }
        let silence = try file("silence.wav", LocalVoiceSound.wav(samples: [Float](repeating: 0, count: 24_000), sampleRate: 24_000))
        refuses("“silence.wav” is silent.") { _ = try LineFile.use(silence, for: line, projectFolder: folder) }
        let session = try file("session.wav", LocalVoiceSound.wav(samples: tone(601, hz: 200, rate: 4_000), sampleRate: 4_000))
        refuses("“session.wav” is 10 minutes 1 second long. A line's take can be at most 10 minutes.") { _ = try LineFile.use(session, for: line, projectFolder: folder) }
        let own = folder.appendingPathComponent(line.take)
        refuses("“t1.wav” is already the take this line plays.") { _ = try LineFile.use(own, for: line, projectFolder: folder) }

        // Nothing was kept, written or changed by any of them.
        XCTAssertTrue(SoundTakes.book(line: "t1", projectFolder: folder).takes.isEmpty)
        XCTAssertEqual(LineFile.longestSeconds, 600)
        XCTAssertEqual(LineFile.kinds, ["wav", "aif", "aiff", "caf", "mp3", "m4a"])
    }

    func testAFileBecomesTheTakeAndTheTakeItHadIsKept() throws {
        var project = film()
        let voiced = sound(1)
        try voice("t1", in: &project, voiced)
        TakeMakers.remember(gemini, for: voiced)
        TakeMakers.record(soundAt: "assets/audio/dialogues/t1.wav", line: "t1", projectFolder: folder)
        let bridge = FakeBridge(project: project, folder: folder)
        let wav = sound(2.5, rate: 44_100)
        let recording = try file("Anita take 3.wav", wav)

        let used = try LineFileRun.use(recording, line: "t1", bridge: bridge)
        XCTAssertEqual(used.path, "assets/audio/dialogues/t1.wav")
        XCTAssertEqual(used.seconds, 2.5, accuracy: 0.01)
        XCTAssertEqual(used.sampleRate, 44_100, "kept at the file's own rate")
        XCTAssertEqual(used.channels, 1)
        // The new take: a recording, named after the file, made by the file.
        XCTAssertEqual([used.take.kind, used.take.note], ["recorded", "Your file “Anita take 3.wav”"])
        XCTAssertEqual(used.maker.service, "file")
        XCTAssertEqual(used.maker.file, "Anita take 3.wav")
        // The take it had: kept, with who made it, so it can be put back.
        let kept = try XCTUnwrap(used.kept)
        XCTAssertEqual([kept.kind, kept.note, kept.maker?.model], ["voiced", "As it was", "Gemini 3.8 Flash TTS"])
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(kept.file)), voiced)
        let book = SoundTakes.book(line: "t1", projectFolder: folder)
        XCTAssertEqual(book.takes.map(\.id), [kept.id, used.take.id])
        XCTAssertEqual(book.current, used.take.id)
        // The file given was only read.
        XCTAssertEqual(try Data(contentsOf: recording), wav)

        // The line plays the file, and says so.
        let playing = try XCTUnwrap(try standing("t1", in: bridge.project).maker)
        XCTAssertEqual(TakeMakers.words(for: playing).title, "Your file: Anita take 3.wav")
        XCTAssertEqual(TakeMakers.words(for: playing).mark, "File")
        // The path is the one the line already had: the project is not edited, and whoever plays or draws it is told.
        XCTAssertEqual(bridge.edits, 0)
        XCTAssertEqual(bridge.changed, ["assets/audio/dialogues/t1.wav"])

        // The line is as long as its take on the film's clock: it was a second, it is two and a half.
        let dialogue = try XCTUnwrap(bridge.project?.sequences[0].scenes[0].dialogues.first { $0.uuid == "t1" })
        XCTAssertEqual(FilmClock.seconds(of: dialogue, wpm: 150, folder: folder), 2.5 + FilmClock.takeTail, accuracy: 0.01)
        XCTAssertEqual(FilmClock.basis(of: dialogue, folder: folder), .take)

        // Putting the earlier take back puts its maker back.
        try SoundTakes.use(kept.id, line: "t1", projectFolder: folder)
        XCTAssertEqual(try standing("t1", in: bridge.project).maker?.model, "Gemini 3.8 Flash TTS")
        XCTAssertEqual(FilmClock.seconds(of: dialogue, wpm: 150, folder: folder), 1 + FilmClock.takeTail, accuracy: 0.01)

        // A take from before the app kept makers, replaced by a file and put back: nothing went wrong, and it says so.
        var older = film()
        try voice("t2", in: &older, sound(0.7))
        XCTAssertEqual(try standing("t2", in: older), .notRecorded(.before))
        let olderBridge = FakeBridge(project: older, folder: folder)
        let swapped = try LineFileRun.use(try file("Anita take 5.wav", sound(1.1)), line: "t2", bridge: olderBridge)
        XCTAssertNil(try XCTUnwrap(swapped.kept).maker)
        try SoundTakes.use(try XCTUnwrap(swapped.kept).id, line: "t2", projectFolder: folder)
        XCTAssertEqual(try standing("t2", in: olderBridge.project), .notRecorded(.kept))
        // A sound put at the line's path by something else is still called that.
        try sound(0.9).write(to: folder.appendingPathComponent("assets/audio/dialogues/t2.wav"))
        XCTAssertEqual(try standing("t2", in: olderBridge.project), .notRecorded(.replaced))

        // A second file: the take in use is one of the kept takes already, so it is not kept twice.
        try SoundTakes.use(used.take.id, line: "t1", projectFolder: folder)
        let again = try LineFileRun.use(try file("Anita take 4.wav", sound(1.5)), line: "t1", bridge: bridge)
        XCTAssertEqual(again.kept?.id, used.take.id)
        XCTAssertEqual(SoundTakes.book(line: "t1", projectFolder: folder).takes.count, 3)
    }

    func testALineWithNoTakeOrATakeElsewhereIsPointedAtTheFile() throws {
        var project = film()
        try voice("m1", in: &project, sound(), at: "assets/audio/dialogues/old name.wav")
        let bridge = FakeBridge(project: project, folder: folder)

        // No take before: nothing to keep, and the line gets one.
        let first = try LineFileRun.use(try file("on set.wav", sound(1.2)), line: "t2", bridge: bridge)
        XCTAssertNil(first.kept)
        XCTAssertEqual(try line("t2", in: bridge.project).take, "assets/audio/dialogues/t2.wav")
        XCTAssertEqual(bridge.edits, 1)
        XCTAssertEqual(SoundTakes.book(line: "t2", projectFolder: folder).takes.map(\.kind), ["recorded"])

        // A take at another path, with no record: kept as it was, and said to be not recorded.
        let second = try LineFileRun.use(try file("on set 2.wav", sound(1.2)), line: "m1", bridge: bridge)
        XCTAssertEqual(try line("m1", in: bridge.project).take, "assets/audio/dialogues/m1.wav")
        XCTAssertEqual(bridge.edits, 2)
        XCTAssertNil(second.kept?.maker)
        XCTAssertTrue(exists("assets/audio/dialogues/old name.wav"), "the sound it had is not removed")
        XCTAssertEqual(bridge.changed, ["assets/audio/dialogues/t2.wav", "assets/audio/dialogues/m1.wav"])

        refuses("There is no line with the id “zzz”.") { _ = try LineFileRun.use(try file("x.wav", sound()), line: "zzz", bridge: bridge) }
        let unsaved = FakeBridge(project: project, folder: nil)
        refuses("Save the project first, so the sound file has somewhere to go.") { _ = try LineFileRun.use(try file("y.wav", sound()), line: "t1", bridge: unsaved) }
    }

    func testEveryKindOfFileTheSystemReadsIsTaken() throws {
        let bridge = FakeBridge(project: film(), folder: folder)
        let kinds: [(name: String, settings: [String: Any])] = [
            ("take.aiff", [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsBigEndianKey: true, AVLinearPCMIsFloatKey: false]),
            ("take.caf", [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 24, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsFloatKey: false]),
            ("take.m4a", [AVFormatIDKey: kAudioFormatMPEG4AAC]),
        ]
        for kind in kinds {
            let source = try encoded(kind.name, seconds: 1.5, settings: kind.settings)
            let before = try Data(contentsOf: source)
            let used = try LineFileRun.use(source, line: "t1", bridge: bridge)
            XCTAssertEqual(used.seconds, 1.5, accuracy: 0.1, kind.name)
            XCTAssertEqual(used.path, "assets/audio/dialogues/t1.wav", "\(kind.name): a line's take is a WAV whatever the file was")
            XCTAssertTrue(used.take.file.hasSuffix(".wav"), kind.name)
            XCTAssertEqual(used.maker.file, kind.name)
            let written = try SoundBuffer(contentsOf: folder.appendingPathComponent(used.path))
            XCTAssertEqual(written.sampleRate, 44_100, kind.name)
            XCTAssertGreaterThan(written.peak(), 0.2, kind.name)
            XCTAssertEqual(try Data(contentsOf: source), before, "\(kind.name) was only read")
        }
    }

    // MARK: - Over MCP

    func testAnAgentUsesAFileAndReadsWhoMadeEachTake() async throws {
        var project = film()
        try voice("m1", in: &project, sound())
        let voiced = sound()
        try voice("t1", in: &project, voiced)
        TakeMakers.remember(gemini, for: voiced)
        TakeMakers.record(soundAt: "assets/audio/dialogues/t1.wav", line: "t1", projectFolder: folder)
        let bridge = FakeBridge(project: project, folder: folder)
        let host = host(bridge)

        // Every line says who made its take, and who would make the next.
        var rows = try await listed(host)
        XCTAssertEqual(rows.map { $0["id"]?.stringValue }, ["m1", "t1", "t2"])
        XCTAssertEqual(rows[0]["madeBy"]?.stringValue, "Not recorded. Made before the app kept this.")
        XCTAssertEqual(rows[0]["maker"]?["recorded"]?.boolValue, false)
        XCTAssertEqual(rows[0]["maker"]?["reason"]?.stringValue, "before")
        XCTAssertNil(rows[0]["maker"]?["model"], "nothing is guessed for a take with no record")
        XCTAssertTrue(rows[1]["madeBy"]?.stringValue?.hasPrefix("Made by Gemini 3.8 Flash TTS (Google, online), voice Kore, on ") ?? false)
        let maker = try XCTUnwrap(rows[1]["maker"])
        XCTAssertEqual([maker["service"]?.stringValue, maker["model"]?.stringValue, maker["modelId"]?.stringValue, maker["voice"]?.stringValue,
                        maker["made"]?.stringValue, maker["mark"]?.stringValue],
                       ["google", "Gemini 3.8 Flash TTS", "gemini-3.8-flash-tts", "Kore", stamp, "Gemini 3.8"])
        XCTAssertEqual([maker["recorded"]?.boolValue, maker["online"]?.boolValue], [true, true])
        XCTAssertNil(rows[2]["madeBy"], "a line with no take has no maker")
        XCTAssertNil(rows[2]["maker"])
        XCTAssertEqual(rows.map { $0["newTakeBy"]?.stringValue }, Array(repeating: "Gemini 2.5 Flash TTS", count: 3),
                       "the shipped setting: Google, the server's own model")

        // What is refused.
        await refused(host, "sound_line_use_file", ["line": "zzz", "path": "/tmp/x.wav"], saying: "no line has the id zzz")
        let nowhere = outside.appendingPathComponent("nowhere.wav").path
        await refused(host, "sound_line_use_file", ["line": "t1", "path": .string(nowhere)], saying: "there is no file at \(nowhere)")
        let silence = try file("silence.wav", LocalVoiceSound.wav(samples: [Float](repeating: 0, count: 24_000), sampleRate: 24_000))
        await refused(host, "sound_line_use_file", ["line": "t1", "path": .string(silence.path)], saying: "“silence.wav” is silent.")
        await refused(host, "sound_line_use_file", ["line": "t1"], saying: "path")
        XCTAssertEqual(bridge.changed, [], "a refusal changes nothing")

        // A file becomes the take.
        let recording = try file("Anita take 3.wav", sound(2))
        let used = try await call(host, "sound_line_use_file", ["line": "t1", "path": .string(recording.path)])
        XCTAssertEqual(used["ok"]?.boolValue, true)
        XCTAssertEqual([used["path"]?.stringValue, used["take"]?.stringValue, used["kept"]?.stringValue, used["file"]?.stringValue],
                       ["assets/audio/dialogues/t1.wav", "take-2", "take-1", "Anita take 3.wav"])
        XCTAssertEqual(used["seconds"]?.doubleValue ?? 0, 2, accuracy: 0.01)
        XCTAssertEqual(used["sampleRate"]?.doubleValue, 24_000)
        XCTAssertTrue(used["madeBy"]?.stringValue?.hasPrefix("Your file “Anita take 3.wav”, brought in on ") ?? false)
        XCTAssertEqual(used["note"]?.stringValue,
                       "“Anita take 3.wav” (2.0 s) is the take this line plays now. The take it had is kept as take-1: sound_take_use puts it back. Nobody has listened to it in the film yet.")
        XCTAssertEqual(bridge.changed, ["assets/audio/dialogues/t1.wav"])

        // The line's takes, each with who made it.
        let takes = try await call(host, "sound_takes_list", ["line": "t1"])
        let list = try XCTUnwrap(takes["takes"]?.arrayValue)
        XCTAssertEqual(list.map { $0["kind"]?.stringValue }, ["voiced", "recorded"])
        XCTAssertEqual(list.map { $0["maker"]?["service"]?.stringValue }, ["google", "file"])
        XCTAssertEqual(list[1]["maker"]?["file"]?.stringValue, "Anita take 3.wav")
        XCTAssertEqual(list[1]["asked"]?.stringValue, "Your file “Anita take 3.wav”")
        XCTAssertEqual(takes["inUse"]?.stringValue, "take-2")
        XCTAssertTrue(takes["inUseMadeBy"]?.stringValue?.hasPrefix("Your file “Anita take 3.wav”") ?? false)
        XCTAssertEqual(takes["inUseMaker"]?["mark"]?.stringValue, "File")
        rows = try await listed(host)
        XCTAssertEqual(rows[1]["maker"]?["service"]?.stringValue, "file")

        // The film as a whole: the engine in use, and who made the takes there are.
        OnlineVoiceModel.learn(["google": [OnlineVoiceModel.preview, OnlineVoiceModel.flash]])
        let overview = try await call(host, "sound_overview")
        XCTAssertEqual(overview["voiceEngine"]?["says"]?.stringValue, "Dialogue voices: Google, online · Server default (Gemini 2.5 Flash TTS)")
        XCTAssertEqual([overview["voiceEngine"]?["service"]?.stringValue, overview["voiceEngine"]?["where"]?.stringValue], ["google", "Google, online"])
        XCTAssertEqual(overview["voiceEngine"]?["models"]?.arrayValue?.first?["lines"]?.intValue, 3)
        let madeBy = try XCTUnwrap(overview["takesMadeBy"]?.arrayValue)
        XCTAssertEqual(Set(madeBy.compactMap { $0["maker"]?.stringValue }), ["Not recorded", "Your own files"])
        XCTAssertEqual(madeBy.compactMap { $0["lines"]?.intValue }, [1, 1])
        XCTAssertTrue(overview["note"]?.stringValue?.hasSuffix("Dialogue voices: Google, online · Server default (Gemini 2.5 Flash TTS)") ?? false)

        // The take from before is put back by the tool that chooses takes.
        _ = try await call(host, "sound_take_use", ["line": "t1", "take": "take-1"])
        rows = try await listed(host)
        XCTAssertEqual(rows[1]["maker"]?["model"]?.stringValue, "Gemini 3.8 Flash TTS")
    }

    #if arch(arm64)
    func testAnAgentReadsWhichModelOnThisMacEachLineGoesTo() async throws {
        _ = try engine(with: [LocalVoiceCatalog.qwen, LocalVoiceCatalog.svara])
        defaults.set("device", forKey: AIFunction.speech.preferenceKey)
        let bridge = FakeBridge(project: film(), folder: folder)
        let host = host(bridge)
        let overview = try await call(host, "sound_overview")
        XCTAssertEqual(overview["voiceEngine"]?["says"]?.stringValue,
                       "Dialogue voices: On this Mac · 2 lines: Qwen3-TTS Voice Design · 1 line: svara-TTS")
        let models = try XCTUnwrap(overview["voiceEngine"]?["models"]?.arrayValue)
        XCTAssertEqual(models.map { $0["model"]?.stringValue }, ["Qwen3-TTS Voice Design", "svara-TTS"])
        XCTAssertEqual(models.map { $0["lines"]?.intValue }, [2, 1])
        let rows = try await listed(host)
        XCTAssertEqual(rows.map { $0["newTakeBy"]?.stringValue }, ["svara-TTS", "Qwen3-TTS Voice Design", "Qwen3-TTS Voice Design"])
    }
    #endif

    func testTheNewToolIsInTheCatalogue() throws {
        XCTAssertEqual(SoundTools.specs.count, 46)
        let spec = try XCTUnwrap(SoundTools.specs.first { $0.id == "sound_line_use_file" })
        XCTAssertFalse(spec.readOnly)
        XCTAssertEqual(spec.params.map(\.name), ["line", "path"])
        XCTAssertEqual(SoundTools.specs.filter(\.readOnly).count, 13, "reading who made a take needed no new tool; sound_effects is the thirteenth")
        XCTAssertEqual(EditCatalog.operations.count + EditorToolHost.hostSpecs.count, 138)
        XCTAssertEqual(EditorToolHost.hostSpecs.filter(\.readOnly).count + EditCatalog.operations.filter(\.readOnly).count, 34)
        XCTAssertLessThan(EditorGuide.instructions.count, 4096)
        XCTAssertTrue(EditorGuide.full.contains("sound_line_use_file"))
    }
}
