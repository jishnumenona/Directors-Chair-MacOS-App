// DC-0158: an opt-in check of the voice models really speaking on this
// Mac, through the app's own route (AIServiceClient → LocalVoiceEngine →
// the model). Unit tests cannot do this: MLX only runs inside the app.
//
//   TEST_RUNNER_DC_VOICE_LIVE=<folder>      where the takes are written
//   TEST_RUNNER_DC_VOICE_MODELS=<folder>    optional: a folder laid out as
//       models/<owner>/<name>/… to speak from WITHOUT downloading (the
//       check writes the ready markers there). Without it the real models
//       are downloaded into the app's own folder, as the settings do.
//   TEST_RUNNER_DC_VOICE_ONLY=qwen|svara    optional: one model only

import XCTest
import DirectorsChairServices
@testable import DirectorsChair_Desktop

final class LocalVoiceLiveCheck: XCTestCase {

    func testTheModelsSpeakThroughTheAppsOwnRoute() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let outPath = environment["DC_VOICE_LIVE"] else {
            throw XCTSkip("Set TEST_RUNNER_DC_VOICE_LIVE to run the live check.")
        }
        let out = URL(fileURLWithPath: outPath)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let only = environment["DC_VOICE_ONLY"]
        let models = LocalVoiceCatalog.options.filter { only == nil || $0.kind.rawValue.lowercased().hasPrefix(only!) }
            .filter(LocalVoiceEngine.canRun)
        XCTAssertFalse(models.isEmpty, "no model in this build can run")

        let engine: LocalVoiceEngine
        if let root = environment["DC_VOICE_MODELS"] {
            let folder = URL(fileURLWithPath: root)
            engine = LocalVoiceEngine(storageRoot: folder)
            for model in models {
                try Data().write(to: folder.appendingPathComponent(".ready-" + model.id.replacingOccurrences(of: "/", with: "_")))
            }
        } else {
            engine = .shared
            for model in models {
                let started = Date()
                try await engine.prepare(model)
                print("VOICE-LIVE downloaded \(model.displayName) in \(Int(Date().timeIntervalSince(started))) s")
            }
        }
        let saved = AIServiceClient.onDeviceSpeechEngine
        AIServiceClient.onDeviceSpeechEngine = engine
        defer { AIServiceClient.onDeviceSpeechEngine = saved }
        let client = AIServiceClient(baseURL: "https://invalid.invalid")

        struct Take { let name: String; let model: LocalVoiceModel.Kind; let request: SpeechGenerationRequest }
        let english = "You sleep here again, the union bills me for a hotel."
        let malayalam = "നീ ഇവിടെ വീണ്ടും ഉറങ്ങിയാൽ, യൂണിയൻ എനിക്ക് ഹോട്ടൽ ബിൽ അയക്കും."
        func line(_ text: String, voice: String, who: String, emotion: String?, age: String? = nil, tone: String? = nil) -> SpeechGenerationRequest {
            SpeechGenerationRequest(text: text, provider: .onDevice, voiceName: voice, emotion: emotion,
                                    characterName: who, voiceTone: tone, voiceAge: age)
        }
        let takes: [Take] = [
            Take(name: "qwen-woman-plain", model: .qwenVoiceDesign, request: line(english, voice: "Kore", who: "Iris", emotion: nil, age: "Late thirties", tone: "Warm")),
            Take(name: "qwen-woman-furious", model: .qwenVoiceDesign, request: line(english, voice: "Kore", who: "Iris", emotion: "furious, loud, clipped, spitting the words", age: "Late thirties", tone: "Warm")),
            Take(name: "qwen-woman-whisper", model: .qwenVoiceDesign, request: line(english, voice: "Kore", who: "Iris", emotion: "a frightened whisper, slow", age: "Late thirties", tone: "Warm")),
            Take(name: "qwen-man-tired", model: .qwenVoiceDesign, request: line("I told you this would happen. Nobody listened to me, and now look at us.", voice: "Algenib", who: "Kav", emotion: "exhausted, close to tears", age: "Older")),
            Take(name: "svara-malayalam-woman-plain", model: .svara, request: line(malayalam, voice: "Kore", who: "Meera", emotion: nil)),
            Take(name: "svara-malayalam-woman-sad", model: .svara, request: line(malayalam, voice: "Kore", who: "Meera", emotion: "quiet, exhausted, close to tears")),
            Take(name: "svara-malayalam-man-angry", model: .svara, request: line(malayalam, voice: "Charon", who: "Kav", emotion: "furious, spitting the words")),
            Take(name: "svara-hindi-woman-afraid", model: .svara, request: line("नमस्ते, आप कैसे हैं? मैं ठीक हूँ।", voice: "Kore", who: "Meera", emotion: "afraid of being heard")),
        ]
        var spoke = 0
        for take in takes where models.contains(where: { $0.kind == take.model }) {
            // The model that will speak is the one the line's script and the stored preference choose.
            if take.model == .qwenVoiceDesign {
                UserDefaults.standard.set(LocalVoiceCatalog.qwen.id, forKey: LocalVoiceCatalog.preferenceKey)
            }
            let started = Date()
            let response = try await client.generateSpeech(take.request)
            let seconds = Date().timeIntervalSince(started)
            XCTAssertTrue(PCMWAVWrapper.hasRIFFHeader(response.audioData), take.name)
            let length = Double(response.audioData.count - 44) / 2 / 24_000
            XCTAssertGreaterThan(length, 1, "\(take.name) is too short to be the line")
            XCTAssertLessThan(length, 25, "\(take.name) ran on")
            try response.audioData.write(to: out.appendingPathComponent(take.name + ".wav"))
            print("VOICE-LIVE \(take.name): \(String(format: "%.2f", length)) s of sound in \(String(format: "%.1f", seconds)) s")
            spoke += 1
        }
        XCTAssertGreaterThan(spoke, 0)
    }

    /// DC-0160: the takes as the app now builds them, with the character's
    /// gender, age in years and standing style, and the line's own emotion.
    /// Needs both models already downloaded in the app's own folder.
    func testTheWholeCharacterReachesTheModels() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let outPath = environment["DC_VOICE_CHARACTER"] else {
            throw XCTSkip("Set TEST_RUNNER_DC_VOICE_CHARACTER to run the live check.")
        }
        let out = URL(fileURLWithPath: outPath)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let engine = LocalVoiceEngine.shared
        let saved = AIServiceClient.onDeviceSpeechEngine
        AIServiceClient.onDeviceSpeechEngine = engine
        defer { AIServiceClient.onDeviceSpeechEngine = saved }
        let client = AIServiceClient(baseURL: "https://invalid.invalid")

        func line(_ text: String, voice: String, who: String, gender: String, years: Int, style: String?,
                  emotion: String?, tone: String? = nil, accent: String? = nil) -> SpeechGenerationRequest {
            var request = SpeechGenerationRequest(text: text, provider: .onDevice, voiceName: voice, emotion: emotion,
                                                  characterName: who, voiceTone: tone, voiceAccent: accent)
            request.voiceGender = gender
            request.characterAge = years
            request.voiceStyle = style
            request.lineEmotion = emotion
            return request
        }
        let malayalam = "നീ ഇവിടെ വീണ്ടും ഉറങ്ങിയാൽ, യൂണിയൻ എനിക്ക് ഹോട്ടൽ ബിൽ അയക്കും."
        // Kav is a man cast on a woman's online voice: the character's gender must win.
        let takes: [(name: String, request: SpeechGenerationRequest)] = [
            ("iris-line-1-plain", line("You sleep here again, the union bills me for a hotel.", voice: "Kore", who: "Iris",
                                       gender: "Female", years: 38, style: "calm and low, never raises it", emotion: nil, tone: "Warm")),
            ("iris-line-2-furious", line("Get out. I mean it. Take the reels and get out of my booth.", voice: "Kore", who: "Iris",
                                         gender: "Female", years: 38, style: "calm and low, never raises it",
                                         emotion: "furious, spitting the words", tone: "Warm")),
            ("iris-line-3-whisper", line("He is still in the lobby. Do not turn the lamp on.", voice: "Kore", who: "Iris",
                                         gender: "Female", years: 38, style: "calm and low, never raises it",
                                         emotion: "urgent whisper, clipped", tone: "Warm")),
            ("kav-man-on-a-womans-voice", line("I told you this would happen. Nobody listened to me, and now look at us.", voice: "Kore",
                                               who: "Kav", gender: "Male", years: 67, style: "gravelly, slow", emotion: "exhausted, close to tears")),
            ("meera-malayalam-sad-calm-style", line(malayalam, voice: "Kore", who: "Meera", gender: "Female", years: 30,
                                                    style: "sharp and cold", emotion: "quiet, close to tears")),
            ("kav-malayalam-man-angry", line(malayalam, voice: "Kore", who: "Kav", gender: "Male", years: 67, style: nil,
                                             emotion: "furious, spitting the words")),
        ]
        for take in takes {
            print("VOICE-LIVE \(take.name) told: \(LocalVoicePrompt.qwenInstruct(for: take.request)) | svara: \(LocalVoicePrompt.svaraVoice(for: take.request)) \(LocalVoicePrompt.svaraTag(for: LocalVoicePrompt.emotion(for: take.request)) ?? "plain")")
            let started = Date()
            let response = try await client.generateSpeech(take.request)
            let length = Double(response.audioData.count - 44) / 2 / 24_000
            XCTAssertGreaterThan(length, 1, "\(take.name) is too short to be the line")
            XCTAssertLessThan(length, 25, "\(take.name) ran on")
            try response.audioData.write(to: out.appendingPathComponent(take.name + ".wav"))
            print("VOICE-LIVE \(take.name): \(String(format: "%.2f", length)) s of sound in \(String(format: "%.1f", Date().timeIntervalSince(started))) s")
        }
    }
}
