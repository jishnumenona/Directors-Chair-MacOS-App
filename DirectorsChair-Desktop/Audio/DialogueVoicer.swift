//
//  DialogueVoicer.swift
//  DirectorsChair-Desktop
//
//  The ONE place that turns a dialogue line into a speech request and a
//  saved take (DC-0081). Before this the Timeline's per-line button and the
//  assistant's generate_dialogue_audio each carried their own copy of the
//  casting rule; the Playback "voice all dialogue" batch is the third
//  caller, so the rule lives here and all three read it.
//

import Foundation
import DirectorsChairCore
import DirectorsChairServices

enum DialogueVoicer {

    /// The provider call, injectable so tests never touch the network.
    typealias Generate = @Sendable (SpeechGenerationRequest) async throws -> Data

    /// Where takes live, relative to the project folder.
    static let audioDirectory = "assets/audio/dialogues"

    /// Gateway parity (services/cost.py): $0.30 per 1k characters, or by
    /// the second of audio when Google's model chosen for dialogue is
    /// billed that way (DC-0195).
    static func estimate(characters: Int) -> Double {
        let provider = AIProviderSelection.shared.provider(for: .speech)
        return OnlineVoiceModel.estimate(characters: characters, model: OnlineVoiceModel.chosen(for: provider))
            ?? 0.30 * Double(max(1, characters)) / 1000.0
    }

    /// The spoken text: script HTML stripped, whitespace trimmed.
    static func plainText(_ text: String) -> String { SoundDesk.plainText(text) }

    /// The character record a line belongs to, by name (case-insensitive).
    static func character(named name: String, in project: Project) -> Character? {
        project.characters.first { $0.name.lowercased() == name.lowercased() }
    }

    /// Gives every character without a voice one of their own, by gender
    /// and age (owner 2026-12-26), and keeps it on the character: it shows
    /// in the Voice tab and every later take uses the same voice. Called
    /// before lines are voiced.
    @MainActor
    static func castVoices(in pvm: ProjectViewModel) {
        guard pvm.project.characters.contains(where: { !VoiceCasting.isCast($0) }) else { return }
        VoiceCasting.fill(&pvm.project.characters)
    }

    /// Where "direct each line from its scene before voicing" is stored. On unless turned off.
    static let directFirstKey = "pref.voice.directFromScene"

    static var directsFirst: Bool {
        UserDefaults.standard.object(forKey: directFirstKey) == nil ? true : UserDefaults.standard.bool(forKey: directFirstKey)
    }

    /// The rule every voicing path follows (owner 2026-12-26): a line is
    /// voiced with its emotion, and a line that has none gets one written
    /// from its scene first. Lines that already have a direction are left
    /// alone and cost nothing; with the setting off nothing is written and
    /// the line is voiced from its tags. A failure never stops the voicing.
    @MainActor
    @discardableResult
    static func directIfNeeded(_ lines: Set<String>, in pvm: ProjectViewModel,
                               write: @escaping DialogueDeliveryRunner.Write = DialogueDeliveryRunner.live)
        async -> DialogueDeliveryRunner.Outcome? {
        guard directsFirst, !lines.isEmpty else { return nil }
        let provider = DialogueDeliveryDirector.provider(chosen: AIProviderSelection.shared.provider(for: .text))
        return await DialogueDeliveryRunner.direct(lines: lines, in: pvm, provider: provider, write: write)
    }

    /// Voice casting: the character's cast voice, else the gender default.
    static func voiceName(for character: Character?) -> String {
        if let character, VoiceCasting.isCast(character), let voice = character.voice { return voice }
        return character?.gender.lowercased() == "female" ? "Kore" : "Charon"
    }

    /// The spoken direction: the character's voice style, then how this
    /// line is delivered. A delivery direction written for the line
    /// (DC-0146) stands in for its bare tags, which it was written from.
    static func emotion(for character: Character?, tags: [String], delivery: String? = nil) -> String? {
        var parts: [String] = []
        if let style = character?.voiceStyle, !style.isEmpty { parts.append(style) }
        let direction = delivery?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if direction.isEmpty {
            parts.append(contentsOf: tags.filter(isSpokenDirection))
        } else {
            parts.append(direction)
        }
        return parts.isEmpty ? nil : "Say \(parts.joined(separator: ", "))"
    }

    /// Screenplay marks that say where a voice comes from or where a pause
    /// falls, not how the line sounds: they are not sent to the voice.
    static func isSpokenDirection(_ tag: String) -> Bool {
        let mark = tag.lowercased().filter { $0.isLetter }
        return !["os", "vo", "oc", "contd", "cont", "continued", "beat", "offscreen", "voiceover", "pause", "intophone", "onphone"]
            .contains(mark)
    }

    /// The request for one line. `text` is already plain. `marked` is the
    /// line's words with momentary sounds marked in them (DC-0195): it is
    /// what is spoken only by a model that reads such marks.
    static func request(text: String, characterName: String, tags: [String], delivery: String? = nil,
                        marked: String? = nil, character: Character?, provider: AIProvider) -> SpeechGenerationRequest {
        SpeechGenerationRequest.line(text: text, characterName: characterName, character: character, tags: tags,
                                     delivery: delivery, marked: marked, provider: provider)
    }

    /// The take's path as stored on `Dialogue.audioFilePath`.
    static func relativePath(for uuid: String) -> String {
        "\(audioDirectory)/\(uuid).wav"
    }

    /// The takes folder next to the project file (created on demand).
    static func directory(besides projectFile: URL) throws -> URL {
        let directory = projectFile.deletingLastPathComponent()
            .appendingPathComponent(audioDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
