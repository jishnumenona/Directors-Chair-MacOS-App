// DirectorsChairServices/AI/VoiceCasting.swift
//
// DC-0147 (owner 2026-12-26): a character with no cast voice no longer
// shares one of two defaults with everyone of the same gender. Each gets a
// voice of their own, chosen by gender and age, that no other character in
// the project holds while one is still free. Pure, so the rule is pinned
// by tests; the app writes the choice onto the character so it shows in
// the Voice tab and stays the same from then on.

import DirectorsChairCore
import Foundation

public enum VoiceCasting {

    public enum AgeBand: Sendable { case young, middle, older }

    // Best first for each age. Every list holds the whole pool, so a later
    // character still gets a voice of their own once the best are taken.
    // Gacrux and Sadachbia are left out: sources disagree on whether each
    // sounds male or female.
    static let female: [AgeBand: [String]] = [
        .young: ["Leda", "Zephyr", "Autonoe", "Laomedeia", "Aoede", "Callirrhoe", "Erinome", "Despina",
                 "Pulcherrima", "Achernar", "Kore", "Vindemiatrix", "Sulafat"],
        .middle: ["Kore", "Erinome", "Despina", "Callirrhoe", "Pulcherrima", "Aoede", "Sulafat", "Achernar",
                  "Autonoe", "Vindemiatrix", "Zephyr", "Laomedeia", "Leda"],
        .older: ["Sulafat", "Vindemiatrix", "Achernar", "Kore", "Despina", "Erinome", "Callirrhoe",
                 "Pulcherrima", "Aoede", "Autonoe", "Zephyr", "Laomedeia", "Leda"],
    ]
    static let male: [AgeBand: [String]] = [
        .young: ["Puck", "Fenrir", "Achird", "Zubenelgenubi", "Umbriel", "Iapetus", "Algieba", "Enceladus",
                 "Schedar", "Orus", "Charon", "Alnilam", "Rasalgethi", "Sadaltager", "Algenib"],
        .middle: ["Charon", "Orus", "Iapetus", "Algieba", "Schedar", "Alnilam", "Umbriel", "Rasalgethi",
                  "Enceladus", "Achird", "Sadaltager", "Zubenelgenubi", "Fenrir", "Algenib", "Puck"],
        .older: ["Algenib", "Charon", "Sadaltager", "Rasalgethi", "Orus", "Alnilam", "Enceladus", "Schedar",
                 "Iapetus", "Algieba", "Umbriel", "Achird", "Zubenelgenubi", "Fenrir", "Puck"],
    ]

    /// Every voice the voice service offers, for a picker: women's voices,
    /// then men's, then the two whose gender sources disagree on.
    public static let femaleVoices: [String] = (female[.middle] ?? []).sorted()
    public static let maleVoices: [String] = (male[.middle] ?? []).sorted()
    public static let otherVoices: [String] = ["Gacrux", "Sadachbia"]

    /// How each voice sounds, in a word, as the voice service describes it.
    public static let character: [String: String] = [
        "Zephyr": "Bright", "Kore": "Firm", "Leda": "Youthful", "Aoede": "Breezy", "Callirrhoe": "Easy-going",
        "Autonoe": "Bright", "Despina": "Smooth", "Erinome": "Clear", "Laomedeia": "Upbeat", "Achernar": "Soft",
        "Pulcherrima": "Forward", "Vindemiatrix": "Gentle", "Sulafat": "Warm",
        "Puck": "Upbeat", "Charon": "Informative", "Fenrir": "Excitable", "Orus": "Firm", "Enceladus": "Breathy",
        "Iapetus": "Clear", "Umbriel": "Easy-going", "Algieba": "Smooth", "Algenib": "Gravelly",
        "Rasalgethi": "Informative", "Alnilam": "Firm", "Schedar": "Even", "Achird": "Friendly",
        "Zubenelgenubi": "Casual", "Sadaltager": "Knowledgeable", "Gacrux": "Mature", "Sadachbia": "Lively",
    ]

    /// "Kore · Firm".
    public static func label(_ voice: String) -> String {
        character[voice].map { "\(voice) · \($0)" } ?? voice
    }

    /// The catalog's spelling of a stored voice name ("kore" → "Kore"), or
    /// the name as stored when the catalog does not have it.
    public static func catalogName(_ voice: String) -> String {
        let wanted = voice.trimmingCharacters(in: .whitespaces)
        return (femaleVoices + maleVoices + otherVoices)
            .first { $0.caseInsensitiveCompare(wanted) == .orderedSame } ?? wanted
    }

    public static func isCast(_ character: Character) -> Bool {
        !(character.voice ?? "").trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The voice-age field when it says something, otherwise the age.
    public static func ageBand(of character: Character) -> AgeBand {
        let said = (character.voiceAge ?? "").lowercased()
        if said.contains("middle") { return .middle }
        if ["young", "child", "teen", "kid"].contains(where: said.contains) { return .young }
        if ["elder", "old", "senior", "aged"].contains(where: said.contains) { return .older }
        if character.age > 0, character.age < 26 { return .young }
        if character.age >= 55 { return .older }
        return .middle
    }

    /// The voices that suit a character, best first. Anyone not marked
    /// female gets the male list, as the old default did.
    public static func candidates(for character: Character) -> [String] {
        let pool = character.gender.lowercased() == "female" ? female : male
        return pool[ageBand(of: character)] ?? []
    }

    /// A voice for every character without one, by character id, in the
    /// project's order. A voice held by a cast character is avoided; when
    /// every suitable voice is taken, the least used is shared.
    public static func assignments(for characters: [Character]) -> [String: String] {
        var uses: [String: Int] = [:]
        for character in characters where isCast(character) {
            uses[(character.voice ?? "").trimmingCharacters(in: .whitespaces).lowercased(), default: 0] += 1
        }
        var chosen: [String: String] = [:]
        for character in characters where !isCast(character) {
            let options = candidates(for: character)
            // min(by:) keeps the first of equals, so the best-suited wins a tie.
            guard let pick = options.min(by: { uses[$0.lowercased(), default: 0] < uses[$1.lowercased(), default: 0] })
            else { continue }
            uses[pick.lowercased(), default: 0] += 1
            chosen[character.characterId] = pick
        }
        return chosen
    }

    /// Gives every uncast character their voice. Returns how many changed.
    @discardableResult
    public static func fill(_ characters: inout [Character]) -> Int {
        let chosen = assignments(for: characters)
        for index in characters.indices {
            if let voice = chosen[characters[index].characterId] { characters[index].voice = voice }
        }
        return chosen.count
    }
}
