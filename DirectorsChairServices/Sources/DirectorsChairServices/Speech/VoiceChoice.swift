// DirectorsChairServices/Speech/VoiceChoice.swift
//
// DC-0165: a chosen voice for a character. The voice model on this Mac
// builds a voice from the character's description afresh on every line,
// so the same character can sound like several people (measured on a
// whole film: two lines by one character were barely more alike than two
// lines by different characters). Here a few voices are made from the
// description, the owner picks one, and from then on every line of that
// character copies the picked take.
//
// Nothing here touches the models: takes are made through whatever speaks
// on this Mac (`AIServiceClient.onDeviceSpeechEngine`), so tests script it.

import DirectorsChairCore
import Foundation
import os

public enum VoiceChoice {

    /// The folder of the project that is open, so that every line voiced
    /// anywhere in the app carries its character's chosen voice without
    /// each caller having to remember to pass it. The app sets this; in
    /// tests and tools there is none.
    public static func openProjectFolder() -> URL? { openFolder.withLock { $0 } }
    public static func setOpenProjectFolder(_ folder: URL?) { openFolder.withLock { $0 = folder } }
    private static let openFolder = OSAllocatedUnfairLock<URL?>(initialState: nil)

    /// Where a project keeps its chosen voices and the takes to choose from.
    public static let folder = "assets/audio/voices"

    public static func folder(of character: Character) -> String { "\(folder)/\(character.characterId)" }
    public static func candidatePath(_ number: Int, of character: Character) -> String { "\(folder(of: character))/candidate-\(number).wav" }
    public static func chosenPath(of character: Character) -> String { "\(folder(of: character))/voice.wav" }

    public struct Problem: LocalizedError, Equatable {
        public let message: String
        public init(_ message: String) { self.message = message }
        public var errorDescription: String? { message }
    }

    /// Where a character's voice stands.
    public enum State: Equatable, Sendable {
        /// No voice chosen: made from the description on every line.
        case described
        /// A voice is chosen and every line copies it.
        case chosen
        /// A voice is chosen, but the copying model is not downloaded, so lines are still made from the description.
        case chosenWithoutModel
        /// A voice was chosen but its file is gone.
        case fileMissing
    }

    public static func state(of character: Character, projectFolder: URL?, copies: Bool) -> State {
        guard let path = character.voiceReference, !path.isEmpty else { return .described }
        if let projectFolder, !FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent(path).path) { return .fileMissing }
        return copies ? .chosen : .chosenWithoutModel
    }

    /// Whether the description has changed since the voice was chosen
    /// (gender, age, tone and the rest of the Voice page).
    public static func descriptionChanged(for character: Character) -> Bool {
        guard character.voiceReference != nil, let then = character.voiceReferenceDescription, !then.isEmpty else { return false }
        return then != description(of: character)
    }

    /// The description a voice is made from: the Voice page, without any line's emotion.
    public static func description(of character: Character) -> String {
        LocalVoicePrompt.qwenInstruct(for: CharacterVoicePlan.request(for: character).copying(nil))
    }

    /// The reference a line of this character's is voiced from, when one is chosen and its file is there.
    public static func reference(for character: Character?, projectFolder: URL?) -> LocalVoiceReference? {
        guard let character, let projectFolder, let path = character.voiceReference, !path.isEmpty,
              let text = character.voiceReferenceText, !text.isEmpty else { return nil }
        let file = projectFolder.appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: file.path) ? LocalVoiceReference(file: file, text: text) : nil
    }

    /// Whether a line of this character's, voiced on this Mac now, would be
    /// copied from their chosen voice: one is chosen, its file is there,
    /// the copying model is downloaded, and the line is not in an Indian
    /// script (those go to the model that speaks them).
    public static func isCopied(_ character: Character?, text: String, projectFolder: URL?, copies: Bool) -> Bool {
        copies && LocalVoiceScript.indianLanguage(of: text) == nil
            && reference(for: character, projectFolder: projectFolder) != nil
    }

    // MARK: - The words a voice is heard in

    public static let standardLine = "This is my voice. Listen to how I sound, because I will sound like this in every scene of the film."

    /// The line the voices are heard in: one of the character's own lines
    /// of a comfortable length in a language the describing model speaks,
    /// else a standard sentence. Long enough to carry a voice, short
    /// enough to copy (the copying model reads fifteen seconds).
    public static func line(for character: Character, in project: Project) -> String {
        let own = project.sequences.flatMap(\.scenes).flatMap(\.dialogues)
            .filter { $0.character.caseInsensitiveCompare(character.name) == .orderedSame }
            .map { FilmClock.plainText($0.text).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { LocalVoiceScript.indianLanguage(of: $0) == nil }
        let comfortable = own.filter { (8...26).contains(FilmClock.words(in: $0)) }
        // The longest comfortable line says most about a voice.
        return comfortable.max { FilmClock.words(in: $0) < FilmClock.words(in: $1) } ?? standardLine
    }

    // MARK: - Making, choosing, letting go

    /// Makes a few voices from the character's description, each speaking
    /// `line`, and saves them as takes to choose from. Returns their paths
    /// in the project. Takes made before are replaced.
    public static func makeCandidates(for character: Character, line: String, count: Int = 3, projectFolder: URL,
                                      round: Int = 0, progress: (@Sendable (Int) async -> Void)? = nil,
                                      speak: (SpeechGenerationRequest) async throws -> Data = { try await AIServiceClient.onDeviceSpeechEngine.speak($0) })
        async throws -> [String] {
        let words = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { throw Problem("Give the words the voices should speak.") }
        guard LocalVoiceScript.indianLanguage(of: words) == nil else {
            throw Problem("A voice is chosen with a line in English or another language the describing model speaks. Lines in an Indian script are spoken by svara-TTS, which has one voice of each kind already.")
        }
        let directory = projectFolder.appendingPathComponent(folder(of: character), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // The words the takes speak are kept beside them: choosing one needs them.
        try words.write(to: directory.appendingPathComponent("candidates.txt"), atomically: true, encoding: .utf8)
        for old in candidates(for: character, projectFolder: projectFolder) {
            try? FileManager.default.removeItem(at: projectFolder.appendingPathComponent(old))
        }
        var made: [String] = []
        for number in 1...max(1, min(6, count)) {
            var request = CharacterVoicePlan.request(for: character, text: words)
            request.voiceReference = nil
            // A voice is built from a description by this model only.
            request.localVoiceModel = LocalVoiceCatalog.qwen.id
            // A different starting point for each: that is what makes them different voices.
            request.voiceSeed = LocalVoicePrompt.seed(for: request) &+ UInt64(round * 97 + number) &* 2_654_435_761
            await progress?(number)
            let sound = try await speak(request)
            let path = candidatePath(number, of: character)
            try sound.write(to: projectFolder.appendingPathComponent(path))
            made.append(path)
        }
        return made
    }

    /// The words the takes to choose from were made with, when that is on record.
    public static func spoken(in candidate: String, projectFolder: URL) -> String? {
        let note = projectFolder.appendingPathComponent(candidate).deletingLastPathComponent().appendingPathComponent("candidates.txt")
        let words = (try? String(contentsOf: note, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (words ?? "").isEmpty ? nil : words
    }

    /// Makes one of the takes the character's voice. The take is copied to
    /// the character's own file, so later takes to choose from do not replace it.
    public static func choose(_ candidate: String, line: String, for characterId: String, in project: inout Project, projectFolder: URL) throws {
        guard let index = project.characters.firstIndex(where: { $0.characterId == characterId }) else {
            throw Problem("There is no such character.")
        }
        try choose(candidate, line: line, for: &project.characters[index], projectFolder: projectFolder)
    }

    public static func choose(_ candidate: String, line: String, for character: inout Character, projectFolder: URL) throws {
        let source = projectFolder.appendingPathComponent(candidate)
        guard FileManager.default.fileExists(atPath: source.path) else { throw Problem("That take is not there any more. Make the voices again.") }
        let take = try LocalVoiceSound.read(source)
        let seconds = Double(take.samples.count) / Double(max(1, take.sampleRate))
        guard seconds <= LocalVoiceReference.longestSeconds else {
            throw Problem("That take is \(Int(seconds)) seconds long; a voice can be copied from at most \(Int(LocalVoiceReference.longestSeconds)). Use a shorter line.")
        }
        let target = projectFolder.appendingPathComponent(chosenPath(of: character))
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        if source.standardizedFileURL != target.standardizedFileURL {
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: source, to: target)
        }
        character.voiceReference = chosenPath(of: character)
        character.voiceReferenceText = line.trimmingCharacters(in: .whitespacesAndNewlines)
        character.voiceReferenceDescription = description(of: character)
    }

    /// The takes to choose from that are in the project now, in order.
    public static func candidates(for character: Character, projectFolder: URL) -> [String] {
        (1...6).map { candidatePath($0, of: character) }
            .filter { FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent($0).path) }
    }

    public static func letGo(of character: inout Character) {
        character.voiceReference = nil
        character.voiceReferenceText = nil
        character.voiceReferenceDescription = nil
    }

    /// Goes back to a voice made from the description on every line. The chosen take's file is left on disk.
    public static func letGo(of characterId: String, in project: inout Project) throws {
        guard let index = project.characters.firstIndex(where: { $0.characterId == characterId }) else {
            throw Problem("There is no such character.")
        }
        letGo(of: &project.characters[index])
    }
}
