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
    /// A sound file in the project was rewritten: anything showing or playing it should read it again.
    func soundChanged(_ path: String)
    /// Performs a line again with a direction for a phrase of it (or for the
    /// whole line) and keeps each answer as a take not yet in use.
    func perform(line: String, phrase: String?, direction: String, count: Int) async throws -> [SoundTake]
    /// Makes a kept take the one in use: the whole of it, or only a phrase
    /// of it joined into the take in use. Returns the line's sound path.
    func useTake(_ take: String, line: String, phrase: String?) throws -> String
    /// Saves the open project to its file (DC-0172).
    func save() async throws
    /// Makes the picture of one shot (by its id) with the project's
    /// reference pictures and stores it on the shot (DC-0173). Returns the
    /// picture's path in the project.
    func makeShotPicture(_ shot: String) async throws -> String
    /// The reference pictures of the open project (DC-0174): a base picture
    /// per character, a primary picture per location and one for each time
    /// of day its scenes use, a front picture per costume, a concept
    /// picture per prop and a kept picture per named angle. In the order
    /// they have to be made. `all` false: only the ones that are missing.
    func referencePictures(all: Bool) -> [ReferencePictureJob]
    /// Makes one of them as the app's own buttons do and stores it on its
    /// owner. Returns the picture's path in the project.
    func makeReferencePicture(_ job: ReferencePictureJob) async throws -> String
    /// The in-app Assistant's tools: what the app's own chat can call.
    func assistantTools() -> [AssistantToolInfo]
    /// Runs one of the Assistant's tools at once, with no approval card,
    /// and returns what it answered.
    func runAssistantTool(_ name: String, arguments: Data) async throws -> String
}

/// One reference picture a project wants (DC-0174).
public struct ReferencePictureJob: Equatable, Sendable {
    /// "character", "location", "costume", "prop" or "angle".
    public var kind: String
    /// The character's id (character, costume), the location's id
    /// (location, angle) or the prop's id.
    public var owner: String
    /// The costume's id, the angle's id, or the location picture's name
    /// ("primary", "night", "golden_hour"…). Empty for a character or prop.
    public var item: String
    /// For people: "Iris Rao", "Echo Clinic: night", "Iris Rao: Audit Whites".
    public var name: String

    public init(kind: String, owner: String, item: String = "", name: String) {
        self.kind = kind; self.owner = owner; self.item = item; self.name = name
    }
}

/// One of the in-app Assistant's tools, as an outside agent sees it.
public struct AssistantToolInfo: Equatable, Sendable {
    public var name: String
    public var summary: String
    /// "reads", "changes" or "spends".
    public var does: String
    /// The lowest plan the app's own chat offers it on.
    public var plan: String
    public var parameters: EditValue
    public init(name: String, summary: String, does: String, plan: String, parameters: EditValue) {
        self.name = name
        self.summary = summary
        self.does = does
        self.plan = plan
        self.parameters = parameters
    }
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
    /// The most takes one sound_voice_change call will change: a take costs
    /// several times its own length, and a call should answer in minutes.
    public static let voiceChangeLimit = 12

    /// How a tool names one sound: by what it is in the project, or by path.
    static let targetParams: [EditParamSpec] = [
        EditParamSpec("line", .string, "A dialogue line's id: its voice take."),
        EditParamSpec("track", .string, "A music track, by name or id."),
        EditParamSpec("note", .string, "A sound note's id: its sound file."),
        EditParamSpec("path", .string, "A sound file's path inside the project folder.")
    ]

    private static let sceneParam = EditParamSpec("scene", .string, "A scene, by name or id. Default: the whole project.")

    /// How a tool says where a sound goes (DC-0190).
    private static let anchorParams: [EditParamSpec] = [
        EditParamSpec("anchor", .string, "Place it against this: the id of a line, action, narration, shot or scene (ids from project_timing with a scene, or project_list)."),
        EditParamSpec("edge", .choice, "Which edge of the anchor.", default: "start", options: ["start", "end"]),
        EditParamSpec("offset", .number, "Seconds from that edge. Negative is before it.", default: 0)
    ]

    public static let specs: [EditToolSpec] = [
        EditToolSpec(id: "sound_overview", category: category, title: "Read the project's sound",
                     summary: "The state of the open project's sound in one read: how many lines are voiced and directed, who has a voice, the music tracks, the sound notes, what is still missing, and the same counts scene by scene. Also which voice engine would speak the film's lines now (voiceEngine: the service, and for voices on this Mac how many lines go to each model) and who made the takes there are (takesMadeBy, counted from each take's record; a take made before the app kept records counts as Not recorded). Start here before any sound work.",
                     symbol: "waveform", readOnly: true),

        EditToolSpec(id: "sound_voices_list", category: category, title: "List the voice cast",
                     summary: "Every character with their voice, how it should sound (tone, personality, pace, accent, age, style notes), how many lines they speak, and the voice the app would choose for anyone without one. Also lists every voice that can be cast.",
                     symbol: "person.wave.2", readOnly: true),
        EditToolSpec(id: "sound_voice_set", category: category, title: "Set a character's voice",
                     summary: "Cast a character and shape how they sound. These are the same fields as the character's Voice page in the app, which is where a voice is defined. Give only what changes; an empty string clears a field. The voice is one from sound_voices_list. Every later take of this character uses it; existing takes are not re-made.",
                     params: [
                        EditParamSpec("character", .string, "The character, by name or id.", required: true),
                        EditParamSpec("voice", .string, "A voice name, such as Kore or Charon."),
                        EditParamSpec("tone", .string, "One or more of \(VoiceAttributes.tones.joined(separator: ", ")), separated by commas."),
                        EditParamSpec("personality", .string, "One of \(VoiceAttributes.personalities.joined(separator: ", "))."),
                        EditParamSpec("pace", .string, "One of \(VoiceAttributes.paces.joined(separator: ", "))."),
                        EditParamSpec("accent", .string, "For example British, Kerala Malayalam, New York."),
                        EditParamSpec("age", .string, "How old the voice sounds: Young, Middle-aged or Elderly."),
                        EditParamSpec("gender", .string, "male, female, neutral or other. A voice model on this Mac needs male or female to know whose voice to make."),
                        EditParamSpec("years", .number, "The character's age in years. A voice model on this Mac builds the voice from it."),
                        EditParamSpec("style", .string, "Free notes on the voice, such as \"calm and low, never raises it\".")
                     ], symbol: "person.crop.circle.badge.checkmark"),
        EditToolSpec(id: "sound_voice_candidates", category: category, title: "Make voices to choose from",
                     summary: "For dialogue voiced on this Mac: makes a few different voices from a character's description, each speaking the same line, and saves them as takes in the project. One of them is then made the character's voice with sound_voice_choose, after which every line of that character copies it and the character sounds like one person on every line. Free; a few seconds a voice. You cannot hear them: tell the person where the takes are and let them choose, or choose the first and say so.",
                     params: [
                        EditParamSpec("character", .string, "The character, by name or id.", required: true),
                        EditParamSpec("count", .integer, "How many voices.", default: 3, min: 1, max: 6),
                        EditParamSpec("line", .string, "The words they speak, 8 to 26 words. Default: one of the character's own lines."),
                        EditParamSpec("round", .integer, "Give 1, 2, 3 … to hear other voices from the same description.", default: 0, min: 0, max: 50)
                     ], symbol: "person.wave.2"),
        EditToolSpec(id: "sound_voice_choose", category: category, title: "Choose a character's voice",
                     summary: "Makes one of the takes from sound_voice_candidates the character's voice. From then on every line of theirs voiced on this Mac copies it (the voice-copying model must be downloaded: sound_voice_model_download model copy). Takes already made are not re-made: voice the lines again to hear them in the chosen voice.",
                     params: [
                        EditParamSpec("character", .string, "The character, by name or id.", required: true),
                        EditParamSpec("candidate", .integer, "Which take, 1 for the first.", required: true, min: 1, max: 6)
                     ], symbol: "checkmark.seal"),
        EditToolSpec(id: "sound_voice_sample", category: category, title: "Use a recording as a character's voice",
                     summary: "Makes a recording of someone speaking (an actor) the character's voice reference. Up to the first 15 seconds of speech are kept in the project, cut at a pause, with the silence at both ends removed. Two models can use it. With the words spoken in the kept part given, exactly, every line of that character voiced on this Mac copies that voice (the voice-copying model must be downloaded: sound_voice_model_download model copy; it is shown the sound and its words together, and it does not reach lines in an Indian script, which svara-TTS speaks). With or without words, the voice changer changes takes already made into that voice, in any language (sound_voice_change). Takes already made are not re-made. Use a person's voice only with their permission.",
                     params: [
                        EditParamSpec("character", .string, "The character, by name or id.", required: true),
                        EditParamSpec("path", .string, "The recording, a sound file on this Mac, as an absolute path. ~ is expanded.", required: true),
                        EditParamSpec("words", .string, "The words spoken in the recording, as they are said. When the recording is longer than 15 seconds, only the words of the part that is kept. Leave out to keep the recording for the voice changer alone.")
                     ], symbol: "waveform.badge.mic"),
        EditToolSpec(id: "sound_voice_release", category: category, title: "Stop copying a chosen voice",
                     summary: "The character's voice is made from their description on every line again. The chosen take's file is left in the project.",
                     params: [EditParamSpec("character", .string, "The character, by name or id.", required: true)],
                     symbol: "xmark.seal"),
        EditToolSpec(id: "sound_voices_cast", category: category, title: "Cast everyone without a voice",
                     summary: "Give every character with no voice one of their own, chosen by gender and age, avoiding voices other characters hold. Characters already cast are untouched.",
                     symbol: "person.3"),

        EditToolSpec(id: "sound_lines_list", category: category, title: "List dialogue lines",
                     summary: "Dialogue lines in story order with their id, scene, speaker, text, tags, delivery direction and voice take. For a line with a take, madeBy says who made it in one sentence and maker gives the same as fields (service, model, modelId, voice, online, made; for a file its name; for a changed take what it was changed from and to). A take made before the app kept this says Not recorded: the app never works it out from the settings. newTakeBy is the model a new take would be made by now, which can differ. Filter by scene, character, or what is missing.",
                     params: [
                        sceneParam,
                        EditParamSpec("character", .string, "Only this character's lines."),
                        EditParamSpec("show", .choice, "Which lines.", default: "all", options: SoundDesk.LineFilter.allCases.map(\.rawValue)),
                        EditParamSpec("limit", .integer, "How many lines at most.", default: 200, min: 1, max: 1000)
                     ], symbol: "text.bubble", readOnly: true),
        EditToolSpec(id: "sound_line_direct", category: category, title: "Write a line's direction",
                     summary: "Set how one line is spoken, as a direction to the voice: emotion and its strength, volume, pace, pauses (\"low and shaken, holding back tears, slows on the last words\"). Written in English whatever the line's language. An empty direction clears it. With marked, also mark momentary sounds inside the line's words for a voice model that reads them (Gemini 3.8 Flash TTS): the line's own words, unchanged, with English tags in angle brackets where a sound happens, such as <sigh>, <laugh>, <gasp>, <short pause>, <long pause>. The script's text is not changed. Give direction, marked, or both. The take is not re-made; call sound_lines_voice with regenerate.",
                     params: [
                        EditParamSpec("line", .string, "The line's id from sound_lines_list.", required: true),
                        EditParamSpec("direction", .string, "How the line is spoken."),
                        EditParamSpec("marked", .string, "The line's words exactly as written, with sounds in angle brackets where they happen. An empty text clears the marks. Refused when a word differs from the line or a tag is not a sound the model knows.")
                     ], symbol: "theatermasks"),
        EditToolSpec(id: "sound_lines_direct", category: category, title: "Direct lines from their scenes",
                     summary: "Have the text service read each scene and write a delivery direction for its lines, with the whole scene and each speaker's voice in view. One paid text request per scene. Lines that already have a direction are kept unless replace is true.",
                     params: [
                        sceneParam,
                        EditParamSpec("lines", .list, "Line ids. Default: every line in the scene, or the project."),
                        EditParamSpec("replace", .boolean, "Write over directions that are already there.", default: false)
                     ], symbol: "wand.and.stars"),
        EditToolSpec(id: "sound_lines_voice", category: category, title: "Voice dialogue lines",
                     summary: "Make voice takes for lines, each in its character's voice and following its direction. SPENDS about $0.30 per 1,000 characters of dialogue with an online service (with Gemini 3.8 Flash TTS about $0.002 for 10 seconds of audio through 2026, $0.0045 from 2027); the result reports the cost. A line with sounds marked in it (sound_line_direct with marked) is spoken with them by a Gemini 3.8 model. Give a scene, a character or line ids; by default only lines with no take are voiced. At most \(voiceLimit) lines per call: call again for more. Characters with no voice are cast first.",
                     params: [
                        sceneParam,
                        EditParamSpec("character", .string, "Only this character's lines."),
                        EditParamSpec("lines", .list, "Line ids. Overrides scene and character."),
                        EditParamSpec("regenerate", .boolean, "Re-make takes that already exist.", default: false),
                        EditParamSpec("direct", .boolean, "Write missing directions from the scene first.", default: true)
                     ], symbol: "waveform.badge.plus"),
        EditToolSpec(id: "sound_line_use_file", category: category, title: "Use a sound file as a line's take",
                     summary: "Makes a sound file on this Mac the take a line plays: a recording of an actor, or a take made elsewhere. The file is read (\(LineFile.kindsInWords)) and written into the project as a 16-bit WAV at its own rate; the file itself is only read, never moved or changed. The take the line had is kept among its takes (sound_takes_list) and sound_take_use puts it back. The new take is of kind recorded and its maker is the file. The line then lasts as long as the file on the Timeline and in Playback. Refused, with the reason: a path with no file, a file that cannot be read as sound, one that is silent, one longer than \(LineFile.length(LineFile.longestSeconds)). Free; nothing leaves this Mac.",
                     params: [
                        EditParamSpec("line", .string, "The line's id from sound_lines_list.", required: true),
                        EditParamSpec("path", .string, "The sound file, as an absolute path. ~ is expanded.", required: true)
                     ], symbol: "waveform.badge.plus"),
        EditToolSpec(id: "sound_line_effects", category: category, title: "Put a sound on a line's take",
                     summary: "Puts sound effects on the take a line plays: a one-click sound by name, or one with some of its settings changed (sound_effects shows them all). It is what \"Shape the Sound…\" does in the app. The sound goes on the take as it was before any sound was put on it, never on top of an earlier one: call it again to change the sound, and with \"As recorded\" to take the sound off. Nothing is changed in place. The result is kept as a new take of kind shaped that remembers the take it was made from (madeFrom) and its settings (sound); the take as it was stays among the line's takes (sound_takes_list) and sound_take_use puts any of them back. The result is one channel, 16-bit, at the take's own rate, at the sound's loudness with no sample above its ceiling, and the line then lasts as long as it does: with a room or an echo that is the words plus the time they ring on. Who made the take stays who made it, with the sound's name added. Refused, with the reason and nothing changed: a line with no take, a take whose file is missing, As recorded for a take that has no sound on it, a setting that is not one. Fast: a few seconds of voice take well under a second. Free; nothing leaves this Mac. Whether it sounds right is for a person's ears: nobody has judged it until someone listens.",
                     params: [
                        EditParamSpec("line", .string, "The line's id from sound_lines_list.", required: true),
                        EditParamSpec("sound", .choice, "The one-click sound to start from. As recorded takes the sound off. sound_effects says what each does.", default: .string(VoiceSound.cleanVoice.name), options: VoiceSound.all.map(\.name)),
                        EditParamSpec("settings", .object, "Only the settings that differ from that sound, in the shape sound_effects shows: {\"room\": {\"on\": true, \"kind\": \"cathedral\", \"amount\": 0.3}}. A key that is not a setting, or a value of the wrong kind, is refused; a figure outside its range is brought to the nearer end.")
                     ], symbol: "slider.horizontal.3"),
        EditToolSpec(id: "sound_line_clear_take", category: category, title: "Discard a line's take",
                     summary: "Forget a line's voice take so the line counts as unvoiced again. The file stays in the project folder.",
                     params: [EditParamSpec("line", .string, "The line's id.", required: true)], symbol: "waveform.slash"),

        EditToolSpec(id: "sound_film_mix", category: category, title: "What is heard, and when",
                     summary: "Every sound of the film on the film's clock, in the order it starts: voice takes, music tracks and sound notes, each with when it starts and ends, how much of that is heard, its level, fades and loop, how it was placed, what is being said and which shot is on screen when it starts, and anything that would stop it being heard as written. This is what Playback plays. Read it after placing a sound to check where it landed. Changes nothing.",
                     params: [
                        sceneParam,
                        EditParamSpec("from", .seconds, "Only sounds that are still going at or after this second of the film.", min: 0),
                        EditParamSpec("to", .seconds, "Only sounds that start before this second of the film.", min: 0),
                        EditParamSpec("kind", .choice, "Only this kind.", options: FilmSound.Kind.allCases.map(\.rawValue)),
                        EditParamSpec("problems", .boolean, "Only sounds with something wrong.", default: false)
                     ], symbol: "waveform.path", readOnly: true),

        EditToolSpec(id: "sound_music_list", category: category, title: "List the music",
                     summary: "The project's music tracks (name, start, length, level, fades, muted, file) and every music cue written into a scene.",
                     symbol: "music.note.list", readOnly: true),
        EditToolSpec(id: "sound_music_add", category: category, title: "Add a music track",
                     summary: "Bring a music file on this Mac into the project as a track: a background score laid under the film. It plays in Playback from where it starts, at its level, fading in and out as set, and is offered to the Editor as a music source. A track stays at its second of the film: it does not move when lines change length. Give start, or an anchor (resolved to a second now). For music that belongs to one scene and should move with it, use sound_note_add with kind music and a file.",
                     params: [
                        EditParamSpec("path", .string, "The file, as an absolute path.", required: true),
                        EditParamSpec("name", .string, "A name for the track. Default: the file's name."),
                        EditParamSpec("start", .seconds, "Where it starts, as a second of the film.", default: 0, min: 0),
                        EditParamSpec("level", .number, "Level, 0 to 1. Under dialogue, 0.15 to 0.35 keeps the voices clear.", default: 1, min: 0, max: 1),
                        EditParamSpec("fadeIn", .seconds, "Seconds to come up to its level.", default: 0, min: 0),
                        EditParamSpec("fadeOut", .seconds, "Seconds to go down to silence at its end.", default: 0, min: 0)
                     ] + anchorParams, symbol: "plus.circle"),
        EditToolSpec(id: "sound_music_update", category: category, title: "Change a music track",
                     summary: "Rename a track, set its level or its fades, mute it, or move where it starts (a second of the film, or an anchor resolved to a second now). Give only what changes.",
                     params: [
                        EditParamSpec("track", .string, "The track, by name or id.", required: true),
                        EditParamSpec("name", .string, "New name."),
                        EditParamSpec("level", .number, "Level, 0 to 1.", min: 0, max: 1),
                        EditParamSpec("muted", .boolean, "Mute or unmute."),
                        EditParamSpec("start", .seconds, "Where it starts, as a second of the film.", min: 0),
                        EditParamSpec("fadeIn", .seconds, "Seconds to come up to its level.", min: 0),
                        EditParamSpec("fadeOut", .seconds, "Seconds to go down to silence at its end.", min: 0)
                     ] + anchorParams, symbol: "slider.horizontal.3"),
        EditToolSpec(id: "sound_music_remove", category: category, title: "Remove a music track",
                     summary: "Take a music track off the project's timeline. The file stays in the project folder.",
                     params: [EditParamSpec("track", .string, "The track, by name or id.", required: true)], symbol: "minus.circle"),

        EditToolSpec(id: "sound_notes_list", category: category, title: "List sound notes",
                     summary: "The sounds written into scenes: ambience, music cues, effects and voice effects, each with its level, loop, fades, whether a sound file is attached, and when it starts and ends on the film's clock.",
                     params: [
                        sceneParam,
                        EditParamSpec("kind", .choice, "Only this kind.", options: SoundDesk.noteKinds)
                     ], symbol: "speaker.wave.2", readOnly: true),
        EditToolSpec(id: "sound_note_add", category: category, title: "Add a sound note",
                     summary: "Put a sound into the film: what is heard and what it does for the moment (\"rain on a tin roof, steady, closing the room in\"). Kinds: ambient (a bed under the scene), music (music for this scene), effects (a spot sound), dialogue_sfx (a treatment of a voice, such as a phone or a radio). With a file it is heard in Playback where the Timeline draws it, at its level, looping and fading as set. Where it goes: give anchor (with edge and offset) to place it against a line, action, narration, shot or scene, and it moves with that when lines change length; or give at to pin it at a second of the film; with neither, an ambience runs under its whole scene and any other kind sits at the end of the scene. The answer says where it landed and what is being said there.",
                     params: [
                        EditParamSpec("scene", .string, "The scene, by name or id. Not needed with anchor or at."),
                        EditParamSpec("description", .string, "The sound.", required: true),
                        EditParamSpec("kind", .choice, "What kind of sound.", default: "ambient", options: SoundDesk.noteKinds),
                        EditParamSpec("level", .integer, "Level, 0 to 100. A bed under dialogue: 15 to 35. A spot effect: 60 to 100.", default: 100, min: 0, max: 100),
                        EditParamSpec("loop", .boolean, "Repeats for as long as it runs.", default: false),
                        EditParamSpec("fadeIn", .seconds, "Fade in.", default: 0, min: 0),
                        EditParamSpec("fadeOut", .seconds, "Fade out.", default: 0, min: 0),
                        EditParamSpec("file", .string, "A sound file on this Mac to attach, as an absolute path."),
                        EditParamSpec("at", .seconds, "Pin it at this second of the film. It stays there.", min: 0),
                        EditParamSpec("length", .seconds, "How long it runs. Default: its file's length; an ambience runs to the end of its scene.", min: 0)
                     ] + anchorParams, symbol: "plus.bubble"),
        EditToolSpec(id: "sound_note_update", category: category, title: "Change a sound note",
                     summary: "Change a sound note's description, kind, level, loop or fades, attach a sound file to it (an absolute path; it is copied into the project; an empty file detaches it), or move it: anchor (with edge and offset) places it against a line, action, narration, shot or scene and it moves with that; at pins it at a second of the film; unplace puts it back at its place in the scene. A note placed in another scene moves to that scene. Give only what changes. The answer says where it is now.",
                     params: [
                        EditParamSpec("note", .string, "The note's id from sound_notes_list.", required: true),
                        EditParamSpec("description", .string, "The sound."),
                        EditParamSpec("kind", .choice, "What kind of sound.", options: SoundDesk.noteKinds),
                        EditParamSpec("level", .integer, "Level, 0 to 100.", min: 0, max: 100),
                        EditParamSpec("loop", .boolean, "Repeats for as long as it runs."),
                        EditParamSpec("fadeIn", .seconds, "Fade in.", min: 0),
                        EditParamSpec("fadeOut", .seconds, "Fade out.", min: 0),
                        EditParamSpec("file", .string, "A sound file to attach, or an empty string to detach."),
                        EditParamSpec("at", .seconds, "Pin it at this second of the film. It stays there.", min: 0),
                        EditParamSpec("length", .seconds, "How long it runs. 0 takes a length set by hand away.", min: 0),
                        EditParamSpec("unplace", .boolean, "Take away its pin or anchor.")
                     ] + anchorParams, symbol: "pencil"),
        EditToolSpec(id: "sound_note_remove", category: category, title: "Remove a sound note",
                     summary: "Delete a sound note from its scene. An attached file stays in the project folder.",
                     params: [EditParamSpec("note", .string, "The note's id.", required: true)], symbol: "trash"),

        EditToolSpec(id: "sound_file_info", category: category, title: "Measure a sound",
                     summary: "Facts about one sound in the project: its length, rate and channels, its loudest moment and average level in dB, where its pauses are (for placing edits between words), and whether an earlier version is kept. Name the sound by what it is: a dialogue line's take, a music track, a sound note's file, or a path in the project folder.",
                     params: SoundTools.targetParams, symbol: "waveform.badge.magnifyingglass", readOnly: true),
        EditToolSpec(id: "sound_file_edit", category: category, title: "Edit a sound",
                     summary: "Change one sound in the project and save it: a list of edits applied in order, exactly the edits the waveform editor makes. Times are in seconds from the start of the sound as it is when that edit runs (an earlier delete moves everything after it). ops: delete, keep (keep only from..to), silence, pause (insert silence at `from` for `seconds`), gain (`db`, on from..to or the whole sound), fade_in and fade_out (from..to, or the first or last half second), normalize (to −1 dB peak), reverse, trim_silence (cut the silent ends: everything under −50 dB), trim_speech (for a voice take: cut it down to its words, leaving 50 ms at each end; this also removes the hiss a copied voice leaves before and after the words, which trim_silence does not), speed (`rate` 0.5–2 without changing pitch, and/or `semitones` of pitch; the whole sound). The first version of the file is kept and can be put back with sound_file_restore.",
                     params: SoundTools.targetParams + [
                        EditParamSpec("edits", .list, "The edits, in order: {\"op\": \"fade_in\", \"from\": 0, \"to\": 0.3}, {\"op\": \"gain\", \"db\": 3}, …", required: true)
                     ], symbol: "waveform.path.ecg"),
        EditToolSpec(id: "sound_file_restore", category: category, title: "Put a sound back as it first was",
                     summary: "Undo every saved edit to a sound: the first version, kept beside the file, is put back.",
                     params: SoundTools.targetParams, symbol: "arrow.uturn.backward.circle"),
        EditToolSpec(id: "sound_effects", category: category, title: "Read the sound effects",
                     summary: "The effects the app can put on a voice, made with macOS's own audio units on this Mac: \"As recorded\" and the seven one-click sounds (Clean voice, Warm narrator, Small room, Large hall, Telephone, Radio, Echo), each with one sentence (says), what it does stage by stage (does) and its settings as sound_effects_file takes them; the thirteen rooms and the characters to choose from; and the range every figure is kept inside. Every sound but As recorded ends at the same loudness (-16 LUFS) with no sample above its ceiling (-1 dBFS). Free; nothing leaves this Mac. Whether a sound is right is for a person's ears: the settings come from measurement, and nobody has judged one until someone listens.",
                     symbol: "slider.horizontal.3", readOnly: true),
        EditToolSpec(id: "sound_effects_file", category: category, title: "Put effects on any sound file",
                     summary: "Puts sound effects on any sound file of a voice on this Mac and writes the result as a new WAV file: a one-click sound by name, or a one-click sound with some of its settings changed. For sound that is not a line of the open project: no project has to be open and none is changed, and the source is only read. The result is one channel, 16-bit, at the source's own rate, at the sound's loudness with no sample above its ceiling (As recorded copies the file instead); unless its speed is changed it is as long as the source and lines up with it, plus, with an echo or a room, the time they ring on. Fast: a line of a few seconds takes well under a second. A file that is already at path is kept, unless overwrite is true, so a list of files can be resumed. Free; nothing leaves this Mac. Nobody has listened to the result until a person does.",
                     params: [
                        EditParamSpec("source", .string, "The sound file to read, as an absolute path. ~ is expanded. WAV, AIFF, CAF, MP3 or M4A.", required: true),
                        EditParamSpec("path", .string, "The WAV file to write, as an absolute path. Its folder is made if needed. Never the source.", required: true),
                        EditParamSpec("sound", .choice, "The one-click sound to start from. sound_effects says what each does.", default: .string(VoiceSound.cleanVoice.name), options: VoiceSound.all.map(\.name)),
                        EditParamSpec("settings", .object, "Only the settings that differ from that sound, in the shape sound_effects shows: {\"room\": {\"on\": true, \"kind\": \"cathedral\", \"amount\": 0.3}}. A key that is not a setting, or a value of the wrong kind, is refused; a figure outside its range is brought to the nearer end."),
                        EditParamSpec("overwrite", .boolean, "Make it again even when the file is already there.", default: false)
                     ], symbol: "waveform.badge.plus"),

        EditToolSpec(id: "sound_line_words", category: category, title: "Find a line's words in its take",
                     summary: "Where each word of a dialogue line falls in its voice take, in seconds, and where the pauses are. Use it to choose a phrase to direct, or to place an edit between words. The times are an estimate made from the pauses in the sound, close enough to choose a phrase, not to cut on a syllable.",
                     params: [EditParamSpec("line", .string, "The line's id.", required: true)],
                     symbol: "text.word.spacing", readOnly: true),
        EditToolSpec(id: "sound_takes_list", category: category, title: "List a line's takes",
                     summary: "Every performance of a dialogue line that has been kept: which is in use, how each was directed, what was asked for, and who made it (madeBy in words, maker as fields; Not recorded for a take kept before the app recorded this). inUseMadeBy is who made the sound the line plays now. Also the line's direction as a whole and the directions given to phrases of it.",
                     params: [EditParamSpec("line", .string, "The line's id.", required: true)],
                     symbol: "square.stack.3d.down.right", readOnly: true),
        EditToolSpec(id: "sound_line_perform", category: category, title: "Direct a line, or part of it",
                     summary: "Direct the performance like an actor's: have a dialogue line spoken again with a direction for one phrase of it (\"the voice breaking, close to tears\" on \"then whose is it\"), or, with no phrase, for the whole line. The direction is in plain words: the emotion and its strength, volume, pace, a pause or a breath, a word to lean on; it should fit the character and what the scene needs at that moment. Returns `count` answers as takes that are NOT yet in use; listen with sound_file_info or choose with sound_take_use. SPENDS: each answer is one voice call for the line, about $0.30 per 1,000 characters.",
                     params: [
                        EditParamSpec("line", .string, "The line's id.", required: true),
                        EditParamSpec("direction", .string, "How it should be spoken.", required: true),
                        EditParamSpec("phrase", .string, "The words of the line the direction is for, as written in the line. Leave out to direct the whole line."),
                        EditParamSpec("count", .integer, "How many answers to make.", default: 3, min: 1, max: 5)
                     ], symbol: "wand.and.stars"),
        EditToolSpec(id: "sound_take_use", category: category, title: "Choose a take",
                     summary: "Make one of a line's kept takes the take in use. With a phrase, only those words are taken from it and joined into the take in use with a short blend, leaving the rest of the performance as it was; without one, the whole take replaces it. The line's direction is updated to the one the take was made with. The take that was in use stays in the list.",
                     params: [
                        EditParamSpec("line", .string, "The line's id.", required: true),
                        EditParamSpec("take", .string, "The take's id from sound_takes_list or sound_line_perform, such as take-3.", required: true),
                        EditParamSpec("phrase", .string, "Take only these words from it.")
                     ], symbol: "checkmark.circle"),

        EditToolSpec(id: "sound_voice_engine", category: category, title: "Read what voices dialogue",
                     summary: "Which voice service speaks dialogue now (google, elevenlabs, or device = a model on this Mac), and for this Mac the downloadable voice models: Qwen3-TTS Voice Design (builds each character's voice from their description; English and nine other major languages) and svara-TTS (19 Indian languages including Malayalam and Hindi; one man's and one woman's voice per language; emotion as happy, sad, anger or fear). For each: whether it is downloaded, its size, and whether it is the preferred one. It reads nothing from the project.",
                     symbol: "cpu", readOnly: true),
        EditToolSpec(id: "sound_voice_engine_set", category: category, title: "Choose what voices dialogue",
                     summary: "Set the app-wide voice service for dialogue, which model on this Mac speaks lines either model could, and which of Google's models speaks when the service is google. A line in an Indian script always goes to svara-TTS on this Mac whatever is preferred; online, Google's models speak it themselves. Voicing on this Mac is free and sends nothing to a server. Give at least one of service, preferred, model.",
                     params: [
                        EditParamSpec("service", .choice, "google and elevenlabs are online and paid; device is a downloaded model on this Mac.", options: ["google", "elevenlabs", "device"]),
                        EditParamSpec("preferred", .choice, "The model on this Mac for lines either could speak.", options: ["qwen", "svara"]),
                        EditParamSpec("model", .choice, "Google's voice model. gemini-3.8-flash-tts speaks over 130 languages including Malayalam, takes the line's direction beside its words and reads inline sounds; gemini-3.8-flash-lite-tts is cheaper; default leaves the choice to the server.", options: ["default"] + OnlineVoiceModel.named)
                     ], symbol: "switch.2"),
        EditToolSpec(id: "sound_voice_model_download", category: category, title: "Download a voice model",
                     summary: "Download a voice model to this Mac so dialogue can be voiced without a server: qwen (about 3.1 GB) or svara (about 3.6 GB with its decoder). Returns when the download is finished, which takes minutes; a model already here returns at once. Needs the download's size plus 2 GB free.",
                     params: [EditParamSpec("model", .choice, "Which model. copy is the voice-copying model that keeps a character's chosen voice the same on every line.", required: true, options: ["qwen", "svara", "copy"])],
                     symbol: "arrow.down.circle"),
        EditToolSpec(id: "sound_voice_model_remove", category: category, title: "Remove a voice model",
                     summary: "Delete a downloaded voice model's files from this Mac. It can be downloaded again. Takes already made with it are kept.",
                     params: [EditParamSpec("model", .choice, "Which model. copy is the voice-copying model that keeps a character's chosen voice the same on every line.", required: true, options: ["qwen", "svara", "copy"])],
                     symbol: "trash"),
        EditToolSpec(id: "sound_line_voice_plan", category: category, title: "See how a line will be voiced",
                     summary: "For one line, with the settings as they are: the service and model that will speak it, whether that is free, and for a model on this Mac exactly what it will be told: the voice description built from the character (gender, age, cast voice, tone, personality, pace, accent, style) and the line's emotion for Qwen3-TTS, or the language voice and emotion tag for svara-TTS. Says what is missing when the line cannot be voiced. Read this before voicing to check a character will sound right; change the character with sound_voice_set and the emotion with sound_line_direct.",
                     params: [EditParamSpec("line", .string, "The line's id.", required: true)],
                     symbol: "text.magnifyingglass", readOnly: true),

        EditToolSpec(id: "sound_takes_export", category: category, title: "Write the takes as files",
                     summary: "Write the voice takes of the film as plain sound files in a folder: one WAV per line, or one per scene with its lines in order and \(TakeExport.gap) s between them. Every file is 24 kHz, mono, 16-bit. A list, lines.csv, is written beside them: each line's number, id, scene, speaker, text, marked text, direction, voice, file, where it starts and ends in the file, and its status (exported, no take, take file missing). Files of the same name are written over. The project is not changed.",
                     params: [
                        EditParamSpec("folder", .string, "Where to write. An absolute path, or a name inside the project folder. Default: audio_out in the project folder."),
                        EditParamSpec("by", .choice, "One file for each line, or one for each scene.", default: "line", options: TakeExport.Grouping.allCases.map(\.rawValue)),
                        sceneParam,
                        EditParamSpec("character", .string, "Only this character's lines.")
                     ], symbol: "square.and.arrow.up.on.square"),
        EditToolSpec(id: "sound_speak", category: category, title: "Speak any text into a file",
                     summary: "Speak a text with one of Google's voices and save it as a WAV file (24 kHz, mono, 16-bit) anywhere on this Mac. For words that are not a line of the open project: another project's script, a trailer, a test of a voice. No project has to be open. SPENDS: Gemini 3.8 Flash TTS costs about $0.002 for 10 seconds of audio through 2026, about $0.0045 from 2027. The text is spoken exactly as given, in its own language; how it is spoken goes in direction, and momentary sounds go inside the text as English tags in angle brackets (<sigh>, <laugh>, <short pause>). A file that is already there is kept and nothing is spent, unless overwrite is true, so a list of lines can be run again after a failure.",
                     params: [
                        EditParamSpec("text", .string, "The words to speak, in any language the model speaks.", required: true),
                        EditParamSpec("path", .string, "The WAV file to write, as an absolute path. ~ is expanded. Its folder is made if needed.", required: true),
                        EditParamSpec("voice", .string, "One of Google's voices, such as Kore, Charon, Puck, Zephyr, Leda, Orus, Sulafat, Gacrux. sound_voices_list has them all.", default: "Kore"),
                        EditParamSpec("direction", .string, "How it is spoken, in English: \"sad and quiet\", \"angry, fast\"."),
                        EditParamSpec("model", .choice, "Which of Google's voice models. default is the one chosen for dialogue, else gemini-3.8-flash-tts.", default: "default", options: ["default"] + OnlineVoiceModel.named),
                        EditParamSpec("overwrite", .boolean, "Speak it again even when the file is already there.", default: false)
                     ], symbol: "waveform.badge.mic"),

        EditToolSpec(id: "sound_voice_changer", category: category, title: "Read the voice changer",
                     summary: "The voice changer on this Mac (Seed-VC): whether it is set up, the folder it runs from and exactly what that folder lacks if it cannot run, whether its program is started, and what is known about it. A voice changer does not read text: it takes a take that is already voiced and a short recording of another voice, and gives the take back in that voice with the same words and timing, in any language. With a project open it also lists each character: whether they have a voice reference, how many of their lines have takes, and how many of those are already changed. Its download entry says whether the app has downloaded Seed-VC, how far a running download is and why one failed. Free; nothing leaves this Mac.",
                     symbol: "person.wave.2", readOnly: true),
        EditToolSpec(id: "sound_voice_changer_set", category: category, title: "Set up the voice changer",
                     summary: "Tell the app where Seed-VC is installed on this Mac, or stop its program. For a Seed-VC that is already on this Mac; on a Mac without one, sound_voice_changer_download fetches it. The folder must already work by itself: it holds Seed-VC's inference.py, its own Python environment (.venv/bin/python) and its weights (checkpoints). The app starts the folder's own Python as a separate program (Seed-VC is GPL-3.0). The answer says what a folder lacks. Give folder or stop.",
                     params: [
                        EditParamSpec("folder", .string, "The Seed-VC folder, as an absolute path. ~ is expanded. An empty string forgets the folder."),
                        EditParamSpec("stop", .boolean, "Stop the changer's program and free its memory (\(VoiceChanger.memoryWords)). It starts again with the next take.", default: false)
                     ], symbol: "folder.badge.gearshape"),
        EditToolSpec(id: "sound_voice_changer_download", category: category, title: "Download the voice changer",
                     summary: "Downloads Seed-VC onto this Mac so the voice changer works without anything being installed by hand: an installer, Seed-VC's program at one fixed version, a Python of its own with its packages, and the weights of its 44.1 kHz model. About \(VoiceChangerDownload.size(SeedVCRecipe.shipped.downloadBytes)) comes over the network and it takes about \(VoiceChangerDownload.size(SeedVCRecipe.shipped.diskBytes)) on disk, in the app's own folder; every piece is checked against a known checksum before it is used. start answers at once and the download goes on in the app: read sound_voice_changer for how far it is (download.state, download.percent, download.detail) and wait until download.state is done. It ends by changing one test take and making the downloaded folder the one the changer runs from. A download that was stopped or failed carries on from the step it had reached. cancel stops it and keeps what is finished. remove deletes everything the download put on this Mac, never a folder chosen with sound_voice_changer_set. Needs Apple silicon and the network; Seed-VC is a GPL-3.0 program fetched from its public source and run separately, and the app does not contain it.",
                     params: [
                        EditParamSpec("action", .choice, "start begins or carries on, cancel stops a running download, remove deletes the download from this Mac.", default: "start", options: ["start", "cancel", "remove"])
                     ], symbol: "arrow.down.circle"),
        EditToolSpec(id: "sound_voice_change", category: category, title: "Change takes to a character's reference voice",
                     summary: "Changes takes that are already voiced into their character's reference voice (the recording or chosen voice from sound_voice_sample or sound_voice_choose): the same words and timing, the reference's voice. Works on any language, Malayalam included, because no text is read. The take it was made from is kept and sound_voice_change_undo puts it back. Give a character (all their voiced lines not yet in the reference voice) or line ids. SLOW: \(VoiceChanger.speedWords) on an M3 Max (a 3-second line takes about 20 seconds), plus about \(Int(VoiceChanger.loadingSeconds)) seconds once to load; at most \(voiceChangeLimit) takes a call, and the answer says how many remain, so call again until remaining is 0. Free. Nobody has checked the result by ear until a person listens: change three lines first and have them heard. Use a voice only with its owner's permission.",
                     params: [
                        EditParamSpec("character", .string, "The character whose takes to change, by name or id."),
                        EditParamSpec("lines", .list, "Line ids. Each is changed to its own character's reference voice. Overrides character."),
                        EditParamSpec("again", .boolean, "Also change takes that are already in the reference voice (after the settings below change).", default: false),
                        EditParamSpec("steps", .integer, "Diffusion steps. More is a little cleaner and slower.", default: 30, min: 10, max: 100),
                        EditParamSpec("semitones", .integer, "Raise or lower the changed voice.", default: 0, min: -12, max: 12),
                        EditParamSpec("matchPitch", .boolean, "Move the take's pitch to the reference's range.", default: true)
                     ], symbol: "person.wave.2"),
        EditToolSpec(id: "sound_voice_change_undo", category: category, title: "Put back the takes from before a voice change",
                     summary: "Makes the take each line had before its voice was changed the take in use again. The changed takes stay in each line's takes (sound_takes_list) and can be used again with sound_take_use. Lines that do not play a changed take are left alone. Give a character or line ids.",
                     params: [
                        EditParamSpec("character", .string, "The character whose takes to put back, by name or id."),
                        EditParamSpec("lines", .list, "Line ids. Overrides character.")
                     ], symbol: "arrow.uturn.backward.circle"),
        EditToolSpec(id: "sound_voice_change_file", category: category, title: "Change the voice of any sound file",
                     summary: "Changes any recording of speech on this Mac into the voice of any reference recording and writes the result as a WAV file (44.1 kHz, mono, 16-bit, at the level of the source). For sound that is not a line of the open project: another project's takes, a narration, a test of a reference. No project has to be open and no project is changed. The source keeps its words and timing; the reference is 1 to 30 seconds of the voice to sound like, and its first 25 seconds are used. SLOW: \(VoiceChanger.speedWords) on an M3 Max, plus about \(Int(VoiceChanger.loadingSeconds)) seconds when the program has to start. A file that is already there is kept, unless overwrite is true, so a list of files can be resumed. Free. Use a voice only with its owner's permission.",
                     params: [
                        EditParamSpec("source", .string, "The recording to change, as an absolute path. ~ is expanded. WAV, AIFF, MP3 or M4A.", required: true),
                        EditParamSpec("reference", .string, "A recording of the voice to sound like, as an absolute path.", required: true),
                        EditParamSpec("path", .string, "The WAV file to write, as an absolute path. Its folder is made if needed.", required: true),
                        EditParamSpec("overwrite", .boolean, "Change it again even when the file is already there.", default: false),
                        EditParamSpec("steps", .integer, "Diffusion steps. More is a little cleaner and slower.", default: 30, min: 10, max: 100),
                        EditParamSpec("semitones", .integer, "Raise or lower the changed voice.", default: 0, min: -12, max: 12),
                        EditParamSpec("matchPitch", .boolean, "Move the source's pitch to the reference's range.", default: true)
                     ], symbol: "waveform.path.badge.plus"),
        EditToolSpec(id: "sound_report", category: category, title: "Write a sound list",
                     summary: "Write one of the lists a sound team is handed, as a CSV file in the project's exports folder: dialogue (every line with speaker, direction and take), voices (the cast and how each sounds), music (tracks and music cues), sound (ambience and effects). Returns the path and the number of rows.",
                     params: [
                        EditParamSpec("kind", .choice, "Which list.", required: true, options: SoundDesk.Report.allCases.map(\.rawValue)),
                        EditParamSpec("path", .string, "Where to write it. Default: the project's exports folder.")
                     ], symbol: "tablecells")
    ]

    public static let ids = Set(specs.map(\.id))

    /// The voice engine and settings the voice-engine tools act on (tests
    /// put their own in).
    nonisolated(unsafe) public static var voiceEngine: LocalVoiceEngine = .shared
    nonisolated(unsafe) public static var voiceDefaults: UserDefaults = .standard
    /// What speaks a text for sound_speak (tests put their own in).
    nonisolated(unsafe) public static var speak: @Sendable (SpeechGenerationRequest) async throws -> Data = { request in
        try await AIServiceClient.shared.generateSpeech(request).audioData
    }

    /// The dialogue voice service in use, as its wire id.
    static var voiceService: String {
        let stored = voiceDefaults.string(forKey: AIFunction.speech.preferenceKey) ?? ""
        return AIProviderCatalog.options(for: .speech).contains { $0.wireId == stored }
            ? stored : AIProviderCatalog.defaultOption(for: .speech).wireId
    }

    static func voiceModel(named name: String, tool: String) throws -> LocalVoiceModel {
        switch name.lowercased() {
        case "qwen": return LocalVoiceCatalog.qwen
        case "svara": return LocalVoiceCatalog.svara
        case "copy": return LocalVoiceCatalog.qwenCopy
        default: throw EditError.invalid("\(tool): model is qwen, svara or copy.")
        }
    }

    static func shortName(_ model: LocalVoiceModel) -> String {
        switch model.kind {
        case .qwenVoiceDesign: return "qwen"
        case .svara: return "svara"
        case .qwenVoiceCopy: return "copy"
        }
    }

    static func state(_ availability: InsightAvailability) -> String {
        switch availability {
        case .ready: return "downloaded"
        case .needsDownload: return "not downloaded"
        case .downloading(let progress): return "downloading \(Int(progress * 100))%"
        case .unavailable(let reason): return "cannot run: \(reason)"
        }
    }

    /// The voice-engine state, as sound_voice_engine and its setters report it.
    static func voiceEngineState() -> EditValue {
        let service = voiceService
        let preferred = LocalVoiceCatalog.selected(in: voiceDefaults)
        let models = LocalVoiceCatalog.downloads.map { model -> EditValue in
            ["model": .string(shortName(model)), "name": .string(model.displayName),
             "state": .string(state(voiceEngine.availability(of: model))),
             "downloaded": .bool(voiceEngine.isDownloaded(model)),
             "sizeGB": .number((Double(model.approxBytes) / 1_000_000_000 * 10).rounded() / 10),
             "preferred": .bool(model == preferred),
             "speaks": .string(model.languages), "about": .string(model.detail)]
        }
        let ready = LocalVoiceCatalog.options.filter { voiceEngine.availability(of: $0) == .ready }
        let note: String
        if service == "device" {
            note = ready.isEmpty ? "Dialogue is set to this Mac, but no voice model is downloaded: call sound_voice_model_download"
                : "Dialogue is voiced on this Mac, free: " + ready.map(\.displayName).joined(separator: " and ")
        } else {
            note = "Dialogue is voiced online by \(service), paid per line"
                + (ready.isEmpty ? "" : "; \(ready.map(\.displayName).joined(separator: " and ")) downloaded and ready on this Mac")
        }
        // DC-0195: which of Google's models speaks when the service is google.
        let online = OnlineVoiceModel.chosen(for: .google, in: voiceDefaults)
        var answer: [String: EditValue] = [
            "service": .string(service),
            "services": .array(AIProviderCatalog.options(for: .speech).map { .string($0.wireId) }),
            "onThisMac": .bool(service == "device"), "models": .array(models),
            "googleModel": .string(online ?? "default"),
            "googleModels": .array((["default"] + OnlineVoiceModel.named).map { .string($0) }),
            "note": .string(note)]
        if service == "google" {
            answer["note"] = .string(note + (online.map { ", by \(OnlineVoiceModel.displayName($0))" } ?? ", by the server's own model")
                                     + (OnlineVoiceModel.readsInlineSounds(online) ? ": it takes each line's direction beside its words and reads inline sounds (sound_line_direct with marked)" : ""))
        }
        return .object(answer)
    }

    // MARK: - The voice changer (DC-0196)

    /// The settings a voice-change tool was given.
    static func changeOptions(_ args: EditArguments, tool: String) throws -> VoiceChangeOptions {
        var options = VoiceChangeOptions()
        if let steps = args.int("steps") {
            guard (10...100).contains(steps) else { throw EditError.invalid("\(tool): steps is 10 to 100.") }
            options.diffusionSteps = steps
        }
        if let semitones = args.int("semitones") {
            guard (-12...12).contains(semitones) else { throw EditError.invalid("\(tool): semitones is -12 to 12.") }
            options.semitones = semitones
        }
        if let match = args.bool("matchPitch") { options.matchPitch = match }
        return options
    }

    // MARK: - Sound effects (DC-0199)

    /// The sound an effects tool was asked for: a one-click sound by name,
    /// with the settings that differ laid over it.
    static func voiceSound(_ args: EditArguments, tool: String) throws -> VoiceSound {
        let name = args.string("sound") ?? VoiceSound.cleanVoice.name
        guard let base = VoiceSound.named(name) else {
            throw EditError.invalid("\(tool): there is no sound called \"\(name)\". The sounds are \(VoiceSound.all.map(\.name).joined(separator: ", ")).")
        }
        guard let given = args.value("settings"), given != .null else { return base }
        guard let changes = ProjectTools.any(given) as? [String: Any] else {
            throw EditError.invalid("\(tool): settings must be a group such as {\"echo\": {\"on\": true, \"timeSeconds\": 0.4}}.")
        }
        do {
            return try base.with(changes: changes)
        } catch let problem as VoiceSound.SettingProblem {
            throw EditError.invalid("\(tool): \(problem.errorDescription ?? "a setting was not understood") sound_effects shows every setting.")
        } catch {
            throw EditError.invalid("\(tool): the settings could not be read: \(error.localizedDescription)")
        }
    }

    private static func settings(of sound: VoiceSound) throws -> EditValue {
        try EditValue.parse(try JSONEncoder().encode(sound))
    }

    private static func tenths(_ value: Double) -> EditValue { .number((value * 10).rounded() / 10) }
    private static func hundredths(_ value: Double) -> EditValue { .number((value * 100).rounded() / 100) }
    private static func number(_ value: Int) -> EditValue { .number(Double(value)) }

    /// What the effects are, as an agent reads them.
    static func effectsAnswer() throws -> EditValue {
        let sounds: [EditValue] = try VoiceSound.all.map { sound in
            ["name": .string(sound.name), "says": .string(sound.says), "does": .array(sound.does.map { .string($0) }),
             "ringsOn": .bool(sound.ringsOn), "settings": try settings(of: sound)]
        }
        let rooms: [EditValue] = VoiceSound.RoomKind.allCases.map {
            ["kind": .string($0.rawValue), "title": .string($0.title), "ringsSeconds": hundredths($0.measuredTailSeconds)]
        }
        let limits: [EditValue] = VoiceSound.limits.map {
            ["setting": .string($0.path), "from": .number($0.low), "to": .number($0.high), "unit": .string($0.unit)]
        }
        return ["ok": true, "sounds": .array(sounds), "rooms": .array(rooms),
                "characters": .array(VoiceSound.CharacterKind.allCases.map { .string($0.rawValue) }),
                "limits": .array(limits),
                "order": "level, rumble cut and voice only, pitch and speed, tone, softer s, evening out, character, echo, room, limiter",
                "note": "sound_effects_file puts one of these on any sound file. They are made with macOS's own audio units; a figure outside its range is brought to the nearer end. The settings come from measurement: nobody has judged a sound by ear until a person listens. sound_line_effects puts one on the take a line plays, keeping the take as it was."]
    }

    /// What a file with effects came out as.
    static func effectsAnswer(_ report: VoiceRenderReport, sound: VoiceSound) throws -> EditValue {
        func level(_ value: Double?) -> EditValue { value.map(tenths) ?? .null }
        var words = String(format: "%.2f s made into %.2f s with %@ in %.2f s.", report.source.seconds, report.result.seconds,
                           sound.name, report.workSeconds)
        if let before = report.source.loudness, let after = report.result.loudness {
            words += String(format: " Loudness %.1f LUFS before, %.1f after; highest sample %.1f dBFS.", before, after, report.result.samplePeakDB)
        }
        if report.tailSeconds > 0 { words += String(format: " It rings on for %.1f s after the voice ends.", report.tailSeconds) }
        if report.copiedAsItIs { words += " The file was copied as it is." }
        if !sound.untouched, !report.reachedTarget {
            words += String(format: " %g LUFS could not be reached under the ceiling: this is as loud as it goes.", sound.targetLoudness)
        }
        words += " Nobody has listened to it yet."
        return ["ok": true, "path": .string(report.file.path), "made": true, "sound": .string(sound.name),
                "seconds": hundredths(report.result.seconds), "sourceSeconds": hundredths(report.source.seconds),
                "ringsOnSeconds": hundredths(report.tailSeconds),
                "sampleRate": .number(report.result.sampleRate), "channels": number(report.result.channels),
                "loudness": level(report.result.loudness), "sourceLoudness": level(report.source.loudness),
                "peakDb": tenths(report.result.samplePeakDB), "sourcePeakDb": tenths(report.source.samplePeakDB),
                "reachedLoudness": .bool(sound.untouched || report.reachedTarget),
                "workSeconds": hundredths(report.workSeconds),
                "does": .array(sound.does.map { .string($0) }), "settings": try settings(of: sound),
                "note": .string(words)]
    }

    /// "2 min 10 s", "45 s".
    static func duration(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        return whole >= 60 ? "\(whole / 60) min \(whole % 60) s" : "\(whole) s"
    }

    /// The app's own download of Seed-VC, as an agent reads it.
    static func voiceChangerDownload(_ status: VoiceChangerDownloadStatus, inUse folder: String) -> EditValue {
        let recipe = VoiceChangerDownload.shared.recipe
        let state: String
        var fields: [String: EditValue] = [:]
        switch status.phase {
        case .notStarted: state = "none"
        case .running: state = "running"
        case .stopped: state = "stopped"
        case .failed(let why):
            state = "failed"
            fields["error"] = .string(why)
        case .done: state = "done"
        }
        fields["state"] = .string(state)
        fields["percent"] = .number((status.fraction * 100).rounded())
        fields["folder"] = .string(status.folder)
        fields["inUse"] = .bool(!folder.isEmpty && URL(fileURLWithPath: folder).standardizedFileURL.path == status.folder)
        fields["downloadBytes"] = .number(Double(recipe.downloadBytes))
        fields["diskBytes"] = .number(Double(status.bytesOnDisk ?? recipe.diskBytes))
        if let step = status.step {
            fields["step"] = .string(step.rawValue)
            fields["stepNumber"] = .number(Double(step.number))
            fields["steps"] = .number(Double(VoiceChangerDownloadStep.allCases.count))
        }
        if !status.detail.isEmpty { fields["detail"] = .string(status.detail) }
        if let remark = status.remark { fields["remark"] = .string(remark) }
        let words: String
        switch status.phase {
        case .notStarted: words = "Seed-VC has not been downloaded by the app. sound_voice_changer_download fetches about \(VoiceChangerDownload.size(recipe.downloadBytes))."
        case .running: words = "Downloading: \(status.detail.isEmpty ? "starting" : status.detail)."
        case .stopped: words = "Part of the download is here. sound_voice_changer_download carries on from where it stopped."
        case .failed(let why): words = "The download failed: \(why)"
        case .done: words = "Downloaded by the app, \(VoiceChangerDownload.size(status.bytesOnDisk ?? recipe.diskBytes)) on this Mac."
        }
        fields["note"] = .string(words)
        return .object(fields)
    }

    /// Where the voice changer stands, and with a project open, where each character's takes stand.
    static func voiceChangerState(project: Project?, folder: URL?) async -> EditValue {
        func count(_ value: Int) -> EditValue { .number(Double(value)) }
        let status = await VoiceChanger.shared.status()
        let state: String
        var lacks: [EditValue] = []
        switch status.state {
        case .notSetUp:
            state = "not set up"
            lacks = VoiceChangerInstall.chosen().missing.map { .string($0) }
        case .ready: state = "ready"
        case .running: state = "running"
        case .failed: state = "failed"
        }
        var note = VoiceChanger.words(for: status)
        let download = await VoiceChangerDownload.shared.status()
        if !status.isSetUp {
            note += download.isRunning ? " It is being downloaded: read this again until download.state is done."
                : " Download it with sound_voice_changer_download, or name a Seed-VC folder that is already on this Mac with sound_voice_changer_set."
        }
        var answer: [String: EditValue] = [
            "model": .string(VoiceChanger.modelName), "setUp": .bool(status.isSetUp), "state": .string(state),
            "folder": .string(status.folder), "lacks": .array(lacks), "programStarted": .bool(status.loaded),
            "perTakeSeconds": .number(VoiceChanger.perTakeSeconds), "measuredSpeed": .number(VoiceChanger.measuredSpeed),
            "loadingSeconds": .number(VoiceChanger.loadingSeconds),
            "licence": .string(VoiceChanger.licence),
            "about": .string("Speech in, speech out: a take that is already voiced, plus 1 to 30 seconds of a reference voice, gives the same words and timing in the reference's voice. No text is read, so any language works. It keeps the take's pace and its emotion as performed; it cannot fix either. Output: 44.1 kHz mono 16-bit WAV at the level of the take it was made from. Seed-VC is a separate GPL-3.0 program the app starts; it is not part of the app. A take needs perTakeSeconds plus measuredSpeed times its length, measured on an M3 Max with macOS 15.0; while its program is started it holds \(VoiceChanger.memoryWords) of memory."),
            "note": .string(note)]
        if let device = status.device { answer["device"] = .string(device) }
        if let speed = status.lastSpeed { answer["lastSpeed"] = .number((speed * 100).rounded() / 100) }
        answer["download"] = SoundTools.voiceChangerDownload(download, inUse: status.folder)
        if let project, let folder {
            answer["characters"] = .array(project.characters.map { person -> EditValue in
                let standing = VoiceChangerTakes.standing(of: person, in: project, projectFolder: folder)
                let reference = VoiceChoice.changerReference(for: person, projectFolder: folder) != nil
                return ["character": .string(person.name), "hasReference": .bool(reference),
                        "reference": .string(reference ? VoiceChoice.referenceName(of: person) : ""),
                        "lines": count(standing.lines), "takes": count(standing.voiced),
                        "changed": count(standing.changed), "changedToAnEarlierReference": count(standing.changedEarlier),
                        "toChange": count(reference ? standing.toChange : 0),
                        "secondsToChange": .number(reference ? (standing.secondsToChange * 10).rounded() / 10 : 0)]
            })
        }
        return .object(answer)
    }

    // MARK: - Who made a take, and who would make the next (DC-0197)

    /// Who made a sound, as fields, beside the same in words.
    static func makerValue(_ standing: TakeMakers.Standing) -> EditValue {
        switch standing {
        case .noTake:
            return .null
        case .notRecorded(let reason):
            return ["recorded": false, "reason": .string(reason.rawValue)]
        case .recorded(let maker):
            var value: [String: EditValue] = [
                "recorded": true, "service": .string(maker.service), "model": .string(maker.model),
                "online": .bool(maker.online), "made": .string(maker.made), "mark": .string(TakeMakers.mark(of: maker))]
            if let id = maker.modelId { value["modelId"] = .string(id) }
            if let voice = maker.voice { value["voice"] = .string(voice) }
            if let file = maker.file { value["file"] = .string(file) }
            if maker.service == TakeMakers.changerService {
                value["changedFrom"] = .string(maker.from ?? "a take whose maker was not recorded")
                value["reference"] = .string(maker.reference ?? "")
            }
            if maker.edited == true { value["edited"] = true }
            if let joined = maker.joined { value["phraseFrom"] = .string(joined) }
            return .object(value)
        }
    }

    /// The model a new take of a line would be made by, with the settings as they are.
    static func voiceSource(of line: SoundDesk.Line, in project: Project) -> LocalVoiceSource {
        let service = voiceService
        let engine = voiceEngine
        let downloaded = engine.downloadedModels.filter { LocalVoiceCatalog.option(id: $0).map(LocalVoiceEngine.canRun) ?? false }
        let online = OnlineVoiceModel.chosen(for: .google, in: voiceDefaults)
        let copying = service == "device" && engine.copiesVoices && LocalVoiceScript.indianLanguage(of: line.text) == nil
            && localRequest(for: line, in: project).voiceReference != nil
        return LocalVoiceSource.of(text: line.text, service: service, price: "", preferred: LocalVoiceCatalog.selected(in: voiceDefaults),
                                   downloaded: downloaded, copying: copying, online: online)
    }

    /// Which voice engine would speak a project's lines now.
    static func voiceEngineInUse(for project: Project) -> VoiceEngineInUse {
        let engine = voiceEngine
        let listed = OnlineVoiceModel.onTheServer
        return VoiceEngineInUse.of(
            sources: SoundDesk.lines(in: project).map { voiceSource(of: $0, in: project) }, service: voiceService,
            downloaded: LocalVoiceCatalog.options.filter { engine.isDownloaded($0) && LocalVoiceEngine.canRun($0) },
            online: OnlineVoiceModel.chosen(for: .google, in: voiceDefaults), onTheServer: listed.isEmpty ? nil : listed)
    }

    static func value(_ engine: VoiceEngineInUse) -> EditValue {
        var value: [String: EditValue] = [
            "service": .string(engine.service), "where": .string(engine.place), "says": .string(engine.sentence),
            "models": .array(engine.parts.map { part in
                var entry: [String: EditValue] = ["model": .string(part.model), "lines": .number(Double(part.lines))]
                if let problem = part.problem { entry["problem"] = .string(problem) }
                return .object(entry)
            })]
        if let warning = engine.warning { value["warning"] = .string(warning) }
        return .object(value)
    }

    /// The request a line is voiced with on this Mac: the character's cast
    /// voice (or the one the app would give them) and everything that
    /// describes them, with the line's own emotion.
    public static func localRequest(for line: SoundDesk.Line, in project: Project) -> SpeechGenerationRequest {
        let person = SoundDesk.characterIndex(line.character, in: project).map { project.characters[$0] }
        return SpeechGenerationRequest.line(
            text: line.text, characterName: line.character, character: person, tags: line.tags, delivery: line.delivery,
            provider: .onDevice, suggestedVoice: person.flatMap { VoiceCasting.assignments(for: project.characters)[$0.characterId] })
    }

    /// The request a line is voiced with by Google (DC-0195). `model` is
    /// the model asked for by name; nil is the server's own.
    public static func onlineRequest(for line: SoundDesk.Line, in project: Project, model: String?) -> SpeechGenerationRequest {
        let person = SoundDesk.characterIndex(line.character, in: project).map { project.characters[$0] }
        return SpeechGenerationRequest.line(
            text: line.text, characterName: line.character, character: person, tags: line.tags, delivery: line.delivery,
            marked: line.marked.isEmpty ? nil : line.marked, provider: .google, model: model ?? "",
            suggestedVoice: person.flatMap { VoiceCasting.assignments(for: project.characters)[$0.characterId] },
            projectFolder: nil)
    }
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
         "direction": .string(line.delivery), "marked": .string(line.marked), "take": .string(line.take)]
    }

    /// A line with who made its take and who would make the next (DC-0197).
    private static func value(_ line: SoundDesk.Line, project: Project, folder: URL?) -> EditValue {
        guard case .object(var row) = value(line) else { return value(line) }
        let standing = TakeMakers.standing(of: line, projectFolder: folder)
        if line.hasTake {
            row["madeBy"] = .string(TakeMakers.words(for: standing).sentence)
            row["maker"] = SoundTools.makerValue(standing)
        }
        row["newTakeBy"] = .string(SoundTools.voiceSource(of: line, in: project).model)
        return .object(row)
    }

    private static func value(_ note: SoundDesk.Note) -> EditValue {
        ["id": .string(note.id), "scene": .string(note.sceneName), "kind": .string(note.kind),
         "description": .string(note.description), "file": .string(note.file), "level": number(note.level),
         "loop": .bool(note.loop), "fadeIn": .number(note.fadeIn), "fadeOut": .number(note.fadeOut)]
    }

    private static func value(_ take: SoundTake) -> EditValue {
        var value: [String: EditValue] = [
            "id": .string(take.id), "file": .string(take.file), "kind": .string(take.kind),
            "direction": .string(take.direction), "asked": .string(take.note),
            "made": .string(ISO8601DateFormatter().string(from: take.made))]
        // DC-0196: a take changed to a reference voice names the take it was made from.
        if let source = take.source { value["madeFrom"] = .string(source) }
        // DC-0199: a shaped take names the sound that was put on it.
        if let sound = take.sound { value["sound"] = .string(sound.name) }
        // DC-0202: a recording kept with the line that has not been in the film.
        if take.spare == true { value["spare"] = .bool(true) }
        // DC-0197: who made it, as it was recorded when the take was kept.
        let standing: TakeMakers.Standing = take.maker.map { .recorded($0) } ?? .notRecorded(.before)
        value["madeBy"] = .string(TakeMakers.words(for: standing).sentence)
        value["maker"] = SoundTools.makerValue(standing)
        return .object(value)
    }

    private static func value(_ track: SoundtrackTrack) -> EditValue {
        ["id": .string(track.id), "name": .string(track.name), "start": .number(track.startTimeOffset),
         "length": .number((track.duration * 100).rounded() / 100), "level": .number(track.volume),
         "fadeIn": .number(track.fadeIn), "fadeOut": .number(track.fadeOut),
         "muted": .bool(track.isMuted), "file": .string(track.audioFilePath)]
    }

    private static func hundredths(_ seconds: Double) -> EditValue { .number((seconds * 100).rounded() / 100) }

    /// One sound of the film as a tool reports it (DC-0190).
    static func value(_ sound: FilmSound.Sound, layout: FilmSound.Layout) -> EditValue {
        var out: [String: EditValue] = [
            "id": .string(sound.id), "kind": .string(sound.kind.rawValue),
            "name": .string(sound.name.count > 80 ? String(sound.name.prefix(80)) + "…" : sound.name),
            "start": hundredths(sound.span.start), "end": hundredths(sound.span.end),
            "clock": .string("\(FilmSound.clock(sound.span.start)) to \(FilmSound.clock(sound.span.end))"),
            "heardSeconds": hundredths(sound.heard),
            "level": .number((sound.level * 100).rounded() / 100), "loop": .bool(sound.loop),
            "fadeIn": .number(sound.fadeIn), "fadeOut": .number(sound.fadeOut),
            "file": .string(sound.file), "placed": .string(sound.placed.rawValue),
            "movesWithTheStory": .bool(sound.placed != .second && sound.placed != .track && sound.placed != .ownTimes),
            "startsDuring": .string(FilmSound.describe(sound.span.start, in: layout))
        ]
        if !sound.sceneName.isEmpty { out["scene"] = .string(sound.sceneName) }
        if let file = sound.fileSeconds { out["fileSeconds"] = hundredths(file) }
        if sound.muted { out["muted"] = true }
        if sound.placed == .anchor {
            var anchor: [String: EditValue] = ["id": .string(sound.anchor), "edge": .string(sound.anchorEdge),
                                               "offset": hundredths(sound.anchorOffset)]
            if let item = layout.item(sound.anchor) {
                anchor["kind"] = .string(item.kind)
                anchor["text"] = .string(String(item.text.prefix(60)))
            } else {
                anchor["kind"] = "scene"
            }
            out["anchor"] = .object(anchor)
        }
        let problems = SoundDesk.problems(of: sound, filmSeconds: layout.total, sceneEnd: layout.scene(sound.scene)?.span.end)
        if !problems.isEmpty { out["problems"] = .array(problems.map { .string($0) }) }
        return .object(out)
    }

    /// Where a tool was asked to put a sound: a second of the film, or an anchor.
    private func asked(_ args: EditArguments, layout: FilmSound.Layout, secondKey: String, tool: String) throws
        -> (second: Double?, anchor: FilmSound.Anchor?) {
        let edge = args.string("edge") ?? "start"
        guard edge == "start" || edge == "end" else { throw EditError.invalid("\(tool): edge is start or end.") }
        if let wanted = args.string("anchor"), !wanted.isEmpty {
            guard !args.has(secondKey) else {
                throw EditError.invalid("\(tool): give anchor or \(secondKey), not both.")
            }
            guard let anchor = FilmSound.anchor(on: wanted, edge: edge, offset: args.double("offset") ?? 0, in: layout) else {
                throw EditError.notFound("\(tool): no line, action, narration, shot or scene has the id “\(wanted)”. project_timing with a scene lists them with their times.")
            }
            return (nil, anchor)
        }
        guard !args.has("offset"), !args.has("edge") else {
            throw EditError.invalid("\(tool): offset and edge go with anchor.")
        }
        if let second = args.double(secondKey) {
            guard second.isFinite, second >= 0 else { throw EditError.invalid("\(tool): \(secondKey) is a second of the film, 0 or more.") }
            return (second, nil)
        }
        return (nil, nil)
    }

    /// One sound of the open project as the film plays it now.
    private func heard(_ id: String, bridge: SoundProjectBridge) -> EditValue {
        guard let project = bridge.project else { return .null }
        let layout = FilmSound.layout(of: project, folder: bridge.projectFolder)
        guard let sound = FilmSound.sounds(of: project, folder: bridge.projectFolder, layout: layout).first(where: { $0.id == id }) else { return .null }
        return Self.value(sound, layout: layout)
    }

    /// Runs a sound tool. The caller has checked `SoundTools.ids`.
    func runSound(_ name: String, _ args: EditArguments) async throws -> EditValue {
        // The voice engine belongs to the app, not to a project.
        switch name {
        case "sound_voice_engine":
            return SoundTools.voiceEngineState()

        case "sound_voice_engine_set":
            guard args.has("service") || args.has("preferred") || args.has("model") else {
                throw EditError.invalid("sound_voice_engine_set: give service, preferred or model.")
            }
            if let model = args.string("model") {
                guard model == "default" || OnlineVoiceModel.named.contains(model) else {
                    throw EditError.invalid("sound_voice_engine_set: model is default, \(OnlineVoiceModel.named.joined(separator: " or ")).")
                }
                SoundTools.voiceDefaults.set(model == "default" ? "" : model,
                                             forKey: AIProviderSelection.modelKey(function: .speech, wireId: "google"))
            }
            if let service = args.string("service") {
                guard AIProviderCatalog.options(for: .speech).contains(where: { $0.wireId == service }) else {
                    throw EditError.invalid("sound_voice_engine_set: service is google, elevenlabs or device.")
                }
                SoundTools.voiceDefaults.set(service, forKey: AIFunction.speech.preferenceKey)
            }
            if let preferred = args.string("preferred") {
                let model = try SoundTools.voiceModel(named: preferred, tool: name)
                guard LocalVoiceCatalog.options.contains(model) else {
                    throw EditError.invalid("\(name): preferred is qwen or svara. The copying model is used by itself for characters with a chosen voice.")
                }
                SoundTools.voiceDefaults.set(model.id, forKey: LocalVoiceCatalog.preferenceKey)
            }
            return SoundTools.voiceEngineState()

        case "sound_voice_model_download":
            let model = try SoundTools.voiceModel(named: try args.requireString("model"), tool: name)
            let was = SoundTools.voiceEngine.isDownloaded(model)
            do {
                try await SoundTools.voiceEngine.prepare(model)
            } catch StoryboardEngineError.insufficientDisk(let needed, let free) {
                let size = { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
                throw EditError.conflict("\(name): not enough disk space. \(model.displayName) needs \(size(needed)) free and this Mac has \(size(free)).")
            } catch {
                throw EditError.conflict("\(name): \(model.displayName) could not be downloaded: \((error as? LocalizedError)?.errorDescription ?? String(describing: error))")
            }
            return ["ok": true, "model": .string(SoundTools.shortName(model)),
                    "state": .string(SoundTools.state(SoundTools.voiceEngine.availability(of: model))),
                    "note": .string(was ? "\(model.displayName) was already downloaded" : "\(model.displayName) downloaded")]

        case "sound_voice_model_remove":
            let model = try SoundTools.voiceModel(named: try args.requireString("model"), tool: name)
            guard SoundTools.voiceEngine.isDownloaded(model) else {
                return ["ok": true, "model": .string(SoundTools.shortName(model)), "note": .string("\(model.displayName) was not downloaded")]
            }
            await SoundTools.voiceEngine.remove(model)
            return ["ok": true, "model": .string(SoundTools.shortName(model)),
                    "state": .string(SoundTools.state(SoundTools.voiceEngine.availability(of: model))),
                    "note": .string("\(model.displayName) removed from this Mac")]

        case "sound_speak":
            let text = try args.requireString("text").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw EditError.invalid("sound_speak: text is empty.") }
            let file = URL(fileURLWithPath: (try args.requireString("path") as NSString).expandingTildeInPath)
            guard file.pathExtension.lowercased() == "wav" else {
                throw EditError.invalid("sound_speak: path must end in .wav.")
            }
            if FileManager.default.fileExists(atPath: file.path), !(args.bool("overwrite") ?? false) {
                return ["ok": true, "path": .string(file.path), "spoken": false, "estimatedCost": 0,
                        "note": "The file is already there and was kept. Pass overwrite to speak it again."]
            }
            let asked = args.string("model") ?? "default"
            guard asked == "default" || OnlineVoiceModel.named.contains(asked) else {
                throw EditError.invalid("sound_speak: model is default, \(OnlineVoiceModel.named.joined(separator: " or ")).")
            }
            let model = asked == "default" ? (OnlineVoiceModel.chosen(for: .google, in: SoundTools.voiceDefaults) ?? OnlineVoiceModel.flash) : asked
            // A sound marked in the text must be one the model knows: anything else would be read aloud.
            let unknown = InlineSounds.sounds(in: text).filter { !InlineSounds.known.contains($0.lowercased()) }
            guard unknown.isEmpty else {
                throw EditError.invalid("sound_speak: \(unknown.map { "<\($0)>" }.joined(separator: ", ")) is not a sound the voice model knows. Use tags such as <sigh>, <laugh>, <gasp>, <short pause>; how it is spoken goes in direction.")
            }
            let direction = args.string("direction")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let request = SpeechGenerationRequest(text: text, provider: .google, voiceName: args.string("voice") ?? "Kore",
                                                  emotion: direction.isEmpty ? nil : direction).spoken(by: model)
            let sound: Data
            do {
                sound = try await SoundTools.speak(request)
            } catch {
                let said = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
                // The app's own advice (choose Server default) is for dialogue; this tool always asks for the model by name.
                if said.contains("cannot speak with") {
                    throw EditError.conflict("sound_speak: the Directors Chair server does not offer \(OnlineVoiceModel.displayName(model)) yet, so nothing was spoken and nothing was spent. It works once the server has been updated.")
                }
                throw EditError.conflict("sound_speak: \(said)")
            }
            // Whatever the service returned, the file is 24 kHz, mono, 16-bit.
            let seconds: Double
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("speak-\(UUID().uuidString).wav")
                try sound.write(to: scratch)
                defer { try? FileManager.default.removeItem(at: scratch) }
                let read = try LocalVoiceSound.read(scratch)
                let samples = Qwen3TTSResampler.resample(read.samples, from: read.sampleRate, to: TakeExport.sampleRate)
                try LocalVoiceSound.wav(samples: samples, sampleRate: TakeExport.sampleRate).write(to: file, options: .atomic)
                seconds = Double(samples.count) / Double(TakeExport.sampleRate)
            } catch {
                throw EditError.conflict("sound_speak: the sound could not be written to \(file.path): \(error.localizedDescription)")
            }
            let cost = OnlineVoiceModel.dollars(perSecondOf: model).map { $0 * seconds } ?? 0
            return ["ok": true, "path": .string(file.path), "spoken": true,
                    "seconds": .number((seconds * 100).rounded() / 100),
                    "model": .string(model), "voice": .string(request.voiceName ?? ""),
                    "direction": .string(direction), "sounds": .array(InlineSounds.sounds(in: text).map { .string("<\($0)>") }),
                    "estimatedCost": .number((cost * 100_000).rounded() / 100_000),
                    "note": .string(String(format: "%.1f s spoken by %@", seconds, OnlineVoiceModel.displayName(model)))]

        case "sound_voice_changer":
            return await SoundTools.voiceChangerState(project: sound?.project, folder: sound?.projectFolder)

        case "sound_voice_changer_set":
            guard args.has("folder") || args.bool("stop") == true else {
                throw EditError.invalid("sound_voice_changer_set: give folder or stop.")
            }
            if let folder = args.string("folder") {
                let path = folder.trimmingCharacters(in: .whitespacesAndNewlines)
                if path.isEmpty {
                    await VoiceChanger.shared.stop()
                    VoiceChangerInstall.choose(nil)
                } else {
                    let install = VoiceChangerInstall(folder: URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true))
                    if let problem = install.problem {
                        throw EditError.conflict("sound_voice_changer_set: \(problem) The folder was not set.")
                    }
                    // A program started from another folder is let go.
                    await VoiceChanger.shared.stop()
                    VoiceChangerInstall.choose(install.folder)
                }
            }
            if args.bool("stop") == true { await VoiceChanger.shared.stop() }
            return await SoundTools.voiceChangerState(project: sound?.project, folder: sound?.projectFolder)

        case "sound_voice_changer_download":
            let download = VoiceChangerDownload.shared
            let action = args.string("action") ?? "start"
            var said = ""
            switch action {
            case "start":
                do {
                    let started = try await download.start()
                    if started {
                        said = "The download has started and goes on in the app. Read sound_voice_changer until download.state is done; it then changes one test take and becomes the folder the voice changer runs from."
                    } else if await download.status().isDone {
                        said = "Seed-VC is already downloaded. Nothing was fetched."
                    } else {
                        said = "A download is already running. Read sound_voice_changer for how far it is."
                    }
                } catch {
                    let why = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
                    throw EditError.conflict("sound_voice_changer_download: \(why)")
                }
            case "cancel":
                guard await download.status().isRunning else {
                    throw EditError.conflict("sound_voice_changer_download: no download is running, so there is nothing to stop.")
                }
                await download.cancel()
                await download.wait()
                said = "The download was stopped. What is finished is kept, and start carries on from there."
            case "remove":
                let before = await download.status()
                do { try await download.remove() } catch {
                    let why = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
                    throw EditError.conflict("sound_voice_changer_download: \(why)")
                }
                said = before.phase == .notStarted
                    ? "Nothing of the download was on this Mac, so nothing was removed."
                    : "Everything the download had put on this Mac was removed. A Seed-VC folder chosen elsewhere is untouched."
            default:
                throw EditError.invalid("sound_voice_changer_download: action is start, cancel or remove.")
            }
            var answer = await SoundTools.voiceChangerState(project: sound?.project, folder: sound?.projectFolder)
            if case .object(var fields) = answer {
                fields["said"] = .string(said)
                answer = .object(fields)
            }
            return answer

        case "sound_voice_change_file":
            let source = URL(fileURLWithPath: (try args.requireString("source") as NSString).expandingTildeInPath)
            let reference = URL(fileURLWithPath: (try args.requireString("reference") as NSString).expandingTildeInPath)
            let file = URL(fileURLWithPath: (try args.requireString("path") as NSString).expandingTildeInPath)
            guard file.pathExtension.lowercased() == "wav" else {
                throw EditError.invalid("sound_voice_change_file: path must end in .wav.")
            }
            guard FileManager.default.fileExists(atPath: source.path) else {
                throw EditError.notFound("sound_voice_change_file: there is no source file at \(source.path).")
            }
            guard FileManager.default.fileExists(atPath: reference.path) else {
                throw EditError.notFound("sound_voice_change_file: there is no reference file at \(reference.path).")
            }
            guard file.standardizedFileURL != source.standardizedFileURL, file.standardizedFileURL != reference.standardizedFileURL else {
                throw EditError.invalid("sound_voice_change_file: path must not be the source or the reference; they are never written over.")
            }
            let options = try SoundTools.changeOptions(args, tool: name)
            if FileManager.default.fileExists(atPath: file.path), !(args.bool("overwrite") ?? false) {
                return ["ok": true, "path": .string(file.path), "changed": false,
                        "note": "The file is already there, so it was kept. Pass overwrite to change it again."]
            }
            if case .notSetUp(let why) = await VoiceChanger.shared.status().state {
                throw EditError.conflict("sound_voice_change_file: \(why) Nothing was written. sound_voice_changer_set sets the folder.")
            }
            let voice: ChangedVoice
            do {
                voice = try await VoiceChanger.changed(source: source, reference: reference, options: options)
            } catch {
                throw EditError.conflict("sound_voice_change_file: \((error as? LocalizedError)?.errorDescription ?? String(describing: error)) Nothing was written.")
            }
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try voice.wav.write(to: file, options: .atomic)
            } catch {
                throw EditError.conflict("sound_voice_change_file: the sound could not be written to \(file.path): \(error.localizedDescription)")
            }
            return ["ok": true, "path": .string(file.path), "changed": true,
                    "seconds": Self.hundredths(voice.seconds), "sourceSeconds": Self.hundredths(voice.sourceSeconds),
                    "sampleRate": Self.number(voice.sampleRate),
                    "workSeconds": Self.hundredths(voice.workSeconds), "speed": Self.hundredths(voice.speed),
                    "loadedModels": .bool(voice.loadedModels),
                    "note": .string(String(format: "%.1f s changed in %@ (%.1f times its length%@). Nobody has listened to it yet.",
                                           voice.sourceSeconds, SoundTools.duration(voice.workSeconds), voice.speed,
                                           voice.loadedModels ? ", loading the models included" : ""))]

        case "sound_effects":
            return try SoundTools.effectsAnswer()

        case "sound_effects_file":
            let source = URL(fileURLWithPath: (try args.requireString("source") as NSString).expandingTildeInPath)
            let file = URL(fileURLWithPath: (try args.requireString("path") as NSString).expandingTildeInPath)
            guard file.pathExtension.lowercased() == "wav" else {
                throw EditError.invalid("sound_effects_file: path must end in .wav.")
            }
            guard FileManager.default.fileExists(atPath: source.path) else {
                throw EditError.notFound("sound_effects_file: there is no source file at \(source.path).")
            }
            guard file.standardizedFileURL != source.standardizedFileURL,
                  file.resolvingSymlinksInPath() != source.resolvingSymlinksInPath() else {
                throw EditError.invalid("sound_effects_file: path must not be the source; it is never written over.")
            }
            let sound = try SoundTools.voiceSound(args, tool: name)
            if FileManager.default.fileExists(atPath: file.path), !(args.bool("overwrite") ?? false) {
                return ["ok": true, "path": .string(file.path), "made": false,
                        "note": "The file is already there, so it was kept. Pass overwrite to make it again."]
            }
            let report: VoiceRenderReport
            do {
                report = try await VoiceRenderer.renderInBackground(take: source, sound: sound, to: file)
            } catch {
                throw EditError.conflict("sound_effects_file: \((error as? LocalizedError)?.errorDescription ?? String(describing: error)) Nothing was written.")
            }
            return try SoundTools.effectsAnswer(report, sound: sound)

        default: break
        }
        let (bridge, project) = try soundBridge(name)
        switch name {
        case "sound_line_voice_plan":
            let id = try args.requireString("line")
            guard let line = SoundDesk.lines(in: project).first(where: { $0.uuid == id }) else {
                throw EditError.notFound("sound_line_voice_plan: no line has the id \(id). Call sound_lines_list for the current ids.")
            }
            let service = SoundTools.voiceService
            let engine = SoundTools.voiceEngine
            let downloaded = engine.downloadedModels.filter { LocalVoiceCatalog.option(id: $0).map(LocalVoiceEngine.canRun) ?? false }
            let preferred = LocalVoiceCatalog.selected(in: SoundTools.voiceDefaults)
            let request = SoundTools.localRequest(for: line, in: project)
            // DC-0165: a character with a chosen voice is copied, whatever model is set for the rest.
            let copying = service == "device" && request.voiceReference != nil && engine.copiesVoices
                && LocalVoiceScript.indianLanguage(of: line.text) == nil
            let online = OnlineVoiceModel.chosen(for: .google, in: SoundTools.voiceDefaults)
            let source = LocalVoiceSource.of(text: line.text, service: service,
                                             price: String(format: "about $%.2f", max(0.01, SoundDesk.voicingCost(of: [line], model: service == "google" ? online : nil))),
                                             preferred: preferred, downloaded: downloaded, copying: copying, online: online)
            var answer: [String: EditValue] = [
                "line": .string(line.uuid), "character": .string(line.character), "text": .string(line.text),
                "service": .string(service), "model": .string(source.model), "where": .string(source.detail),
                "free": .bool(service == "device"),
                "emotion": .string(LocalVoicePrompt.emotion(for: request) ?? ""),
                "note": .string("\(source.model), \(source.detail)")
            ]
            if copying {
                answer["told"] = ["language": .string(LocalVoiceScript.qwenLanguage(of: line.text)),
                                  "copies": .string("the character's chosen voice"),
                                  "delivery": .string(LocalVoicePrompt.emotion(for: request).map { "This line is spoken: \($0)." } ?? "none")]
            } else if service == "device", case .success(let model) = LocalVoiceCatalog.model(for: line.text, preferred: preferred, downloaded: downloaded) {
                switch model.kind {
                case .qwenVoiceDesign:
                    answer["told"] = ["language": .string(LocalVoiceScript.qwenLanguage(of: line.text)),
                                      "voiceAndDelivery": .string(LocalVoicePrompt.qwenInstruct(for: request))]
                case .svara:
                    answer["told"] = ["voice": .string(LocalVoicePrompt.svaraVoice(for: request)),
                                      "emotionTag": .string(LocalVoicePrompt.svaraTag(for: LocalVoicePrompt.emotion(for: request)) ?? "none"),
                                      "text": .string(LocalVoicePrompt.svaraText(for: request))]
                case .qwenVoiceCopy:
                    break   // never chosen by itself: it stands in for the described voice
                }
            }
            // DC-0195: what Google is sent. Its 3.8 voice models take the
            // words, the direction and the inline sounds apart; the older
            // model takes one sentence.
            if service == "google" {
                let model = online
                let online = SoundTools.onlineRequest(for: line, in: project, model: model)
                if OnlineVoiceModel.readsInlineSounds(model) {
                    answer["told"] = ["voice": .string(online.voiceName ?? ""),
                                      "direction": .string(online.styleDirection ?? "none"),
                                      "transcript": .string(online.text),
                                      "sounds": .array(InlineSounds.sounds(in: online.text).map { .string("<\($0)>") })]
                } else {
                    answer["told"] = ["voice": .string(online.voiceName ?? ""),
                                      "instruction": .string(online.styleInstruction.map { "Say in a \($0) voice: \(online.text)" } ?? online.text)]
                    if !line.marked.isEmpty {
                        answer["warning"] = "This line has sounds marked in it, which this model does not read, so they are left out. Choose a Gemini 3.8 model with sound_voice_engine_set."
                    }
                }
            }
            if let problem = source.problem { answer["problem"] = .string(problem) }
            if service == "device", let warning = LocalVoicePrompt.speakerWarning(for: request) { answer["warning"] = .string(warning) }
            return .object(answer)


        case "sound_overview":
            let overview = SoundDesk.overview(of: project)
            // DC-0197: who would voice the film's lines now, and who made the takes there are.
            let engineInUse = SoundTools.voiceEngineInUse(for: project)
            var madeBy: [(maker: String, lines: Int)] = []
            for line in SoundDesk.lines(in: project, filter: .voiced) {
                let standing = TakeMakers.standing(of: line, projectFolder: bridge.projectFolder)
                let name = standing.maker.map(TakeMakers.group) ?? "Not recorded"
                if let at = madeBy.firstIndex(where: { $0.maker == name }) { madeBy[at].lines += 1 } else { madeBy.append((name, 1)) }
            }
            madeBy.sort { $0.lines > $1.lines }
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
                "voiceEngine": SoundTools.value(engineInUse),
                "takesMadeBy": .array(madeBy.map { ["maker": .string($0.maker), "lines": Self.number($0.lines)] }),
                "note": .string("\(overview.voiced) of \(overview.lines) lines voiced, \(overview.musicTracks) music tracks, \(overview.soundNotes) sound notes. \(engineInUse.sentence)")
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
                     "chosenVoice": .string(person.voiceReference ?? ""),
                     "chosenVoiceFrom": .string((person.voiceReference ?? "").isEmpty ? "" : (VoiceChoice.isRecording(person) ? "recording" : "made")),
                     "recording": .string(VoiceChoice.isRecording(person) ? (person.voiceReferenceRecording ?? "") : ""),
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
                                               age: args.values["age"]?.stringValue, gender: args.values["gender"]?.stringValue,
                                               years: args.int("years"))
            guard wanted != SoundDesk.VoiceChange() else {
                throw EditError.invalid("sound_voice_set: give at least one of voice, tone, personality, pace, accent, age, style, gender, years.")
            }
            try change(bridge) { try SoundDesk.setVoice(wanted, of: character, in: &$0) }
            let now = bridge.project.flatMap { project in SoundDesk.characterIndex(character, in: project).map { project.characters[$0] } }
            return ["ok": true, "character": .string(now?.name ?? character), "voice": .string(now?.voice ?? ""),
                    "note": .string("\(now?.name ?? character): \(now?.voice ?? "no voice")")]

        case "sound_voice_candidates":
            let wanted = try args.requireString("character")
            guard let index = SoundDesk.characterIndex(wanted, in: project), let folder = bridge.projectFolder else {
                throw EditError.notFound("sound_voice_candidates: there is no character called “\(wanted)”.")
            }
            let person = project.characters[index]
            let line = args.string("line").flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
                ?? VoiceChoice.line(for: person, in: project)
            do {
                let made = try await VoiceChoice.makeCandidates(for: person, line: line, count: args.int("count") ?? 3,
                                                                projectFolder: folder, round: args.int("round") ?? 0)
                return ["character": .string(person.name), "line": .string(line),
                        "description": .string(VoiceChoice.description(of: person)),
                        "candidates": .array(made.enumerated().map { ["candidate": .number(Double($0.offset + 1)), "file": .string($0.element)] }),
                        "note": "Made from the description above. The person should listen and choose; then call sound_voice_choose with the candidate's number."]
            } catch let problem as VoiceChoice.Problem {
                throw EditError.invalid("sound_voice_candidates: \(problem.message)")
            } catch let problem as LocalVoiceError {
                throw EditError.conflict("sound_voice_candidates: \(problem.errorDescription ?? "the voice could not be made")")
            }

        case "sound_voice_choose":
            let wanted = try args.requireString("character")
            guard let index = SoundDesk.characterIndex(wanted, in: project), let folder = bridge.projectFolder else {
                throw EditError.notFound("sound_voice_choose: there is no character called “\(wanted)”.")
            }
            let person = project.characters[index]
            let number = args.int("candidate") ?? 1
            let take = VoiceChoice.candidatePath(number, of: person)
            // The words are the ones the take was made with: the same line the candidates tool used.
            let line = VoiceChoice.spoken(in: take, projectFolder: folder) ?? VoiceChoice.line(for: person, in: project)
            do {
                try change(bridge) { try VoiceChoice.choose(take, line: line, for: person.characterId, in: &$0, projectFolder: folder) }
            } catch let problem as VoiceChoice.Problem {
                throw EditError.invalid("sound_voice_choose: \(problem.message)")
            }
            let copies = SoundTools.voiceEngine.copiesVoices
            return ["ok": true, "character": .string(person.name), "voice": .string(VoiceChoice.chosenPath(of: person)),
                    "copied": .bool(copies),
                    "note": .string(copies ? "\(person.name)'s lines now copy this voice. Voice them again (sound_lines_voice with regenerate) to hear it."
                                    : "Chosen, but the voice-copying model is not downloaded, so lines are still made from the description: call sound_voice_model_download with model copy.")]

        case "sound_voice_sample":
            let wanted = try args.requireString("character")
            guard let index = SoundDesk.characterIndex(wanted, in: project), let folder = bridge.projectFolder else {
                throw EditError.notFound("sound_voice_sample: there is no character called “\(wanted)”.")
            }
            let person = project.characters[index]
            let file = URL(fileURLWithPath: (try args.requireString("path") as NSString).expandingTildeInPath)
            guard FileManager.default.fileExists(atPath: file.path) else {
                throw EditError.notFound("sound_voice_sample: there is no file at \(file.path).")
            }
            let words = (args.string("words") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            var kept: VoiceChoice.Recording?
            do {
                try change(bridge) { kept = try VoiceChoice.use(recording: file, words: words, for: person.characterId, in: &$0, projectFolder: folder) }
            } catch let problem as VoiceChoice.Problem {
                throw EditError.invalid("sound_voice_sample: \(problem.message)")
            }
            let copies = SoundTools.voiceEngine.copiesVoices
            let lines = VoiceChoice.lines(of: person, in: project)
            var notes: [String] = []
            if let kept, kept.wasCut {
                notes.append(String(format: "The recording is %.1f s long; its first %.1f s are kept, so the words must be the words of that part only.", kept.fileSeconds, kept.seconds))
            }
            let changer = await VoiceChanger.shared.status()
            if words.isEmpty {
                // DC-0196: kept for the voice changer alone, which needs only the sound.
                notes.append("Kept without its words, so only the voice changer can use it: lines are still spoken from the description, and sound_voice_change changes their takes into this voice. Give words to let the voice-copying model speak new lines in it too.")
            } else {
                notes.append(copies ? "\(person.name)'s lines now copy this voice. Voice them again (sound_lines_voice with regenerate) to hear it."
                                    : "Kept, but the voice-copying model is not downloaded, so lines are still made from the description: call sound_voice_model_download with model copy.")
                if lines.indianScript > 0 {
                    notes.append("\(lines.indianScript) of \(person.name)'s \(lines.all) lines are in an Indian script: those are spoken by svara-TTS, which cannot copy a voice. The voice changer can change their takes into this voice (sound_voice_change).")
                }
                if let caution = VoiceChoice.wordsCaution(words) { notes.append(caution) }
                if SoundTools.voiceService != "device" {
                    notes.append("Dialogue is not voiced on this Mac at the moment, so the recording is not copied until it is (sound_voice_engine_set); the voice changer works on takes from any service.")
                }
            }
            if !changer.isSetUp { notes.append("The voice changer is not set up on this Mac (sound_voice_changer).") }
            return ["ok": true, "character": .string(person.name), "voice": .string(VoiceChoice.chosenPath(of: person)),
                    "recording": .string(file.lastPathComponent),
                    "seconds": .number(((kept?.seconds ?? 0) * 100).rounded() / 100),
                    "fileSeconds": .number(((kept?.fileSeconds ?? 0) * 100).rounded() / 100),
                    "cut": .bool(kept?.wasCut ?? false), "copied": .bool(copies && !words.isEmpty),
                    "usedBy": .array((words.isEmpty ? [] : [EditValue.string("copy")]) + [.string("changer")]),
                    "linesInAnIndianScript": .number(Double(lines.indianScript)), "lines": .number(Double(lines.all)),
                    "note": .string(notes.joined(separator: " "))]

        case "sound_voice_release":
            let wanted = try args.requireString("character")
            guard let index = SoundDesk.characterIndex(wanted, in: project) else {
                throw EditError.notFound("sound_voice_release: there is no character called “\(wanted)”.")
            }
            let id = project.characters[index].characterId
            try change(bridge) { try VoiceChoice.letGo(of: id, in: &$0) }
            return ["ok": true, "character": .string(project.characters[index].name), "note": "The voice is made from the description on every line again."]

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
            return ["total": Self.number(all.count),
                    "lines": .array(all.prefix(limit).map { Self.value($0, project: project, folder: bridge.projectFolder) }),
                    "note": .string("\(all.count) line\(all.count == 1 ? "" : "s")")]

        case "sound_line_direct":
            let line = try args.requireString("line")
            guard args.has("direction") || args.has("marked") else {
                throw EditError.invalid("sound_line_direct: give direction, marked, or both.")
            }
            var notes: [String] = []
            var answer: [String: EditValue] = ["ok": true, "line": .string(line)]
            // One change, so a marked text that is refused leaves the direction as it was.
            let direction = args.values["direction"]?.stringValue
            let marked = args.values["marked"]?.stringValue
            do {
                try change(bridge) {
                    if let marked { try SoundDesk.setMarked(marked, line: line, in: &$0) }
                    if let direction { try SoundDesk.setDirection(direction, line: line, in: &$0) }
                }
            } catch EditError.notFound(let message) where !message.contains("no line with the id") {
                throw EditError.invalid("sound_line_direct: \(message)")
            }
            if let direction {
                answer["direction"] = .string(direction)
                notes.append(direction.isEmpty ? "Direction cleared" : "Direction written")
            }
            if let marked {
                let kept = marked.trimmingCharacters(in: .whitespacesAndNewlines)
                answer["marked"] = .string(kept)
                answer["sounds"] = .array(InlineSounds.sounds(in: kept).map { .string("<\($0)>") })
                notes.append(kept.isEmpty ? "Marks cleared"
                             : "Sounds marked" + (OnlineVoiceModel.readsInlineSounds(OnlineVoiceModel.chosen(for: .google, in: SoundTools.voiceDefaults)) && SoundTools.voiceService == "google"
                                                  ? "" : "; they are read only when dialogue is voiced by google with a Gemini 3.8 model (sound_voice_engine_set)"))
            }
            answer["note"] = .string(notes.joined(separator: ". "))
            return .object(answer)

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
                "directed": Self.number(directed),
                "estimatedCost": Self.money(SoundTools.voiceService == "device" ? 0 : SoundDesk.voicingCost(of: lines)),
                "onThisMac": .bool(SoundTools.voiceService == "device"),
                "remaining": Self.number(remaining),
                "note": .string("\(result.voiced) line\(result.voiced == 1 ? "" : "s") voiced" + (result.failed > 0 ? ", \(result.failed) failed" : ""))
            ]
            if let problem = result.problem { answer["problem"] = .string(problem) }
            return .object(answer)

        case "sound_voice_change", "sound_voice_change_undo":
            guard let folder = bridge.projectFolder else {
                throw EditError.conflict("\(name): the open project has no folder yet. Save it first.")
            }
            let undo = name == "sound_voice_change_undo"
            let explicit = args.strings("lines")
            var groups: [(person: Character, lines: [SoundDesk.Line])] = []
            if explicit.isEmpty {
                guard let wanted = args.string("character") else {
                    throw EditError.invalid("\(name): name a character, or give line ids.")
                }
                guard let index = SoundDesk.characterIndex(wanted, in: project) else {
                    throw EditError.notFound("\(name): there is no character called “\(wanted)”.")
                }
                let person = project.characters[index]
                let all = SoundDesk.lines(in: project, character: person.name)
                let voiced = all.filter(\.hasTake)
                guard !voiced.isEmpty else {
                    throw EditError.conflict(all.isEmpty
                        ? "\(name): \(person.name) speaks no lines, so there are no takes."
                        : "\(name): none of \(person.name)'s \(all.count) lines has a take. Voice them first (sound_lines_voice): the voice changer changes takes, it does not speak text.")
                }
                groups = [(person, undo ? voiced : VoiceChangerTakes.linesToChange(of: person, in: project, projectFolder: folder,
                                                                                  again: args.bool("again") ?? false))]
            } else {
                let all = Dictionary(uniqueKeysWithValues: SoundDesk.lines(in: project).map { ($0.uuid, $0) })
                let unknown = explicit.filter { all[$0] == nil }
                guard unknown.isEmpty else {
                    throw EditError.notFound("\(name): no line has the id \(unknown.joined(separator: ", ")). Call sound_lines_list for the current ids.")
                }
                let chosen = explicit.compactMap { all[$0] }
                let bare = chosen.filter { !$0.hasTake }
                guard bare.isEmpty else {
                    throw EditError.conflict("\(name): no take on \(bare.count == 1 ? "line" : "lines") \(bare.map(\.uuid).joined(separator: ", ")). Voice \(bare.count == 1 ? "it" : "them") first (sound_lines_voice): the voice changer changes takes, it does not speak text.")
                }
                for line in chosen {
                    guard let index = SoundDesk.characterIndex(line.character, in: project) else {
                        throw EditError.conflict("\(name): line \(line.uuid) is spoken by “\(line.character)”, who is not one of the project's characters, so there is no voice reference for it.")
                    }
                    let person = project.characters[index]
                    if let at = groups.firstIndex(where: { $0.person.characterId == person.characterId }) {
                        groups[at].lines.append(line)
                    } else {
                        groups.append((person, [line]))
                    }
                }
            }
            let names = groups.map(\.person.name).joined(separator: ", ")
            if undo {
                let result = VoiceChangeRun.restore(lines: groups.flatMap(\.lines), bridge: bridge)
                var answer: [String: EditValue] = [
                    "ok": .bool(result.problem == nil), "character": .string(names),
                    "restored": Self.number(result.restored), "untouched": Self.number(result.untouched),
                    "note": .string(result.restored == 0
                        ? "No line of \(names) plays a changed take, so nothing was put back."
                        : "\(result.restored) take\(result.restored == 1 ? "" : "s") put back as \(result.restored == 1 ? "it was" : "they were") before the voice change. The changed takes are still in each line's takes (sound_takes_list).")]
                if let problem = result.problem { answer["problem"] = .string(problem) }
                return .object(answer)
            }
            let options = try SoundTools.changeOptions(args, tool: name)
            if case .notSetUp(let why) = await VoiceChanger.shared.status().state {
                throw EditError.conflict("\(name): \(why) Nothing was changed. sound_voice_changer_set sets the folder.")
            }
            for group in groups where VoiceChoice.changerReference(for: group.person, projectFolder: folder) == nil {
                let person = group.person
                throw EditError.conflict((person.voiceReference ?? "").isEmpty
                    ? "\(name): \(person.name) has no voice reference. Give them one with sound_voice_sample (a recording of the voice; its words are not needed for the voice changer), or choose a made voice with sound_voice_candidates and sound_voice_choose."
                    : "\(name): \(person.name)'s voice reference is missing from the project's files (\(person.voiceReference ?? "")). Give the recording again with sound_voice_sample.")
            }
            let wanted = groups.reduce(0) { $0 + $1.lines.count }
            guard wanted > 0 else {
                return ["ok": true, "character": .string(names), "changed": 0, "failed": 0, "remaining": 0,
                        "note": .string("Every take of \(names) is already in the reference voice. Pass again to change them once more.")]
            }
            var budget = SoundTools.voiceChangeLimit
            var total = VoiceChangeResult()
            for group in groups {
                let part = Array(group.lines.prefix(budget))
                guard !part.isEmpty else { break }
                budget -= part.count
                let result = await VoiceChangeRun.change(lines: part, of: group.person, bridge: bridge, options: options)
                total.changed += result.changed
                total.failed += result.failed
                total.soundSeconds += result.soundSeconds
                total.workSeconds += result.workSeconds
                total.lines += result.lines
                if let problem = result.problem { total.problem = problem }
                // The changer could not go on: the takes after this one would fail the same way.
                if result.left > 0 { break }
            }
            let remaining = wanted - total.changed - total.failed
            let speed = total.soundSeconds > 0 ? total.workSeconds / total.soundSeconds : 0
            var note = total.summary(remaining: remaining)
            if total.changed > 0 {
                note += String(format: " in %@ (%.1f times their length). ", SoundTools.duration(total.workSeconds), speed)
                    + "The takes they were made from are kept: sound_voice_change_undo puts them back. Nobody has listened to the changed takes yet."
            }
            if remaining > 0, total.problem == nil || total.changed > 0 { note += " Call again for the next \(min(remaining, SoundTools.voiceChangeLimit))." }
            var answer: [String: EditValue] = [
                "ok": .bool(total.changed > 0 || total.failed == 0), "character": .string(names),
                "changed": Self.number(total.changed), "failed": Self.number(total.failed), "remaining": Self.number(remaining),
                "soundSeconds": Self.hundredths(total.soundSeconds), "workSeconds": Self.hundredths(total.workSeconds),
                "speed": Self.hundredths(speed),
                "lines": .array(total.lines.map { line in
                    line.changed ? ["line": .string(line.id), "changed": true, "take": .string(line.note), "seconds": Self.hundredths(line.seconds)]
                                 : ["line": .string(line.id), "changed": false, "problem": .string(line.note)]
                }),
                "note": .string(note)]
            if let problem = total.problem { answer["problem"] = .string(problem) }
            return .object(answer)

        case "sound_line_use_file":
            let id = try args.requireString("line")
            guard SoundDesk.lines(in: project).contains(where: { $0.uuid == id }) else {
                throw EditError.notFound("sound_line_use_file: no line has the id \(id). Call sound_lines_list for the current ids.")
            }
            let file = URL(fileURLWithPath: (try args.requireString("path") as NSString).expandingTildeInPath)
            guard FileManager.default.fileExists(atPath: file.path) else {
                throw EditError.notFound("sound_line_use_file: there is no file at \(file.path).")
            }
            let used: LineFile.Used
            do { used = try LineFileRun.use(file, line: id, bridge: bridge) } catch let problem as SoundDesk.Problem {
                throw EditError.invalid("sound_line_use_file: \(problem.message)")
            } catch {
                throw EditError.conflict("sound_line_use_file: \(error.localizedDescription)")
            }
            var answer: [String: EditValue] = [
                "ok": true, "line": .string(id), "path": .string(used.path), "take": .string(used.take.id),
                "file": .string(file.lastPathComponent), "seconds": Self.hundredths(used.seconds),
                "sampleRate": .number(used.sampleRate), "channels": Self.number(used.channels),
                "madeBy": .string(TakeMakers.words(for: used.maker).sentence),
                "note": .string(String(format: "“%@” (%.1f s) is the take this line plays now. ", file.lastPathComponent, used.seconds)
                    + (used.kept.map { "The take it had is kept as \($0.id): sound_take_use puts it back." } ?? "The line had no take before.")
                    + " Nobody has listened to it in the film yet.")]
            if let kept = used.kept { answer["kept"] = .string(kept.id) }
            return .object(answer)

        case "sound_line_effects":
            let id = try args.requireString("line")
            guard SoundDesk.lines(in: project).contains(where: { $0.uuid == id }) else {
                throw EditError.notFound("sound_line_effects: no line has the id \(id). Call sound_lines_list for the current ids.")
            }
            let sound = try SoundTools.voiceSound(args, tool: name)
            let used: LineSound.Used
            do { used = try await LineSoundRun.shape(line: id, sound: sound, bridge: bridge) } catch let problem as SoundDesk.Problem {
                throw EditError.invalid("sound_line_effects: \(problem.message) Nothing was changed.")
            } catch {
                throw EditError.conflict("sound_line_effects: \(error.localizedDescription) Nothing was changed.")
            }
            let standing: TakeMakers.Standing = used.take.maker.map { .recorded($0) } ?? .notRecorded(.kept)
            var words: String
            if let on = used.sound {
                words = String(format: "“%@” is on this line's take now (%.1f s", on.name, used.seconds)
                    + (used.tailSeconds > 0 ? String(format: ", of which it rings on for %.1f s after the words", used.tailSeconds) : "")
                    + "). The take as it was is kept as \(used.original?.id ?? "a take"): call this again with As recorded, or sound_take_use, to put it back."
            } else {
                words = "The sound was taken off: the line plays the take as it was (\(used.take.id)). The shaped takes stay among its takes."
            }
            words += " Nobody has listened to it in the film yet."
            var answer: [String: EditValue] = [
                "ok": true, "line": .string(id), "path": .string(used.path), "take": .string(used.take.id),
                "sound": .string(used.sound?.name ?? VoiceSound.asRecorded.name),
                "seconds": Self.hundredths(used.seconds), "ringsOnSeconds": Self.hundredths(used.tailSeconds),
                "loudness": used.loudness.map { .number(($0 * 10).rounded() / 10) } ?? .null,
                "madeBy": .string(TakeMakers.words(for: standing).sentence),
                "note": .string(words)]
            if let original = used.original { answer["madeFrom"] = .string(original.id) }
            if let kept = used.kept { answer["kept"] = .string(kept.id) }
            return .object(answer)

        case "sound_line_clear_take":
            let line = try args.requireString("line")
            try change(bridge) { try SoundDesk.clearTake(line: line, in: &$0) }
            return ["ok": true, "line": .string(line), "note": "Take discarded"]

        case "sound_film_mix":
            let layout = FilmSound.layout(of: project, folder: bridge.projectFolder)
            var sounds = FilmSound.sounds(of: project, folder: bridge.projectFolder, layout: layout)
            let all = sounds.count
            if let wanted = args.string("scene") {
                guard let scene = SoundDesk.scene(wanted, in: project), let span = layout.scene(scene.uuid)?.span else {
                    throw EditError.notFound("sound_film_mix: there is no scene called “\(wanted)”.")
                }
                // A music track has no scene: it counts when it plays during this one.
                sounds = sounds.filter { $0.scene == scene.uuid || ($0.scene.isEmpty && $0.span.start < span.end && $0.span.end > span.start) }
            }
            if let from = args.double("from") { sounds = sounds.filter { $0.span.end > from } }
            if let to = args.double("to") { sounds = sounds.filter { $0.span.start < to } }
            if let kind = args.string("kind") {
                guard let wanted = FilmSound.Kind(rawValue: kind) else {
                    throw EditError.invalid("sound_film_mix: kind is one of \(FilmSound.Kind.allCases.map(\.rawValue).joined(separator: ", ")).")
                }
                sounds = sounds.filter { $0.kind == wanted }
            }
            if args.bool("problems") == true {
                sounds = sounds.filter { !SoundDesk.problems(of: $0, filmSeconds: layout.total, sceneEnd: layout.scene($0.scene)?.span.end).isEmpty }
            }
            let limit = 300
            let silent = sounds.filter { !$0.isHeard }.count
            return ["filmSeconds": Self.hundredths(layout.total), "film": .string(FilmSound.clock(layout.total)),
                    "total": Self.number(sounds.count), "heard": Self.number(sounds.count - silent), "silent": Self.number(silent),
                    "sounds": .array(sounds.prefix(limit).map { Self.value($0, layout: layout) }),
                    "note": .string(sounds.count > limit
                                    ? "The first \(limit) of \(sounds.count) are listed. Give scene, from and to, or kind, for fewer."
                                    : "\(sounds.count) of the film's \(all) sounds. Times are seconds of the film. heardSeconds is how much of a sound's place has sound in it.")]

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
            let layout = FilmSound.layout(of: project, folder: bridge.projectFolder)
            let place = try asked(args, layout: layout, secondKey: "start", tool: name)
            track.startTimeOffset = max(0, place.anchor.flatMap { FilmSound.second(of: $0, in: layout) } ?? place.second ?? 0)
            track.volume = min(1, max(0, args.double("level") ?? 1))
            track.fadeIn = max(0, args.double("fadeIn") ?? 0)
            track.fadeOut = max(0, args.double("fadeOut") ?? 0)
            let added = track
            try change(bridge) { SoundDesk.addMusic(added, to: &$0) }
            return ["ok": true, "track": Self.value(added), "heard": heard(added.id, bridge: bridge),
                    "note": .string("Added “\(added.name)”, \(SoundDesk.clock(added.duration)), from \(FilmSound.clock(added.startTimeOffset)). It stays at that second of the film.")]

        case "sound_music_update":
            let track = try args.requireString("track")
            let layout = FilmSound.layout(of: project, folder: bridge.projectFolder)
            let place = try asked(args, layout: layout, secondKey: "start", tool: name)
            let wanted = SoundDesk.MusicChange(name: args.string("name"), level: args.double("level"),
                                               muted: args.bool("muted"),
                                               start: place.anchor.flatMap { FilmSound.second(of: $0, in: layout) } ?? place.second,
                                               fadeIn: args.double("fadeIn"), fadeOut: args.double("fadeOut"))
            guard wanted != SoundDesk.MusicChange() else {
                throw EditError.invalid("sound_music_update: give at least one of name, level, muted, start, anchor, fadeIn, fadeOut.")
            }
            try change(bridge) { try SoundDesk.updateMusic(wanted, track: track, in: &$0) }
            let now = bridge.project.flatMap { project in SoundDesk.trackIndex(args.string("name") ?? track, in: project).map { project.soundtracks[$0] } }
            return ["ok": true, "track": now.map(Self.value) ?? .null, "heard": now.map { heard($0.id, bridge: bridge) } ?? .null,
                    "note": .string("Changed “\(now?.name ?? track)”")]

        case "sound_music_remove":
            let track = try args.requireString("track")
            try change(bridge) { try SoundDesk.removeMusic(track: track, from: &$0) }
            return ["ok": true, "note": .string("Removed “\(track)”")]

        case "sound_notes_list":
            let notes = SoundDesk.notes(in: project, scene: args.string("scene"), kind: args.string("kind"))
            let layout = FilmSound.layout(of: project, folder: bridge.projectFolder)
            let placed = Dictionary(FilmSound.sounds(of: project, folder: bridge.projectFolder, layout: layout).map { ($0.id, $0) },
                                    uniquingKeysWith: { first, _ in first })
            return ["total": Self.number(notes.count),
                    "notes": .array(notes.map { note in
                        var row = Self.value(note).objectValue ?? [:]
                        if let sound = placed[note.id] {
                            row["start"] = Self.hundredths(sound.span.start)
                            row["end"] = Self.hundredths(sound.span.end)
                            row["placed"] = .string(sound.placed.rawValue)
                            row["heardSeconds"] = Self.hundredths(sound.heard)
                        }
                        return .object(row)
                    }),
                    "note": .string("\(notes.count) sound note\(notes.count == 1 ? "" : "s"). start and end are seconds of the film; sound_film_mix says what is being said there.")]

        case "sound_note_add":
            let layout = FilmSound.layout(of: project, folder: bridge.projectFolder)
            let place = try asked(args, layout: layout, secondKey: "at", tool: name)
            // The scene: the one named, else the anchor's, else the one playing at that second.
            let scene: String
            if let anchor = place.anchor {
                scene = anchor.scene
            } else if let wanted = args.string("scene"), !wanted.isEmpty {
                scene = wanted
            } else if let second = place.second, let playing = layout.scene(at: second) {
                scene = playing.id
            } else {
                throw EditError.invalid("sound_note_add: give scene, or anchor, or at.")
            }
            let wanted = SoundDesk.NoteChange(kind: args.string("kind") ?? "ambient", description: try args.requireString("description"),
                                              level: args.int("level"), loop: args.bool("loop"),
                                              fadeIn: args.double("fadeIn"), fadeOut: args.double("fadeOut"))
            let spot = SoundDesk.NotePlace(second: place.second, anchor: place.anchor, length: args.double("length").flatMap { $0 > 0 ? $0 : nil })
            var id = ""
            try change(bridge) {
                id = try SoundDesk.addNote(wanted, toScene: scene, in: &$0)
                if spot != SoundDesk.NotePlace() { try SoundDesk.place(note: id, spot, in: &$0) }
            }
            if let path = args.string("file"), !path.isEmpty { try attach(path, toNote: id, bridge: bridge, tool: name) }
            let now = heard(id, bridge: bridge)
            return ["ok": true, "note_id": .string(id), "heard": now,
                    "note": .string("Sound note added. It starts at \(now["startsDuring"]?.stringValue ?? "its place in the scene").")]

        case "sound_note_update":
            let note = try args.requireString("note")
            let layout = FilmSound.layout(of: project, folder: bridge.projectFolder)
            let place = try asked(args, layout: layout, secondKey: "at", tool: name)
            let wanted = SoundDesk.NoteChange(kind: args.string("kind"), description: args.string("description"),
                                              level: args.int("level"), loop: args.bool("loop"),
                                              fadeIn: args.double("fadeIn"), fadeOut: args.double("fadeOut"))
            let file = args.values["file"]?.stringValue
            let unplace = args.bool("unplace") ?? false
            guard !(unplace && (place.second != nil || place.anchor != nil)) else {
                throw EditError.invalid("sound_note_update: unplace takes a pin or an anchor away; give it without at or anchor.")
            }
            // A note pinned at a second belongs to the scene playing then.
            let spot = SoundDesk.NotePlace(second: place.second, anchor: place.anchor, clears: unplace, length: args.double("length"),
                                           scene: place.second.flatMap { layout.scene(at: $0)?.id })
            guard wanted != SoundDesk.NoteChange() || file != nil || spot != SoundDesk.NotePlace() else {
                throw EditError.invalid("sound_note_update: give at least one thing to change.")
            }
            try change(bridge) {
                try SoundDesk.updateNote(wanted, note: note, in: &$0)
                if spot != SoundDesk.NotePlace() { try SoundDesk.place(note: note, spot, in: &$0) }
            }
            if let file {
                if file.isEmpty {
                    try change(bridge) { try SoundDesk.updateNote(.init(file: ""), note: note, in: &$0) }
                } else {
                    try attach(file, toNote: note, bridge: bridge, tool: name)
                }
            }
            let now = heard(note, bridge: bridge)
            return ["ok": true, "note_id": .string(note), "heard": now,
                    "note": .string("Sound note changed. It starts at \(now["startsDuring"]?.stringValue ?? "its place in the scene").")]

        case "sound_note_remove":
            let note = try args.requireString("note")
            try change(bridge) { try SoundDesk.removeNote(note, from: &$0) }
            return ["ok": true, "note": "Sound note removed"]

        case "sound_takes_export":
            guard let projectFolder = bridge.projectFolder else {
                throw EditError.conflict("sound_takes_export: the project has not been saved yet.")
            }
            guard let grouping = TakeExport.Grouping(rawValue: args.string("by") ?? "line") else {
                throw EditError.invalid("sound_takes_export: by is line or scene.")
            }
            let named = (args.string("folder") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let folder: URL
            if named.isEmpty {
                folder = projectFolder.appendingPathComponent("audio_out", isDirectory: true)
            } else if named.hasPrefix("/") || named.hasPrefix("~") {
                folder = URL(fileURLWithPath: (named as NSString).expandingTildeInPath, isDirectory: true)
            } else {
                folder = projectFolder.appendingPathComponent(named, isDirectory: true)
            }
            if let scene = args.string("scene"), SoundDesk.scene(scene, in: project) == nil {
                throw EditError.notFound("sound_takes_export: there is no scene called “\(scene)”.")
            }
            let result: TakeExport.Result
            do {
                result = try TakeExport.export(project: project, projectFolder: projectFolder, to: folder, by: grouping,
                                               scene: args.string("scene"), character: args.string("character"))
            } catch {
                throw EditError.conflict("sound_takes_export: could not write to \(folder.path): \(error.localizedDescription)")
            }
            let without = result.rows.filter { $0.status != "exported" }
            return ["ok": true, "folder": .string(result.folder.path), "list": .string(result.list.path),
                    "files": Self.number(result.files), "lines": Self.number(result.rows.count),
                    "exported": Self.number(result.exported), "withoutTake": Self.number(result.withoutTake),
                    "notExported": .array(without.prefix(50).map { ["line": .string($0.line), "speaker": .string($0.speaker), "status": .string($0.status)] }),
                    "note": .string("\(result.exported) of \(result.rows.count) line\(result.rows.count == 1 ? "" : "s") written as \(result.files) file\(result.files == 1 ? "" : "s")"
                                    + (result.withoutTake > 0 ? "; \(result.withoutTake) \(result.withoutTake == 1 ? "has" : "have") no take to write" : ""))]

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

        case "sound_line_words":
            let id = try args.requireString("line")
            let found = try soundFile(EditArguments(["line": .string(id)], tool: name), project: project, bridge: bridge, tool: name)
            let sound = try readSound(found.url, tool: name)
            let text = SoundDesk.lines(in: project).first { $0.uuid == id }?.text ?? ""
            let placed = SoundWords.place(text, in: sound)
            func time(_ frame: Int) -> EditValue { .number((sound.time(of: frame) * 100).rounded() / 100) }
            return ["line": .string(id), "text": .string(text), "seconds": .number((sound.seconds * 100).rounded() / 100),
                    "words": .array(placed.map { ["word": .string($0.text), "from": time($0.frames.lowerBound), "to": time($0.frames.upperBound)] }),
                    "pauses": .array(sound.quietStretches().map { ["from": time($0.lowerBound), "to": time($0.upperBound)] }),
                    "note": .string("\(placed.count) words placed by the pauses in the sound (an estimate)")]

        case "sound_takes_list":
            let id = try args.requireString("line")
            guard let folder = bridge.projectFolder else { throw EditError.conflict("sound_takes_list: the project has not been saved yet.") }
            guard SoundDesk.lines(in: project).contains(where: { $0.uuid == id }) else {
                throw EditError.notFound("sound_takes_list: no line has the id \(id). Call sound_lines_list for the current ids.")
            }
            let book = SoundTakes.book(line: id, projectFolder: folder)
            let playing = SoundDesk.lines(in: project).first { $0.uuid == id }.map { TakeMakers.standing(of: $0, projectFolder: folder) } ?? .noTake
            return ["line": .string(id), "inUse": .string(book.current ?? ""),
                    "inUseMadeBy": .string(TakeMakers.words(for: playing).sentence), "inUseMaker": SoundTools.makerValue(playing),
                    "direction": .string(book.base),
                    "phrases": .array(book.phrases.map { ["words": .string($0.words), "direction": .string($0.direction)] }),
                    "takes": .array(book.takes.map(Self.value)),
                    "note": .string(book.takes.isEmpty ? "No takes kept yet" : "\(book.takes.count) take\(book.takes.count == 1 ? "" : "s") kept")]

        case "sound_line_perform":
            let id = try args.requireString("line")
            let direction = try args.requireString("direction")
            let phrase = args.string("phrase")
            let takes: [SoundTake]
            do {
                takes = try await bridge.perform(line: id, phrase: phrase, direction: direction,
                                                 count: min(5, max(1, args.int("count") ?? 3)))
            } catch let problem as SoundDesk.Problem {
                throw EditError.notFound("sound_line_perform: \(problem.message)")
            } catch {
                throw EditError.conflict("sound_line_perform: \(error.localizedDescription)")
            }
            return ["ok": true, "line": .string(id), "answers": .array(takes.map(Self.value)),
                    "note": .string("\(takes.count) answer\(takes.count == 1 ? "" : "s") made; none is in use until chosen with sound_take_use")]

        case "sound_take_use":
            let id = try args.requireString("line"), take = try args.requireString("take")
            let path: String
            do { path = try bridge.useTake(take, line: id, phrase: args.string("phrase")) } catch let problem as SoundDesk.Problem {
                throw EditError.notFound("sound_take_use: \(problem.message)")
            } catch {
                throw EditError.conflict("sound_take_use: \(error.localizedDescription)")
            }
            return ["ok": true, "line": .string(id), "path": .string(path),
                    "note": .string(args.has("phrase") ? "Those words now come from \(take)" : "\(take) is in use")]

        case "sound_file_info":
            let found = try soundFile(args, project: project, bridge: bridge, tool: name)
            let sound = try readSound(found.url, tool: name)
            let pauses = sound.quietStretches()
            return [
                "path": .string(found.path), "seconds": .number((sound.seconds * 1000).rounded() / 1000),
                "sampleRate": .number(sound.sampleRate), "channels": Self.number(sound.channels.count),
                "peakDb": .number((SoundBuffer.decibels(sound.peak()) * 10).rounded() / 10),
                "levelDb": .number((SoundBuffer.decibels(sound.level()) * 10).rounded() / 10),
                "pauses": .array(pauses.prefix(60).map {
                    ["from": .number((sound.time(of: $0.lowerBound) * 100).rounded() / 100),
                     "to": .number((sound.time(of: $0.upperBound) * 100).rounded() / 100)]
                }),
                "firstVersionKept": .bool(bridge.projectFolder.map { SoundDesk.original(of: found.path, projectFolder: $0) != nil } ?? false),
                "note": .string(String(format: "%.2f s, peak %.1f dB, %d pause%@", sound.seconds,
                                       SoundBuffer.decibels(sound.peak()), pauses.count, pauses.count == 1 ? "" : "s"))
            ]

        case "sound_file_edit":
            let found = try soundFile(args, project: project, bridge: bridge, tool: name)
            guard let list = args.value("edits")?.arrayValue, !list.isEmpty else {
                throw EditError.invalid("sound_file_edit: \"edits\" must be a list such as [{\"op\": \"fade_in\", \"from\": 0, \"to\": 0.3}].")
            }
            var editing = SoundEditing(try readSound(found.url, tool: name))
            for (index, entry) in list.enumerated() {
                let edit = try Self.soundEdit(entry, on: editing.sound, number: index + 1)
                do { try editing.apply(edit) } catch {
                    throw EditError.invalid("sound_file_edit: edit \(index + 1) failed: \(error.localizedDescription)")
                }
            }
            guard editing.isChanged else { return ["ok": true, "changed": false, "note": "Those edits change nothing"] }
            let saved = try keepSound(editing.sound, found: found, bridge: bridge, tool: name)
            return ["ok": true, "changed": true, "path": .string(saved),
                    "seconds": .number((editing.sound.seconds * 1000).rounded() / 1000),
                    "steps": .array(editing.done.map { .string($0) }),
                    "note": .string(editing.done.joined(separator: "; "))]

        case "sound_file_restore":
            let found = try soundFile(args, project: project, bridge: bridge, tool: name)
            guard let folder = bridge.projectFolder, let first = SoundDesk.original(of: found.path, projectFolder: folder) else {
                throw EditError.conflict("sound_file_restore: no earlier version of \(found.path) is kept; it has not been edited.")
            }
            let sound = try readSound(first, tool: name)
            // DC-0197: who made the first version, asked while it is still kept.
            let firstMaker = TakeMakers.firstMaker(ofSoundAt: found.path, projectFolder: folder)
            do {
                try sound.write(to: found.url)
                try FileManager.default.removeItem(at: first)
            } catch {
                throw EditError.conflict("sound_file_restore: \(error.localizedDescription)")
            }
            if case .line(let id) = found.kind {
                TakeMakers.record(firstMaker, soundAt: found.path, line: id, projectFolder: folder)
            }
            try pointAtSound(found.path, sound: sound, found: found, bridge: bridge)
            return ["ok": true, "path": .string(found.path), "seconds": .number((sound.seconds * 1000).rounded() / 1000),
                    "note": "Put back as it first was"]

        default:
            throw EditError.invalid("\(name) is not a sound tool.")
        }
    }

    // MARK: Sound files

    private struct FoundSound {
        enum Kind { case line(String), track(String), note(String), file }
        var kind: Kind
        var path: String
        var url: URL
    }

    /// The one sound a call names, by line, track, note or path.
    private func soundFile(_ args: EditArguments, project: Project, bridge: SoundProjectBridge, tool: String) throws -> FoundSound {
        guard let folder = bridge.projectFolder else {
            throw EditError.conflict("\(tool): the project has not been saved yet, so it has no sound files.")
        }
        var kind = FoundSound.Kind.file
        var path = ""
        if let id = args.string("line") {
            guard let line = SoundDesk.lines(in: project).first(where: { $0.uuid == id }) else {
                throw EditError.notFound("\(tool): no line has the id \(id). Call sound_lines_list for the current ids.")
            }
            guard line.hasTake else { throw EditError.conflict("\(tool): that line has no voice take yet. Voice it with sound_lines_voice first.") }
            (kind, path) = (.line(id), line.take)
        } else if let wanted = args.string("track") {
            guard let index = SoundDesk.trackIndex(wanted, in: project) else {
                throw EditError.notFound("\(tool): there is no music track called \(wanted). Call sound_music_list.")
            }
            (kind, path) = (.track(project.soundtracks[index].id), project.soundtracks[index].audioFilePath)
        } else if let id = args.string("note") {
            guard let note = SoundDesk.notes(in: project).first(where: { $0.id == id }) else {
                throw EditError.notFound("\(tool): no sound note has the id \(id). Call sound_notes_list.")
            }
            guard note.hasFile else { throw EditError.conflict("\(tool): that sound note has no sound file attached.") }
            (kind, path) = (.note(id), note.file)
        } else if let given = args.string("path") {
            path = given
        } else {
            throw EditError.invalid("\(tool): name the sound with one of line, track, note or path.")
        }
        let url = folder.appendingPathComponent(path).standardizedFileURL
        guard url.path.hasPrefix(folder.standardizedFileURL.path + "/") else {
            throw EditError.invalid("\(tool): \(path) is outside the project folder.")
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw EditError.notFound("\(tool): there is no file at \(path) in the project folder.")
        }
        return FoundSound(kind: kind, path: path, url: url)
    }

    private func readSound(_ url: URL, tool: String) throws -> SoundBuffer {
        do { return try SoundBuffer(contentsOf: url) } catch {
            throw EditError.invalid("\(tool): \(url.lastPathComponent) could not be read as sound: \(error.localizedDescription)")
        }
    }

    /// Saves an edited sound (the first version kept) and points the project at it.
    private func keepSound(_ sound: SoundBuffer, found: FoundSound, bridge: SoundProjectBridge, tool: String) throws -> String {
        guard let folder = bridge.projectFolder else { throw EditError.conflict("\(tool): the project has not been saved yet.") }
        // DC-0197: a line's take keeps its maker through an edit, marked as edited.
        var before: TakeMaker?
        if case .line(let id) = found.kind { before = TakeMakers.standing(ofSoundAt: found.path, line: id, projectFolder: folder).maker }
        let saved: String
        do { saved = try SoundDesk.saveEdited(sound, over: found.path, projectFolder: folder) } catch {
            throw EditError.conflict("\(tool): the sound could not be saved: \(error.localizedDescription)")
        }
        if case .line(let id) = found.kind {
            TakeMakers.record(TakeMakers.edited(before), soundAt: saved, line: id, projectFolder: folder)
        }
        try pointAtSound(saved, sound: sound, found: found, bridge: bridge)
        return saved
    }

    private func pointAtSound(_ path: String, sound: SoundBuffer, found: FoundSound, bridge: SoundProjectBridge) throws {
        switch found.kind {
        case .line(let id): try change(bridge) { try SoundDesk.setTake(path, line: id, in: &$0) }
        case .track(let id):
            let samples = sound.outline(buckets: 2_048).map { max(abs($0.low), abs($0.high)) }
            try change(bridge) { try SoundDesk.setMusicFile(path, seconds: sound.seconds, samples: samples, track: id, in: &$0) }
        case .note(let id): try change(bridge) { try SoundDesk.updateNote(.init(file: path), note: id, in: &$0) }
        case .file: break
        }
        bridge.soundChanged(path)
    }

    /// One entry of sound_file_edit's list as an edit on the sound as it stands.
    static func soundEdit(_ entry: EditValue, on sound: SoundBuffer, number: Int) throws -> SoundEdit {
        guard let op = entry["op"]?.stringValue else {
            throw EditError.invalid("sound_file_edit: edit \(number) has no \"op\".")
        }
        let from = entry["from"]?.doubleValue, to = entry["to"]?.doubleValue
        var range: Range<Int>?
        if from != nil || to != nil {
            let lower = sound.frame(at: from ?? 0), upper = sound.frame(at: to ?? sound.seconds)
            guard upper > lower else {
                throw EditError.invalid("sound_file_edit: edit \(number) (\(op)): \"to\" must be after \"from\", inside the sound (\(String(format: "%.2f", sound.seconds)) s long).")
            }
            range = lower..<upper
        }
        func needRange() throws -> Range<Int> {
            guard let range else { throw EditError.invalid("sound_file_edit: edit \(number) (\(op)) needs \"from\" and \"to\" in seconds.") }
            return range
        }
        let half = min(sound.frames, Int(sound.sampleRate * 0.5))
        switch op {
        case "delete": return .delete(try needRange())
        case "keep": return .keep(try needRange())
        case "silence": return .silence(try needRange())
        case "pause":
            guard let seconds = entry["seconds"]?.doubleValue, seconds > 0 else {
                throw EditError.invalid("sound_file_edit: edit \(number) (pause) needs \"seconds\", the length of the pause.")
            }
            return .insertSilence(at: sound.frame(at: from ?? 0), seconds: seconds)
        case "gain":
            guard let db = entry["db"]?.doubleValue else {
                throw EditError.invalid("sound_file_edit: edit \(number) (gain) needs \"db\": positive is louder, negative quieter.")
            }
            return .gain(decibels: db, range)
        case "fade_in": return .fadeIn(range ?? 0..<half)
        case "fade_out": return .fadeOut(range ?? (sound.frames - half)..<sound.frames)
        case "normalize": return .normalize(peak: entry["db"]?.doubleValue ?? -1, range)
        case "reverse": return .reverse(range)
        case "trim_silence": return .trimSilentEnds
        case "trim_speech": return .trimToSpeech
        case "speed":
            let rate = entry["rate"]?.doubleValue ?? 1, semitones = entry["semitones"]?.doubleValue ?? 0
            guard rate >= 0.5, rate <= 2 else { throw EditError.invalid("sound_file_edit: edit \(number) (speed): \"rate\" is between 0.5 and 2.") }
            return .retime(rate: rate, semitones: semitones)
        default:
            throw EditError.invalid("sound_file_edit: edit \(number): \"\(op)\" is not an edit. Use delete, keep, silence, pause, gain, fade_in, fade_out, normalize, reverse, trim_silence, trim_speech or speed.")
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
