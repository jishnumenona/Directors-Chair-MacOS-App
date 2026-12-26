// DirectorsChairServices/EditorAgent/SoundTools.swift
//
// DC-0148: the Sound section's capabilities as agent tools. Everything the
// section can do — read the state of a project's sound, cast and shape
// voices, direct and voice lines, manage music and sound notes, write the
// sound team's lists — an agent can do through these, on the same rules
// (`SoundDesk`). Unlike the editing tools these change the PROJECT, so they
// go through a bridge the app provides; with no project open they refuse.

import DirectorsChairCore
import Foundation

/// What the sound tools need from the app that owns the open project.
@MainActor
public protocol SoundProjectBridge: AnyObject {
    var project: Project? { get }
    var projectFolder: URL? { get }
    /// Applies a change to the open project and marks it as changed.
    func edit(_ change: (inout Project) throws -> Void) throws
    /// Copies a music file into the project and reads its length and waveform.
    func importMusic(from file: URL) throws -> SoundtrackTrack
    /// Writes delivery directions for these lines from their scenes.
    func direct(lines: Set<String>, replacing: Bool) async -> SoundDirectingResult
    /// Voices these lines, in order, in each character's voice.
    func voice(lines: [String]) async -> SoundVoicingResult
}

public struct SoundDirectingResult: Equatable, Sendable {
    public var written: Int
    public var scenes: Int
    public var problem: String?
    public init(written: Int, scenes: Int, problem: String? = nil) {
        self.written = written; self.scenes = scenes; self.problem = problem
    }
}

public struct SoundVoicingResult: Equatable, Sendable {
    public var voiced: Int
    public var failed: Int
    public var skipped: Int
    public var problem: String?
    public init(voiced: Int, failed: Int, skipped: Int, problem: String? = nil) {
        self.voiced = voiced; self.failed = failed; self.skipped = skipped; self.problem = problem
    }
}

public enum SoundTools {
    public static let category = "Project sound"
    /// The most lines one sound_lines_voice call will voice.
    public static let voiceLimit = 60

    private static let sceneParam = EditParamSpec("scene", .string, "A scene, by name or id. Default: the whole project.")

    public static let specs: [EditToolSpec] = [
        EditToolSpec(id: "sound_overview", category: category, title: "Read the project's sound",
                     summary: "The state of the open project's sound in one read: how many lines are voiced and directed, who has a voice, the music tracks, the sound notes, what is still missing, and the same counts scene by scene. Start here before any sound work.",
                     symbol: "waveform", readOnly: true),

        EditToolSpec(id: "sound_voices_list", category: category, title: "List the voice cast",
                     summary: "Every character with their voice, how it should sound (tone, personality, pace, accent, age, style notes), how many lines they speak, and the voice the app would choose for anyone without one. Also lists every voice that can be cast.",
                     symbol: "person.wave.2", readOnly: true),
        EditToolSpec(id: "sound_voice_set", category: category, title: "Set a character's voice",
                     summary: "Cast a character and shape how they sound. Give only what changes; an empty string clears a field. The voice is one from sound_voices_list. Every later take of this character uses it; existing takes are not re-made.",
                     params: [
                        EditParamSpec("character", .string, "The character, by name or id.", required: true),
                        EditParamSpec("voice", .string, "A voice name, such as Kore or Charon."),
                        EditParamSpec("tone", .string, "For example Warm, Cold, Authoritative, Gentle."),
                        EditParamSpec("personality", .string, "For example Confident, Nervous, Sarcastic."),
                        EditParamSpec("pace", .string, "Slow, Normal, Fast or Varied."),
                        EditParamSpec("accent", .string, "For example British, Kerala Malayalam, New York."),
                        EditParamSpec("age", .string, "Young, Middle-aged or Elderly."),
                        EditParamSpec("style", .string, "Free notes on the voice, such as \"calm and low, never raises it\".")
                     ], symbol: "person.crop.circle.badge.checkmark"),
        EditToolSpec(id: "sound_voices_cast", category: category, title: "Cast everyone without a voice",
                     summary: "Give every character with no voice one of their own, chosen by gender and age, avoiding voices other characters hold. Characters already cast are untouched.",
                     symbol: "person.3"),

        EditToolSpec(id: "sound_lines_list", category: category, title: "List dialogue lines",
                     summary: "Dialogue lines in story order with their id, scene, speaker, text, tags, delivery direction and voice take. Filter by scene, character, or what is missing.",
                     params: [
                        sceneParam,
                        EditParamSpec("character", .string, "Only this character's lines."),
                        EditParamSpec("show", .choice, "Which lines.", default: "all", options: SoundDesk.LineFilter.allCases.map(\.rawValue)),
                        EditParamSpec("limit", .integer, "How many lines at most.", default: 200, min: 1, max: 1000)
                     ], symbol: "text.bubble", readOnly: true),
        EditToolSpec(id: "sound_line_direct", category: category, title: "Write a line's direction",
                     summary: "Set how one line is spoken, as a direction to the voice: emotion and its strength, volume, pace, pauses (\"low and shaken, holding back tears, slows on the last words\"). Written in English whatever the line's language. An empty direction clears it. The take is not re-made; call sound_lines_voice with regenerate.",
                     params: [
                        EditParamSpec("line", .string, "The line's id from sound_lines_list.", required: true),
                        EditParamSpec("direction", .string, "How the line is spoken.", required: true)
                     ], symbol: "theatermasks"),
        EditToolSpec(id: "sound_lines_direct", category: category, title: "Direct lines from their scenes",
                     summary: "Have the text service read each scene and write a delivery direction for its lines, with the whole scene and each speaker's voice in view. One paid text request per scene. Lines that already have a direction are kept unless replace is true.",
                     params: [
                        sceneParam,
                        EditParamSpec("lines", .list, "Line ids. Default: every line in the scene, or the project."),
                        EditParamSpec("replace", .boolean, "Write over directions that are already there.", default: false)
                     ], symbol: "wand.and.stars"),
        EditToolSpec(id: "sound_lines_voice", category: category, title: "Voice dialogue lines",
                     summary: "Make voice takes for lines, each in its character's voice and following its direction. SPENDS about $0.30 per 1,000 characters of dialogue; the result reports the cost. Give a scene, a character or line ids; by default only lines with no take are voiced. At most \(voiceLimit) lines per call: call again for more. Characters with no voice are cast first.",
                     params: [
                        sceneParam,
                        EditParamSpec("character", .string, "Only this character's lines."),
                        EditParamSpec("lines", .list, "Line ids. Overrides scene and character."),
                        EditParamSpec("regenerate", .boolean, "Re-make takes that already exist.", default: false),
                        EditParamSpec("direct", .boolean, "Write missing directions from the scene first.", default: true)
                     ], symbol: "waveform.badge.plus"),
        EditToolSpec(id: "sound_line_clear_take", category: category, title: "Discard a line's take",
                     summary: "Forget a line's voice take so the line counts as unvoiced again. The file stays in the project folder.",
                     params: [EditParamSpec("line", .string, "The line's id.", required: true)], symbol: "waveform.slash"),

        EditToolSpec(id: "sound_music_list", category: category, title: "List the music",
                     summary: "The project's music tracks (name, start, length, level, muted, file) and every music cue written into a scene.",
                     symbol: "music.note.list", readOnly: true),
        EditToolSpec(id: "sound_music_add", category: category, title: "Add a music track",
                     summary: "Bring a music file on this Mac into the project as a track. It plays under the timeline in Playback and is offered to the Editor as a music source.",
                     params: [
                        EditParamSpec("path", .string, "The file, as an absolute path.", required: true),
                        EditParamSpec("name", .string, "A name for the track. Default: the file's name."),
                        EditParamSpec("start", .seconds, "Where it starts on the timeline.", default: 0, min: 0),
                        EditParamSpec("level", .number, "Level, 0 to 1.", default: 1, min: 0, max: 1)
                     ], symbol: "plus.circle"),
        EditToolSpec(id: "sound_music_update", category: category, title: "Change a music track",
                     summary: "Rename a track, set its level, mute it, or move where it starts. Give only what changes.",
                     params: [
                        EditParamSpec("track", .string, "The track, by name or id.", required: true),
                        EditParamSpec("name", .string, "New name."),
                        EditParamSpec("level", .number, "Level, 0 to 1.", min: 0, max: 1),
                        EditParamSpec("muted", .boolean, "Mute or unmute."),
                        EditParamSpec("start", .seconds, "Where it starts on the timeline.", min: 0)
                     ], symbol: "slider.horizontal.3"),
        EditToolSpec(id: "sound_music_remove", category: category, title: "Remove a music track",
                     summary: "Take a music track off the project's timeline. The file stays in the project folder.",
                     params: [EditParamSpec("track", .string, "The track, by name or id.", required: true)], symbol: "minus.circle"),

        EditToolSpec(id: "sound_notes_list", category: category, title: "List sound notes",
                     summary: "The sounds written into scenes: ambience, music cues, effects and voice effects, each with its level, loop, fades and whether a sound file is attached.",
                     params: [
                        sceneParam,
                        EditParamSpec("kind", .choice, "Only this kind.", options: SoundDesk.noteKinds)
                     ], symbol: "speaker.wave.2", readOnly: true),
        EditToolSpec(id: "sound_note_add", category: category, title: "Add a sound note",
                     summary: "Write a sound into a scene: what is heard and what it does for the moment (\"rain on a tin roof, steady, closing the room in\"). Kinds: ambient (a bed under the scene), music (a cue for the composer), effects (a spot sound), dialogue_sfx (a treatment of a voice, such as a phone or a radio).",
                     params: [
                        EditParamSpec("scene", .string, "The scene, by name or id.", required: true),
                        EditParamSpec("description", .string, "The sound.", required: true),
                        EditParamSpec("kind", .choice, "What kind of sound.", default: "ambient", options: SoundDesk.noteKinds),
                        EditParamSpec("level", .integer, "Level, 0 to 100.", default: 100, min: 0, max: 100),
                        EditParamSpec("loop", .boolean, "Repeats for as long as it runs.", default: false),
                        EditParamSpec("fadeIn", .seconds, "Fade in.", default: 0, min: 0),
                        EditParamSpec("fadeOut", .seconds, "Fade out.", default: 0, min: 0),
                        EditParamSpec("file", .string, "A sound file on this Mac to attach, as an absolute path.")
                     ], symbol: "plus.bubble"),
        EditToolSpec(id: "sound_note_update", category: category, title: "Change a sound note",
                     summary: "Change a sound note's description, kind, level, loop or fades, or attach a sound file to it (an absolute path; it is copied into the project). An empty file detaches it. Give only what changes.",
                     params: [
                        EditParamSpec("note", .string, "The note's id from sound_notes_list.", required: true),
                        EditParamSpec("description", .string, "The sound."),
                        EditParamSpec("kind", .choice, "What kind of sound.", options: SoundDesk.noteKinds),
                        EditParamSpec("level", .integer, "Level, 0 to 100.", min: 0, max: 100),
                        EditParamSpec("loop", .boolean, "Repeats for as long as it runs."),
                        EditParamSpec("fadeIn", .seconds, "Fade in.", min: 0),
                        EditParamSpec("fadeOut", .seconds, "Fade out.", min: 0),
                        EditParamSpec("file", .string, "A sound file to attach, or an empty string to detach.")
                     ], symbol: "pencil"),
        EditToolSpec(id: "sound_note_remove", category: category, title: "Remove a sound note",
                     summary: "Delete a sound note from its scene. An attached file stays in the project folder.",
                     params: [EditParamSpec("note", .string, "The note's id.", required: true)], symbol: "trash"),

        EditToolSpec(id: "sound_report", category: category, title: "Write a sound list",
                     summary: "Write one of the lists a sound team is handed, as a CSV file in the project's exports folder: dialogue (every line with speaker, direction and take), voices (the cast and how each sounds), music (tracks and music cues), sound (ambience and effects). Returns the path and the number of rows.",
                     params: [
                        EditParamSpec("kind", .choice, "Which list.", required: true, options: SoundDesk.Report.allCases.map(\.rawValue)),
                        EditParamSpec("path", .string, "Where to write it. Default: the project's exports folder.")
                     ], symbol: "tablecells")
    ]

    public static let ids = Set(specs.map(\.id))
}

extension EditorToolHost {

    private func soundBridge(_ tool: String) throws -> (bridge: SoundProjectBridge, project: Project) {
        guard let bridge = sound, let project = bridge.project else {
            throw EditError.conflict("\(tool): no project is open in the app.")
        }
        return (bridge, project)
    }

    private func change(_ bridge: SoundProjectBridge, _ work: (inout Project) throws -> Void) throws {
        do {
            try bridge.edit(work)
        } catch let problem as SoundDesk.Problem {
            throw EditError.notFound(problem.message)
        }
    }

    private static func number(_ value: Int) -> EditValue { .number(Double(value)) }
    private static func money(_ value: Double) -> EditValue { .number((value * 1000).rounded() / 1000) }

    private static func value(_ line: SoundDesk.Line) -> EditValue {
        ["id": .string(line.uuid), "scene": .string(line.sceneName), "character": .string(line.character),
         "text": .string(line.text), "tags": .array(line.tags.map { .string($0) }),
         "direction": .string(line.delivery), "take": .string(line.take)]
    }

    private static func value(_ note: SoundDesk.Note) -> EditValue {
        ["id": .string(note.id), "scene": .string(note.sceneName), "kind": .string(note.kind),
         "description": .string(note.description), "file": .string(note.file), "level": number(note.level),
         "loop": .bool(note.loop), "fadeIn": .number(note.fadeIn), "fadeOut": .number(note.fadeOut)]
    }

    private static func value(_ track: SoundtrackTrack) -> EditValue {
        ["id": .string(track.id), "name": .string(track.name), "start": .number(track.startTimeOffset),
         "length": .number((track.duration * 100).rounded() / 100), "level": .number(track.volume),
         "muted": .bool(track.isMuted), "file": .string(track.audioFilePath)]
    }

    /// Runs a sound tool. The caller has checked `SoundTools.ids`.
    func runSound(_ name: String, _ args: EditArguments) async throws -> EditValue {
        let (bridge, project) = try soundBridge(name)
        switch name {
        case "sound_overview":
            let overview = SoundDesk.overview(of: project)
            return [
                "project": .string(project.name),
                "languages": .array(project.languages.map { .string($0) }),
                "lines": Self.number(overview.lines), "voiced": Self.number(overview.voiced),
                "directed": Self.number(overview.directed),
                "characters": Self.number(overview.characters),
                "charactersWithVoice": Self.number(overview.charactersWithVoice),
                "musicTracks": Self.number(overview.musicTracks), "musicSeconds": .number(overview.musicSeconds.rounded()),
                "soundNotes": Self.number(overview.soundNotes), "soundNotesWithFile": Self.number(overview.soundNotesWithFile),
                "musicCues": Self.number(overview.musicCues),
                "missing": .array(overview.gaps.map { .string($0.text) }),
                "scenes": .array(overview.scenes.map { scene in
                    ["id": .string(scene.id), "name": .string(scene.name), "sequence": .string(scene.sequence),
                     "lines": Self.number(scene.lines), "voiced": Self.number(scene.voiced),
                     "directed": Self.number(scene.directed), "soundNotes": Self.number(scene.soundNotes),
                     "soundNotesWithFile": Self.number(scene.soundNotesWithFile), "musicCues": Self.number(scene.musicCues)]
                }),
                "note": .string("\(overview.voiced) of \(overview.lines) lines voiced, \(overview.musicTracks) music tracks, \(overview.soundNotes) sound notes")
            ]

        case "sound_voices_list":
            let counts = SoundDesk.lineCounts(in: project)
            let suggested = VoiceCasting.assignments(for: project.characters)
            return [
                "characters": .array(project.characters.map { person in
                    ["id": .string(person.characterId), "name": .string(person.name), "role": .string(person.role),
                     "gender": .string(person.gender), "age": Self.number(person.age),
                     "voice": .string(VoiceCasting.isCast(person) ? VoiceCasting.catalogName(person.voice ?? "") : ""),
                     "wouldGet": .string(suggested[person.characterId] ?? ""),
                     "tone": .string(person.voiceTone ?? ""), "personality": .string(person.voicePersonality ?? ""),
                     "pace": .string(person.voicePace ?? ""), "accent": .string(person.voiceAccent ?? ""),
                     "voiceAge": .string(person.voiceAge ?? ""), "style": .string(person.voiceStyle ?? ""),
                     "lines": Self.number(counts[person.name.lowercased()] ?? 0)]
                }),
                "voices": [
                    "women": .array(VoiceCasting.femaleVoices.map { .string(VoiceCasting.label($0)) }),
                    "men": .array(VoiceCasting.maleVoices.map { .string(VoiceCasting.label($0)) }),
                    "other": .array(VoiceCasting.otherVoices.map { .string(VoiceCasting.label($0)) })
                ],
                "note": .string("\(project.characters.filter(VoiceCasting.isCast).count) of \(project.characters.count) characters have a voice")
            ]

        case "sound_voice_set":
            let character = try args.requireString("character")
            let wanted = SoundDesk.VoiceChange(voice: args.values["voice"]?.stringValue, style: args.values["style"]?.stringValue,
                                               tone: args.values["tone"]?.stringValue,
                                               personality: args.values["personality"]?.stringValue,
                                               pace: args.values["pace"]?.stringValue, accent: args.values["accent"]?.stringValue,
                                               age: args.values["age"]?.stringValue)
            guard wanted != SoundDesk.VoiceChange() else {
                throw EditError.invalid("sound_voice_set: give at least one of voice, tone, personality, pace, accent, age, style.")
            }
            try change(bridge) { try SoundDesk.setVoice(wanted, of: character, in: &$0) }
            let now = bridge.project.flatMap { project in SoundDesk.characterIndex(character, in: project).map { project.characters[$0] } }
            return ["ok": true, "character": .string(now?.name ?? character), "voice": .string(now?.voice ?? ""),
                    "note": .string("\(now?.name ?? character): \(now?.voice ?? "no voice")")]

        case "sound_voices_cast":
            var given: [String: String] = [:]
            try change(bridge) { project in
                given = VoiceCasting.assignments(for: project.characters)
                VoiceCasting.fill(&project.characters)
            }
            let names = Dictionary(uniqueKeysWithValues: project.characters.map { ($0.characterId, $0.name) })
            return ["ok": true, "cast": Self.number(given.count),
                    "voices": .object(Dictionary(uniqueKeysWithValues: given.map { (names[$0.key] ?? $0.key, EditValue.string($0.value)) })),
                    "note": .string(given.isEmpty ? "Everyone already had a voice" : "\(given.count) characters given a voice")]

        case "sound_lines_list":
            let filter = SoundDesk.LineFilter(rawValue: args.string("show") ?? "all") ?? .all
            let all = SoundDesk.lines(in: project, scene: args.string("scene"), character: args.string("character"), filter: filter)
            let limit = max(1, args.int("limit") ?? 200)
            return ["total": Self.number(all.count), "lines": .array(all.prefix(limit).map(Self.value)),
                    "note": .string("\(all.count) line\(all.count == 1 ? "" : "s")")]

        case "sound_line_direct":
            let line = try args.requireString("line")
            let direction = args.values["direction"]?.stringValue ?? ""
            try change(bridge) { try SoundDesk.setDirection(direction, line: line, in: &$0) }
            return ["ok": true, "line": .string(line), "direction": .string(direction),
                    "note": .string(direction.isEmpty ? "Direction cleared" : "Direction written")]

        case "sound_lines_direct":
            let explicit = Set(args.strings("lines"))
            let wanted = explicit.isEmpty
                ? Set(SoundDesk.lines(in: project, scene: args.string("scene")).map(\.uuid))
                : explicit
            guard !wanted.isEmpty else { throw EditError.conflict("sound_lines_direct: there are no lines to direct.") }
            let result = await bridge.direct(lines: wanted, replacing: args.bool("replace") ?? false)
            var answer: [String: EditValue] = ["ok": .bool(result.problem == nil || result.written > 0),
                                               "written": Self.number(result.written), "scenesRead": Self.number(result.scenes),
                                               "note": .string("\(result.written) direction\(result.written == 1 ? "" : "s") written from \(result.scenes) scene\(result.scenes == 1 ? "" : "s")")]
            if let problem = result.problem { answer["problem"] = .string(problem) }
            return .object(answer)

        case "sound_lines_voice":
            let regenerate = args.bool("regenerate") ?? false
            let explicit = args.strings("lines")
            var lines: [SoundDesk.Line]
            if explicit.isEmpty {
                guard args.has("scene") || args.has("character") else {
                    throw EditError.invalid("sound_lines_voice: name a scene, a character, or line ids. Voicing is paid, so there is no whole-project default; go scene by scene.")
                }
                lines = SoundDesk.lines(in: project, scene: args.string("scene"), character: args.string("character"),
                                        filter: regenerate ? .all : .unvoiced)
            } else {
                let all = Dictionary(uniqueKeysWithValues: SoundDesk.lines(in: project).map { ($0.uuid, $0) })
                let unknown = explicit.filter { all[$0] == nil }
                guard unknown.isEmpty else {
                    throw EditError.notFound("sound_lines_voice: no line has the id \(unknown.joined(separator: ", ")). Call sound_lines_list for the current ids.")
                }
                lines = explicit.compactMap { all[$0] }.filter { regenerate || !$0.hasTake }
            }
            guard !lines.isEmpty else {
                return ["ok": true, "voiced": 0, "note": "Every line asked for already has a take; pass regenerate to re-make them."]
            }
            let remaining = max(0, lines.count - SoundTools.voiceLimit)
            lines = Array(lines.prefix(SoundTools.voiceLimit))
            var directed = 0
            if args.bool("direct") ?? true {
                directed = await bridge.direct(lines: Set(lines.map(\.uuid)), replacing: false).written
            }
            let result = await bridge.voice(lines: lines.map(\.uuid))
            var answer: [String: EditValue] = [
                "ok": .bool(result.voiced > 0 || result.failed == 0),
                "voiced": Self.number(result.voiced), "failed": Self.number(result.failed), "skipped": Self.number(result.skipped),
                "directed": Self.number(directed), "estimatedCost": Self.money(SoundDesk.voicingCost(of: lines)),
                "remaining": Self.number(remaining),
                "note": .string("\(result.voiced) line\(result.voiced == 1 ? "" : "s") voiced" + (result.failed > 0 ? ", \(result.failed) failed" : ""))
            ]
            if let problem = result.problem { answer["problem"] = .string(problem) }
            return .object(answer)

        case "sound_line_clear_take":
            let line = try args.requireString("line")
            try change(bridge) { try SoundDesk.clearTake(line: line, in: &$0) }
            return ["ok": true, "line": .string(line), "note": "Take discarded"]

        case "sound_music_list":
            let cues = SoundDesk.notes(in: project, kind: "music")
            return ["tracks": .array(project.soundtracks.sorted { $0.sortOrder < $1.sortOrder }.map(Self.value)),
                    "cues": .array(cues.map(Self.value)),
                    "note": .string("\(project.soundtracks.count) track\(project.soundtracks.count == 1 ? "" : "s"), \(cues.count) music cue\(cues.count == 1 ? "" : "s")")]

        case "sound_music_add":
            let path = try args.requireString("path")
            let file = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            guard FileManager.default.fileExists(atPath: file.path) else {
                throw EditError.notFound("sound_music_add: there is no file at \(file.path).")
            }
            var track: SoundtrackTrack
            do {
                track = try bridge.importMusic(from: file)
            } catch {
                throw EditError.invalid("sound_music_add: \(file.lastPathComponent) could not be read as sound: \(error.localizedDescription)")
            }
            if let name = args.string("name"), !name.isEmpty { track.name = name }
            track.startTimeOffset = max(0, args.double("start") ?? 0)
            track.volume = min(1, max(0, args.double("level") ?? 1))
            let added = track
            try change(bridge) { SoundDesk.addMusic(added, to: &$0) }
            return ["ok": true, "track": Self.value(added),
                    "note": .string("Added “\(added.name)”, \(SoundDesk.clock(added.duration))")]

        case "sound_music_update":
            let track = try args.requireString("track")
            let wanted = SoundDesk.MusicChange(name: args.string("name"), level: args.double("level"),
                                               muted: args.bool("muted"), start: args.double("start"))
            guard wanted != SoundDesk.MusicChange() else {
                throw EditError.invalid("sound_music_update: give at least one of name, level, muted, start.")
            }
            try change(bridge) { try SoundDesk.updateMusic(wanted, track: track, in: &$0) }
            let now = bridge.project.flatMap { project in SoundDesk.trackIndex(args.string("name") ?? track, in: project).map { project.soundtracks[$0] } }
            return ["ok": true, "track": now.map(Self.value) ?? .null, "note": .string("Changed “\(now?.name ?? track)”")]

        case "sound_music_remove":
            let track = try args.requireString("track")
            try change(bridge) { try SoundDesk.removeMusic(track: track, from: &$0) }
            return ["ok": true, "note": .string("Removed “\(track)”")]

        case "sound_notes_list":
            let notes = SoundDesk.notes(in: project, scene: args.string("scene"), kind: args.string("kind"))
            return ["total": Self.number(notes.count), "notes": .array(notes.map(Self.value)),
                    "note": .string("\(notes.count) sound note\(notes.count == 1 ? "" : "s")")]

        case "sound_note_add":
            let scene = try args.requireString("scene")
            let wanted = SoundDesk.NoteChange(kind: args.string("kind") ?? "ambient", description: try args.requireString("description"),
                                              level: args.int("level"), loop: args.bool("loop"),
                                              fadeIn: args.double("fadeIn"), fadeOut: args.double("fadeOut"))
            var id = ""
            try change(bridge) { id = try SoundDesk.addNote(wanted, toScene: scene, in: &$0) }
            if let path = args.string("file"), !path.isEmpty { try attach(path, toNote: id, bridge: bridge, tool: name) }
            return ["ok": true, "note_id": .string(id), "note": "Sound note added"]

        case "sound_note_update":
            let note = try args.requireString("note")
            let wanted = SoundDesk.NoteChange(kind: args.string("kind"), description: args.string("description"),
                                              level: args.int("level"), loop: args.bool("loop"),
                                              fadeIn: args.double("fadeIn"), fadeOut: args.double("fadeOut"))
            let file = args.values["file"]?.stringValue
            guard wanted != SoundDesk.NoteChange() || file != nil else {
                throw EditError.invalid("sound_note_update: give at least one thing to change.")
            }
            try change(bridge) { try SoundDesk.updateNote(wanted, note: note, in: &$0) }
            if let file {
                if file.isEmpty {
                    try change(bridge) { try SoundDesk.updateNote(.init(file: ""), note: note, in: &$0) }
                } else {
                    try attach(file, toNote: note, bridge: bridge, tool: name)
                }
            }
            return ["ok": true, "note_id": .string(note), "note": "Sound note changed"]

        case "sound_note_remove":
            let note = try args.requireString("note")
            try change(bridge) { try SoundDesk.removeNote(note, from: &$0) }
            return ["ok": true, "note": "Sound note removed"]

        case "sound_report":
            guard let kind = SoundDesk.Report(rawValue: try args.requireString("kind")) else {
                throw EditError.invalid("sound_report: kind is one of \(SoundDesk.Report.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            let text = SoundDesk.report(kind, for: project)
            let destination: URL
            if let path = args.string("path"), !path.isEmpty {
                destination = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            } else {
                guard let folder = bridge.projectFolder else {
                    throw EditError.conflict("sound_report: the project has not been saved yet.")
                }
                destination = folder.appendingPathComponent("exports", isDirectory: true).appendingPathComponent(kind.fileName)
            }
            do {
                try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: destination, atomically: true, encoding: .utf8)
            } catch {
                throw EditError.conflict("sound_report: could not write \(destination.path): \(error.localizedDescription)")
            }
            let rows = max(0, text.split(separator: "\n").count - 1)
            return ["ok": true, "path": .string(destination.path), "rows": Self.number(rows),
                    "note": .string("\(kind.title): \(rows) row\(rows == 1 ? "" : "s")")]

        default:
            throw EditError.invalid("\(name) is not a sound tool.")
        }
    }

    private func attach(_ path: String, toNote id: String, bridge: SoundProjectBridge, tool: String) throws {
        guard let folder = bridge.projectFolder else {
            throw EditError.conflict("\(tool): the project has not been saved yet, so a file cannot be attached.")
        }
        let relative: String
        do {
            relative = try SoundDesk.bringIn(URL(fileURLWithPath: (path as NSString).expandingTildeInPath), named: id,
                                             folder: SoundDesk.noteFolder, projectFolder: folder)
        } catch let problem as SoundDesk.Problem {
            throw EditError.notFound("\(tool): \(problem.message)")
        }
        try change(bridge) { try SoundDesk.updateNote(.init(file: relative), note: id, in: &$0) }
    }
}
