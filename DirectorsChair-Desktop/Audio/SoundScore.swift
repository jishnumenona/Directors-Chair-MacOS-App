//
//  SoundScore.swift
//  DirectorsChair-Desktop
//
//  DC-0148: the film laid out in time for the Sound section's Score view —
//  when each scene starts and how long it runs, when each line is spoken,
//  where each written sound falls. The clock is Playback's (the same
//  estimates and manual durations `PlaybackViewModel.buildPlaylist` uses),
//  so the Score, the playhead and what is heard agree; a test holds the two
//  together.
//

import Foundation
import CoreGraphics
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

struct SoundScore: Equatable {

    struct SceneSpan: Identifiable, Equatable {
        var id: String
        var name: String
        var sequence: String
        var start: Double
        var duration: Double
        /// Project-relative path of the scene's picture, "" when it has none.
        var still: String
        var caption: String
        var lines: Int
        var voiced: Int
    }

    struct Clip: Identifiable, Equatable {
        var line: SoundDesk.Line
        var start: Double
        var duration: Double
        var id: String { line.uuid }
    }

    /// A sound note at its moment in the film: where `FilmSound.place` puts
    /// it, which is where the Timeline draws it and Playback plays it.
    struct Cue: Identifiable, Equatable {
        var note: SoundDesk.Note
        var start: Double
        var duration: Double
        var id: String { note.id }
    }

    /// What one scene holds, for drawing only the scenes on screen.
    struct SceneContent: Equatable {
        var clips: [Clip] = []
        var beds: [Cue] = []
        var effects: [Cue] = []
        var musicCues: [Cue] = []
    }

    /// By scene id.
    var content: [String: SceneContent] = [:]
    var scenes: [SceneSpan] = []
    var clips: [Clip] = []
    var beds: [Cue] = []
    var effects: [Cue] = []
    var musicCues: [Cue] = []
    /// The film's length on Playback's clock.
    var total: Double = 0
    /// How far the Score runs: the film, or a music track that outlasts it.
    var span: Double = 0

    /// The line being spoken at a moment of the film, or nil between lines.
    /// Clips are in time order.
    func clip(at time: Double) -> Clip? {
        var low = 0, high = clips.count - 1
        while low <= high {
            let middle = (low + high) / 2, clip = clips[middle]
            if time < clip.start { high = middle - 1 }
            else if time >= clip.start + clip.duration { low = middle + 1 }
            else { return clip }
        }
        return nil
    }

    /// `folder` is the project's folder: a line with a voice take lasts as
    /// long as the take.
    init(project: Project, folder: URL? = nil) {
        let wpm = FilmClock.wpm(of: project)
        // One pass over the project: a film of hundreds of scenes must open at once.
        let lines = Dictionary(uniqueKeysWithValues: SoundDesk.lines(in: project).map { ($0.uuid, $0) })
        var notes: [String: [SoundDesk.Note]] = [:]
        for note in SoundDesk.notes(in: project) { notes[note.sceneUUID, default: []].append(note) }
        var t: Double = 0
        for sequence in project.sequences {
            for scene in sequence.scenes {
                let sceneStart = t
                // (place in the scene, start) for placing sound notes afterwards.
                var moments: [(order: Int, start: Double)] = []
                var spans: [String: FilmClock.Span] = [:]
                var items: [(order: Int, length: Double, dialogue: Dialogue?, id: String)] = []
                // DC-0171: the one clock every screen uses.
                for dialogue in scene.dialogues {
                    items.append((dialogue.chronologyNumber, FilmClock.seconds(of: dialogue, wpm: wpm, folder: folder), dialogue, dialogue.id))
                }
                for action in scene.actions where action.parentDialogueId == nil {
                    items.append((action.chronologyNumber, FilmClock.seconds(of: action), nil, action.id))
                }
                for narration in scene.narrations where narration.parentDialogueId == nil {
                    items.append((narration.chronologyNumber, FilmClock.seconds(of: narration, wpm: wpm), nil, narration.id))
                }
                // The same order Playback uses: by place in the scene, ties as listed.
                let ordered = items.enumerated().sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }
                    .map(\.element)
                var spoken = 0, voiced = 0
                var held = SceneContent()
                for item in ordered {
                    moments.append((item.order, t))
                    spans[item.id] = FilmClock.Span(start: t, duration: item.length)
                    if let dialogue = item.dialogue, let line = lines[dialogue.uuid] {
                        held.clips.append(Clip(line: line, start: t, duration: item.length))
                        spoken += 1
                        if line.hasTake { voiced += 1 }
                    }
                    t += item.length
                }
                if scene.dialogues.isEmpty && scene.actions.isEmpty && scene.narrations.isEmpty {
                    t += Double(TimelineWPMConstants.minSceneDuration)
                }
                let caption = [scene.timeOfDay, scene.location].compactMap { $0 }.filter { !$0.isEmpty }
                    .joined(separator: " · ")
                scenes.append(SceneSpan(id: scene.uuid, name: scene.name, sequence: sequence.name, start: sceneStart,
                                        duration: t - sceneStart, still: scene.sceneOverviewImage ?? "",
                                        caption: caption, lines: spoken, voiced: voiced))

                // DC-0190: one rule for where a sound note sits, shared with the
                // Timeline and with what Playback plays.
                let written = Dictionary(scene.soundNotes.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
                let place = FilmSound.ScenePlace(id: scene.uuid, start: sceneStart, end: t, items: spans, order: moments)
                for note in notes[scene.uuid] ?? [] {
                    guard let stored = written[note.id] else { continue }
                    let span = FilmSound.place(stored, in: place,
                                               fileSeconds: note.hasFile ? TakeLengths.shared.seconds(of: note.file, in: folder) : nil).span
                    let cue = Cue(note: note, start: span.start, duration: span.duration)
                    switch note.kind.lowercased() {
                    case "ambient": held.beds.append(cue)
                    case "music": held.musicCues.append(cue)
                    default: held.effects.append(cue)
                    }
                }
                clips += held.clips
                beds += held.beds
                effects += held.effects
                musicCues += held.musicCues
                content[scene.uuid] = held
            }
        }
        total = t
        span = max(t, project.soundtracks.map { $0.startTimeOffset + $0.duration }.max() ?? 0)
    }

    /// The scene playing at a time.
    func scene(at time: Double) -> SceneSpan? {
        scenes.last { $0.start <= time } ?? scenes.first
    }

    /// "1:30", "1:02:03" or "90" → seconds.
    static func seconds(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":").map { Double($0) }
        guard !parts.isEmpty, parts.count <= 3, !parts.contains(where: { $0 == nil }) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }
}
