// DirectorsChairServices/Sources/DirectorsChairServices/Timing/FilmSound.swift
//
// DC-0190: when every sound of the film is heard. One rule, read by the
// Timeline (where a sound's block is drawn), the Sound score, Playback
// (what comes out of the speakers) and the tools an agent places sound
// with. A sound that is drawn at one moment and heard at another is the
// bug this file exists to prevent.

import Foundation
import DirectorsChairCore

public enum FilmSound {

    // MARK: - The film on its clock

    /// A line, an action or a narration at its moment of the film.
    public struct Item: Identifiable, Equatable, Sendable {
        public var id: String
        /// "dialogue", "action" or "narration".
        public var kind: String
        /// The id of its scene.
        public var scene: String
        /// The speaker of a line; "" for an action or a narration.
        public var who: String
        public var text: String
        public var span: FilmClock.Span
        /// The line's voice take, a path in the project; "" when it has none.
        public var take: String
        /// Its place in the scene's order.
        public var order: Int
    }

    public struct SceneSpan: Identifiable, Equatable, Sendable {
        public var id: String
        public var name: String
        public var sequence: String
        public var span: FilmClock.Span
    }

    public struct ShotSpan: Identifiable, Equatable, Sendable {
        public var id: String
        public var number: Int
        /// The id of its scene.
        public var scene: String
        public var span: FilmClock.Span
    }

    /// The whole film laid out on the app's one clock (`FilmClock`): the
    /// same walk the Timeline, Playback and `project_timing` make.
    public struct Layout: Equatable, Sendable {
        public var scenes: [SceneSpan] = []
        /// In the order they play.
        public var items: [Item] = []
        public var shots: [ShotSpan] = []
        public var total: Double = 0

        public init() {}

        /// The scene playing at a moment. After the film's end: the last scene.
        public func scene(at time: Double) -> SceneSpan? {
            scenes.last { $0.span.start <= time } ?? scenes.first
        }

        public func scene(_ id: String) -> SceneSpan? { scenes.first { $0.id == id } }

        /// The line, action or narration playing at a moment, or nil between them.
        public func item(at time: Double) -> Item? {
            items.first { time >= $0.span.start && time < $0.span.end }
        }

        public func item(_ id: String) -> Item? { items.first { $0.id == id } }

        /// The shot on screen at a moment.
        public func shot(at time: Double) -> ShotSpan? {
            shots.first { $0.span.duration > 0 && time >= $0.span.start && time < $0.span.end }
        }

        public func shot(_ id: String) -> ShotSpan? { shots.first { $0.id == id } }
    }

    public static func layout(of project: Project, folder: URL?) -> Layout {
        let wpm = FilmClock.wpm(of: project)
        var layout = Layout()
        var t = 0.0
        for sequence in project.sequences {
            for scene in sequence.scenes {
                let start = t
                var rows: [Item] = []
                for line in scene.dialogues {
                    rows.append(Item(id: line.id, kind: "dialogue", scene: scene.uuid, who: line.character,
                                     text: FilmClock.plainText(line.text),
                                     span: FilmClock.Span(start: 0, duration: FilmClock.seconds(of: line, wpm: wpm, folder: folder)),
                                     take: line.audioFilePath ?? "", order: line.chronologyNumber))
                }
                for action in scene.actions where action.parentDialogueId == nil {
                    rows.append(Item(id: action.id, kind: "action", scene: scene.uuid, who: "", text: action.description,
                                     span: FilmClock.Span(start: 0, duration: FilmClock.seconds(of: action)),
                                     take: "", order: action.chronologyNumber))
                }
                for narration in scene.narrations where narration.parentDialogueId == nil {
                    rows.append(Item(id: narration.id, kind: "narration", scene: scene.uuid, who: "",
                                     text: FilmClock.plainText(narration.text),
                                     span: FilmClock.Span(start: 0, duration: FilmClock.seconds(of: narration, wpm: wpm)),
                                     take: "", order: narration.chronologyNumber))
                }
                // By place in the scene; ties as listed (lines, then actions, then narrations).
                var spans: [String: FilmClock.Span] = [:]
                for var row in rows.enumerated().sorted(by: { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }).map(\.element) {
                    row.span.start = t
                    spans[row.id] = row.span
                    layout.items.append(row)
                    t += row.span.duration
                }
                if rows.isEmpty { t += FilmClock.minSceneSeconds }
                layout.scenes.append(SceneSpan(id: scene.uuid, name: scene.name, sequence: sequence.name,
                                               span: FilmClock.Span(start: start, duration: t - start)))
                let shown = FilmClock.shotSpans(for: scene.shots, sceneStart: start,
                                                sceneLength: max(t - start, FilmClock.minSceneSeconds), items: spans)
                for (shot, span) in zip(scene.shots, shown) {
                    layout.shots.append(ShotSpan(id: shot.uuid, number: shot.shotId, scene: scene.uuid, span: span))
                }
            }
        }
        layout.total = t
        return layout
    }

    // MARK: - Where a sound note sits

    /// How a sound came to be where it is.
    public enum Placed: String, Sendable {
        /// At a second of the film set by hand. It stays there.
        case second
        /// Against a line, an action, a narration or its scene. It moves with it.
        case anchor
        /// By its own start and end times.
        case ownTimes = "own_times"
        /// Attached to a line: it starts with the line.
        case line
        /// An ambience under its scene, from the scene's start.
        case scene
        /// At its place in the scene's order.
        case order
        /// A voice take: with its line.
        case take
        /// A music track: at its second of the film.
        case track
    }

    /// What a note is placed within: its scene, on the film's clock.
    public struct ScenePlace: Sendable {
        public var id: String
        public var start: Double
        public var end: Double
        /// When each line, action and narration of the scene plays, by id.
        public var items: [String: FilmClock.Span]
        /// The same items in the order they play: (place in the scene, start).
        public var order: [(order: Int, start: Double)]

        public init(id: String, start: Double, end: Double, items: [String: FilmClock.Span],
                    order: [(order: Int, start: Double)]) {
            self.id = id; self.start = start; self.end = end; self.items = items; self.order = order
        }
    }

    /// Where a sound note sits on the film's clock, and why.
    ///
    /// Start, first that applies: a second set by hand; its anchor's edge
    /// plus its offset; the line it is attached to; its own start time; for
    /// an ambience the scene's start; else the start of the first line,
    /// action or narration at or after its place in the scene (the scene's
    /// end when it comes after them all).
    ///
    /// Length, first that applies: a length set by hand; its own end time
    /// (when its own times place it); for an ambience, to the end of its
    /// scene (once through its file when the file is shorter and does not
    /// loop); its file's length; the length of the line it is attached to;
    /// `FilmClock.soundNoteSeconds`.
    public static func place(_ note: SoundNote, in scene: ScenePlace, fileSeconds: Double?) -> (span: FilmClock.Span, placed: Placed) {
        let file = (fileSeconds ?? 0) > 0 ? fileSeconds : nil
        let attached = note.parentDialogueId.flatMap { scene.items[$0] }
        // A note attached to a line goes with the line, as it always has;
        // its own times count only when it is attached to nothing.
        let ownTimes: (start: Double, end: Double)? = {
            guard attached == nil, let start = note.startTime, let end = note.endTime, end > start else { return nil }
            return (start, end)
        }()
        let isAmbience = note.soundType.lowercased() == "ambient"

        var start: Double
        let placed: Placed
        if let second = note.manualStartTime {
            (start, placed) = (second, .second)
        } else if let against = anchorSpan(of: note, in: scene) {
            (start, placed) = ((note.anchorEdge == "end" ? against.end : against.start) + (note.anchorOffset ?? 0), .anchor)
        } else if let attached {
            (start, placed) = (attached.start, .line)
        } else if let ownTimes {
            (start, placed) = (ownTimes.start, .ownTimes)
        } else if isAmbience {
            (start, placed) = (scene.start, .scene)
        } else {
            let at = scene.order.first { $0.order >= note.chronologyNumber }?.start
            (start, placed) = (at ?? (scene.order.isEmpty ? scene.start : scene.end), .order)
        }
        start = max(0, start)

        let length: Double
        if let hand = note.manualDuration, hand > 0 {
            length = hand
        } else if let ownTimes {
            length = ownTimes.end - ownTimes.start
        } else if isAmbience, scene.end - start > 0.05 {
            let room = scene.end - start
            length = (file != nil && !note.loop) ? min(room, file ?? room) : room
        } else if let file {
            length = file
        } else if let attached, attached.duration > 0 {
            length = attached.duration
        } else {
            length = FilmClock.soundNoteSeconds
        }
        return (FilmClock.Span(start: start, duration: length), placed)
    }

    /// What a note is anchored to, when that is still in its scene.
    static func anchorSpan(of note: SoundNote, in scene: ScenePlace) -> FilmClock.Span? {
        guard let id = note.anchorId, !id.isEmpty else { return nil }
        if id == scene.id { return FilmClock.Span(start: scene.start, duration: scene.end - scene.start) }
        return scene.items[id]
    }

    // MARK: - Every sound of the film

    public enum Kind: String, CaseIterable, Sendable {
        case voice, music, ambience, effect
        case musicCue = "music_cue"
        case voiceEffect = "voice_effect"

        /// From a sound note's stored type.
        public init(soundType: String) {
            switch soundType.lowercased() {
            case "ambient": self = .ambience
            case "music": self = .musicCue
            case "dialogue_sfx": self = .voiceEffect
            default: self = .effect
            }
        }

        public var title: String {
            switch self {
            case .voice: return "Voice"
            case .music: return "Music track"
            case .ambience: return "Ambience"
            case .effect: return "Effect"
            case .musicCue: return "Music cue"
            case .voiceEffect: return "Voice effect"
            }
        }
    }

    /// One sound of the film: a voice take, a music track, or a sound note.
    public struct Sound: Identifiable, Equatable, Sendable {
        /// The line's id, the track's id or the note's id.
        public var id: String
        public var kind: Kind
        /// The line's words, the track's name or the note's description.
        public var name: String
        /// The id and name of its scene; "" for a music track.
        public var scene: String
        public var sceneName: String
        /// Its sound file, a path in the project; "" when it has none.
        public var file: String
        /// The file's own length; nil when there is no file or it cannot be read.
        public var fileSeconds: Double?
        /// Where it sits on the film's clock: the block the Timeline draws.
        public var span: FilmClock.Span
        /// 0…1.
        public var level: Double
        public var loop: Bool
        public var fadeIn: Double
        public var fadeOut: Double
        public var muted: Bool
        public var placed: Placed
        /// What it is placed against (`placed == .anchor`), else "".
        public var anchor: String
        public var anchorEdge: String
        public var anchorOffset: Double

        public init(id: String, kind: Kind, name: String, scene: String, sceneName: String, file: String, fileSeconds: Double?,
                    span: FilmClock.Span, level: Double, loop: Bool, fadeIn: Double, fadeOut: Double, muted: Bool,
                    placed: Placed, anchor: String, anchorEdge: String, anchorOffset: Double) {
            self.id = id
            self.kind = kind
            self.name = name
            self.scene = scene
            self.sceneName = sceneName
            self.file = file
            self.fileSeconds = fileSeconds
            self.span = span
            self.level = level
            self.loop = loop
            self.fadeIn = fadeIn
            self.fadeOut = fadeOut
            self.muted = muted
            self.placed = placed
            self.anchor = anchor
            self.anchorEdge = anchorEdge
            self.anchorOffset = anchorOffset
        }

        /// The seconds of its span in which sound comes out: none without a
        /// readable file; once through the file unless it loops.
        public var heard: Double {
            guard let fileSeconds, fileSeconds > 0 else { return 0 }
            return loop ? span.duration : min(span.duration, fileSeconds)
        }

        /// Whether anything of it reaches the speakers.
        public var isHeard: Bool { heard > 0 && level > 0 && !muted }
    }

    /// Every sound of the film in the order it starts: the voice takes, the
    /// music tracks and the sound notes (those without a file too: they
    /// have a place and make no sound).
    public static func sounds(of project: Project, folder: URL?) -> [Sound] {
        sounds(of: project, folder: folder, layout: layout(of: project, folder: folder))
    }

    public static func sounds(of project: Project, folder: URL?, layout: Layout) -> [Sound] {
        var found: [Sound] = []
        var items: [String: [Item]] = [:]
        for item in layout.items { items[item.scene, default: []].append(item) }
        let names = Dictionary(layout.scenes.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })

        for item in layout.items where item.kind == "dialogue" && !item.take.isEmpty {
            found.append(Sound(id: item.id, kind: .voice, name: item.text, scene: item.scene, sceneName: names[item.scene] ?? "",
                               file: item.take, fileSeconds: TakeLengths.shared.seconds(of: item.take, in: folder),
                               span: item.span, level: 1, loop: false, fadeIn: 0, fadeOut: 0, muted: false,
                               placed: .take, anchor: "", anchorEdge: "", anchorOffset: 0))
        }
        for track in project.soundtracks.sorted(by: { $0.sortOrder < $1.sortOrder }) {
            found.append(Sound(id: track.id, kind: .music, name: track.name, scene: "", sceneName: "",
                               file: track.audioFilePath,
                               fileSeconds: TakeLengths.shared.seconds(of: track.audioFilePath, in: folder),
                               span: FilmClock.Span(start: track.startTimeOffset, duration: track.duration),
                               level: min(1, max(0, track.volume)), loop: false, fadeIn: track.fadeIn, fadeOut: track.fadeOut,
                               muted: track.isMuted, placed: .track, anchor: "", anchorEdge: "", anchorOffset: 0))
        }
        for scene in project.sequences.flatMap(\.scenes) {
            guard let span = layout.scene(scene.uuid)?.span else { continue }
            let own = items[scene.uuid] ?? []
            let place = ScenePlace(id: scene.uuid, start: span.start, end: span.end,
                                   items: Dictionary(own.map { ($0.id, $0.span) }, uniquingKeysWith: { first, _ in first }),
                                   order: own.map { ($0.order, $0.span.start) })
            for note in scene.soundNotes.sorted(by: { $0.chronologyNumber < $1.chronologyNumber }) {
                let file = note.audioFilePath ?? ""
                let seconds = file.isEmpty ? nil : TakeLengths.shared.seconds(of: file, in: folder)
                let (spot, placed) = FilmSound.place(note, in: place, fileSeconds: seconds)
                found.append(Sound(id: note.uuid, kind: Kind(soundType: note.soundType), name: note.description,
                                   scene: scene.uuid, sceneName: scene.name, file: file, fileSeconds: seconds, span: spot,
                                   level: Double(note.volume) / 100, loop: note.loop, fadeIn: note.fadeInDuration,
                                   fadeOut: note.fadeOutDuration, muted: false, placed: placed,
                                   anchor: placed == .anchor ? (note.anchorId ?? "") : "",
                                   anchorEdge: placed == .anchor ? (note.anchorEdge == "end" ? "end" : "start") : "",
                                   anchorOffset: placed == .anchor ? (note.anchorOffset ?? 0) : 0))
            }
        }
        return found.enumerated().sorted { ($0.element.span.start, $0.offset) < ($1.element.span.start, $1.offset) }.map(\.element)
    }

    // MARK: - What comes out of the speakers

    /// How loud a sound is at a moment of the film, 0…1: its level, brought
    /// up over its fade in and down over its fade out. 0 outside the time
    /// it is heard. A muted sound still has a gain; the player skips it.
    public static func gain(of sound: Sound, at time: Double) -> Double {
        let into = time - sound.span.start, heard = sound.heard
        guard into >= 0, into < heard else { return 0 }
        var gain = min(1, max(0, sound.level))
        if sound.fadeIn > 0 { gain *= min(1, into / sound.fadeIn) }
        if sound.fadeOut > 0 { gain *= min(1, (heard - into) / sound.fadeOut) }
        return max(0, gain)
    }

    /// Where in its file a sound is at a moment of the film, or nil when it
    /// is not being heard then. A looping sound starts its file again.
    public static func filePosition(of sound: Sound, at time: Double) -> Double? {
        guard let length = sound.fileSeconds, length > 0 else { return nil }
        let into = time - sound.span.start
        guard into >= 0, into < sound.heard else { return nil }
        return sound.loop ? into.truncatingRemainder(dividingBy: length) : into
    }

    // MARK: - Anchors

    /// What a sound is placed against, as it is stored on the note.
    public struct Anchor: Equatable, Sendable {
        /// The id of the scene the note belongs in.
        public var scene: String
        /// A line, action or narration of that scene, or the scene's own id.
        public var id: String
        /// "start" or "end".
        public var edge: String
        /// Seconds from that edge; negative is before it.
        public var offset: Double

        public init(scene: String, id: String, edge: String = "start", offset: Double = 0) {
            self.scene = scene; self.id = id; self.edge = edge == "end" ? "end" : "start"; self.offset = offset
        }
    }

    /// The anchor that holds a sound at a second of the film as it stands
    /// now: the line, action or narration playing then, else the scene, and
    /// how far into it. A sound placed this way stays with that moment of
    /// the story when earlier lines get longer or shorter.
    public static func anchor(at time: Double, in layout: Layout) -> Anchor? {
        guard let scene = layout.scene(at: time) else { return nil }
        if let item = layout.items.first(where: { $0.scene == scene.id && time >= $0.span.start && time < $0.span.end }) {
            return Anchor(scene: scene.id, id: item.id, offset: time - item.span.start)
        }
        return Anchor(scene: scene.id, id: scene.id, offset: time - scene.span.start)
    }

    /// The anchor for "at this edge of that thing, plus an offset": a line,
    /// an action, a narration, a scene (by id or name) or a shot. A shot is
    /// not stored as an anchor: the sound is anchored to what plays at that
    /// moment of the shot, in the shot's scene.
    public static func anchor(on wanted: String, edge: String, offset: Double, in layout: Layout) -> Anchor? {
        let edge = edge == "end" ? "end" : "start"
        if let item = layout.item(wanted) { return Anchor(scene: item.scene, id: item.id, edge: edge, offset: offset) }
        if let scene = layout.scene(wanted) ?? layout.scenes.first(where: { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }) {
            return Anchor(scene: scene.id, id: scene.id, edge: edge, offset: offset)
        }
        if let shot = layout.shot(wanted), let scene = layout.scene(shot.scene) {
            let time = (edge == "end" ? shot.span.end : shot.span.start) + offset
            if let item = layout.items.first(where: { $0.scene == scene.id && time >= $0.span.start && time < $0.span.end }) {
                return Anchor(scene: scene.id, id: item.id, offset: time - item.span.start)
            }
            return Anchor(scene: scene.id, id: scene.id, offset: time - scene.span.start)
        }
        return nil
    }

    /// The second of the film an anchor stands for now, or nil when what it
    /// names is gone.
    public static func second(of anchor: Anchor, in layout: Layout) -> Double? {
        let span = anchor.id == anchor.scene ? layout.scene(anchor.scene)?.span : layout.item(anchor.id)?.span
        guard let span else { return nil }
        return max(0, (anchor.edge == "end" ? span.end : span.start) + anchor.offset)
    }

    // MARK: - Reading a moment

    /// "1:02.35": minutes, seconds and hundredths, for telling a person or
    /// an agent exactly where something is.
    public static func clock(_ seconds: Double) -> String {
        let hundredths = Int((max(0, seconds) * 100).rounded())
        let (minutes, rest) = (hundredths / 6000, hundredths % 6000)
        return String(format: "%d:%02d.%02d", minutes, rest / 100, rest % 100)
    }

    /// What is happening at a moment, in words: "0:42.30, in “The Lamp”,
    /// 0.40 s into Narrator: “Once, at the edge…”, shot 5 on screen".
    public static func describe(_ time: Double, in layout: Layout) -> String {
        var parts = [clock(time)]
        if time >= layout.total, layout.total > 0 {
            parts.append("after the film's last line")
        } else if let scene = layout.scene(at: time) {
            parts.append("in “\(scene.name)”")
        }
        if let item = layout.item(at: time) {
            let words = item.text.count > 48 ? String(item.text.prefix(48)) + "…" : item.text
            let what = item.kind == "dialogue" ? "\(item.who): “\(words)”" : "the \(item.kind) “\(words)”"
            parts.append(String(format: "%.2f s into %@", time - item.span.start, what))
        } else if time < layout.total {
            parts.append("between lines")
        }
        if let shot = layout.shot(at: time) { parts.append("shot \(shot.number) on screen") }
        return parts.joined(separator: ", ")
    }
}
