// DC-0158: dialogue voiced by a downloaded model on this Mac — which model
// speaks a line, what it is asked for, the downloads' state on disk, and
// the route that keeps such a line off the server.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

final class LocalVoiceTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var savedQwen: (any QwenVoiceRunning)?
    private var savedSvara: (any SvaraVoiceRunning)?
    private var savedEngine: (any OnDeviceSpeechGenerating)!

    private actor Qwen: QwenVoiceRunning {
        var asked: [(text: String, language: String, instruct: String, seed: UInt64?, folder: URL)] = []
        var unloads = 0
        func speak(text: String, language: String, instruct: String, seed: UInt64?, weightsDirectory: URL) async throws -> LocalVoiceAudio {
            asked.append((text, language, instruct, seed, weightsDirectory))
            return LocalVoiceAudio(samples: (0..<2_400).map { sin(Float($0) * 0.1) * 0.5 }, sampleRate: 24_000)
        }
        func unload() async { unloads += 1 }
    }

    private actor Svara: SvaraVoiceRunning {
        var asked: [(text: String, voice: String, folder: URL, codec: URL)] = []
        var silent = false
        var unloads = 0
        func beSilent() { silent = true }
        func speak(text: String, voice: String, seed: UInt64?, weightsDirectory: URL, codecDirectory: URL) async throws -> LocalVoiceAudio {
            asked.append((text, voice, weightsDirectory, codecDirectory))
            return LocalVoiceAudio(samples: silent ? [Float](repeating: 0, count: 100) : [0.2, -0.2, 0.4], sampleRate: 24_000)
        }
        func unload() async { unloads += 1 }
    }

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("dc-voice-\(UUID().uuidString)")
        defaults = UserDefaults(suiteName: "dc-voice-\(UUID().uuidString)")
        savedQwen = LocalVoiceEngine.qwenRunner
        savedSvara = LocalVoiceEngine.svaraRunner
        savedEngine = AIServiceClient.onDeviceSpeechEngine
    }

    override func tearDown() {
        LocalVoiceEngine.qwenRunner = savedQwen
        LocalVoiceEngine.svaraRunner = savedSvara
        AIServiceClient.onDeviceSpeechEngine = savedEngine
        try? FileManager.default.removeItem(at: root)
    }

    private func markReady(_ model: LocalVoiceModel) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent(".ready-" + model.id.replacingOccurrences(of: "/", with: "_")))
    }

    // MARK: - The catalogue

    func testTheCatalogueHoldsTheTwoModelsAndAChoiceThatDegradesSafely() {
        XCTAssertEqual(LocalVoiceCatalog.options.map(\.kind), [.qwenVoiceDesign, .svara])
        XCTAssertEqual(LocalVoiceCatalog.svara.repositories.map(\.id), [LocalVoiceCatalog.svara.id, LocalVoiceCatalog.svaraCodec],
                       "svara-TTS is downloaded with the decoder it speaks through")
        XCTAssertGreaterThan(LocalVoiceCatalog.svara.approxBytes, 3_500_000_000)
        XCTAssertTrue(LocalVoiceCatalog.svara.languages.contains("Malayalam"))
        XCTAssertEqual(LocalVoiceCatalog.selected(in: defaults), LocalVoiceCatalog.qwen)
        defaults.set(LocalVoiceCatalog.svara.id, forKey: LocalVoiceCatalog.preferenceKey)
        XCTAssertEqual(LocalVoiceCatalog.selected(in: defaults), LocalVoiceCatalog.svara)
        defaults.set("a model that was withdrawn", forKey: LocalVoiceCatalog.preferenceKey)
        XCTAssertEqual(LocalVoiceCatalog.selected(in: defaults), LocalVoiceCatalog.qwen)
    }

    func testALinesScriptDecidesItsLanguage() {
        XCTAssertEqual(LocalVoiceScript.indianLanguage(of: "നീ ഇവിടെ വീണ്ടും ഉറങ്ങിയാൽ."), "Malayalam")
        XCTAssertEqual(LocalVoiceScript.indianLanguage(of: "नमस्ते, आप कैसे हैं?"), "Hindi")
        XCTAssertEqual(LocalVoiceScript.indianLanguage(of: "வணக்கம் Ravi"), "Tamil")
        XCTAssertNil(LocalVoiceScript.indianLanguage(of: "You sleep here again."))
        XCTAssertNil(LocalVoiceScript.indianLanguage(of: "Her name is മീര, as you know very well."),
                     "one name in another script does not change the line's language")
        XCTAssertNil(LocalVoiceScript.indianLanguage(of: "… 12!"))
        XCTAssertEqual(LocalVoiceScript.qwenLanguage(of: "You sleep here again."), "Auto")
        XCTAssertEqual(LocalVoiceScript.qwenLanguage(of: "你又睡在这里了。"), "Chinese")
        XCTAssertEqual(LocalVoiceScript.qwenLanguage(of: "またここで寝たの？"), "Japanese")
        XCTAssertEqual(LocalVoiceScript.qwenLanguage(of: "또 여기서 잤어?"), "Korean")
        XCTAssertEqual(LocalVoiceScript.qwenLanguage(of: "Ты опять спал здесь."), "Russian")
    }

    func testWhichModelSpeaksALine() {
        let qwen = LocalVoiceCatalog.qwen, svara = LocalVoiceCatalog.svara
        let malayalam = "നീ ഇവിടെ വീണ്ടും ഉറങ്ങിയാൽ."
        XCTAssertEqual(LocalVoiceCatalog.model(for: malayalam, preferred: qwen, downloaded: [qwen.id, svara.id]), .success(svara),
                       "an Indian-script line goes to the one model that can say it")
        XCTAssertEqual(LocalVoiceCatalog.model(for: malayalam, preferred: qwen, downloaded: [qwen.id]),
                       .failure(.needsModel(svara, forLanguage: "Malayalam")))
        XCTAssertEqual(LocalVoiceCatalog.model(for: "Run. Now.", preferred: qwen, downloaded: [qwen.id, svara.id]), .success(qwen))
        XCTAssertEqual(LocalVoiceCatalog.model(for: "Run. Now.", preferred: svara, downloaded: [qwen.id, svara.id]), .success(svara))
        XCTAssertEqual(LocalVoiceCatalog.model(for: "Run. Now.", preferred: qwen, downloaded: [svara.id]), .success(svara),
                       "the model that is here speaks when the preferred one is not")
        XCTAssertEqual(LocalVoiceCatalog.model(for: "Run. Now.", preferred: qwen, downloaded: []), .failure(.noModel))
        XCTAssertTrue(LocalVoiceError.needsModel(svara, forLanguage: "Malayalam").errorDescription?.contains("Malayalam") == true)
    }

    // MARK: - What each model is asked for

    func testQwenIsToldWhoSpeaksThenHowTheLineIsSpoken() {
        let request = SpeechGenerationRequest(text: "Run. Now.", provider: .onDevice, voiceName: "kore",
                                              emotion: "Say in an urgent whisper, clipped.", characterName: "Mara",
                                              voiceTone: "Warm", voicePersonality: "none", voicePace: "Slow",
                                              voiceAccent: "Irish", voiceAge: "Older")
        XCTAssertEqual(LocalVoicePrompt.qwenInstruct(for: request),
                       "An older woman, firm voice, warm tone, slow pace, Irish accent. This line is spoken: in an urgent whisper, clipped.")
        XCTAssertEqual(LocalVoicePrompt.qwenInstruct(for: SpeechGenerationRequest(text: "x", voiceName: "Charon")),
                       "A man, informative voice.")
        XCTAssertEqual(LocalVoicePrompt.qwenInstruct(for: SpeechGenerationRequest(text: "x")), "A speaker.")
        XCTAssertEqual(LocalVoicePrompt.gender(ofVoice: "Gacrux"), nil, "a voice sources disagree on is not called either")
    }

    func testEverythingKnownAboutACharacterReachesTheModel() {
        var mara = Character(name: "Mara")
        mara.gender = "female"
        mara.age = 34
        mara.voiceStyle = "calm and low, never raises it"
        let request = SpeechGenerationRequest(text: "Run. Now.", provider: .onDevice, voiceName: "Charon",
                                              emotion: "Say calm and low, never raises it, furious", characterName: "Mara",
                                              voiceTone: "Warm", voicePersonality: "Sarcastic", voicePace: "Fast",
                                              voiceAccent: "Kerala", voiceAge: "Young")
            .describing(mara, delivery: " furious, spitting the words ", tags: ["O.S."])
        XCTAssertEqual(LocalVoicePrompt.qwenInstruct(for: request),
                       "A 34-year-old woman who sounds young, informative voice, warm tone, sarcastic, fast pace, Kerala accent, "
                       + "calm and low, never raises it. This line is spoken: furious, spitting the words.",
                       "the character's own gender leads over the cast voice's, and the standing style is not repeated as the emotion")
        XCTAssertEqual(LocalVoicePrompt.svaraTag(for: LocalVoicePrompt.emotion(for: request)), "<anger>",
                       "the tag is read from the line's emotion, not from 'calm' in the standing style")
        XCTAssertEqual(LocalVoicePrompt.svaraVoice(for: request), "English (Indian) (Female)")

        XCTAssertEqual(LocalVoicePrompt.lineEmotion(delivery: nil, tags: ["O.S.", "urgent", "(beat)"]), "urgent",
                       "marks that are not a sound are left out")
        XCTAssertNil(LocalVoicePrompt.lineEmotion(delivery: "  ", tags: ["V.O."]))
        var nobody = Character(name: "Crowd")
        nobody.gender = "neutral"
        nobody.age = 0
        let plain = SpeechGenerationRequest(text: "x", voiceName: "Kore").describing(nobody, delivery: nil, tags: [])
        XCTAssertEqual(LocalVoicePrompt.qwenInstruct(for: plain), "A woman, firm voice.", "with no gender given, the cast voice says")
    }

    func testACharacterAlwaysStartsFromTheSameSeed() {
        let one = SpeechGenerationRequest(text: "a", voiceName: "Kore", characterName: "Mara")
        let two = SpeechGenerationRequest(text: "something else entirely", voiceName: "Leda", emotion: "angry", characterName: "mara")
        XCTAssertEqual(LocalVoicePrompt.seed(for: one), LocalVoicePrompt.seed(for: two))
        XCTAssertNotEqual(LocalVoicePrompt.seed(for: one),
                          LocalVoicePrompt.seed(for: SpeechGenerationRequest(text: "a", characterName: "Ilya")))
    }

    func testSvaraIsGivenAVoiceForTheLanguageAndTheNearestEmotionTag() {
        let line = SpeechGenerationRequest(text: "നീ ഇവിടെ വീണ്ടും ഉറങ്ങിയാൽ.", voiceName: "Charon",
                                           emotion: "quiet, exhausted, close to tears")
        XCTAssertEqual(LocalVoicePrompt.svaraVoice(for: line), "Malayalam (Male)")
        XCTAssertEqual(LocalVoicePrompt.svaraText(for: line), "നീ ഇവിടെ വീണ്ടും ഉറങ്ങിയാൽ. <sad>")
        XCTAssertEqual(LocalVoicePrompt.svaraVoice(for: SpeechGenerationRequest(text: "Sit down.", voiceName: "Kore")),
                       "English (Indian) (Female)")
        XCTAssertEqual(LocalVoicePrompt.svaraTag(for: "furious, spitting the words"), "<anger>")
        XCTAssertEqual(LocalVoicePrompt.svaraTag(for: "an urgent whisper, afraid of being heard"), "<fear>")
        XCTAssertEqual(LocalVoicePrompt.svaraTag(for: "warm, teasing, a half laugh"), "<happy>")
        XCTAssertEqual(LocalVoicePrompt.svaraTag(for: "tired at first, then angry"), "<sad>", "the first feeling named leads")
        XCTAssertNil(LocalVoicePrompt.svaraTag(for: "flat, measured"))
        XCTAssertNil(LocalVoicePrompt.svaraTag(for: nil))
        XCTAssertEqual(LocalVoicePrompt.svaraText(for: SpeechGenerationRequest(text: " Sit down. ")), "Sit down.")
    }

    func testSamplesBecomeAWavFile() {
        let wav = LocalVoiceSound.wav(samples: [0, 1, -1, 2, .nan], sampleRate: 24_000)
        XCTAssertTrue(PCMWAVWrapper.hasRIFFHeader(wav))
        XCTAssertEqual(wav.count, 44 + 10)
        let body = [UInt8](wav.suffix(10))
        XCTAssertEqual(Array(body[2..<4]), [0xFF, 0x7F], "full scale is the largest 16-bit value")
        XCTAssertEqual(Array(body[6..<8]), [0xFF, 0x7F], "a sample beyond full scale is held at it")
        XCTAssertEqual(Array(body[8..<10]), [0, 0], "a sample that is not a number is silence")
    }

    func testAVeryQuietTakeIsRaisedAndALoudOneIsLeftAlone() {
        func level(_ samples: [Float]) -> Float {
            20 * log10((samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot())
        }
        let quiet = (0..<4_800).map { sin(Float($0) * 0.2) * 0.02 }
        XCTAssertEqual(level(quiet), -37, accuracy: 0.2)
        XCTAssertEqual(level(LocalVoiceSound.audible(quiet)), LocalVoiceSound.quietestLevel, accuracy: 0.2)
        let loud = (0..<4_800).map { sin(Float($0) * 0.2) * 0.4 }
        XCTAssertEqual(LocalVoiceSound.audible(loud), loud)
        var spiky = quiet
        spiky[100] = 0.9
        XCTAssertLessThanOrEqual(LocalVoiceSound.audible(spiky).map(abs).max() ?? 0, 0.951, "a raised take never clips")
        XCTAssertEqual(LocalVoiceSound.audible([0, 0, 0]), [0, 0, 0], "silence is not amplified into noise")
    }

    // MARK: - The engine

    func testAModelIsReadyOnlyWhenItsMarkerIsOnDiskAndItCanRun() throws {
        LocalVoiceEngine.qwenRunner = Qwen()
        LocalVoiceEngine.svaraRunner = nil
        let engine = LocalVoiceEngine(storageRoot: root, defaults: defaults)
        #if arch(arm64)
        XCTAssertEqual(engine.availability(of: LocalVoiceCatalog.qwen), .needsDownload(expectedBytes: LocalVoiceCatalog.qwen.approxBytes))
        guard case .unavailable = engine.availability(of: LocalVoiceCatalog.svara) else {
            return XCTFail("a model with no runner in this build is not offered")
        }
        try markReady(LocalVoiceCatalog.qwen)
        XCTAssertEqual(engine.availability(of: LocalVoiceCatalog.qwen), .ready)
        XCTAssertEqual(engine.availability(), .ready)
        XCTAssertEqual(engine.downloadedModels, [LocalVoiceCatalog.qwen.id])
        #endif
    }

    func testRemovingAModelTakesItsMarkerItsFilesAndWhatItNeeded() async throws {
        LocalVoiceEngine.svaraRunner = Svara()
        let engine = LocalVoiceEngine(storageRoot: root, defaults: defaults)
        try markReady(LocalVoiceCatalog.svara)
        for repository in LocalVoiceCatalog.svara.repositories {
            let folder = engine.directory(of: repository.id)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("w".utf8).write(to: folder.appendingPathComponent("model.safetensors"))
        }
        await engine.remove(LocalVoiceCatalog.svara)
        XCTAssertFalse(engine.isDownloaded(LocalVoiceCatalog.svara))
        XCTAssertFalse(FileManager.default.fileExists(atPath: engine.directory(of: LocalVoiceCatalog.svara.id).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: engine.directory(of: LocalVoiceCatalog.svaraCodec).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("models/mlx-community").path),
                       "the owner's folder goes when nothing is left in it")
    }

    #if arch(arm64)
    func testALineGoesToItsModelWithItsFolderAndComesBackAsWav() async throws {
        let qwen = Qwen(), svara = Svara()
        LocalVoiceEngine.qwenRunner = qwen
        LocalVoiceEngine.svaraRunner = svara
        let engine = LocalVoiceEngine(storageRoot: root, defaults: defaults)
        try markReady(LocalVoiceCatalog.qwen)
        try markReady(LocalVoiceCatalog.svara)

        let english = try await engine.speak(SpeechGenerationRequest(text: " Run. Now. ", provider: .onDevice, voiceName: "Kore",
                                                                     emotion: "urgent", characterName: "Mara"))
        XCTAssertTrue(PCMWAVWrapper.hasRIFFHeader(english))
        XCTAssertEqual(english.count, 44 + 4_800)
        let asked = await qwen.asked
        XCTAssertEqual(asked.count, 1)
        XCTAssertEqual(asked[0].text, "Run. Now.")
        XCTAssertEqual(asked[0].language, "Auto")
        XCTAssertEqual(asked[0].instruct, "A woman, firm voice. This line is spoken: urgent.")
        XCTAssertEqual(asked[0].folder, engine.directory(of: LocalVoiceCatalog.qwen.id))
        XCTAssertNotNil(asked[0].seed)

        _ = try await engine.speak(SpeechGenerationRequest(text: "നീ ഇവിടെ വീണ്ടും ഉറങ്ങിയാൽ.", provider: .onDevice,
                                                           voiceName: "Kore", emotion: "furious"))
        let spoken = await svara.asked
        XCTAssertEqual(spoken.map(\.voice), ["Malayalam (Female)"])
        XCTAssertEqual(spoken[0].text, "നീ ഇവിടെ വീണ്ടും ഉറങ്ങിയാൽ. <anger>")
        XCTAssertEqual(spoken[0].codec, engine.directory(of: LocalVoiceCatalog.svaraCodec))
        let unloads = await qwen.unloads
        XCTAssertEqual(unloads, 1, "the other model leaves memory before this one speaks")
    }

    func testTheEngineRefusesWhatItCannotSpeak() async throws {
        let svara = Svara()
        LocalVoiceEngine.qwenRunner = Qwen()
        LocalVoiceEngine.svaraRunner = svara
        let engine = LocalVoiceEngine(storageRoot: root, defaults: defaults)
        do {
            _ = try await engine.speak(SpeechGenerationRequest(text: "Run.", provider: .onDevice))
            XCTFail("nothing is downloaded")
        } catch { XCTAssertEqual(error as? LocalVoiceError, .noModel) }

        try markReady(LocalVoiceCatalog.qwen)
        do {
            _ = try await engine.speak(SpeechGenerationRequest(text: "नमस्ते", provider: .onDevice))
            XCTFail("the Indian-language model is not downloaded")
        } catch { XCTAssertEqual(error as? LocalVoiceError, .needsModel(LocalVoiceCatalog.svara, forLanguage: "Hindi")) }

        try markReady(LocalVoiceCatalog.svara)
        await svara.beSilent()
        do {
            _ = try await engine.speak(SpeechGenerationRequest(text: "नमस्ते", provider: .onDevice))
            XCTFail("silence is not a take")
        } catch { XCTAssertEqual(error as? LocalVoiceError, .empty) }
    }
    #endif

    // MARK: - The route

    private struct Scripted: OnDeviceSpeechGenerating {
        let result: Result<Data, LocalVoiceError>
        func speak(_ request: SpeechGenerationRequest) async throws -> Data { try result.get() }
    }

    func testALineForThisMacNeverReachesTheServer() async throws {
        let wav = LocalVoiceSound.wav(samples: [0.1, 0.2], sampleRate: 24_000)
        AIServiceClient.onDeviceSpeechEngine = Scripted(result: .success(wav))
        let client = AIServiceClient(baseURL: "https://invalid.invalid")
        let response = try await client.generateSpeech(SpeechGenerationRequest(text: "Run.", provider: .onDevice))
        XCTAssertEqual(response.audioData, wav)
        XCTAssertEqual(response.mimeType, "audio/wav")
    }

    func testARefusalOnThisMacIsReportedNotSentOnline() async {
        AIServiceClient.onDeviceSpeechEngine = Scripted(result: .failure(.noModel))
        let client = AIServiceClient(baseURL: "https://invalid.invalid")
        do {
            _ = try await client.generateSpeech(SpeechGenerationRequest(text: "Run.", provider: .onDevice))
            XCTFail("an unready engine must refuse")
        } catch { XCTAssertEqual(error as? LocalVoiceError, .noModel) }
    }

    func testDialogueVoicesOfferThisMacAfterTheOnlineServices() {
        let options = AIProviderCatalog.options(for: .speech)
        XCTAssertEqual(options.map(\.wireId), ["google", "elevenlabs", "device"])
        XCTAssertEqual(AIProviderCatalog.defaultOption(for: .speech).wireId, "google", "the default stays a service everyone has")
        XCTAssertEqual(AIProvider(rawValue: "device"), .onDevice)
        XCTAssertEqual(AIServicePreset.thisMac.choices(readiness: .init(localText: false, storyboard: false, comfyUI: false, localVoice: true))[.speech],
                       "device")
        XCTAssertNil(AIServicePreset.thisMac.choices(readiness: .init(localText: false, storyboard: false, comfyUI: false))[.speech])
    }

    func testALineSaysWhichModelWillSpeakIt() {
        let qwen = LocalVoiceCatalog.qwen, svara = LocalVoiceCatalog.svara
        func source(_ text: String, _ service: String, _ downloaded: Set<String>) -> LocalVoiceSource {
            LocalVoiceSource.of(text: text, service: service, price: "about $0.02", preferred: qwen, downloaded: downloaded)
        }
        XCTAssertEqual(source("Run.", "google", []),
                       LocalVoiceSource(model: "Gemini 2.5 Flash TTS", detail: "Google, online · about $0.02", problem: nil))
        XCTAssertEqual(source("Run.", "elevenlabs", []).model, "ElevenLabs")
        XCTAssertEqual(source("Run.", "device", [qwen.id, svara.id]),
                       LocalVoiceSource(model: "Qwen3-TTS Voice Design", detail: "on this Mac · free", problem: nil))
        XCTAssertEqual(source("നീ ഇവിടെ.", "device", [qwen.id, svara.id]).model, "svara-TTS")
        let missing = source("നീ ഇവിടെ.", "device", [qwen.id])
        XCTAssertEqual(missing.model, "svara-TTS")
        XCTAssertEqual(missing.detail, "on this Mac · not downloaded")
        XCTAssertTrue(missing.problem?.contains("Malayalam") == true)
        XCTAssertEqual(source("Run.", "device", []).model, "No voice model")
    }

    func testThePriceOfVoicingIsFreeOnThisMac() {
        let line = SoundDesk.Line(uuid: "x", sceneUUID: "s", sceneName: "S", character: "Mara",
                                  text: String(repeating: "a", count: 200), tags: [], delivery: "", take: "")
        XCTAssertEqual(SoundDesk.voicingPrice(of: [line], onThisMac: false), "about $0.06")
        XCTAssertEqual(SoundDesk.voicingPrice(of: [line], takes: 3, onThisMac: false), "about $0.18")
        XCTAssertEqual(SoundDesk.voicingPrice(of: [line], takes: 3, onThisMac: true), "free on this Mac")
    }

    // DC-0161
    func testAnUnstatedSpeakerIsWarnedAbout() {
        var request = SpeechGenerationRequest(text: "Hello.", provider: .onDevice, characterName: "Sam")
        XCTAssertEqual(LocalVoicePrompt.speakerWarning(for: request)?.hasPrefix("Sam's gender is not set"), true)
        request.voiceName = "Kore"      // a cast voice gives a guess, which is said
        XCTAssertEqual(LocalVoicePrompt.speakerWarning(for: request)?.contains("a woman's voice is used, guessed from the online voice Kore"), true)
        request.voiceGender = "male"
        XCTAssertNil(LocalVoicePrompt.speakerWarning(for: request))
    }

    // DC-0162
    func testACharactersVoicePlanSaysWhatEachServiceIsTold() {
        var iris = Character(name: "Iris", gender: "female", voice: "Kore", voiceStyle: "calm and low", voiceTone: "Warm, Weary", age: 38)
        let both: Set<String> = [LocalVoiceCatalog.qwen.id, LocalVoiceCatalog.svara.id]
        let here = CharacterVoicePlan.of(iris, service: "device", preferred: LocalVoiceCatalog.qwen, downloaded: both)
        XCTAssertEqual(here.model, LocalVoiceCatalog.qwen.displayName)
        XCTAssertEqual(here.told?.contains("A 38-year-old woman, firm voice, warm, weary tone, calm and low."), true, here.told ?? "")
        XCTAssertEqual(here.told?.contains("woman's voice of the line's language"), true)
        XCTAssertNil(here.warning)
        XCTAssertNotNil(CharacterVoicePlan.of(iris, service: "device", preferred: LocalVoiceCatalog.qwen, downloaded: []).warning)
        let online = CharacterVoicePlan.of(iris, service: "google", preferred: LocalVoiceCatalog.qwen, downloaded: both)
        XCTAssertEqual(online.told, "Voice Kore, told: 38-year-old woman's, warm, weary tone, calm and low")
        XCTAssertNil(online.warning)
        var wrong = iris
        wrong.gender = "male"
        XCTAssertEqual(CharacterVoicePlan.of(wrong, service: "google", preferred: LocalVoiceCatalog.qwen, downloaded: both)
            .warning?.hasPrefix("Kore is a woman's voice and Iris is set to Male."), true)
        iris.gender = "neutral"
        XCTAssertNotNil(CharacterVoicePlan.of(iris, service: "device", preferred: LocalVoiceCatalog.qwen, downloaded: both).warning)
        XCTAssertEqual(VoiceAttributes.toggled("Weary", in: "Warm, Weary"), "Warm")
        XCTAssertEqual(VoiceAttributes.toggled("Cold", in: nil), "Cold")
        XCTAssertTrue(VoiceAttributes.has("warm", in: "Warm, Weary"))
    }

    // DC-0164: nothing set on the character's Voice page, and nothing said
    // about the line, may be missing from a voicing prompt.
    func testEveryVoiceAttributeAndTheLinesEmotionIsInEveryPrompt() {
        var kav = Character(name: "Kav", gender: "male", voice: "Algenib", voiceStyle: "never raises it", voicePace: "Slow",
                            voiceAccent: "Kerala", voiceTone: "Weary", voiceAge: "Elderly", voicePersonality: "Sarcastic", age: 67)
        let said = ["67-year-old", "man", "elderly", "weary", "sarcastic", "slow", "Kerala", "never raises it", "close to tears"]

        // Online: one instruction, and the named voice.
        let online = SpeechGenerationRequest.line(text: "Look at us.", characterName: "Kav", character: kav, tags: ["O.S."],
                                                  delivery: "close to tears", provider: .google)
        let wire = online.wireFields
        XCTAssertEqual(wire["voice_name"], "Algenib")
        for word in said { XCTAssertEqual(wire["emotion"]?.contains(word), true, "online prompt lacks “\(word)”: \(wire["emotion"] ?? "")") }
        XCTAssertEqual(wire["emotion"], "67-year-old man's, elderly, weary tone, sarcastic, slow pace, Kerala accent, never raises it, close to tears")

        // On this Mac, described voice: the same, and the voice's character word.
        let here = SpeechGenerationRequest.line(text: "Look at us.", characterName: "Kav", character: kav, tags: ["O.S."],
                                                delivery: "close to tears", provider: .onDevice)
        let told = LocalVoicePrompt.qwenInstruct(for: here)
        for word in said + ["gravelly"] { XCTAssertTrue(told.contains(word), "Qwen prompt lacks “\(word)”: \(told)") }

        // No emotion written: the tags that describe a sound stand in; stage marks do not.
        let tagged = SpeechGenerationRequest.line(text: "Look at us.", characterName: "Kav", character: kav, tags: ["O.S.", "bitter"],
                                                  provider: .google)
        XCTAssertEqual(tagged.wireFields["emotion"]?.hasSuffix("never raises it, bitter"), true)
        XCTAssertEqual(LocalVoicePrompt.svaraText(for: tagged), "Look at us. <anger>")
        XCTAssertEqual(LocalVoicePrompt.svaraVoice(for: tagged), "English (Indian) (Male)")

        // Uncast: the project's suggestion, else a voice of the character's gender.
        kav.voice = nil
        XCTAssertEqual(SpeechGenerationRequest.line(text: "x", characterName: "Kav", character: kav, provider: .google,
                                                    suggestedVoice: "Charon").voiceName, "Charon")
        XCTAssertEqual(SpeechGenerationRequest.line(text: "x", characterName: "Kav", character: kav, provider: .google).voiceName, "Charon")

        // The prompt that writes a line's emotion knows the same person.
        kav.voice = "Algenib"
        let brief = DialogueDeliveryDirector.voiceLine(for: kav) ?? ""
        for word in ["male", "67 years old", "Elderly", "Weary", "Sarcastic", "Slow pace", "Kerala accent", "never raises it", "voice Algenib"] {
            XCTAssertTrue(brief.contains(word), "the emotion-writing prompt lacks “\(word)”: \(brief)")
        }
    }

    // DC-0165: a character with a chosen voice is spoken in it.
    private actor Copy: QwenVoiceCopying {
        var asked: [(text: String, referenceText: String, instruct: String?, samples: Int, rate: Int, folder: URL)] = []
        func speak(text: String, language: String, referenceSamples: [Float], referenceSampleRate: Int, referenceText: String,
                   instruct: String?, seed: UInt64, weightsDirectory: URL) async throws -> LocalVoiceAudio {
            asked.append((text, referenceText, instruct, referenceSamples.count, referenceSampleRate, weightsDirectory))
            return LocalVoiceAudio(samples: [0.3, -0.3, 0.2], sampleRate: 24_000)
        }
        func unload() async {}
    }

    func testALineWithAChosenVoiceIsCopiedWhenTheCopyingModelIsHere() async throws {
        let qwen = Qwen(), copy = Copy()
        let savedCopy = LocalVoiceEngine.qwenCopyRunner, savedRead = LocalVoiceEngine.readReference
        defer { LocalVoiceEngine.qwenCopyRunner = savedCopy; LocalVoiceEngine.readReference = savedRead }
        LocalVoiceEngine.qwenRunner = qwen
        LocalVoiceEngine.qwenCopyRunner = copy
        LocalVoiceEngine.readReference = { _ in LocalVoiceAudio(samples: [Float](repeating: 0.1, count: 48_000), sampleRate: 24_000) }
        let engine = LocalVoiceEngine(storageRoot: root, defaults: defaults)
        try markReady(LocalVoiceCatalog.qwen)
        var request = SpeechGenerationRequest(text: "Get out.", provider: .onDevice, characterName: "Iris")
        request.lineEmotion = "furious"
        request.voiceReference = LocalVoiceReference(file: URL(fileURLWithPath: "/tmp/iris.wav"), text: "You sleep here again.")

        // The copying model is not downloaded: the voice is made from the description, as before.
        _ = try await engine.speak(request)
        var copied = await copy.asked.count, designed = await qwen.asked.count
        XCTAssertEqual([copied, designed], [0, 1])
        XCTAssertFalse(engine.copiesVoices)

        try markReady(LocalVoiceCatalog.qwenCopy)
        XCTAssertTrue(engine.copiesVoices)
        XCTAssertEqual(engine.downloadedModels, [LocalVoiceCatalog.qwen.id], "the copying model is not a voice of its own")
        _ = try await engine.speak(request)
        copied = await copy.asked.count; designed = await qwen.asked.count
        XCTAssertEqual([copied, designed], [1, 1])
        let asked = await copy.asked[0]
        XCTAssertEqual(asked.text, "Get out.")
        XCTAssertEqual(asked.referenceText, "You sleep here again.")
        XCTAssertEqual(asked.instruct, "This line is spoken: furious.")
        XCTAssertEqual(asked.samples, 48_000)
        XCTAssertEqual(asked.folder.lastPathComponent, "Qwen3-TTS-12Hz-1.7B-Base-8bit")

        // A chosen voice wins over the model set for everyone else, and a
        // caller can name the model (choosing a voice is done by the describing one).
        defaults.set(LocalVoiceCatalog.svara.id, forKey: LocalVoiceCatalog.preferenceKey)
        try markReady(LocalVoiceCatalog.svara)
        _ = try await engine.speak(request)
        copied = await copy.asked.count
        XCTAssertEqual(copied, 2)
        var named = request
        named.voiceReference = nil
        named.localVoiceModel = LocalVoiceCatalog.qwen.id
        named.voiceSeed = 77
        _ = try await engine.speak(named)
        designed = await qwen.asked.count
        let seed = await qwen.asked.last?.seed
        XCTAssertEqual(designed, 2)
        XCTAssertEqual(seed, 77)
        defaults.removeObject(forKey: LocalVoiceCatalog.preferenceKey)

        // No chosen voice: described. A take too long to copy: refused, plainly.
        request.voiceReference = nil
        _ = try await engine.speak(request)
        designed = await qwen.asked.count
        XCTAssertEqual(designed, 3)
        request.voiceReference = LocalVoiceReference(file: URL(fileURLWithPath: "/tmp/iris.wav"), text: "x")
        LocalVoiceEngine.readReference = { _ in LocalVoiceAudio(samples: [Float](repeating: 0.1, count: 24_000 * 20), sampleRate: 24_000) }
        do { _ = try await engine.speak(request); XCTFail("a 20 second take was copied") } catch let error as LocalVoiceError {
            XCTAssertEqual(error.errorDescription?.contains("20 seconds long"), true)
        }
        XCTAssertEqual(LocalVoiceCatalog.downloads.map(\.kind), [.qwenVoiceDesign, .qwenVoiceCopy, .svara])
    }

    func testASoundFileIsReadAsMonoSamples() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("take.wav")
        try LocalVoiceSound.wav(samples: (0..<2_400).map { sin(Float($0) * 0.1) * 0.5 }, sampleRate: 24_000).write(to: file)
        let read = try LocalVoiceSound.read(file)
        XCTAssertEqual(read.sampleRate, 24_000)
        XCTAssertEqual(read.samples.count, 2_400)
        XCTAssertEqual(read.samples[10], sin(1.0) * 0.5, accuracy: 0.001)
    }

    /// A one-word line ended before it began when copying a long reference
    /// take ("Mine." had no audio at all): the model may not end a line
    /// until it has spoken a frame per text token, at least three and at
    /// most a second's worth.
    /// N-044: a take is saved without the silence the model leaves before
    /// the first word and after the last; the words and the pauses between
    /// them are kept whole.
    func testATakeIsSavedWithoutItsSilentEnds() {
        let rate = 24_000
        func tone(_ seconds: Double) -> [Float] { (0..<Int(seconds * Double(rate))).map { sin(Float($0) * 0.05) * 0.4 } }
        // The hiss a copied voice leaves in its silences: about -50 dB.
        func hush(_ seconds: Double) -> [Float] { [Float](repeating: 0.003, count: Int(seconds * Double(rate))) }
        let take = hush(0.6) + tone(1.0) + hush(0.8) + tone(0.5) + hush(0.4)
        let trimmed = LocalVoiceSound.trimmed(take, sampleRate: rate)
        // 1.0 + 0.8 + 0.5 of speech and pause, with 50 ms kept at each end.
        XCTAssertEqual(Double(trimmed.count) / Double(rate), 2.3 + 0.10, accuracy: 0.03)
        // The pause inside is still there, whole.
        let middle = trimmed[Int(1.3 * Double(rate))..<Int(1.6 * Double(rate))]
        XCTAssertLessThan(middle.map { abs($0) }.max() ?? 1, 0.004)
        // No click: both ends start from nothing.
        XCTAssertEqual(trimmed.first ?? 1, 0, accuracy: 0.0001)
        XCTAssertEqual(trimmed.last ?? 1, 0, accuracy: 0.0001)
        // A take with no silence to lose, and one with nothing loud in it, come back as they are.
        XCTAssertEqual(LocalVoiceSound.trimmed(tone(1), sampleRate: rate), tone(1))
        XCTAssertEqual(LocalVoiceSound.trimmed(hush(1), sampleRate: rate), hush(1))
    }

    func testALineCannotEndBeforeItHasBegun() {
        XCTAssertEqual(Qwen3TTSModel.minFrames(textTokens: 0), 3)
        XCTAssertEqual(Qwen3TTSModel.minFrames(textTokens: 2), 3)
        XCTAssertEqual(Qwen3TTSModel.minFrames(textTokens: 7), 7)
        XCTAssertEqual(Qwen3TTSModel.minFrames(textTokens: 80), 12)
    }
}
