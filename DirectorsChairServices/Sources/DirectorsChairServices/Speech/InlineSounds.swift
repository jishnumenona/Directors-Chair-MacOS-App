//
//  InlineSounds.swift
//  DirectorsChairServices
//
//  Google's Gemini 3.8 voice models (DC-0195), and the momentary sounds a
//  line can carry for them.
//
//  These models take a line in three parts: the words, as a transcript that
//  is read aloud exactly; how they are spoken, as a direction beside the
//  words; and momentary sounds (a sigh, a laugh, a pause) as English tags in
//  angle brackets inside the words. The older online model takes one
//  sentence, "Say in a … voice: …", and reads a tag aloud.
//  Guide: https://aistudio.google.com/docs/speech-generation
//

import Foundation
import DirectorsChairCore

/// The online voice models the server can be asked for by name.
public enum OnlineVoiceModel {
    public static let flash = "gemini-3.8-flash-tts"
    public static let flashLite = "gemini-3.8-flash-lite-tts"
    /// The model the server spoke with before these, and still does when a request names none.
    public static let preview = "gemini-2.5-flash-preview-tts"

    /// The models offered by name, best first.
    public static let named: [String] = [flash, flashLite]

    /// Whether a model takes the direction beside the words and reads
    /// inline sound tags: the Gemini 3.8 voice models.
    public static func readsInlineSounds(_ model: String?) -> Bool {
        guard let model = model?.lowercased() else { return false }
        return model.hasPrefix("gemini-3.8-") && model.hasSuffix("-tts")
    }

    public static func displayName(_ model: String) -> String {
        switch model {
        case flash: return "Gemini 3.8 Flash TTS"
        case flashLite: return "Gemini 3.8 Flash-Lite TTS"
        case preview: return "Gemini 2.5 Flash TTS"
        default: return model
        }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var learned: [String] = []

    /// Google's voice models as the server last listed them in its /health
    /// answer, its own first. Empty until it has been asked, and from a
    /// server that speaks with one fixed model.
    public static var onTheServer: [String] {
        lock.lock(); defer { lock.unlock() }
        return learned
    }

    /// Keeps what a /health answer said.
    public static func learn(_ speechModels: [String: [String]]) {
        lock.lock(); defer { lock.unlock() }
        learned = speechModels[AIProvider.google.rawValue] ?? []
    }

    /// The model that speaks for a choice: the one asked for, else the
    /// server's own as far as it is known.
    public static func speaking(_ chosen: String?) -> String {
        chosen ?? onTheServer.first ?? preview
    }

    /// Asks the server which of Google's voice models it has, at most once
    /// in ten minutes. nil when the server could not be reached.
    @discardableResult
    public static func refresh() async -> [String]? {
        guard let models = await SpeechModelsMemo.shared.models(baseURL: ServiceEnvironment.aiProxyURL, session: .shared) else { return nil }
        return models[AIProvider.google.rawValue] ?? []
    }

    /// The model chosen for dialogue spoken by Google, or nil when the
    /// choice is left to the server.
    public static func chosen(for provider: AIProvider, in defaults: UserDefaults = .standard) -> String? {
        guard provider == .google else { return nil }
        let stored = defaults.string(forKey: AIProviderSelection.modelKey(function: .speech, wireId: provider.rawValue)) ?? ""
        return stored.isEmpty ? nil : stored
    }

    /// Google's price for a second of audio from a model billed that way,
    /// in dollars: 25 audio tokens a second, at $9 a million for Flash and
    /// $6 for Flash-Lite through 31 Dec 2026, twice that from 1 Jan 2027.
    public static func dollars(perSecondOf model: String?, on day: Date = Date()) -> Double? {
        let through2026: Double
        switch model {
        case flash: through2026 = 9
        case flashLite: through2026 = 6
        default: return nil
        }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        let doubled = utc.component(.year, from: day) >= 2027
        return 25 * through2026 * (doubled ? 2 : 1) / 1_000_000
    }

    /// Roughly what speaking some characters of text costs with a model
    /// billed by the second: about ten characters a second.
    public static func estimate(characters: Int, model: String?, on day: Date = Date()) -> Double? {
        dollars(perSecondOf: model, on: day).map { $0 * Double(max(1, characters)) / 10 }
    }
}

/// Momentary sounds marked inside a line's words: "I'll come. <sigh> Tomorrow."
public enum InlineSounds {

    /// The sounds Google's guide lists. A tag is one of these in angle
    /// brackets, in English whatever the line's language.
    public static let known: [String] = [
        "short pause", "long pause", "sigh", "sighs", "laugh", "laughter", "chuckle", "chuckles", "giggle", "snicker",
        "cackle", "gasp", "breath", "heavy breath", "exhales", "pant", "cough", "throat-clearing", "sneeze", "yawn",
        "sob", "cry", "whimper", "groan", "moan", "grunt", "growl", "grr", "argh", "hiss", "snort", "tsk",
        "pff", "phew", "cheer", "shout", "scream", "shriek", "whispers", "whispering"
    ]

    private static let tagPattern = try! NSRegularExpression(pattern: "<([^<>]*)>")

    /// The tags in a marked text, in order, without their brackets.
    public static func sounds(in marked: String) -> [String] {
        let whole = NSRange(location: 0, length: marked.utf16.count)
        return tagPattern.matches(in: marked, range: whole).compactMap { match in
            Range(match.range(at: 1), in: marked).map { String(marked[$0]).trimmingCharacters(in: .whitespaces) }
        }
    }

    /// A marked text without its tags.
    public static func words(of marked: String) -> String {
        let whole = NSRange(location: 0, length: marked.utf16.count)
        return tagPattern.stringByReplacingMatches(in: marked, range: whole, withTemplate: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func letters(_ text: String) -> String { text.filter { !$0.isWhitespace } }

    /// Whether a marked text still holds exactly the words of the line.
    /// Spaces do not count: a tag may sit anywhere between the words.
    public static func holds(_ marked: String, theWordsOf text: String) -> Bool {
        letters(words(of: marked)) == letters(SoundDesk.plainText(text))
    }

    /// What is wrong with a marked text for a line, or nil when it can be used.
    public static func problem(with marked: String, for text: String) -> String? {
        let sounds = sounds(in: marked)
        guard !sounds.isEmpty else {
            return "There is no sound marked in it. Write a sound in angle brackets where it happens, such as <sigh> or <short pause>."
        }
        let unknown = sounds.filter { !known.contains($0.lowercased()) }
        if !unknown.isEmpty {
            let named = unknown.map { "<\($0)>" }.joined(separator: ", ")
            return "\(named) \(unknown.count == 1 ? "is" : "are") not a sound the voice model knows. A tag is a momentary sound: \(known.prefix(12).map { "<\($0)>" }.joined(separator: ", ")) and the like. How the whole line is spoken belongs in its direction."
        }
        if marked.contains("<") != marked.contains(">") || words(of: marked).contains(where: { "<>".contains($0) }) {
            return "A tag is not closed. Write each sound as <sigh>, with both brackets."
        }
        guard holds(marked, theWordsOf: text) else {
            return "The words are not the line's own words. Keep every word and mark of the line as it is written, and only add sounds in angle brackets."
        }
        return nil
    }

    /// The marked text of a line when it is still good for the line as it
    /// is written now, else nil: a line edited after it was marked is
    /// spoken as written.
    public static func current(_ marked: String?, for text: String) -> String? {
        guard let marked = marked?.trimmingCharacters(in: .whitespacesAndNewlines), !marked.isEmpty,
              problem(with: marked, for: text) == nil else { return nil }
        return marked
    }

    /// What a model is given to read: the marked text for a model that
    /// reads the tags, the line's own words for every other.
    public static func transcript(of text: String, marked: String?, model: String?) -> String {
        guard OnlineVoiceModel.readsInlineSounds(model), let marked = current(marked, for: text) else { return text }
        return marked
    }
}
