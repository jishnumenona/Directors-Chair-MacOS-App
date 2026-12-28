// DirectorsChairServices/AI/DialogueDeliveryDirector.swift
//
// DC-0146: how each dialogue line should be spoken, written from the
// scene it sits in. The text model reads the scene — place, time, what
// happens, every line in order, each speaker's voice — and returns one
// short direction per line. The voice service is then given that
// direction with the line, so a take carries the emotion of the moment
// and not only the character's fixed style.
//
// Pure: builds the request and reads the answer. The caller makes the call.

import DirectorsChairCore
import Foundation

public enum DialogueDeliveryDirector {

    /// Bump when the wording changes in a way that should be re-judged.
    public static let version = 3

    public static let systemPrompt = """
    You are a dialogue director preparing voice actors for a film scene. For each numbered \
    dialogue line you write ONE delivery direction: how the line is spoken at that moment in \
    the scene.

    Rules:
    - Base each direction on the scene: where it is, what has just happened, what the speaker \
    wants, who they are speaking to, and how the feeling moves from line to line.
    - Describe the voice only: emotion and its intensity, volume, pace, pitch, breath, pauses, \
    where the stress falls. No camera, no movement, no facial expression.
    - Keep the character's own voice: a calm character stays recognisably calm under stress.
    - Tags on a line are the writer's intention. Honour them.
    - 6 to 20 words per direction, lower case, no full stop, no quotation marks, never repeat \
    the line's words.
    - Write every direction in English, whatever language the lines are in.
    - Do not make every line intense. Most lines in a scene are quiet; save extremes for the \
    moments that earn them.

    - Every line gets its own direction, written for that line alone. Two lines never share \
    the same wording.

    Answer with a JSON object only, one key per line label, in this shape:
    {"L1": "<how L1 is spoken>", "L2": "<how L2 is spoken>"}
    """

    /// One spoken line as the model is shown it.
    public struct Line: Equatable, Sendable {
        public let label: String
        public let uuid: String
    }

    /// The scene laid out for the model, and which label stands for which line.
    public struct Brief: Equatable, Sendable {
        public let prompt: String
        public let lines: [Line]
    }

    /// What the project knows beyond the scene itself.
    public struct Context: Equatable, Sendable {
        public var projectName: String
        public var genre: String
        /// The film in two or three sentences.
        public var logline: String
        public var languages: [String]
        /// The scene before this one, as "name: what happened".
        public var before: String

        public init(projectName: String = "", genre: String = "", logline: String = "",
                    languages: [String] = [], before: String = "") {
            self.projectName = projectName
            self.genre = genre
            self.logline = logline
            self.languages = languages
            self.before = before
        }

        /// Everything the project holds for a scene: its name, genre,
        /// logline, languages and the scene that comes before.
        public init(project: Project, sceneUUID: String) {
            let scenes = project.sequences.flatMap(\.scenes)
            var before = ""
            if let at = scenes.firstIndex(where: { $0.uuid == sceneUUID }), at > 0 {
                let earlier = scenes[at - 1]
                let about = earlier.sceneOverviewSummary.flatMap { $0.isEmpty ? nil : $0 } ?? earlier.description
                let text = DialogueDeliveryDirector.plain(about)
                if !text.isEmpty { before = "\(earlier.name): \(String(text.prefix(400)))" }
            }
            self.init(projectName: project.name, genre: project.genre,
                      logline: DialogueDeliveryDirector.plain(project.overviewLogline),
                      languages: project.languages, before: before)
        }
    }

    /// The scene as text. Returns nil when the scene has no spoken line.
    /// `only` limits which lines are asked for (the rest still appear as
    /// context); nil = every line.
    public static func brief(scene: DirectorsChairCore.Scene, characters: [Character], projectName: String = "",
                             genre: String = "", only: Set<String>? = nil) -> Brief? {
        brief(scene: scene, characters: characters, context: Context(projectName: projectName, genre: genre), only: only)
    }

    public static func brief(scene: DirectorsChairCore.Scene, characters: [Character], context: Context,
                             only: Set<String>? = nil) -> Brief? {
        let projectName = context.projectName, genre = context.genre
        var items: [(order: Int, rank: Int, text: String, line: Line?)] = []
        var lines: [Line] = []
        let spoken = scene.dialogues.enumerated()
            .sorted { ($0.element.chronologyNumber, $0.offset) < ($1.element.chronologyNumber, $1.offset) }
            .map(\.element)
        for dialogue in spoken {
            let text = plain(dialogue.text)
            guard !text.isEmpty else { continue }
            let asked = only.map { $0.contains(dialogue.uuid) } ?? true
            var row = ""
            var line: Line?
            if asked {
                let label = "L\(lines.count + 1)"
                line = Line(label: label, uuid: dialogue.uuid)
                lines.append(line!)
                row = "[\(label)] "
            }
            row += "\(dialogue.character.uppercased()): \(text)"
            if !dialogue.tags.isEmpty { row += "  (tags: \(dialogue.tags.joined(separator: ", ")))" }
            items.append((dialogue.chronologyNumber, 1, row, line))
        }
        guard !lines.isEmpty else { return nil }
        for action in scene.actions {
            let text = plain(action.description)
            if !text.isEmpty { items.append((action.chronologyNumber, 0, "(action) \(text)", nil)) }
        }
        for narration in scene.narrations {
            let text = plain(narration.text)
            if !text.isEmpty { items.append((narration.chronologyNumber, 0, "(narration) \(text)", nil)) }
        }

        var parts: [String] = []
        var header: [String] = []
        if !projectName.isEmpty { header.append("Film: \(projectName)") }
        if !genre.isEmpty { header.append("Genre: \(genre)") }
        if !context.logline.isEmpty { header.append("Story: \(context.logline)") }
        if !context.languages.isEmpty { header.append("Dialogue language: \(context.languages.joined(separator: ", "))") }
        if !context.before.isEmpty { header.append("Just before this scene — \(context.before)") }
        header.append("Scene: \(scene.name)")
        if let place = scene.location, !place.isEmpty { header.append("Place: \(place)") }
        if let time = scene.timeOfDay, !time.isEmpty { header.append("Time: \(time)") }
        if let weather = scene.weather, !weather.isEmpty { header.append("Weather: \(weather)") }
        parts.append(header.joined(separator: "\n"))
        let about = plain(scene.description)
        if !about.isEmpty { parts.append("What happens: \(about)") }
        if let summary = scene.sceneOverviewSummary, !summary.isEmpty, summary != about {
            parts.append("Summary: \(summary)")
        }
        let notes = plain(scene.notes)
        if !notes.isEmpty { parts.append("Director's notes: \(String(notes.prefix(400)))") }
        if let feelings = scene.sceneEmotionalAnalysis, !feelings.isEmpty {
            let strongest = feelings.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(4).map(\.key)
            parts.append("Feeling of the scene: \(strongest.joined(separator: ", "))")
        }

        let speakers = Set(spoken.map { $0.character.lowercased() })
        let voices = characters.filter { speakers.contains($0.name.lowercased()) }.compactMap { voiceLine(for: $0) }
        if !voices.isEmpty { parts.append("The speakers:\n" + voices.joined(separator: "\n")) }

        let script = items.sorted { ($0.order, $0.rank) < ($1.order, $1.rank) }.map(\.text)
        parts.append("The scene, in order:\n" + script.joined(separator: "\n"))
        parts.append("Write a delivery direction for each of: \(lines.map(\.label).joined(separator: ", ")).")
        return Brief(prompt: parts.joined(separator: "\n\n"), lines: lines)
    }

    /// The request for a brief. The answer is short: about 40 tokens a line.
    /// The text service that writes the directions (owner 2026-12-26). The
    /// model on this Mac gives every line the same sentence, so when it is
    /// the chosen text service the first cloud one stands in for this job.
    public static func provider(chosen: AIProvider) -> AIProvider {
        guard chosen == .onDevice else { return chosen }
        let cloud = AIProviderCatalog.options(for: .text).first { !$0.runsOnThisMac }
        return cloud.flatMap { AIProvider(rawValue: $0.wireId) } ?? .google
    }

    public static func request(for brief: Brief, provider: AIProvider) -> TextGenerationRequest {
        TextGenerationRequest(prompt: brief.prompt, provider: provider,
                              maxTokens: min(4096, 300 + brief.lines.count * 60),
                              temperature: 0.6, systemPrompt: systemPrompt)
    }

    /// The directions in the model's answer, by dialogue uuid. Lines the
    /// model left out, or answered with nothing usable, are absent.
    public static func directions(in answer: String, for brief: Brief) -> [String: String] {
        guard let start = answer.firstIndex(of: "{"), let end = answer.lastIndex(of: "}"), start < end,
              let object = try? JSONSerialization.jsonObject(with: Data(answer[start...end].utf8)) as? [String: Any]
        else { return [:] }
        var found: [String: String] = [:]
        for line in brief.lines {
            guard let raw = object[line.label] as? String else { continue }
            let direction = tidy(raw)
            if !direction.isEmpty, !direction.contains("<") { found[line.uuid] = direction }
        }
        // A model that hands the same sentence to three or more lines has
        // not read the scene. Those lines go without, and are voiced from
        // their tags.
        let uses = Dictionary(grouping: found.values, by: { $0.lowercased() }).mapValues(\.count)
        return found.filter { (uses[$0.value.lowercased()] ?? 0) < 3 }
    }

    /// One line, no wrapping quotes or closing full stop, at most 200 characters.
    static func tidy(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix(".") { text.removeLast() }
        // Quotes that wrap the whole direction go; a quoted word at either end stays.
        for (open, close) in [("\"", "\""), ("“", "”"), ("'", "'")] {
            if text.count > 1, text.hasPrefix(open), text.hasSuffix(close),
               !text.dropFirst().dropLast().contains(where: { String($0) == open || String($0) == close }) {
                text = String(text.dropFirst().dropLast())
            }
        }
        while text.hasSuffix(".") { text.removeLast() }
        if text.count > 200 { text = String(text.prefix(200)).trimmingCharacters(in: .whitespaces) }
        return text
    }

    static func voiceLine(for character: Character) -> String? {
        var traits: [String] = []
        if !character.gender.isEmpty { traits.append(character.gender.lowercased()) }
        for value in [character.voiceAge, character.voiceTone, character.voicePersonality,
                      character.voicePace.map { "\($0) pace" }, character.voiceAccent.map { "\($0) accent" },
                      character.voiceStyle] {
            if let value, !value.isEmpty { traits.append(value) }
        }
        // Who the person is: role, age, the strongest traits, what is written about them.
        var who: [String] = []
        if !character.role.isEmpty { who.append(character.role) }
        if character.age > 0 { who.append("\(character.age) years old") }
        let strong = character.traits.filter { $0.value >= 75 }
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(4).map { $0.key.lowercased() }
        if !strong.isEmpty { who.append("strongly \(strong.joined(separator: ", "))") }
        let about = plain(character.about)
        if !about.isEmpty { who.append(String(about.prefix(300))) }
        guard !traits.isEmpty || !who.isEmpty else { return nil }
        if VoiceCasting.isCast(character), let voice = character.voice {
            let name = VoiceCasting.catalogName(voice)
            traits.append("voice \(name)" + (VoiceCasting.character[name].map { " (\($0.lowercased()))" } ?? ""))
        }
        var line = "- \(character.name): \(traits.joined(separator: ", "))"
        if !who.isEmpty { line += (traits.isEmpty ? "" : ". ") + who.joined(separator: ". ") }
        return line
    }

    /// Script text without its HTML.
    static func plain(_ text: String) -> String {
        var result = text
        if result.contains("<"), let regex = try? NSRegularExpression(pattern: "<[^>]+>") {
            result = regex.stringByReplacingMatches(in: result, range: NSRange(location: 0, length: result.utf16.count),
                                                    withTemplate: " ")
        }
        return result.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }
}
