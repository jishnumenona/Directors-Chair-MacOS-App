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
        var request = SpeechGenerationRequest.line(text: text, characterName: character.name, character: character, provider: provider)
        if !VoiceCasting.isCast(character) { request.voiceName = nil }
        return request
    }

    /// `projectFolder` and `copies` (the voice-copying model is downloaded)
    /// say whether a chosen voice is in use (DC-0165).
    public static func of(_ character: Character, service wireId: String, preferred: LocalVoiceModel,
                          downloaded: Set<String>, projectFolder: URL? = nil, copies: Bool = false) -> CharacterVoicePlan {
        let request = request(for: character)
        switch wireId {
        case "device":
            switch VoiceChoice.state(of: character, projectFolder: projectFolder, copies: copies) {
            case .chosen:
                return CharacterVoicePlan(
                    model: LocalVoiceCatalog.qwenCopy.displayName, detail: "on this Mac · free",
                    told: VoiceChoice.isRecording(character)
                        ? "Every line copies the recording “\(character.voiceReferenceRecording ?? "")”; the line's emotion is given with it. A line in an Indian script is spoken by svara-TTS instead, which cannot copy a voice."
                        : "Every line copies \(character.name)'s chosen voice; the line's emotion is given with it. A line in an Indian script is spoken by svara-TTS instead.",
                    warning: VoiceChoice.descriptionChanged(for: character)
                        ? "The description below has changed since this voice was chosen. Choose again to hear the new description." : nil)
            case .described, .chosenWithoutModel, .fileMissing, .recordingWithoutWords:
                break
            }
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
                told.append("\(LocalVoiceCatalog.svara.displayName) speaks lines in an Indian script in the \(person) voice of the line's language, with the line's emotion as happy, sad, anger or fear. It has one voice of each kind, so age, tone, personality, pace, accent and style cannot reach it.")
            }
            var warning = LocalVoicePrompt.speakerWarning(for: request)
            switch VoiceChoice.state(of: character, projectFolder: projectFolder, copies: copies) {
            case .chosenWithoutModel:
                warning = "A voice is chosen for \(character.name), but \(LocalVoiceCatalog.qwenCopy.displayName) is not downloaded, so lines are still made from the description. Download it in Settings › AI Services."
            case .fileMissing:
                warning = VoiceChoice.isRecording(character)
                    ? "\(character.name)'s recording is missing from the project's files. Use the recording again."
                    : "\(character.name)'s chosen voice is missing from the project's files. Choose again."
            case .recordingWithoutWords:
                warning = "\(character.name)'s recording has no words typed for it, so lines are still made from the description. The voice changer can change their takes into it; type its words and \(LocalVoiceCatalog.qwenCopy.displayName) can speak new lines in it too."
            case .described, .chosen:
                break
            }
            return CharacterVoicePlan(model: first.displayName, detail: "on this Mac · free", told: told.joined(separator: "\n"),
                                      warning: warning)
        case "elevenlabs":
            return CharacterVoicePlan(model: "ElevenLabs", detail: "online", told: nil, warning: nil)
        default:
            let voice = VoiceCasting.isCast(character) ? VoiceCasting.catalogName(character.voice ?? "") : nil
            let told = [voice.map { "Voice \($0)" }, request.styleInstruction.map { "told: \($0)" }].compactMap { $0 }.joined(separator: ", ")
            var warning: String?
            if let voice {
                let stated = character.gender.lowercased()
                if stated == "male", VoiceCasting.femaleVoices.contains(voice) {
                    warning = "\(voice) is a woman's voice and \(character.name) is set to Male. An online voice is a fixed person: choose a man's voice, because the description cannot change who is heard."
                } else if stated == "female", VoiceCasting.maleVoices.contains(voice) {
                    warning = "\(voice) is a man's voice and \(character.name) is set to Female. An online voice is a fixed person: choose a woman's voice, because the description cannot change who is heard."
                }
            } else {
                warning = "No voice is chosen yet. Choose one below."
            }
            return CharacterVoicePlan(model: OnlineVoiceModel.displayName(OnlineVoiceModel.speaking(OnlineVoiceModel.chosen(for: .google))),
                                      detail: "Google, online", told: told.isEmpty ? nil : told, warning: warning)
        }
    }
}
