// DirectorsChairCore/Editing/EditDocument.swift
//
// DC-0137 Editor: the edit, as one value. Everything the Editor shows,
// renders or lets an agent change is in this document — tracks of clips with
// absolute positions, transitions on the cuts, keyframes by property path,
// an ordered effect stack per clip. The renderer compiles it; the MCP tools
// mutate it; undo is a previous copy of it.
//
// Time is exact: Int64 ticks at 240,000 per second, a rate every common
// frame rate (23.976, 24, 25, 29.97, 30, 50, 59.94, 60) and 48 kHz audio
// divide evenly. Timeline positions are snapped to the frame grid.

import Foundation

// MARK: - Time

public typealias EditTicks = Int64

public enum EditClock {
    public static let timescale: Int64 = 240_000

    public static func ticks(seconds: Double) -> EditTicks {
        EditTicks((seconds * Double(timescale)).rounded())
    }

    public static func seconds(_ ticks: EditTicks) -> Double {
        Double(ticks) / Double(timescale)
    }
}

public struct EditFrameRate: Codable, Equatable, Hashable, Sendable {
    public var numerator: Int
    public var denominator: Int

    public init(numerator: Int, denominator: Int = 1) {
        self.numerator = max(1, numerator)
        self.denominator = max(1, denominator)
    }

    /// The nearest standard rate for a decimal such as 23.976 or 29.97.
    public init(fps: Double) {
        let ntsc: [(Double, Int)] = [(23.976, 24000), (29.97, 30000), (59.94, 60000), (47.952, 48000), (119.88, 120000)]
        if let match = ntsc.first(where: { abs($0.0 - fps) < 0.01 }) {
            self.init(numerator: match.1, denominator: 1001)
        } else {
            self.init(numerator: max(1, Int(fps.rounded())), denominator: 1)
        }
    }

    public var fps: Double { Double(numerator) / Double(denominator) }

    public var ticksPerFrame: EditTicks {
        max(1, EditClock.timescale * Int64(denominator) / Int64(numerator))
    }

    public func snap(_ ticks: EditTicks) -> EditTicks {
        let frame = ticksPerFrame
        return ((ticks + (ticks >= 0 ? frame / 2 : -frame / 2)) / frame) * frame
    }

    public func frames(_ ticks: EditTicks) -> Int { Int(ticks / ticksPerFrame) }
    public func ticks(frames: Int) -> EditTicks { EditTicks(frames) * ticksPerFrame }
}

// MARK: - Settings

public struct EditSettings: Codable, Equatable, Sendable {
    public var width: Int
    public var height: Int
    public var frameRate: EditFrameRate
    public var sampleRate: Int
    /// "#RRGGBB" — what shows where no clip covers the frame.
    public var backgroundColor: String
    /// "sdr" (Rec. 709, the default), "hlg" or "pq" (Rec. 2020 HDR, 10-bit).
    public var dynamicRange: String?

    public init(width: Int = 1920, height: Int = 1080, frameRate: EditFrameRate = EditFrameRate(numerator: 24),
                sampleRate: Int = 48_000, backgroundColor: String = "#000000") {
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.sampleRate = sampleRate
        self.backgroundColor = backgroundColor
    }

    public var aspect: Double { Double(width) / Double(max(1, height)) }
    public var range: String { dynamicRange ?? "sdr" }
    public var isHDR: Bool { range == "hlg" || range == "pq" }
}

// MARK: - Sources

public enum EditSourceKind: String, Codable, CaseIterable, Sendable {
    case video, audio, image, text
}

/// One thing the edit can draw on. Sources are read-only material: the
/// Sources tab shows them, clips reference them, nothing here edits them.
public struct EditSource: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: EditSourceKind
    public var name: String
    /// Project-relative when the file is inside the project folder,
    /// absolute otherwise. Empty for text sources.
    public var path: String
    public var duration: EditTicks
    public var width: Int
    public var height: Int
    public var frameRate: Double
    public var hasVideo: Bool
    public var hasAudio: Bool
    public var audioChannels: Int
    /// What it is for the edit: footage, generated, still, music, sfx,
    /// voice, script, reference.
    public var role: String
    /// Where it came from: take, shot, scene, character, location,
    /// soundtrack, import.
    public var origin: String
    /// Story context — scene, shot, take, character, rating, notes.
    public var context: [String: String]
    public var tags: [String]
    /// The words, for text sources and for transcribed media.
    public var text: String
    public var fileSize: Int64
    public var missing: Bool

    public init(id: String = EditID.make("src"), kind: EditSourceKind, name: String, path: String = "",
                duration: EditTicks = 0, width: Int = 0, height: Int = 0, frameRate: Double = 0,
                hasVideo: Bool = false, hasAudio: Bool = false, audioChannels: Int = 0,
                role: String = "", origin: String = "import", context: [String: String] = [:],
                tags: [String] = [], text: String = "", fileSize: Int64 = 0, missing: Bool = false) {
        self.id = id
        self.kind = kind
        self.name = name
        self.path = path
        self.duration = duration
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.hasVideo = hasVideo
        self.hasAudio = hasAudio
        self.audioChannels = audioChannels
        self.role = role
        self.origin = origin
        self.context = context
        self.tags = tags
        self.text = text
        self.fileSize = fileSize
        self.missing = missing
    }

    /// Stills, titles and text have no intrinsic length.
    public var isTimeless: Bool { kind == .image || kind == .text }
}

// MARK: - Clip pieces

public enum EditFitMode: String, Codable, CaseIterable, Sendable {
    case fit, fill, stretch, none
}

/// Geometry in resolution-independent units: x and y are fractions of the
/// frame (0,0 = centred, +x right, +y down); scale 1 = the fitted size.
public struct EditTransform: Codable, Equatable, Sendable {
    public var x: Double = 0
    public var y: Double = 0
    public var scale: Double = 1
    public var scaleX: Double = 1
    public var scaleY: Double = 1
    public var rotation: Double = 0
    public var anchorX: Double = 0.5
    public var anchorY: Double = 0.5
    public var cropLeft: Double = 0
    public var cropTop: Double = 0
    public var cropRight: Double = 0
    public var cropBottom: Double = 0
    public var flipHorizontal: Bool = false
    public var flipVertical: Bool = false
    public var fit: EditFitMode = .fit

    public init() {}

    public var isIdentity: Bool { self == EditTransform() }
}

public struct EditTitle: Codable, Equatable, Sendable {
    public var text: String
    public var fontName: String = "Helvetica Neue"
    /// Fraction of the frame height.
    public var fontSize: Double = 0.08
    public var bold: Bool = true
    public var italic: Bool = false
    public var color: String = "#FFFFFF"
    public var alignment: String = "center"
    public var tracking: Double = 0
    public var lineSpacing: Double = 1.1
    /// Fraction of the frame width the text may occupy before wrapping.
    public var maxWidth: Double = 0.84
    public var strokeColor: String = "#000000"
    public var strokeWidth: Double = 0
    public var shadowOpacity: Double = 0.6
    public var shadowBlur: Double = 0.008
    public var shadowOffsetY: Double = 0.004
    public var backgroundColor: String = ""
    public var backgroundPadding: Double = 0.02
    public var backgroundCornerRadius: Double = 0.01
    public var uppercase: Bool = false

    public init(text: String) { self.text = text }
}

public struct EditEffect: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    /// Catalogue id, e.g. "color.exposure" or a plug-in's "pack.effect".
    public var type: String
    public var enabled: Bool
    public var params: [String: EditValue]

    public init(id: String = EditID.make("fx"), type: String, enabled: Bool = true, params: [String: EditValue] = [:]) {
        self.id = id
        self.type = type
        self.enabled = enabled
        self.params = params
    }
}

public enum EditInterpolation: String, Codable, CaseIterable, Sendable {
    case linear, hold, easeIn, easeOut, easeInOut, bezier
}

public struct EditKeyframe: Codable, Equatable, Sendable {
    /// Ticks from the clip's start.
    public var time: EditTicks
    public var value: Double
    /// How the value travels from this keyframe to the next.
    public var interpolation: EditInterpolation
    /// Cubic-bezier control points [x1, y1, x2, y2] when interpolation is bezier.
    public var bezier: [Double]?

    public init(time: EditTicks, value: Double, interpolation: EditInterpolation = .linear, bezier: [Double]? = nil) {
        self.time = time
        self.value = value
        self.interpolation = interpolation
        self.bezier = bezier
    }
}

/// Steadying for one clip. The measured camera path lives in a file beside
/// the edit (`analysis/<id>.json`); the clip only says how to use it.
public struct EditStabilization: Codable, Equatable, Sendable {
    /// Name of the analysis file, without extension.
    public var analysisId: String
    /// 0 = untouched, 1 = as steady as the analysis allows.
    public var strength: Double
    /// How long a stretch of movement is averaged, in seconds: longer = steadier, more crop.
    public var smoothing: Double
    /// Extra zoom that hides the moving edges; 0 = worked out from the path.
    public var zoom: Double

    public init(analysisId: String, strength: Double = 1, smoothing: Double = 1, zoom: Double = 0) {
        self.analysisId = analysisId
        self.strength = strength
        self.smoothing = smoothing
        self.zoom = zoom
    }
}

public enum EditClipKind: String, Codable, CaseIterable, Sendable {
    case media, title, solid, adjustment
}

public struct EditClip: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: EditClipKind
    public var sourceId: String?
    public var name: String
    /// Position on the timeline.
    public var start: EditTicks
    /// Length on the timeline.
    public var duration: EditTicks
    /// Where in the source this clip begins (source time).
    public var sourceIn: EditTicks
    /// Playback rate: 2 = twice as fast, 0.5 = half speed.
    public var speed: Double
    public var enabled: Bool
    /// Clips sharing a link id (a picture and its sound) move together.
    public var linkId: String?
    public var transform: EditTransform
    public var opacity: Double
    public var blendMode: String
    public var effects: [EditEffect]
    public var title: EditTitle?
    /// "#RRGGBB" for solid clips.
    public var color: String
    public var gainDb: Double
    public var pan: Double
    public var fadeIn: EditTicks
    public var fadeOut: EditTicks
    public var muted: Bool
    /// Property path → keyframes, e.g. "transform.scale", "opacity",
    /// "gainDb", "effect.<effect id>.<param>".
    public var keyframes: [String: [EditKeyframe]]
    public var notes: String
    public var label: String
    /// Plays its source backwards. `sourceIn` is then measured from the
    /// source's END (reversed source time), so every trim rule still holds.
    public var reversed: Bool?
    /// Which stabilisation analysis steadies this clip, if any.
    public var stabilization: EditStabilization?

    public init(id: String = EditID.make("clip"), kind: EditClipKind = .media, sourceId: String? = nil,
                name: String = "", start: EditTicks = 0, duration: EditTicks = 0, sourceIn: EditTicks = 0,
                speed: Double = 1) {
        self.id = id
        self.kind = kind
        self.sourceId = sourceId
        self.name = name
        self.start = start
        self.duration = duration
        self.sourceIn = sourceIn
        self.speed = speed
        self.enabled = true
        self.linkId = nil
        self.transform = EditTransform()
        self.opacity = 1
        self.blendMode = "normal"
        self.effects = []
        self.title = nil
        self.color = "#000000"
        self.gainDb = 0
        self.pan = 0
        self.fadeIn = 0
        self.fadeOut = 0
        self.muted = false
        self.keyframes = [:]
        self.notes = ""
        self.label = ""
    }

    public var end: EditTicks { start + duration }
    public var isReversed: Bool { reversed ?? false }

    /// How much source time the clip consumes.
    public var sourceDuration: EditTicks { EditTicks((Double(duration) * speed).rounded()) }
    public var sourceOut: EditTicks { sourceIn + sourceDuration }

    public func contains(_ time: EditTicks) -> Bool { time >= start && time < end }
}

public struct EditTransition: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    /// Catalogue id: dissolve, dipToBlack, dipToWhite, wipeLeft, wipeRight,
    /// wipeUp, wipeDown, pushLeft, pushRight, slideLeft, slideRight, zoom,
    /// blur, crossfade (audio).
    public var type: String
    /// Outgoing clip; nil = a fade in at the start of `toClipId`.
    public var fromClipId: String?
    /// Incoming clip; nil = a fade out at the end of `fromClipId`.
    public var toClipId: String?
    public var duration: EditTicks
    public var params: [String: EditValue]

    public init(id: String = EditID.make("tr"), type: String, fromClipId: String?, toClipId: String?,
                duration: EditTicks, params: [String: EditValue] = [:]) {
        self.id = id
        self.type = type
        self.fromClipId = fromClipId
        self.toClipId = toClipId
        self.duration = duration
        self.params = params
    }
}

public enum EditTrackKind: String, Codable, CaseIterable, Sendable {
    case video, audio
}

public struct EditTrack: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: EditTrackKind
    public var name: String
    public var enabled: Bool
    public var locked: Bool
    public var muted: Bool
    public var solo: Bool
    public var gainDb: Double
    /// Sorted by start, never overlapping.
    public var clips: [EditClip]
    public var transitions: [EditTransition]

    public init(id: String = EditID.make("trk"), kind: EditTrackKind, name: String) {
        self.id = id
        self.kind = kind
        self.name = name
        self.enabled = true
        self.locked = false
        self.muted = false
        self.solo = false
        self.gainDb = 0
        self.clips = []
        self.transitions = []
    }

    public var end: EditTicks { clips.map(\.end).max() ?? 0 }

    public func clip(at time: EditTicks) -> EditClip? { clips.first { $0.contains(time) } }
}

public struct EditMarker: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var time: EditTicks
    public var name: String
    public var color: String
    public var note: String

    public init(id: String = EditID.make("mk"), time: EditTicks, name: String, color: String = "blue", note: String = "") {
        self.id = id
        self.time = time
        self.name = name
        self.color = color
        self.note = note
    }
}

// MARK: - Document

public struct EditDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var id: String
    public var name: String
    public var settings: EditSettings
    public var sources: [EditSource]
    /// Video tracks stack bottom to top in array order; audio tracks mix.
    public var tracks: [EditTrack]
    public var markers: [EditMarker]
    /// Goes up by one with every committed change.
    public var revision: Int
    /// The brief the user gave for this edit — context for the agent.
    public var brief: String

    public init(name: String = "Edit", settings: EditSettings = EditSettings()) {
        self.schemaVersion = EditDocument.currentSchemaVersion
        self.id = EditID.make("edit")
        self.name = name
        self.settings = settings
        self.sources = []
        self.tracks = [EditTrack(kind: .video, name: "V1"), EditTrack(kind: .audio, name: "A1")]
        self.markers = []
        self.revision = 0
        self.brief = ""
    }

    public var duration: EditTicks { tracks.map(\.end).max() ?? 0 }
    public var videoTracks: [EditTrack] { tracks.filter { $0.kind == .video } }
    public var audioTracks: [EditTrack] { tracks.filter { $0.kind == .audio } }
    public var clipCount: Int { tracks.reduce(0) { $0 + $1.clips.count } }

    public func source(_ id: String?) -> EditSource? {
        guard let id else { return nil }
        return sources.first { $0.id == id }
    }

    public func trackIndex(_ id: String) -> Int? { tracks.firstIndex { $0.id == id } }

    /// (track index, clip index) of a clip anywhere in the edit.
    public func locate(clip id: String) -> (track: Int, clip: Int)? {
        for (trackIndex, track) in tracks.enumerated() {
            if let clipIndex = track.clips.firstIndex(where: { $0.id == id }) {
                return (trackIndex, clipIndex)
            }
        }
        return nil
    }

    public func clip(_ id: String) -> EditClip? {
        guard let place = locate(clip: id) else { return nil }
        return tracks[place.track].clips[place.clip]
    }

    public var allClips: [EditClip] { tracks.flatMap(\.clips) }
}

// MARK: - Ids

public enum EditID {
    /// Short, readable, unique enough for one document: "clip_3f9a1c2b".
    public static func make(_ prefix: String) -> String {
        let raw = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return "\(prefix)_\(raw.prefix(8))"
    }
}
