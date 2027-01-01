// DirectorsChairServices/Sound/SoundDesk.swift
//
// DC-0148: everything the Sound section and the sound tools know about a
// project, in one pure place — what there is to hear (lines, voices,
// music, sound notes), what is still missing, the changes either of them
// can make, and the lists a sound team is handed. The section's tabs and
// the MCP tools both call this, so a number or a rule cannot differ
// between the screen and an agent.

import DirectorsChairCore
import Foundation

public enum SoundDesk {

    public struct Problem: Error, Equatable, LocalizedError {
        public let message: String
        public init(_ message: String) { self.message = message }
        public var errorDescription: String? { message }
    }

    // MARK: - Text

    /// The spoken text of a line: script markup stripped, whitespace trimmed.
    public static func plainText(_ text: String) -> String {
        var result = text
        if result.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<"),
           let regex = try? NSRegularExpression(pattern: "<[^>]+>", options: .caseInsensitive) {
            let range = NSRange(location: 0, length: result.utf16.count)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "3:07" or "1:02:45".
    public static func clock(_ seconds: Double) -> String {
        let total = Int(max(0, seconds).rounded())
        let (hours, minutes, rest) = (total / 3600, (total % 3600) / 60, total % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest)
                         : String(format: "%d:%02d", minutes, rest)
    }

    // MARK: - Lines

    public struct Line: Identifiable, Equatable, Sendable {
        public var id: String { uuid }
        public var uuid: String
        public var sceneUUID: String
        public var sceneName: String
        public var character: String
        /// Plain spoken text.
        public var text: String
        public var tags: [String]
        public var delivery: String
        /// Project-relative path of the voice take, "" when there is none.
        public var take: String
        /// The line's words with momentary sounds marked in them (DC-0195),
        /// "" when there are none or the line was edited since.
        public var marked: String = ""

        public init(uuid: String, sceneUUID: String, sceneName: String, character: String, text: String,
                    tags: [String], delivery: String, take: String) {
            self.uuid = uuid
            self.sceneUUID = sceneUUID
            self.sceneName = sceneName
            self.character = character
            self.text = text
            self.tags = tags
            self.delivery = delivery
            self.take = take
        }

        public var hasTake: Bool { !take.isEmpty }
        public var hasDirection: Bool { !delivery.isEmpty }
        /// The emotion to show on the line wherever it is drawn: how it is
        /// spoken, else its tags, else nothing.
        public var emotion: String {
            let spoken = delivery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !spoken.isEmpty { return spoken }
            return tags.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ", ")
        }
    }

    public enum LineFilter: String, CaseIterable, Sendable {
        case all, unvoiced, voiced, undirected
        public var title: String {
            switch self {
            case .all: return "All lines"
            case .unvoiced: return "No voice take"
            case .voiced: return "Voiced"
            case .undirected: return "No direction"
            }
        }
    }

    /// Every line with something to say, in story order.
    public static func lines(in project: Project, scene: String? = nil, character: String? = nil,
                             filter: LineFilter = .all) -> [Line] {
        var found: [Line] = []
        for item in project.sequences.flatMap(\.scenes) where scene == nil || matches(item, scene ?? "") {
            let ordered = item.dialogues.enumerated()
                .sorted { ($0.element.chronologyNumber, $0.offset) < ($1.element.chronologyNumber, $1.offset) }
                .map(\.element)
            for dialogue in ordered {
                let text = plainText(dialogue.text)
                guard !text.isEmpty else { continue }
                if let character, dialogue.character.caseInsensitiveCompare(character) != .orderedSame { continue }
                var line = Line(uuid: dialogue.uuid, sceneUUID: item.uuid, sceneName: item.name,
                                character: dialogue.character, text: text, tags: dialogue.tags,
                                delivery: (dialogue.delivery ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                                take: dialogue.audioFilePath ?? "")
                line.marked = InlineSounds.current(dialogue.markedText, for: text) ?? ""
                switch filter {
                case .all: found.append(line)
                case .unvoiced: if !line.hasTake { found.append(line) }
                case .voiced: if line.hasTake { found.append(line) }
                case .undirected: if !line.hasDirection { found.append(line) }
                }
            }
        }
        return found
    }

    /// A scene is named by its uuid or its name (case-insensitive).
    static func matches(_ scene: Scene, _ wanted: String) -> Bool {
        scene.uuid == wanted || scene.name.caseInsensitiveCompare(wanted) == .orderedSame
    }

    public static func scene(_ wanted: String, in project: Project) -> Scene? {
        project.sequences.flatMap(\.scenes).first { matches($0, wanted) }
    }

    // MARK: - Overview

    public struct SceneSound: Identifiable, Equatable, Sendable {
        public var id: String
        public var name: String
        public var sequence: String
        public var lines = 0
        public var voiced = 0
        public var directed = 0
        public var soundNotes = 0
        public var soundNotesWithFile = 0
        public var musicCues = 0
    }

    /// One thing still to do, most useful first.
    public struct Gap: Identifiable, Equatable, Sendable {
        public enum Kind: String, Sendable { case cast, direct, voice, attach, music }
        public var kind: Kind
        public var count: Int
        public var text: String
        public var id: String { kind.rawValue }
    }

    public struct Overview: Equatable, Sendable {
        public var lines = 0
        public var voiced = 0
        public var directed = 0
        public var characters = 0
        public var speakingCharacters = 0
        public var charactersWithVoice = 0
        public var musicTracks = 0
        public var musicSeconds: Double = 0
        public var soundNotes = 0
        public var soundNotesWithFile = 0
        public var musicCues = 0
        public var scenes: [SceneSound] = []

        public var charactersWithoutVoice: Int { characters - charactersWithVoice }

        public var gaps: [Gap] {
            var found: [Gap] = []
            func people(_ count: Int) -> String { count == 1 ? "1 character has" : "\(count) characters have" }
            func lines(_ count: Int) -> String { count == 1 ? "1 line has" : "\(count) lines have" }
            if charactersWithoutVoice > 0 {
                found.append(Gap(kind: .cast, count: charactersWithoutVoice, text: "\(people(charactersWithoutVoice)) no voice"))
            }
            if self.lines - directed > 0 {
                found.append(Gap(kind: .direct, count: self.lines - directed, text: "\(lines(self.lines - directed)) no delivery direction"))
            }
            if self.lines - voiced > 0 {
                found.append(Gap(kind: .voice, count: self.lines - voiced, text: "\(lines(self.lines - voiced)) no voice take"))
            }
            let silent = soundNotes - soundNotesWithFile
            if silent > 0 {
                found.append(Gap(kind: .attach, count: silent,
                                 text: silent == 1 ? "1 sound note has no sound file" : "\(silent) sound notes have no sound file"))
            }
            if musicCues > 0, musicTracks == 0 {
                found.append(Gap(kind: .music, count: musicCues,
                                 text: musicCues == 1 ? "1 music cue is written and the project has no music"
                                                      : "\(musicCues) music cues are written and the project has no music"))
            }
            return found
        }
    }

    public static func overview(of project: Project) -> Overview {
        var result = Overview()
        var speakers: Set<String> = []
        for sequence in project.sequences {
            for scene in sequence.scenes {
                var row = SceneSound(id: scene.uuid, name: scene.name, sequence: sequence.name)
                for dialogue in scene.dialogues where !plainText(dialogue.text).isEmpty {
                    row.lines += 1
                    speakers.insert(dialogue.character.lowercased())
                    if !(dialogue.audioFilePath ?? "").isEmpty { row.voiced += 1 }
                    if !(dialogue.delivery ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { row.directed += 1 }
                }
                row.soundNotes = scene.soundNotes.count
                row.soundNotesWithFile = scene.soundNotes.filter { !($0.audioFilePath ?? "").isEmpty }.count
                row.musicCues = scene.soundNotes.filter { $0.soundType.lowercased() == "music" }.count
                result.lines += row.lines
                result.voiced += row.voiced
                result.directed += row.directed
                result.soundNotes += row.soundNotes
                result.soundNotesWithFile += row.soundNotesWithFile
                result.musicCues += row.musicCues
                result.scenes.append(row)
            }
        }
        result.characters = project.characters.count
        result.speakingCharacters = project.characters.filter { speakers.contains($0.name.lowercased()) }.count
        result.charactersWithVoice = project.characters.filter(VoiceCasting.isCast).count
        result.musicTracks = project.soundtracks.count
        result.musicSeconds = project.soundtracks.reduce(0) { $0 + $1.duration }
        return result
    }

    /// How many lines each character speaks, by lowercased name.
    public static func lineCounts(in project: Project) -> [String: Int] {
        var counts: [String: Int] = [:]
        for line in lines(in: project) { counts[line.character.lowercased(), default: 0] += 1 }
        return counts
    }

    // MARK: - Voices

    /// The changes one call can make to a character's voice. nil = leave.
    public struct VoiceChange: Equatable, Sendable {
        public var voice: String?
        public var style: String?
        public var tone: String?
        public var personality: String?
        public var pace: String?
        public var accent: String?
        public var age: String?
        /// "male", "female", "neutral" or "other": who is heard speaking.
        public var gender: String?
        /// The character's age in years.
        public var years: Int?
        public init(voice: String? = nil, style: String? = nil, tone: String? = nil, personality: String? = nil,
                    pace: String? = nil, accent: String? = nil, age: String? = nil, gender: String? = nil, years: Int? = nil) {
            self.voice = voice; self.style = style; self.tone = tone; self.personality = personality
            self.pace = pace; self.accent = accent; self.age = age; self.gender = gender; self.years = years
        }
    }

    /// A character by id or name (case-insensitive).
    public static func characterIndex(_ wanted: String, in project: Project) -> Int? {
        project.characters.firstIndex { $0.characterId == wanted }
            ?? project.characters.firstIndex { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }
    }

    /// An empty string clears a field.
    public static func setVoice(_ change: VoiceChange, of character: String, in project: inout Project) throws {
        guard let index = characterIndex(character, in: project) else {
            throw Problem("There is no character called “\(character)”.")
        }
        func value(_ text: String) -> String? {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let voice = change.voice { project.characters[index].voice = value(voice).map(VoiceCasting.catalogName) }
        if let style = change.style { project.characters[index].voiceStyle = value(style) }
        if let tone = change.tone { project.characters[index].voiceTone = value(tone) }
        if let personality = change.personality { project.characters[index].voicePersonality = value(personality) }
        if let pace = change.pace { project.characters[index].voicePace = value(pace) }
        if let accent = change.accent { project.characters[index].voiceAccent = value(accent) }
        if let age = change.age { project.characters[index].voiceAge = value(age) }
        if let gender = change.gender {
            let wanted = gender.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let known = ["male": "male", "man": "male", "female": "female", "woman": "female", "neutral": "neutral", "": "neutral", "other": "other"]
            guard let stored = known[wanted] else { throw Problem("A gender is male, female, neutral or other, not “\(gender)”.") }
            project.characters[index].gender = stored
        }
        if let years = change.years {
            guard (0...150).contains(years) else { throw Problem("An age is between 0 and 150 years, not \(years).") }
            project.characters[index].age = years
        }
    }

    // MARK: - Line directions

    static func locate(line uuid: String, in project: Project) -> (sequence: Int, scene: Int, dialogue: Int)? {
        for (s, sequence) in project.sequences.enumerated() {
            for (c, scene) in sequence.scenes.enumerated() {
                if let d = scene.dialogues.firstIndex(where: { $0.uuid == uuid }) { return (s, c, d) }
            }
        }
        return nil
    }

    /// An empty direction clears it: the line is voiced from its tags.
    public static func setDirection(_ direction: String, line uuid: String, in project: inout Project) throws {
        guard let at = locate(line: uuid, in: project) else { throw Problem("There is no line with the id “\(uuid)”.") }
        let trimmed = direction.trimmingCharacters(in: .whitespacesAndNewlines)
        project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue].delivery = trimmed.isEmpty ? nil : trimmed
    }

    /// Marks momentary sounds in a line's words (DC-0195): the line's own
    /// words with English tags in angle brackets where a sound happens,
    /// "I'll come. <sigh> Tomorrow." The script's text is not changed. An
    /// empty text clears the marks. Refused when a tag is not a sound the
    /// voice model knows, or when the words are not the line's words.
    public static func setMarked(_ marked: String, line uuid: String, in project: inout Project) throws {
        guard let at = locate(line: uuid, in: project) else { throw Problem("There is no line with the id “\(uuid)”.") }
        let trimmed = marked.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue].markedText = nil
            return
        }
        let text = plainText(project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue].text)
        if let problem = InlineSounds.problem(with: trimmed, for: text) { throw Problem(problem) }
        project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue].markedText = trimmed
    }

    /// Forgets a line's voice take. The file is left on disk.
    public static func clearTake(line uuid: String, in project: inout Project) throws {
        guard let at = locate(line: uuid, in: project) else { throw Problem("There is no line with the id “\(uuid)”.") }
        project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue].audioFilePath = nil
    }

    // MARK: - Music

    public struct MusicChange: Equatable, Sendable {
        public var name: String?
        /// 0…1.
        public var level: Double?
        public var muted: Bool?
        /// Seconds from the start of the timeline.
        public var start: Double?
        /// Seconds to come up to its level, and to go down to silence at its end (DC-0190).
        public var fadeIn: Double?
        public var fadeOut: Double?
        public init(name: String? = nil, level: Double? = nil, muted: Bool? = nil, start: Double? = nil,
                    fadeIn: Double? = nil, fadeOut: Double? = nil) {
            self.name = name; self.level = level; self.muted = muted; self.start = start
            self.fadeIn = fadeIn; self.fadeOut = fadeOut
        }
    }

    /// A track by id or name (case-insensitive).
    public static func trackIndex(_ wanted: String, in project: Project) -> Int? {
        project.soundtracks.firstIndex { $0.id == wanted }
            ?? project.soundtracks.firstIndex { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }
    }

    public static func updateMusic(_ change: MusicChange, track: String, in project: inout Project) throws {
        guard let index = trackIndex(track, in: project) else { throw Problem("There is no music track called “\(track)”.") }
        if let name = change.name?.trimmingCharacters(in: .whitespaces), !name.isEmpty { project.soundtracks[index].name = name }
        if let level = change.level { project.soundtracks[index].volume = min(1, max(0, level)) }
        if let muted = change.muted { project.soundtracks[index].isMuted = muted }
        if let start = change.start { project.soundtracks[index].startTimeOffset = max(0, start) }
        if let fadeIn = change.fadeIn { project.soundtracks[index].fadeIn = max(0, fadeIn) }
        if let fadeOut = change.fadeOut { project.soundtracks[index].fadeOut = max(0, fadeOut) }
    }

    public static func addMusic(_ track: SoundtrackTrack, to project: inout Project) {
        var track = track
        track.sortOrder = project.soundtracks.count
        project.soundtracks.append(track)
    }

    /// Takes the track off the timeline. The file is left on disk.
    public static func removeMusic(track: String, from project: inout Project) throws {
        guard let index = trackIndex(track, in: project) else { throw Problem("There is no music track called “\(track)”.") }
        project.soundtracks.remove(at: index)
        for position in project.soundtracks.indices { project.soundtracks[position].sortOrder = position }
    }

    // MARK: - Sound notes

    public static let noteKinds = ["ambient", "music", "effects", "dialogue_sfx"]

    public static func kindName(_ soundType: String) -> String {
        switch soundType.lowercased() {
        case "ambient": return "Ambience"
        case "music": return "Music cue"
        case "effects": return "Effect"
        case "dialogue_sfx": return "Voice effect"
        default: return soundType.isEmpty ? "Sound" : soundType.capitalized
        }
    }

    public struct Note: Identifiable, Equatable, Sendable {
        public var id: String
        public var sceneUUID: String
        public var sceneName: String
        public var kind: String
        public var description: String
        /// Project-relative path of the sound file, "" when there is none.
        public var file: String
        /// 0…100.
        public var level: Int
        public var loop: Bool
        public var fadeIn: Double
        public var fadeOut: Double

        public var hasFile: Bool { !file.isEmpty }
    }

    /// Every sound note, in story order. `kind` is a stored sound type.
    public static func notes(in project: Project, scene: String? = nil, kind: String? = nil) -> [Note] {
        project.sequences.flatMap(\.scenes).filter { scene == nil || matches($0, scene ?? "") }.flatMap { item in
            item.soundNotes.sorted { $0.chronologyNumber < $1.chronologyNumber }
                .filter { kind == nil || $0.soundType.lowercased() == kind?.lowercased() }
                .map { note in
                    Note(id: note.uuid, sceneUUID: item.uuid, sceneName: item.name, kind: note.soundType,
                         description: note.description, file: note.audioFilePath ?? "", level: note.volume,
                         loop: note.loop, fadeIn: note.fadeInDuration, fadeOut: note.fadeOutDuration)
                }
        }
    }

    public struct NoteChange: Equatable, Sendable {
        public var kind: String?
        public var description: String?
        /// Project-relative path; "" detaches the file.
        public var file: String?
        public var level: Int?
        public var loop: Bool?
        public var fadeIn: Double?
        public var fadeOut: Double?
        public init(kind: String? = nil, description: String? = nil, file: String? = nil, level: Int? = nil,
                    loop: Bool? = nil, fadeIn: Double? = nil, fadeOut: Double? = nil) {
            self.kind = kind; self.description = description; self.file = file; self.level = level
            self.loop = loop; self.fadeIn = fadeIn; self.fadeOut = fadeOut
        }
    }

    static func locate(note uuid: String, in project: Project) -> (sequence: Int, scene: Int, note: Int)? {
        for (s, sequence) in project.sequences.enumerated() {
            for (c, scene) in sequence.scenes.enumerated() {
                if let n = scene.soundNotes.firstIndex(where: { $0.uuid == uuid }) { return (s, c, n) }
            }
        }
        return nil
    }

    private static func apply(_ change: NoteChange, to note: inout SoundNote) throws {
        if let kind = change.kind {
            guard noteKinds.contains(kind.lowercased()) else {
                throw Problem("A sound note is one of: \(noteKinds.joined(separator: ", ")).")
            }
            note.soundType = kind.lowercased()
        }
        if let description = change.description { note.description = description.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let file = change.file { note.audioFilePath = file.isEmpty ? nil : file }
        if let level = change.level { note.volume = min(100, max(0, level)) }
        if let loop = change.loop { note.loop = loop }
        if let fadeIn = change.fadeIn { note.fadeInDuration = max(0, fadeIn) }
        if let fadeOut = change.fadeOut { note.fadeOutDuration = max(0, fadeOut) }
    }

    /// Adds a sound note at the end of a scene and returns its id.
    @discardableResult
    public static func addNote(_ change: NoteChange, toScene wanted: String, in project: inout Project) throws -> String {
        guard (change.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            throw Problem("A sound note needs a description of the sound.")
        }
        for s in project.sequences.indices {
            for c in project.sequences[s].scenes.indices where matches(project.sequences[s].scenes[c], wanted) {
                let scene = project.sequences[s].scenes[c]
                let last = (scene.soundNotes.map(\.chronologyNumber) + scene.dialogues.map(\.chronologyNumber)).max() ?? 0
                var note = SoundNote(chronologyNumber: last + 1)
                try apply(change, to: &note)
                project.sequences[s].scenes[c].soundNotes.append(note)
                return note.uuid
            }
        }
        throw Problem("There is no scene called “\(wanted)”.")
    }

    public static func updateNote(_ change: NoteChange, note uuid: String, in project: inout Project) throws {
        guard let at = locate(note: uuid, in: project) else { throw Problem("There is no sound note with the id “\(uuid)”.") }
        try apply(change, to: &project.sequences[at.sequence].scenes[at.scene].soundNotes[at.note])
    }

    /// Where a sound note goes on the film's clock (DC-0190). The rule that
    /// reads it is `FilmSound.place`.
    public struct NotePlace: Equatable, Sendable {
        /// Pin it at this second of the film. It stays there when lines change length.
        public var second: Double?
        /// Place it against a line, action or narration, or its scene. It moves with it.
        public var anchor: FilmSound.Anchor?
        /// Take away a pin or an anchor, so it sits at its place in the scene again.
        public var clears = false
        /// How long it runs, set by hand. 0 takes the hand-set length away.
        public var length: Double?
        /// The scene it belongs in now, by id. nil: it stays in its scene.
        /// An anchor names its own scene.
        public var scene: String?

        public init(second: Double? = nil, anchor: FilmSound.Anchor? = nil, clears: Bool = false,
                    length: Double? = nil, scene: String? = nil) {
            self.second = second; self.anchor = anchor; self.clears = clears; self.length = length; self.scene = scene
        }
    }

    /// Places a sound note. A note placed in another scene moves to it and
    /// keeps its id; a line it was attached to stays behind.
    public static func place(note uuid: String, _ place: NotePlace, in project: inout Project) throws {
        guard let at = locate(note: uuid, in: project) else { throw Problem("There is no sound note with the id “\(uuid)”.") }
        var note = project.sequences[at.sequence].scenes[at.scene].soundNotes[at.note]
        if place.clears {
            note.manualStartTime = nil
            (note.anchorId, note.anchorEdge, note.anchorOffset) = (nil, nil, nil)
        }
        if let second = place.second {
            note.manualStartTime = max(0, second)
            (note.anchorId, note.anchorEdge, note.anchorOffset) = (nil, nil, nil)
        }
        if let anchor = place.anchor {
            note.manualStartTime = nil
            (note.anchorId, note.anchorEdge, note.anchorOffset) = (anchor.id, anchor.edge, anchor.offset)
        }
        if let length = place.length { note.manualDuration = length > 0 ? length : nil }

        let home = project.sequences[at.sequence].scenes[at.scene].uuid
        let wanted = place.anchor?.scene ?? place.scene ?? home
        guard wanted != home else {
            project.sequences[at.sequence].scenes[at.scene].soundNotes[at.note] = note
            return
        }
        for s in project.sequences.indices {
            for c in project.sequences[s].scenes.indices where project.sequences[s].scenes[c].uuid == wanted {
                let scene = project.sequences[s].scenes[c]
                note.chronologyNumber = ((scene.soundNotes.map(\.chronologyNumber) + scene.dialogues.map(\.chronologyNumber)).max() ?? 0) + 1
                note.parentDialogueId = nil
                project.sequences[at.sequence].scenes[at.scene].soundNotes.remove(at: at.note)
                project.sequences[s].scenes[c].soundNotes.append(note)
                return
            }
        }
        throw Problem("There is no scene with the id “\(wanted)”.")
    }

    /// A sound file put on the Timeline at a second of the film (DC-0190):
    /// an effect note in the scene playing then, with the file attached,
    /// held against the line, action or narration under that second (or the
    /// scene, between lines) so it stays with that moment of the story when
    /// earlier lines change length. Returns the note's id.
    @discardableResult
    public static func addEffect(file: URL, at second: Double, in project: inout Project, projectFolder: URL) throws -> String {
        // Refused before anything is written: a file with no sound in it
        // would sit on the Timeline and never be heard.
        guard TakeLengths.measure(file) != nil else {
            throw Problem("“\(file.lastPathComponent)” cannot be read as sound. Use a WAV, AIFF, MP3 or M4A file.")
        }
        let layout = FilmSound.layout(of: project, folder: projectFolder)
        guard let anchor = FilmSound.anchor(at: max(0, second), in: layout) else {
            throw Problem("The film has no scene yet. Add a scene first.")
        }
        let name = file.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var changed = project
        let id = try addNote(NoteChange(kind: "effects", description: name.isEmpty ? "Sound effect" : name),
                             toScene: anchor.scene, in: &changed)
        let path = try bringIn(file, named: id, folder: noteFolder, projectFolder: projectFolder)
        try updateNote(NoteChange(file: path), note: id, in: &changed)
        try place(note: id, NotePlace(anchor: anchor), in: &changed)
        project = changed
        return id
    }

    /// A sound the film may not play as written, in words for a person or
    /// an agent. Empty when it will be heard as placed.
    public static func problems(of sound: FilmSound.Sound, filmSeconds: Double, sceneEnd: Double? = nil) -> [String] {
        var found: [String] = []
        func seconds(_ value: Double) -> String { String(format: "%.2f s", value) }
        if sound.file.isEmpty {
            found.append("No sound file is attached, so it makes no sound.")
        } else if sound.fileSeconds == nil {
            found.append("Its file (\(sound.file)) is missing or cannot be read as sound.")
        } else if let file = sound.fileSeconds, sound.kind != .voice {
            // A voice line is left out: its place is its take and a breath,
            // or a length set by hand, and project_check reports a take
            // longer than its line.
            if !sound.loop, file < sound.span.duration - 0.05 {
                found.append("Its file lasts \(seconds(file)) and its place \(seconds(sound.span.duration)): it is silent from \(FilmSound.clock(sound.span.start + file)). Set loop to fill the place.")
            } else if file > sound.span.duration + 0.05, !sound.loop {
                found.append("Its file lasts \(seconds(file)) and is cut after \(seconds(sound.span.duration))\(sound.fadeOut > 0 ? "" : ", with no fade out").")
            } else if sound.kind == .ambience, sound.placed == .scene, !sound.loop, let sceneEnd, sound.span.end < sceneEnd - 0.05 {
                found.append("Its file lasts \(seconds(file)) and its scene runs to \(FilmSound.clock(sceneEnd)): the ambience stops at \(FilmSound.clock(sound.span.end)). Set loop to run it under the whole scene.")
            }
        }
        if sound.muted { found.append("It is muted.") }
        if sound.level <= 0 { found.append("Its level is 0.") }
        if filmSeconds > 0 {
            if sound.span.start >= filmSeconds {
                found.append("It starts at \(FilmSound.clock(sound.span.start)), after the film ends (\(FilmSound.clock(filmSeconds))): Playback never reaches it.")
            } else if sound.kind != .music, sound.span.start + sound.heard > filmSeconds + 0.05 {
                found.append("It runs \(seconds(sound.span.start + sound.heard - filmSeconds)) past the film's end and is cut there.")
            }
        }
        return found
    }

    public static func removeNote(_ uuid: String, from project: inout Project) throws {
        guard let at = locate(note: uuid, in: project) else { throw Problem("There is no sound note with the id “\(uuid)”.") }
        project.sequences[at.sequence].scenes[at.scene].soundNotes.remove(at: at.note)
    }

    // MARK: - Lists for the sound team

    public enum Report: String, CaseIterable, Identifiable, Sendable {
        case dialogue, voices, music, sound
        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .dialogue: return "Dialogue list"
            case .voices: return "Voice cast"
            case .music: return "Music cue sheet"
            case .sound: return "Sound cue list"
            }
        }

        public var purpose: String {
            switch self {
            case .dialogue: return "Every line in story order with its speaker, direction and whether it has a voice take. For a table read, a recording session or a dub."
            case .voices: return "Each character with their voice, how it should sound and how many lines they speak. For casting and recording."
            case .music: return "The music tracks with where each starts and how long it runs, then every music cue written into a scene. For the composer and for clearances."
            case .sound: return "Every ambience and effect written into a scene, with its level, loop and fades and whether a sound file is attached. For the sound designer."
            }
        }

        public var fileName: String { title.replacingOccurrences(of: " ", with: "-").lowercased() + ".csv" }
    }

    static func csv(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map { field in
                field.contains(where: { ",\"\n\r".contains($0) })
                    ? "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
                    : field
            }.joined(separator: ",")
        }.joined(separator: "\n") + "\n"
    }

    public static func report(_ kind: Report, for project: Project) -> String {
        switch kind {
        case .dialogue:
            var rows = [["#", "Scene", "Character", "Line", "Direction", "Tags", "Voice take"]]
            for (index, line) in lines(in: project).enumerated() {
                rows.append(["\(index + 1)", line.sceneName, line.character, line.text, line.delivery,
                             line.tags.joined(separator: "; "), line.take])
            }
            return csv(rows)
        case .voices:
            let counts = lineCounts(in: project)
            var rows = [["Character", "Role", "Gender", "Age", "Voice", "Tone", "Personality", "Pace", "Accent", "Voice age", "Style notes", "Lines"]]
            for person in project.characters {
                rows.append([person.name, person.role, person.gender, person.age > 0 ? "\(person.age)" : "",
                             person.voice ?? "", person.voiceTone ?? "", person.voicePersonality ?? "",
                             person.voicePace ?? "", person.voiceAccent ?? "", person.voiceAge ?? "",
                             person.voiceStyle ?? "", "\(counts[person.name.lowercased()] ?? 0)"])
            }
            return csv(rows)
        case .music:
            var rows = [["Kind", "Title or scene", "Starts", "Length", "Level", "Muted", "Description or file"]]
            for track in project.soundtracks.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                rows.append(["Track", track.name, clock(track.startTimeOffset), clock(track.duration),
                             "\(Int((track.volume * 100).rounded()))%", track.isMuted ? "yes" : "no", track.audioFilePath])
            }
            for note in notes(in: project, kind: "music") {
                rows.append(["Cue", note.sceneName, "", "", "\(note.level)%", "", note.description])
            }
            return csv(rows)
        case .sound:
            var rows = [["Scene", "Kind", "Sound", "Level", "Loop", "Fade in", "Fade out", "Sound file"]]
            for note in notes(in: project) where note.kind.lowercased() != "music" {
                rows.append([note.sceneName, kindName(note.kind), note.description, "\(note.level)%",
                             note.loop ? "yes" : "no", String(format: "%.1f s", note.fadeIn),
                             String(format: "%.1f s", note.fadeOut), note.file])
            }
            return csv(rows)
        }
    }
}

// MARK: - Files

extension SoundDesk {
    /// Where sound files attached to sound notes are kept in a project.
    public static let noteFolder = "assets/audio/sound"

    /// Copies a sound file into the project and returns its project-relative
    /// path. A file already inside the project is used where it is.
    public static func bringIn(_ file: URL, named name: String, folder: String, projectFolder: URL) throws -> String {
        guard FileManager.default.fileExists(atPath: file.path) else {
            throw Problem("There is no file at \(file.path).")
        }
        let root = projectFolder.standardizedFileURL.path + "/"
        let path = file.standardizedFileURL.path
        if path.hasPrefix(root) { return String(path.dropFirst(root.count)) }
        let directory = projectFolder.appendingPathComponent(folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileName = "\(name).\(file.pathExtension.isEmpty ? "wav" : file.pathExtension.lowercased())"
        let destination = directory.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
        try FileManager.default.copyItem(at: file, to: destination)
        return "\(folder)/\(fileName)"
    }

    /// What voicing some lines costs, in dollars (gateway rate: $0.30 per
    /// 1,000 characters). `model` is the online model asked for by name:
    /// one billed by the second of audio is estimated that way (DC-0195).
    public static func voicingCost(of lines: [Line], model: String? = OnlineVoiceModel.chosen(for: AIProviderSelection.shared.provider(for: .speech))) -> Double {
        lines.reduce(0) {
            $0 + (OnlineVoiceModel.estimate(characters: $1.text.count, model: model)
                  ?? 0.30 * Double(max(1, $1.text.count)) / 1000.0)
        }
    }

    /// The price of voicing some lines as it is shown: "about $0.06" with
    /// a voice service, "free on this Mac" when a downloaded model speaks.
    public static func voicingPrice(of lines: [Line], takes: Int = 1, onThisMac: Bool) -> String {
        if onThisMac { return "free on this Mac" }
        return String(format: "about $%.2f", max(0.01, voicingCost(of: lines) * Double(max(1, takes))))
    }
}

// MARK: - A scene as a script page

extension SoundDesk {
    /// One thing on a scene's page, in the order it happens: a spoken line
    /// or a sound written into the scene.
    public enum ScriptItem: Identifiable, Equatable, Sendable {
        case line(Line)
        case note(Note)

        public var id: String {
            switch self {
            case .line(let line): return "line-" + line.uuid
            case .note(let note): return "note-" + note.id
            }
        }
    }

    /// A scene's lines and sound notes interleaved by their place in the scene.
    public static func script(of wanted: String, in project: Project) -> [ScriptItem] {
        guard let scene = scene(wanted, in: project) else { return [] }
        let lines = Dictionary(uniqueKeysWithValues: lines(in: project, scene: scene.uuid).map { ($0.uuid, $0) })
        let notes = Dictionary(uniqueKeysWithValues: notes(in: project, scene: scene.uuid).map { ($0.id, $0) })
        var placed: [(order: Int, tie: Int, item: ScriptItem)] = []
        for (index, dialogue) in scene.dialogues.enumerated() {
            if let line = lines[dialogue.uuid] { placed.append((dialogue.chronologyNumber, index, .line(line))) }
        }
        for (index, note) in scene.soundNotes.enumerated() {
            // A sound at the same place as a line is heard under it: it comes first.
            if let found = notes[note.uuid] { placed.append((note.chronologyNumber, -1000 + index, .note(found))) }
        }
        return placed.sorted { ($0.order, $0.tie) < ($1.order, $1.tie) }.map(\.item)
    }

    /// Makes a file already in the project a line's voice take (a recording
    /// of an actor, or a take made elsewhere).
    public static func setTake(_ path: String, line uuid: String, in project: inout Project) throws {
        guard let at = locate(line: uuid, in: project) else { throw Problem("There is no line with the id “\(uuid)”.") }
        project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue].audioFilePath = path.isEmpty ? nil : path
    }

    /// Where voice takes are kept in a project.
    public static let takeFolder = "assets/audio/dialogues"
}

// MARK: - Saving an edited sound

extension SoundDesk {
    /// Where an edited sound is written, and what is kept of the sound as it
    /// was. A WAV is written over itself after a copy of the first version is
    /// put beside it as "<name>.original.wav" (once: later saves keep that
    /// first copy). Any other kind of file is left untouched and the edit is
    /// written beside it as "<name>.wav". Returns the project-relative path
    /// of the edited sound, which may differ from the path that was opened.
    public static func saveEdited(_ sound: SoundBuffer, over path: String, projectFolder: URL) throws -> String {
        let source = projectFolder.appendingPathComponent(path)
        let isWav = source.pathExtension.lowercased() == "wav"
        let stem = (path as NSString).deletingPathExtension
        let target = isWav ? path : stem + ".wav"
        if isWav {
            let keep = projectFolder.appendingPathComponent(stem + ".original.wav")
            if !FileManager.default.fileExists(atPath: keep.path), FileManager.default.fileExists(atPath: source.path) {
                try FileManager.default.copyItem(at: source, to: keep)
            }
        }
        try sound.write(to: projectFolder.appendingPathComponent(target))
        return target
    }

    /// The sound as it first was, if an edit has been saved over it.
    public static func original(of path: String, projectFolder: URL) -> URL? {
        let keep = projectFolder.appendingPathComponent((path as NSString).deletingPathExtension + ".original.wav")
        return FileManager.default.fileExists(atPath: keep.path) ? keep : nil
    }

    /// Points a music track at a new file and length (after an edit).
    public static func setMusicFile(_ path: String, seconds: Double, samples: [Float], track: String,
                                    in project: inout Project) throws {
        guard let index = trackIndex(track, in: project) else { throw Problem("There is no music track called “\(track)”.") }
        project.soundtracks[index].audioFilePath = path
        project.soundtracks[index].duration = seconds
        project.soundtracks[index].waveformSamples = samples
    }
}
