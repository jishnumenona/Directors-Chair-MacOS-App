// DC-0162: the one list of what a character's voice can be set to. The
// character's Voice page, Sound › Cast and the MCP tools all offer these,
// and all write the same fields on the character.

import Foundation
import DirectorsChairCore

public enum VoiceAttributes {
    public static let genders = ["male", "female", "neutral", "other"]
    public static let tones = ["Warm", "Cold", "Authoritative", "Gentle", "Intense", "Playful", "Serious", "Mysterious",
                               "Defiant", "Weary", "Bright"]
    public static let personalities = ["Confident", "Nervous", "Sarcastic", "Cheerful", "Melancholic", "Aggressive", "Calm", "Dramatic"]
    public static let paces = ["Very Slow", "Slow", "Normal", "Moderate", "Fast", "Rapid"]
    public static let ages = ["Young", "Middle-aged", "Elderly"]
    public static let accents = ["British", "American Southern", "New York", "Irish", "Australian", "None"]

    /// A field can hold several words, separated by commas ("Warm, Weary").
    public static func words(in value: String?) -> [String] {
        (value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    public static func has(_ word: String, in value: String?) -> Bool {
        words(in: value).contains { $0.caseInsensitiveCompare(word) == .orderedSame }
    }

    /// The field with the word added, or removed when it was there. An
    /// empty string when nothing is left.
    public static func toggled(_ word: String, in value: String?) -> String {
        var all = words(in: value)
        if let index = all.firstIndex(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) {
            all.remove(at: index)
        } else {
            all.append(word)
        }
        return all.joined(separator: ", ")
    }
}

/// How a character will be voiced with the settings as they are: the
/// model, where it runs, and what it is told about the character.
public struct CharacterVoicePlan: Equatable, Sendable {
    public var model: String
    public var detail: String
    /// The description the voice is made from, or the instruction sent
    /// with each line to an online voice. nil when there is nothing to say.
    public var told: String?
    public var warning: String?

    /// The request a character's line is voiced with, before any line's
    /// own emotion.
    public static func request(for character: Character, text: String = "", provider: AIProvider = .onDevice) -> SpeechGenerationRequest {
        SpeechGenerationRequest(text: text, provider: provider, voiceName: character.voice, characterName: character.name,
                                voiceTone: character.voiceTone, voicePersonality: character.voicePersonality,
                                voicePace: character.voicePace, voiceAccent: character.voiceAccent, voiceAge: character.voiceAge)
            .describing(character, delivery: nil, tags: [])
    }

    public static func of(_ character: Character, service wireId: String, preferred: LocalVoiceModel,
                          downloaded: Set<String>) -> CharacterVoicePlan {
        let request = request(for: character)
        switch wireId {
        case "device":
            guard !downloaded.isEmpty else {
                return CharacterVoicePlan(model: "No voice model", detail: "on this Mac · not downloaded", told: nil,
                                          warning: LocalVoiceError.noModel.errorDescription)
            }
            let qwen = downloaded.contains(LocalVoiceCatalog.qwen.id), svara = downloaded.contains(LocalVoiceCatalog.svara.id)
            let first = preferred.kind == .svara && svara ? LocalVoiceCatalog.svara : (qwen ? LocalVoiceCatalog.qwen : LocalVoiceCatalog.svara)
            var told: [String] = []
            if qwen { told.append("\(LocalVoiceCatalog.qwen.displayName) is told: \(LocalVoicePrompt.qwenInstruct(for: request))") }
            if svara {
                let person = LocalVoicePrompt.person(for: request) == "man" ? "man's" : "woman's"
                told.append("\(LocalVoiceCatalog.svara.displayName) speaks lines in an Indian script in the \(person) voice of the line's language.")
            }
            return CharacterVoicePlan(model: first.displayName, detail: "on this Mac · free", told: told.joined(separator: "\n"),
                                      warning: LocalVoicePrompt.speakerWarning(for: request))
        case "elevenlabs":
            return CharacterVoicePlan(model: "ElevenLabs", detail: "online", told: nil, warning: nil)
        default:
            let voice = VoiceCasting.isCast(character) ? VoiceCasting.catalogName(character.voice ?? "") : nil
            var style = request
            style.emotion = character.voiceStyle
            let told = [voice.map { "Voice \($0)" }, style.styleInstruction.map { "told: \($0)" }].compactMap { $0 }.joined(separator: ", ")
            return CharacterVoicePlan(model: "Gemini 2.5 Flash TTS", detail: "Google, online", told: told.isEmpty ? nil : told,
                                      warning: voice == nil ? "No voice is chosen yet. Choose one below." : nil)
        }
    }
}
