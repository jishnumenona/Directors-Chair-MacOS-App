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
import DirectorsChairCore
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

    /// DC-0165: a chosen voice, with the real models, through the app's own
    /// route. Makes three voices from a description, chooses the first,
    /// then speaks the same four lines twice: copied from the chosen voice,
    /// and made from the description as before. Writes every take, and
    /// prints how alike each line's voice is to the chosen one.
    ///
    ///   TEST_RUNNER_DC_VOICE_CHOSEN=<folder>
    func testAChosenVoiceHoldsAcrossLines() async throws {
        guard let outPath = ProcessInfo.processInfo.environment["DC_VOICE_CHOSEN"] else {
            throw XCTSkip("Set TEST_RUNNER_DC_VOICE_CHOSEN to run the live check.")
        }
        let out = URL(fileURLWithPath: outPath)
        let folder = out.appendingPathComponent("project")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let engine = LocalVoiceEngine.shared
        for model in [LocalVoiceCatalog.qwen, LocalVoiceCatalog.qwenCopy] where !engine.isDownloaded(model) {
            let started = Date()
            try await engine.prepare(model)
            print("VOICE-CHOSEN downloaded \(model.displayName) in \(Int(Date().timeIntervalSince(started))) s")
        }
        XCTAssertTrue(engine.copiesVoices)
        let saved = AIServiceClient.onDeviceSpeechEngine
        AIServiceClient.onDeviceSpeechEngine = engine
        defer { AIServiceClient.onDeviceSpeechEngine = saved }

        var iris = Character(name: "Iris", gender: "female")
        iris.age = 38
        iris.voiceTone = "Warm"
        iris.voiceStyle = "calm and low, never raises it"
        let words = "You sleep here again, the union bills me for a hotel, and I am not paying it twice."

        var started = Date()
        let takes = try await VoiceChoice.makeCandidates(for: iris, line: words, projectFolder: folder)
        print("VOICE-CHOSEN made \(takes.count) voices in \(Int(Date().timeIntervalSince(started))) s from: \(VoiceChoice.description(of: iris))")
        for (index, take) in takes.enumerated() {
            let name = "voice \(["A", "B", "C"][index]).wav"
            try? FileManager.default.removeItem(at: out.appendingPathComponent(name))
            try FileManager.default.copyItem(at: folder.appendingPathComponent(take), to: out.appendingPathComponent(name))
        }
        try VoiceChoice.choose(takes[0], line: words, for: &iris, projectFolder: folder)

        let lines: [(name: String, text: String, emotion: String?)] = [
            ("1 plain", "The second reel is in the tin by the door. Bring it up when you come.", nil),
            ("2 furious", "Get out. I mean it. Take the reels and get out of my booth.", "furious, spitting the words"),
            ("3 whisper", "He is still in the lobby. Do not turn the lamp on.", "urgent whisper, clipped"),
            ("4 close to tears", "Forty years I kept this place running. Forty years, and they send a letter.", "quiet, close to tears")
        ]
        var described = iris
        VoiceChoice.letGo(of: &described)
        var made: [(name: String, way: String, file: URL)] = []
        for (way, person) in [("copied", iris), ("described", described)] {
            for line in lines {
                let request = SpeechGenerationRequest.line(text: line.text, characterName: "Iris", character: person,
                                                           delivery: line.emotion, provider: .onDevice, projectFolder: folder)
                XCTAssertEqual(request.voiceReference != nil, way == "copied")
                started = Date()
                let sound = try await engine.speak(request)
                let file = out.appendingPathComponent("\(way) \(line.name).wav")
                try sound.write(to: file)
                let take = try LocalVoiceSound.read(file)
                let seconds = Double(take.samples.count) / Double(take.sampleRate)
                XCTAssertGreaterThan(seconds, 0.5, "\(way) \(line.name)")
                XCTAssertLessThan(seconds, 20, "\(way) \(line.name)")
                print("VOICE-CHOSEN \(way) \(line.name): \(String(format: "%.1f", seconds)) s of speech, made in \(Int(Date().timeIntervalSince(started))) s")
                made.append((line.name, way, file))
            }
        }

        // How alike each line's voice is to the chosen one, by the copying model's own measure.
        let core = QwenVoiceCore()
        let chosen = try LocalVoiceSound.read(folder.appendingPathComponent(VoiceChoice.chosenPath(of: iris)))
        let directory = engine.directory(of: LocalVoiceCatalog.qwenCopy.id)
        var scores: [String: [Float]] = [:]
        for take in made {
            let sound = try LocalVoiceSound.read(take.file)
            let score = try await core.likeness(of: chosen.samples, sampleRate: chosen.sampleRate,
                                                to: sound.samples, sampleRate: sound.sampleRate, modelDirectory: directory)
            scores[take.way, default: []].append(score)
            print("VOICE-CHOSEN likeness to the chosen voice, \(take.way) \(take.name): \(String(format: "%.2f", score))")
        }
        await core.unload()
        let mean: ([Float]) -> Float = { $0.isEmpty ? 0 : $0.reduce(0, +) / Float($0.count) }
        print("VOICE-CHOSEN mean likeness: copied \(String(format: "%.2f", mean(scores["copied"] ?? []))), described \(String(format: "%.2f", mean(scores["described"] ?? [])))")
        XCTAssertGreaterThan(mean(scores["copied"] ?? []), mean(scores["described"] ?? []),
                             "a chosen voice should hold better than one made afresh on every line")
    }

    /// DC-0191: a recording of someone speaking becomes a character's
    /// voice, with the real copying model, through the app's own route.
    /// For each case in `<folder>/cases.json` (name, recording, words,
    /// other: a different person's recording, gender) it keeps the
    /// recording as the app does, speaks three lines copied from it and
    /// the same three made from the description, writes every take, and
    /// prints how alike each is to the recording and to the other person.
    ///
    ///   TEST_RUNNER_DC_VOICE_RECORDING=<folder>
    func testARecordingIsTheVoiceOfEveryLine() async throws {
        guard let outPath = ProcessInfo.processInfo.environment["DC_VOICE_RECORDING"] else {
            throw XCTSkip("Set TEST_RUNNER_DC_VOICE_RECORDING to run the live check.")
        }
        struct Case: Decodable { let name, recording, words, other, gender: String }
        let out = URL(fileURLWithPath: outPath)
        let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: out.appendingPathComponent("cases.json")))
        let engine = LocalVoiceEngine.shared
        XCTAssertTrue(engine.copiesVoices, "the voice-copying model is not downloaded")
        let saved = AIServiceClient.onDeviceSpeechEngine
        AIServiceClient.onDeviceSpeechEngine = engine
        defer { AIServiceClient.onDeviceSpeechEngine = saved }
        let lines: [(name: String, text: String, emotion: String?)] = [
            ("1 plain", "The second reel is in the tin by the door. Bring it up when you come.", nil),
            ("2 furious", "Get out. I mean it. Take the reels and get out of my booth.", "furious, spitting the words"),
            ("3 close to tears", "Forty years I kept this place running. Forty years, and they send a letter.", "quiet, close to tears")
        ]
        let core = QwenVoiceCore()
        let directory = engine.directory(of: LocalVoiceCatalog.qwenCopy.id)
        for one in cases {
            let folder = out.appendingPathComponent("project \(one.name)")
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var person = Character(name: one.name, gender: one.gender)
            person.age = 40
            let kept = try VoiceChoice.use(recording: URL(fileURLWithPath: one.recording), words: one.words, for: &person, projectFolder: folder)
            print("VOICE-RECORDING \(one.name): kept \(String(format: "%.2f", kept.seconds)) s of \(String(format: "%.2f", kept.fileSeconds)) s\(kept.wasCut ? " (cut)" : "")")
            var described = person
            VoiceChoice.letGo(of: &described)

            var made: [(way: String, name: String, file: URL)] = []
            for (way, who) in [("copied", person), ("described", described)] {
                for line in lines {
                    let request = SpeechGenerationRequest.line(text: line.text, characterName: one.name, character: who,
                                                               delivery: line.emotion, provider: .onDevice, projectFolder: folder)
                    XCTAssertEqual(request.voiceReference != nil, way == "copied")
                    let started = Date()
                    let sound = try await engine.speak(request)
                    let file = out.appendingPathComponent("\(one.name) \(way) \(line.name).wav")
                    try sound.write(to: file)
                    let take = try LocalVoiceSound.read(file)
                    let seconds = Double(take.samples.count) / Double(take.sampleRate)
                    XCTAssertGreaterThan(seconds, 0.5, "\(one.name) \(way) \(line.name)")
                    XCTAssertLessThan(seconds, 20, "\(one.name) \(way) \(line.name)")
                    print("VOICE-RECORDING \(one.name) \(way) \(line.name): \(String(format: "%.1f", seconds)) s of speech, made in \(Int(Date().timeIntervalSince(started))) s")
                    made.append((way, line.name, file))
                }
            }

            let own = try LocalVoiceSound.read(folder.appendingPathComponent(VoiceChoice.chosenPath(of: person)))
            let other = try LocalVoiceSound.read(URL(fileURLWithPath: one.other))
            var toOwn: [String: [Float]] = [:], toOther: [String: [Float]] = [:]
            for take in made {
                let sound = try LocalVoiceSound.read(take.file)
                let near = try await core.likeness(of: own.samples, sampleRate: own.sampleRate,
                                                   to: sound.samples, sampleRate: sound.sampleRate, modelDirectory: directory)
                let far = try await core.likeness(of: other.samples, sampleRate: other.sampleRate,
                                                  to: sound.samples, sampleRate: sound.sampleRate, modelDirectory: directory)
                toOwn[take.way, default: []].append(near)
                toOther[take.way, default: []].append(far)
                print("VOICE-RECORDING \(one.name) \(take.way) \(take.name): likeness to the recording \(String(format: "%.2f", near)), to the other person \(String(format: "%.2f", far))")
            }
            let between = try await core.likeness(of: own.samples, sampleRate: own.sampleRate,
                                                  to: other.samples, sampleRate: other.sampleRate, modelDirectory: directory)
            let mean: ([Float]) -> Float = { $0.isEmpty ? 0 : $0.reduce(0, +) / Float($0.count) }
            print("VOICE-RECORDING \(one.name) MEAN: copied→recording \(String(format: "%.2f", mean(toOwn["copied"] ?? []))), copied→other \(String(format: "%.2f", mean(toOther["copied"] ?? []))), described→recording \(String(format: "%.2f", mean(toOwn["described"] ?? []))), recording↔other \(String(format: "%.2f", between))")
            XCTAssertGreaterThan(mean(toOwn["copied"] ?? []), mean(toOwn["described"] ?? []),
                                 "\(one.name): lines copied from the recording should sound more like it than lines made from the description")
            XCTAssertGreaterThan(mean(toOwn["copied"] ?? []), mean(toOther["copied"] ?? []),
                                 "\(one.name): lines copied from the recording should sound more like it than like someone else")
        }
        await core.unload()
    }

    /// How alike the voices in some takes are to the first of them, by the
    /// copying model's measure (for reading the numbers the check above prints).
    ///
    ///   TEST_RUNNER_DC_VOICE_LIKENESS=<first.wav>|<other.wav>|…
    func testHowAlikeTakesAre() async throws {
        guard let list = ProcessInfo.processInfo.environment["DC_VOICE_LIKENESS"] else {
            throw XCTSkip("Set TEST_RUNNER_DC_VOICE_LIKENESS to compare takes.")
        }
        let files = list.split(separator: "|").map { URL(fileURLWithPath: String($0)) }
        let core = QwenVoiceCore()
        let directory = LocalVoiceEngine.shared.directory(of: LocalVoiceCatalog.qwenCopy.id)
        let first = try LocalVoiceSound.read(files[0])
        for other in files.dropFirst() {
            let sound = try LocalVoiceSound.read(other)
            let score = try await core.likeness(of: first.samples, sampleRate: first.sampleRate,
                                                to: sound.samples, sampleRate: sound.sampleRate, modelDirectory: directory)
            print("VOICE-LIKENESS \(String(format: "%.3f", score))  \(files[0].lastPathComponent)  vs  \(other.lastPathComponent)")
        }
        await core.unload()
    }
}
