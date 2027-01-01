// DirectorsChairServices/Speech/LocalVoice.swift
//
// DC-0158: the voice models that speak dialogue on this Mac, and the pure
// rules that turn a line (its words, its character's voice, its emotion)
// into what each model is asked for. Nothing here touches MLX, so every
// rule is pinned by tests.
//
// Two models, chosen after both were run on the owner's Mac:
//   • Qwen3-TTS Voice Design: the voice is described in words, so each
//     character sounds like their own description; ten major languages.
//   • svara-TTS: nineteen Indian languages, a man's and a woman's voice in
//     each, emotion as one of a few tags.

import Foundation
import AVFoundation

/// A voice model that can be downloaded and run on this Mac.
public struct LocalVoiceModel: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case qwenVoiceDesign, svara, qwenVoiceCopy }

    /// The model's repository on Hugging Face.
    public let id: String
    public let kind: Kind
    public let displayName: String
    /// One line on what it is good at.
    public let detail: String
    /// What it speaks, for the settings row.
    public let languages: String
    /// Everything downloaded for it: the model, then anything it needs.
    public let repositories: [Repository]

    public struct Repository: Equatable, Sendable {
        public let id: String
        public let approxBytes: Int64
    }

    public var approxBytes: Int64 { repositories.reduce(0) { $0 + $1.approxBytes } }
}

public enum LocalVoiceCatalog {
    public static let qwen = LocalVoiceModel(
        id: "mlx-community/Qwen3-TTS-12Hz-1.7B-VoiceDesign-8bit",
        kind: .qwenVoiceDesign,
        displayName: "Qwen3-TTS Voice Design",
        detail: "Builds each character's voice from their description and speaks the line with its emotion, given in plain words.",
        languages: "English, Chinese, Japanese, Korean, German, French, Russian, Portuguese, Spanish, Italian",
        repositories: [.init(id: "mlx-community/Qwen3-TTS-12Hz-1.7B-VoiceDesign-8bit", approxBytes: 3_080_000_000)])

    public static let svara = LocalVoiceModel(
        id: "mlx-community/svara-tts-v1-8bit",
        kind: .svara,
        displayName: "svara-TTS",
        detail: "Indian languages, with a man's and a woman's voice in each. Emotion is one of happy, sad, angry or afraid.",
        languages: "Malayalam, Hindi, Tamil, Telugu, Kannada, Bengali, Marathi, Gujarati, Punjabi and ten more, with Indian English",
        repositories: [.init(id: "mlx-community/svara-tts-v1-8bit", approxBytes: 3_530_000_000),
                       .init(id: svaraCodec, approxBytes: 80_000_000)])

    /// The sound decoder svara-TTS writes its audio through.
    public static let svaraCodec = "mlx-community/snac_24khz"

    /// DC-0165: keeps a character's chosen voice the same on every line by
    /// copying a reference take. It is not a voice of its own: it speaks
    /// only lines whose character has a chosen voice.
    public static let qwenCopy = LocalVoiceModel(
        id: "mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit",
        kind: .qwenVoiceCopy,
        displayName: "Qwen3-TTS Voice Copy",
        detail: "Keeps each character's chosen voice the same on every line, by copying a take you have approved.",
        languages: "English, Chinese, Japanese, Korean, German, French, Russian, Portuguese, Spanish, Italian",
        repositories: [.init(id: "mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit", approxBytes: 3_104_000_000)])

    /// The models that speak a line by themselves.
    public static let options: [LocalVoiceModel] = [qwen, svara]

    /// Everything that can be downloaded, in the order the settings list it.
    public static let downloads: [LocalVoiceModel] = [qwen, qwenCopy, svara]

    public static func download(id: String) -> LocalVoiceModel? { downloads.first { $0.id == id } }

    /// The model used for lines either model could speak.
    public static let preferenceKey = "pref.ai.localVoiceModel"

    public static func option(id: String) -> LocalVoiceModel? { options.first { $0.id == id } }

    public static func selected(in defaults: UserDefaults = .standard) -> LocalVoiceModel {
        option(id: defaults.string(forKey: preferenceKey) ?? "") ?? options[0]
    }

    /// Which model speaks a line. A line written in an Indian script goes
    /// to svara-TTS, which is the only one that can say it; any other line
    /// goes to the preferred model when it is downloaded, else to the one
    /// that is.
    public static func model(for text: String, preferred: LocalVoiceModel,
                             downloaded: Set<String>) -> Result<LocalVoiceModel, LocalVoiceError> {
        if let language = LocalVoiceScript.indianLanguage(of: text) {
            return downloaded.contains(svara.id) ? .success(svara) : .failure(.needsModel(svara, forLanguage: language))
        }
        if downloaded.contains(preferred.id) { return .success(preferred) }
        if let other = options.first(where: { downloaded.contains($0.id) }) { return .success(other) }
        return .failure(.noModel)
    }
}

/// A take whose voice is copied: the character's chosen voice.
public struct LocalVoiceReference: Equatable, Sendable {
    /// The take, a sound file on this Mac, at most `longestSeconds` long.
    public var file: URL
    /// The words spoken in it.
    public var text: String
    public init(file: URL, text: String) {
        self.file = file
        self.text = text
    }
    /// The copying model reads only this much of a take, and its words
    /// must be the words inside that much.
    public static let longestSeconds: Double = 15
}

/// What will speak a line, for showing beside the button that voices it.
public struct LocalVoiceSource: Equatable, Sendable {
    /// The model: "Qwen3-TTS Voice Design", "Gemini 2.5 Flash TTS".
    public var model: String
    /// Where it runs and what it costs: "on this Mac · free", "Google, online · about $0.02".
    public var detail: String
    /// Why the line cannot be voiced as things stand, or nil.
    public var problem: String?

    public init(model: String, detail: String, problem: String? = nil) {
        self.model = model
        self.detail = detail
        self.problem = problem
    }

    /// The model behind a dialogue-voice choice for one line.
    /// `copying`: the line's character has a chosen voice and the model
    /// that copies it is downloaded (DC-0165). `online`: Google's model
    /// asked for by name, nil for the server's own (DC-0195).
    public static func of(text: String, service wireId: String, price: String,
                          preferred: LocalVoiceModel, downloaded: Set<String>, copying: Bool = false,
                          online: String? = nil) -> LocalVoiceSource {
        switch wireId {
        case "device":
            if copying, LocalVoiceScript.indianLanguage(of: text) == nil {
                return LocalVoiceSource(model: LocalVoiceCatalog.qwenCopy.displayName, detail: "on this Mac · free", problem: nil)
            }
            switch LocalVoiceCatalog.model(for: text, preferred: preferred, downloaded: downloaded) {
            case .success(let model):
                return LocalVoiceSource(model: model.displayName, detail: "on this Mac · free", problem: nil)
            case .failure(let refusal):
                var name = "No voice model"
                if case .needsModel(let model, _) = refusal { name = model.displayName }
                return LocalVoiceSource(model: name, detail: "on this Mac · not downloaded", problem: refusal.errorDescription)
            }
        case "elevenlabs":
            return LocalVoiceSource(model: "ElevenLabs", detail: "online · \(price)", problem: nil)
        default:
            return LocalVoiceSource(model: OnlineVoiceModel.displayName(OnlineVoiceModel.speaking(online)),
                                    detail: "Google, online · \(price)", problem: nil)
        }
    }
}

public enum LocalVoiceError: LocalizedError, Equatable {
    case noModel
    case needsModel(LocalVoiceModel, forLanguage: String)
    case notOnThisMac
    case failed(String)
    case empty

    public var errorDescription: String? {
        switch self {
        case .noModel:
            return "No voice model is downloaded yet. Download one in Settings › AI Services, under On this Mac."
        case .needsModel(let model, let language):
            return "This line is in \(language). Download \(model.displayName) in Settings › AI Services to voice it on this Mac."
        case .notOnThisMac:
            return "Voices on this Mac need Apple silicon."
        case .failed(let reason):
            return "The voice model could not speak this line: \(reason)"
        case .empty:
            return "The voice model returned no sound for this line."
        }
    }
}

// MARK: - What language a line is in

public enum LocalVoiceScript {
    /// The Indian language a line is written in, by its script, or nil for
    /// a line in any other script. Devanagari is read as Hindi.
    public static func indianLanguage(of text: String) -> String? {
        var counts: [String: Int] = [:]
        var other = 0
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            switch scalar.value {
            case 0x0900...0x097F: counts["Hindi", default: 0] += 1
            case 0x0980...0x09FF: counts["Bengali", default: 0] += 1
            case 0x0A00...0x0A7F: counts["Punjabi", default: 0] += 1
            case 0x0A80...0x0AFF: counts["Gujarati", default: 0] += 1
            case 0x0B80...0x0BFF: counts["Tamil", default: 0] += 1
            case 0x0C00...0x0C7F: counts["Telugu", default: 0] += 1
            case 0x0C80...0x0CFF: counts["Kannada", default: 0] += 1
            case 0x0D00...0x0D7F: counts["Malayalam", default: 0] += 1
            default: other += 1
            }
        }
        guard let best = counts.max(by: { $0.value < $1.value }), best.value >= other else { return nil }
        return best.key
    }

    /// The language name Qwen3-TTS is told, by the line's script.
    public static func qwenLanguage(of text: String) -> String {
        var han = 0, kana = 0, hangul = 0, cyrillic = 0, latin = 0
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            switch scalar.value {
            case 0x3040...0x30FF: kana += 1
            case 0x4E00...0x9FFF: han += 1
            case 0xAC00...0xD7AF: hangul += 1
            case 0x0400...0x04FF: cyrillic += 1
            case 0x0041...0x024F: latin += 1
            default: break
            }
        }
        if kana > 0 { return "Japanese" }
        let most = max(han, hangul, cyrillic, latin)
        if most == 0 { return "Auto" }
        if most == han { return "Chinese" }
        if most == hangul { return "Korean" }
        if most == cyrillic { return "Russian" }
        // Latin script: English unless the accent names another language.
        return "Auto"
    }
}

// MARK: - What each model is asked for

public enum LocalVoicePrompt {
    private static let empty: Set<String> = ["none", "normal", "neutral", "default", "n/a"]

    private static func clean(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty || empty.contains(text.lowercased()) ? nil : text
    }

    /// "woman", "man", or nil when the cast voice does not say.
    public static func gender(ofVoice voice: String?) -> String? {
        guard let voice = clean(voice) else { return nil }
        let name = VoiceCasting.catalogName(voice)
        if VoiceCasting.femaleVoices.contains(name) { return "woman" }
        if VoiceCasting.maleVoices.contains(name) { return "man" }
        return nil
    }

    /// Screenplay marks that say where a voice comes from or where a pause
    /// falls, not how the line sounds.
    private static let marks: Set<String> = ["os", "vo", "oc", "contd", "cont", "continued", "beat", "offscreen",
                                              "voiceover", "pause", "intophone", "onphone"]

    /// How one line is spoken: its delivery, else the tags that describe a
    /// sound, else nil.
    public static func lineEmotion(delivery: String?, tags: [String]) -> String? {
        if let delivery = clean(delivery) { return delivery }
        let spoken = tags.compactMap(clean).filter { !marks.contains($0.lowercased().filter(\.isLetter)) }
        return spoken.isEmpty ? nil : spoken.joined(separator: ", ")
    }

    /// The speaker: "woman" or "man" from the character's gender, else from
    /// the cast voice, else nil.
    public static func person(for request: SpeechGenerationRequest) -> String? {
        switch clean(request.voiceGender)?.lowercased() {
        case "female": return "woman"
        case "male": return "man"
        default: return gender(ofVoice: request.voiceName)
        }
    }

    /// What to say when the character does not state whether a man or a
    /// woman speaks: it is then guessed from the online voice's name, or
    /// left to the model. nil when it is stated.
    public static func speakerWarning(for request: SpeechGenerationRequest) -> String? {
        if let stated = clean(request.voiceGender)?.lowercased(), ["male", "female"].contains(stated) { return nil }
        let who = clean(request.characterName) ?? "This character"
        if let guessed = gender(ofVoice: request.voiceName), let voice = clean(request.voiceName) {
            return "\(who)'s gender is not set to male or female, so a \(guessed)'s voice is used, guessed from the online voice \(VoiceCasting.catalogName(voice)). Set it on the character's Voice page."
        }
        return "\(who)'s gender is not set to male or female, so the model chooses the voice itself (svara-TTS uses the woman's). Set it on the character's Voice page."
    }

    /// How this line is spoken, for a model on this Mac: the line's own
    /// emotion when the request states it, else the whole spoken direction.
    public static func emotion(for request: SpeechGenerationRequest) -> String? {
        guard var emotion = clean(request.lineEmotion) ?? clean(request.emotion) else { return nil }
        for lead in ["Say ", "Speak "] where emotion.hasPrefix(lead) { emotion = String(emotion.dropFirst(lead.count)) }
        emotion = emotion.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        // A line with no emotion of its own carries only the character's
        // standing style in `emotion` (it is written for the online
        // service). That is who is speaking, already said once, not how
        // this line is spoken: saying it again as the line's emotion told
        // the model "calm and low. This line is spoken: calm and low."
        if clean(request.lineEmotion) == nil, let style = clean(request.voiceStyle),
           emotion.caseInsensitiveCompare(style.trimmingCharacters(in: CharacterSet(charactersIn: ". "))) == .orderedSame {
            return nil
        }
        return emotion.isEmpty ? nil : emotion
    }

    /// The voice and the delivery, in plain words, for Qwen3-TTS Voice
    /// Design: who is speaking first (gender, age, the cast voice's
    /// character, tone, personality, pace, accent, standing style), then
    /// how this line is said.
    public static func qwenInstruct(for request: SpeechGenerationRequest) -> String {
        let person = person(for: request)
        var who: String
        if let years = request.characterAge, years > 0 {
            who = "A \(years)-year-old \(person ?? "speaker")"
            if let age = clean(request.voiceAge)?.lowercased() { who += " who sounds \(age)" }
        } else if let age = clean(request.voiceAge)?.lowercased() {
            who = "\("aeiou".contains(age.prefix(1)) ? "An" : "A") \(age) \(person ?? "speaker")"
        } else {
            who = "A \(person ?? "speaker")"
        }
        var sound: [String] = []
        if let name = clean(request.voiceName), let word = VoiceCasting.character[VoiceCasting.catalogName(name)] {
            sound.append("\(word.lowercased()) voice")
        }
        if let tone = clean(request.voiceTone) { sound.append("\(tone.lowercased()) tone") }
        if let personality = clean(request.voicePersonality) { sound.append(personality.lowercased()) }
        if let pace = clean(request.voicePace) { sound.append("\(pace.lowercased()) pace") }
        if let accent = clean(request.voiceAccent) { sound.append("\(accent) accent") }
        if let style = clean(request.voiceStyle) { sound.append(style) }
        var result = who + (sound.isEmpty ? "" : ", " + sound.joined(separator: ", ")) + "."
        if let emotion = emotion(for: request) { result += " This line is spoken: \(emotion)." }
        return result
    }

    /// The same number for the same character every time, so the model
    /// starts each of their lines from the same place.
    public static func seed(for request: SpeechGenerationRequest) -> UInt64 {
        if let chosen = request.voiceSeed { return chosen }
        let key = (clean(request.characterName) ?? clean(request.voiceName) ?? "voice").lowercased()
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in key.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        return hash
    }

    /// svara-TTS's voice for a line: its language, and a man's or a
    /// woman's voice. Indian English when the line is not in an Indian script.
    public static func svaraVoice(for request: SpeechGenerationRequest) -> String {
        let language = LocalVoiceScript.indianLanguage(of: request.text) ?? "English (Indian)"
        let person = person(for: request) == "man" ? "Male" : "Female"
        return "\(language) (\(person))"
    }

    /// The one emotion tag svara-TTS understands that is nearest to how the
    /// line is spoken, or nil for a plain reading.
    public static func svaraTag(for emotion: String?) -> String? {
        guard let text = clean(emotion)?.lowercased() else { return nil }
        let families: [(tag: String, words: [String])] = [
            ("<anger>", ["anger", "angry", "furious", "fury", "rage", "raging", "shout", "yell", "snap", "seeth", "bitter",
                         "hostile", "irritat", "annoy", "contempt", "threat", "menac", "defian", "harsh", "cold", "accus", "sharp"]),
            ("<fear>", ["fear", "afraid", "scared", "terrif", "frighten", "panic", "anxious", "nervous", "trembl", "dread",
                        "alarm", "urgent", "desperat", "breathless", "shak", "worried", "uneasy"]),
            ("<sad>", ["sad", "grief", "griev", "sorrow", "mourn", "tear", "cry", "sob", "heartbr", "broken", "weary", "tired",
                       "exhaust", "resign", "defeat", "lonely", "regret", "ashamed", "pleading", "hurt", "wistful", "hollow"]),
            ("<happy>", ["happy", "joy", "delight", "glad", "cheer", "laugh", "excited", "warm", "playful", "teasing", "proud",
                         "relie", "hopeful", "tender", "loving", "amused", "bright", "smil"]),
        ]
        var best: (tag: String, at: String.Index)?
        for family in families {
            for word in family.words {
                if let range = text.range(of: word), best == nil || range.lowerBound < best!.at {
                    best = (family.tag, range.lowerBound)
                }
            }
        }
        return best?.tag
    }

    /// The line as svara-TTS reads it: the words, then the emotion tag.
    public static func svaraText(for request: SpeechGenerationRequest) -> String {
        let words = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return svaraTag(for: emotion(for: request)).map { "\(words) \($0)" } ?? words
    }
}

// MARK: - Sound out

public enum LocalVoiceSound {
    /// The quietest a take is left, as an average level. The models speak
    /// a sad or frightened line very quietly (about -34 dB was measured),
    /// which is lost beside the other lines; such a take is raised to this
    /// level and no further, so it is still the quiet one.
    public static let quietestLevel: Float = -26

    /// A take raised to `quietestLevel` when it is quieter than that, never
    /// so far that its loudest moment clips. A louder take is untouched.
    public static func audible(_ samples: [Float]) -> [Float] {
        guard !samples.isEmpty else { return samples }
        var sum: Float = 0, peak: Float = 0
        for sample in samples where sample.isFinite {
            sum += sample * sample
            peak = max(peak, abs(sample))
        }
        let level = (sum / Float(samples.count)).squareRoot()
        let wanted = Float(pow(10, Double(quietestLevel) / 20))
        guard level > 0.0005, level < wanted, peak > 0 else { return samples }
        let gain = min(wanted / level, 0.95 / peak)
        return gain > 1 ? samples.map { $0 * gain } : samples
    }

    /// A take with the silence cut off both ends, leaving 50 ms of it.
    ///
    /// The models start a take with silence and leave more after the last
    /// word: over the 87 lines of Echoes of Tomorrow (28 Dec 2026) that was
    /// 0.27 s before the first word and 0.15 s after the last, on average,
    /// and as much as 0.9 s. A line lasts as long as its take, so every
    /// reply came that much late and the film played back slowly. The words
    /// themselves, and the pauses between them, are not touched.
    ///
    /// The ends are found a hundredth of a second at a time: the first and
    /// the last stretch whose loudest sample is above -42 dB. That is under
    /// the softest start of a word measured (an f begins near -45 dB and is
    /// inside the 50 ms kept) and over the hiss a copied voice leaves in its
    /// silences (-50 dB and lower), which a lower bar would take for
    /// speech. A take with nothing that loud is returned as it is.
    public static func trimmed(_ samples: [Float], sampleRate: Int) -> [Float] {
        let window = max(1, sampleRate / 100)
        guard samples.count > window * 4 else { return samples }
        let floor = Float(pow(10, -42.0 / 20))
        func loud(_ start: Int) -> Bool {
            for index in start..<min(samples.count, start + window) where abs(samples[index]) >= floor { return true }
            return false
        }
        var first = 0
        while first < samples.count, !loud(first) { first += window }
        guard first < samples.count else { return samples }
        var last = ((samples.count - 1) / window) * window
        while last > first, !loud(last) { last -= window }
        let keep = sampleRate * 50 / 1000
        let from = max(0, first - keep), to = min(samples.count, last + window + keep)
        guard from > 0 || to < samples.count else { return samples }
        var kept = Array(samples[from..<to])
        // A cut in the middle of a breath clicks: 5 ms of fade at each end.
        let fade = min(kept.count / 2, max(1, sampleRate * 5 / 1000))
        for index in 0..<fade {
            let gain = Float(index) / Float(fade)
            kept[index] *= gain
            kept[kept.count - 1 - index] *= gain
        }
        return kept
    }

    /// A sound file as mono samples between -1 and 1, at its own rate.
    public static func read(_ url: URL) throws -> LocalVoiceAudio {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard file.length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw LocalVoiceError.empty
        }
        try file.read(into: buffer)
        guard let channels = buffer.floatChannelData else { throw LocalVoiceError.empty }
        let frames = Int(buffer.frameLength), count = Int(format.channelCount)
        var samples = [Float](repeating: 0, count: frames)
        for channel in 0..<count {
            let data = channels[channel]
            for frame in 0..<frames { samples[frame] += data[frame] / Float(count) }
        }
        return LocalVoiceAudio(samples: samples, sampleRate: Int(format.sampleRate.rounded()))
    }

    /// Samples between -1 and 1 as a 16-bit mono WAV file.
    public static func wav(samples: [Float], sampleRate: Int) -> Data {
        var pcm = Data(capacity: samples.count * 2)
        for sample in samples {
            var value = Int16(max(-1, min(1, sample.isFinite ? sample : 0)) * 32_767).littleEndian
            withUnsafeBytes(of: &value) { pcm.append(contentsOf: $0) }
        }
        return PCMWAVWrapper.wrapIfNeeded(pcm, sampleRate: UInt32(sampleRate))
    }
}
