// DirectorsChairCore/Editing/EditCatalog.swift
//
// DC-0137 Editor: every built-in tool, effect and transition, described once.
// Operations are what an agent calls; effects go on a clip's stack through
// effect_add; transitions go on a cut through transition_add. Installed
// plug-ins append to the same lists at run time (EditCatalog.installed).

import Foundation

public enum EditCatalog {
    public static let blendModes = [
        "normal", "multiply", "screen", "overlay", "softLight", "hardLight", "darken", "lighten",
        "colorDodge", "colorBurn", "difference", "exclusion", "add", "hue", "saturation", "color", "luminosity"
    ]

    public static let interpolations = EditInterpolation.allCases.map(\.rawValue)

    // MARK: Lookup

    /// Tools added by installed plug-in packages. Set by the plug-in store.
    nonisolated(unsafe) public static var installed: [EditToolSpec] = []

    /// What each installed preset adds to a clip: preset id → its effects.
    nonisolated(unsafe) public static var presetEffects: [String: [EditEffect]] = [:]

    public static var all: [EditToolSpec] { operations + effects + transitions + installed }

    public static func spec(_ id: String) -> EditToolSpec? { all.first { $0.id == id } }

    public static func effect(_ id: String) -> EditToolSpec? {
        (effects + installed).first { $0.id == id && ($0.kind == .effect || $0.kind == .preset) }
    }

    public static func transition(_ id: String) -> EditToolSpec? {
        (transitions + installed).first { $0.id == id && $0.kind == .transition }
    }

    // MARK: Shared parameters

    private static let ease = EditParamSpec("ease", .choice, "How the move accelerates.",
                                            default: "easeInOut", options: interpolations)
    private static let fromTime = EditParamSpec("start", .seconds, "When the move begins, measured from the clip's start. Default: the clip's start.", min: 0)
    private static let toTime = EditParamSpec("end", .seconds, "When the move ends, measured from the clip's start. Default: the clip's end.", min: 0)
    private static let trackParam = EditParamSpec("trackId", .string, "The track's id. Default: the first track of the right kind.")

    // MARK: Operations

    public static let operations: [EditToolSpec] = [
        // ---- Look at the edit --------------------------------------------
        EditToolSpec(id: "timeline_get_state", category: "Inspect", title: "Read the timeline",
                     summary: "Read the edit: settings, tracks, clips with their ids and times, transitions, markers. Call this first, and again whenever you need current ids.",
                     params: [
                        EditParamSpec("detail", .choice, "summary = one line per clip; full = every attribute.", default: "summary", options: ["summary", "full"]),
                        EditParamSpec("from", .seconds, "Only clips that end after this time.", min: 0),
                        EditParamSpec("to", .seconds, "Only clips that start before this time.", min: 0),
                        trackParam
                     ], symbol: "list.bullet.rectangle", readOnly: true),
        EditToolSpec(id: "clip_get", category: "Inspect", title: "Read a clip",
                     summary: "Read every attribute of one clip: timing, source range and remaining handles, transform, effects with their ids and values, keyframes, audio.",
                     params: [.clip()], symbol: "info.circle", readOnly: true),
        EditToolSpec(id: "sources_list", category: "Inspect", title: "List sources",
                     summary: "List the media and text the edit can use: footage, generated shots, stills, music, sound effects, voice, script text. Each has an id for clip_insert.",
                     params: [
                        EditParamSpec("kind", .choice, "Only this kind.", options: EditSourceKind.allCases.map(\.rawValue)),
                        EditParamSpec("role", .string, "Only this role: footage, generated, still, music, sfx, voice, script, reference."),
                        EditParamSpec("search", .string, "Words to find in the name, context, tags or text."),
                        EditParamSpec("limit", .integer, "How many to return.", default: 60, min: 1, max: 300),
                        EditParamSpec("offset", .integer, "Skip this many.", default: 0, min: 0)
                     ], symbol: "tray.full", readOnly: true),
        EditToolSpec(id: "source_get", category: "Inspect", title: "Read a source",
                     summary: "Read one source in full: file, duration, size, frame rate, story context (scene, shot, take, rating) and its text or transcript.",
                     params: [EditParamSpec("sourceId", .string, "The source's id.", required: true)],
                     symbol: "doc.text.magnifyingglass", readOnly: true),
        EditToolSpec(id: "tools_list", category: "Inspect", title: "List effects and transitions",
                     summary: "List the effect, transition and preset types that effect_add and transition_add accept, with each one's parameters, ranges and defaults. Includes installed plug-ins.",
                     params: [
                        EditParamSpec("kind", .choice, "Only this kind.", options: ["effect", "transition", "preset"]),
                        EditParamSpec("category", .string, "Only this category, e.g. Colour, Blur, Stylize, Keying.")
                     ], symbol: "square.grid.2x2", readOnly: true),
        EditToolSpec(id: "timeline_check", category: "Inspect", title: "Quality check",
                     summary: "Check the edit for problems an editor would catch: gaps in picture, flash frames, missing media, transitions without enough spare footage, audio likely to clip, sound and picture out of sync. Also returns shot-length statistics. Run it before saying the edit is done.",
                     params: [EditParamSpec("flashFrames", .integer, "Clips shorter than this many frames are reported.", default: 6, min: 1, max: 48)],
                     symbol: "checkmark.seal", readOnly: true),

        // ---- Edit set-up ------------------------------------------------
        EditToolSpec(id: "timeline_set_settings", category: "Timeline", title: "Timeline settings",
                     summary: "Set the edit's frame size, frame rate, background colour, name or brief. Changing size keeps every clip's framing because geometry is stored as fractions of the frame.",
                     params: [
                        EditParamSpec("width", .integer, "Frame width.", min: 64, max: 8192, unit: "pixels"),
                        EditParamSpec("height", .integer, "Frame height.", min: 64, max: 8192, unit: "pixels"),
                        EditParamSpec("fps", .number, "Frame rate: 23.976, 24, 25, 29.97, 30, 50, 59.94 or 60.", min: 1, max: 120),
                        EditParamSpec("backgroundColor", .color, "Shown where no clip covers the frame."),
                        EditParamSpec("dynamicRange", .choice, "sdr = Rec. 709 (default). hlg or pq = Rec. 2020 HDR: the edit is worked and exported in 10-bit HDR.", options: ["sdr", "hlg", "pq"]),
                        EditParamSpec("name", .string, "The edit's name."),
                        EditParamSpec("brief", .string, "What this edit is for, in the user's words.")
                     ], symbol: "gearshape"),
        EditToolSpec(id: "track_add", category: "Timeline", title: "Add a track",
                     summary: "Add a video or audio track. Video tracks stack: a higher track covers the ones below.",
                     params: [
                        EditParamSpec("kind", .choice, "video or audio.", required: true, options: ["video", "audio"]),
                        EditParamSpec("name", .string, "Track name. Default: V2, A2 and so on."),
                        EditParamSpec("index", .integer, "Position among tracks of its kind, 0 = bottom. Default: on top.", min: 0)
                     ], symbol: "plus.rectangle.on.rectangle"),
        EditToolSpec(id: "track_update", category: "Timeline", title: "Track state",
                     summary: "Rename a track, enable or disable it, lock it against edits, mute or solo it, or set its volume.",
                     params: [
                        EditParamSpec("trackId", .string, "The track's id.", required: true),
                        EditParamSpec("name", .string, "New name."),
                        EditParamSpec("enabled", .boolean, "Disabled tracks do not render."),
                        EditParamSpec("locked", .boolean, "Locked tracks refuse edits and do not ripple."),
                        EditParamSpec("muted", .boolean, "Silence the track."),
                        EditParamSpec("solo", .boolean, "Hear only solo tracks."),
                        EditParamSpec("gainDb", .number, "Track volume.", min: -96, max: 24, unit: "dB")
                     ], symbol: "slider.horizontal.3"),
        EditToolSpec(id: "track_remove", category: "Timeline", title: "Remove a track",
                     summary: "Remove a track and every clip on it.",
                     params: [EditParamSpec("trackId", .string, "The track's id.", required: true)], symbol: "minus.rectangle"),
        EditToolSpec(id: "marker_add", category: "Timeline", title: "Add a marker",
                     summary: "Put a named marker on the timeline: a beat, a note, a place to come back to.",
                     params: [
                        EditParamSpec("time", .seconds, "Where on the timeline.", required: true, min: 0),
                        EditParamSpec("name", .string, "Short label.", required: true),
                        EditParamSpec("note", .string, "Longer note."),
                        EditParamSpec("color", .choice, "Marker colour.", default: "blue", options: ["blue", "red", "green", "yellow", "purple", "orange"])
                     ], symbol: "bookmark"),
        EditToolSpec(id: "marker_remove", category: "Timeline", title: "Remove a marker",
                     summary: "Remove a marker.",
                     params: [EditParamSpec("markerId", .string, "The marker's id.", required: true)], symbol: "bookmark.slash"),

        // ---- Assembly ---------------------------------------------------
        EditToolSpec(id: "clip_insert", category: "Assemble", title: "Add a clip",
                     summary: "Put part of a source on the timeline. mode append = after the last clip on the track; overwrite = at a time, replacing what is there; insert = at a time, pushing everything later down the timeline on all unlocked tracks. A video source with sound also gets a linked audio clip.",
                     params: [
                        EditParamSpec("sourceId", .string, "The source to use (from sources_list).", required: true),
                        EditParamSpec("mode", .choice, "append, overwrite or insert.", default: "append", options: ["append", "overwrite", "insert"]),
                        EditParamSpec("at", .seconds, "Timeline position for overwrite and insert.", min: 0),
                        EditParamSpec("sourceIn", .seconds, "Where in the source to start. Default 0.", min: 0),
                        EditParamSpec("sourceOut", .seconds, "Where in the source to stop. Default: the source's end.", min: 0),
                        EditParamSpec("duration", .seconds, "Length on the timeline, instead of sourceOut. Stills and text default to 4 seconds.", min: 0),
                        trackParam,
                        EditParamSpec("audioTrackId", .string, "Track for the linked sound. Default: the first audio track."),
                        EditParamSpec("withAudio", .boolean, "Also place the source's sound.", default: true),
                        EditParamSpec("name", .string, "Clip name. Default: the source's name.")
                     ], symbol: "plus.rectangle"),
        EditToolSpec(id: "clip_add_title", category: "Titles", title: "Add a title",
                     summary: "Put text on the timeline: a title card, lower third, caption or credit. Position is the text block's centre as a fraction of the frame (0,0 = centre; y 0.38 = lower third).",
                     params: titleParams(requireText: true) + [
                        EditParamSpec("at", .seconds, "Timeline position. Default: the playhead's track end.", min: 0),
                        EditParamSpec("duration", .seconds, "How long it shows.", default: 4, min: 0.04),
                        trackParam
                     ], symbol: "textformat"),
        EditToolSpec(id: "title_update", category: "Titles", title: "Restyle a title",
                     summary: "Change a title clip's words or style.",
                     params: [.clip("The title clip's id.")] + titleParams(requireText: false), symbol: "textformat.alt"),
        EditToolSpec(id: "clip_add_solid", category: "Assemble", title: "Add a colour",
                     summary: "Put a plain colour on the timeline: a black slug, a white flash, a colour wash (lower its opacity or change its blend mode).",
                     params: [
                        EditParamSpec("color", .color, "The colour.", default: "#000000"),
                        EditParamSpec("at", .seconds, "Timeline position.", required: true, min: 0),
                        EditParamSpec("duration", .seconds, "Length.", default: 2, min: 0.04),
                        trackParam
                     ], symbol: "rectangle.fill"),
        EditToolSpec(id: "clip_add_adjustment", category: "Assemble", title: "Add an adjustment layer",
                     summary: "Put an adjustment layer on a video track: effects added to it apply to everything beneath it for its length. Use it for a grade or look across many clips.",
                     params: [
                        EditParamSpec("at", .seconds, "Timeline position.", required: true, min: 0),
                        EditParamSpec("duration", .seconds, "Length.", required: true, min: 0.04),
                        trackParam
                     ], symbol: "square.stack.3d.up"),
        EditToolSpec(id: "clip_split", category: "Cut", title: "Cut",
                     summary: "Cut clips in two at a time (the blade). With clipId, cuts that clip and its linked sound; without, cuts every clip under that time on unlocked tracks. Returns the ids of both halves.",
                     params: [
                        EditParamSpec("at", .seconds, "Timeline time to cut at.", required: true, min: 0),
                        EditParamSpec("clipId", .string, "Cut only this clip (and what is linked to it)."),
                        EditParamSpec("trackId", .string, "Cut only on this track.")
                     ], symbol: "scissors"),
        EditToolSpec(id: "clip_delete", category: "Cut", title: "Delete",
                     summary: "Remove clips. ripple false leaves a gap (lift); ripple true closes it by pulling later clips earlier (extract). Linked sound goes with its picture.",
                     params: [
                        EditParamSpec("clipIds", .list, "Ids of the clips to remove.", required: true),
                        EditParamSpec("ripple", .boolean, "Close the gap.", default: false),
                        EditParamSpec("keepLinked", .boolean, "Leave linked clips in place.", default: false)
                     ], symbol: "trash"),
        EditToolSpec(id: "range_delete", category: "Cut", title: "Delete a time range",
                     summary: "Remove everything between two times on unlocked tracks, cutting clips at the edges. ripple true closes the gap.",
                     params: [
                        EditParamSpec("from", .seconds, "Start of the range.", required: true, min: 0),
                        EditParamSpec("to", .seconds, "End of the range.", required: true, min: 0),
                        EditParamSpec("ripple", .boolean, "Close the gap.", default: true),
                        EditParamSpec("trackIds", .list, "Only these tracks. Default: all unlocked tracks.")
                     ], symbol: "rectangle.dashed"),
        EditToolSpec(id: "clip_move", category: "Assemble", title: "Move",
                     summary: "Move a clip to another time or track. Linked clips move with it. Refused if it would land on another clip unless overwrite is true.",
                     params: [
                        .clip(),
                        EditParamSpec("to", .seconds, "New start time.", min: 0),
                        EditParamSpec("trackId", .string, "New track (same kind)."),
                        EditParamSpec("overwrite", .boolean, "Replace whatever is at the destination.", default: false)
                     ], symbol: "arrow.left.and.right"),
        EditToolSpec(id: "clip_duplicate", category: "Assemble", title: "Duplicate",
                     summary: "Copy a clip with its effects and keyframes to another time or track.",
                     params: [
                        .clip(),
                        EditParamSpec("at", .seconds, "Where the copy starts. Default: right after the original.", min: 0),
                        EditParamSpec("trackId", .string, "Track for the copy. Default: the same track."),
                        EditParamSpec("overwrite", .boolean, "Replace whatever is there.", default: false)
                     ], symbol: "plus.square.on.square"),
        EditToolSpec(id: "clip_link", category: "Assemble", title: "Link or unlink",
                     summary: "Link clips so they move and trim together (a picture and its sound), or unlink them.",
                     params: [
                        EditParamSpec("clipIds", .list, "Ids of the clips.", required: true),
                        EditParamSpec("linked", .boolean, "true to link, false to unlink.", default: true)
                     ], symbol: "link"),

        // ---- Trim -------------------------------------------------------
        EditToolSpec(id: "clip_trim", category: "Trim", title: "Trim",
                     summary: "Move a clip's start or end. normal = leave a gap or use the free space; ripple = later clips follow so no gap opens; roll = move the cut, the neighbour gives or takes the frames so nothing else shifts. Returns the spare footage (handles) left on each side.",
                     params: [
                        .clip(),
                        EditParamSpec("edge", .choice, "Which end to move.", required: true, options: ["start", "end"]),
                        EditParamSpec("delta", .seconds, "Move the edge by this much; negative = earlier."),
                        EditParamSpec("to", .seconds, "Or move the edge to this timeline time.", min: 0),
                        EditParamSpec("mode", .choice, "normal, ripple or roll.", default: "normal", options: ["normal", "ripple", "roll"])
                     ], symbol: "arrow.left.to.line"),
        EditToolSpec(id: "clip_slip", category: "Trim", title: "Slip",
                     summary: "Change which part of the source a clip shows without moving or resizing it on the timeline. Positive delta shows later footage.",
                     params: [.clip(), EditParamSpec("delta", .seconds, "How far to slip the source.", required: true)],
                     symbol: "arrow.left.arrow.right.square"),
        EditToolSpec(id: "clip_slide", category: "Trim", title: "Slide",
                     summary: "Move a clip earlier or later between its neighbours; the neighbours lengthen and shorten to make room, so the edit's length does not change.",
                     params: [.clip(), EditParamSpec("delta", .seconds, "How far to slide; negative = earlier.", required: true)],
                     symbol: "rectangle.lefthalf.inset.filled.arrow.left"),

        // ---- Time -------------------------------------------------------
        EditToolSpec(id: "clip_set_speed", category: "Time", title: "Speed",
                     summary: "Play a clip faster or slower. 0.5 = half speed (slow motion), 2 = double. The clip's length changes; ripple true moves later clips to match. Linked sound changes with it.",
                     params: [
                        .clip(),
                        EditParamSpec("speed", .number, "Playback rate.", required: true, min: 0.05, max: 20),
                        EditParamSpec("ripple", .boolean, "Later clips follow the new length.", default: true)
                     ], symbol: "speedometer"),
        EditToolSpec(id: "clip_speed_ramp", category: "Time", title: "Speed ramp",
                     summary: "Change a clip's speed over time — a ramp into slow motion, a speed-up, a whip. Give points of {time, speed}: time in seconds from the clip's start, speed 1 = normal, 0.25 = quarter speed, 4 = four times. The clip keeps its place and length on the timeline; how much source it plays changes. An empty list removes the ramp. Linked sound follows.",
                     params: [
                        .clip(),
                        EditParamSpec("points", .list, "Two or more {time, speed, interpolation} objects. interpolation: linear, hold, easeIn, easeOut or easeInOut (default).", required: true)
                     ], symbol: "waveform.path.ecg"),
        EditToolSpec(id: "clip_reverse", category: "Time", title: "Reverse",
                     summary: "Play a clip backwards, picture and linked sound. The clip shows the same stretch of source, last frame first. Call again (or reversed false) to play forwards.",
                     params: [
                        .clip(),
                        EditParamSpec("reversed", .boolean, "true = backwards, false = forwards. Omit to switch.")
                     ], symbol: "backward"),
        EditToolSpec(id: "clip_stabilize_adjust", category: "Time", title: "Adjust stabilisation",
                     summary: "Tune or remove the steadying that clip_stabilize added. More smoothing = steadier but more of the edges cropped.",
                     params: [
                        .clip(),
                        EditParamSpec("strength", .number, "0 = untouched, 1 = fully steadied.", min: 0, max: 1),
                        EditParamSpec("smoothing", .seconds, "How long a stretch of movement is averaged.", min: 0.1, max: 5),
                        EditParamSpec("zoom", .number, "Zoom that hides the moving edges, e.g. 1.08. 0 = automatic.", min: 0, max: 2),
                        EditParamSpec("remove", .boolean, "Take the stabilisation off.")
                     ], symbol: "scope"),
        EditToolSpec(id: "clip_freeze_frame", category: "Time", title: "Hold length",
                     summary: "Set how long a still, title, colour or adjustment clip lasts.",
                     params: [
                        .clip(),
                        EditParamSpec("duration", .seconds, "New length.", required: true, min: 0.04),
                        EditParamSpec("ripple", .boolean, "Later clips follow.", default: true)
                     ], symbol: "pause.rectangle"),

        // ---- Framing ----------------------------------------------------
        EditToolSpec(id: "transform_resize", category: "Framing", title: "Resize",
                     summary: "Scale a clip. 1 = fitted to the frame, 2 = twice as large, 0.5 = half. scaleX and scaleY stretch one axis.",
                     params: [
                        .clip(),
                        EditParamSpec("scale", .number, "Overall size.", min: 0.01, max: 20),
                        EditParamSpec("scaleX", .number, "Extra horizontal stretch.", min: 0.01, max: 20),
                        EditParamSpec("scaleY", .number, "Extra vertical stretch.", min: 0.01, max: 20)
                     ], symbol: "arrow.up.left.and.arrow.down.right"),
        EditToolSpec(id: "transform_position", category: "Framing", title: "Position",
                     summary: "Move a clip in the frame. x and y are fractions of the frame from the centre: x 0.25 = a quarter-frame right, y -0.25 = a quarter-frame up.",
                     params: [
                        .clip(),
                        EditParamSpec("x", .number, "Horizontal offset.", min: -4, max: 4),
                        EditParamSpec("y", .number, "Vertical offset.", min: -4, max: 4)
                     ], symbol: "move.3d"),
        EditToolSpec(id: "transform_rotate", category: "Framing", title: "Rotate",
                     summary: "Rotate a clip around its anchor point. Positive is clockwise.",
                     params: [
                        .clip(),
                        EditParamSpec("degrees", .number, "Angle.", required: true, min: -3600, max: 3600, unit: "degrees"),
                        EditParamSpec("anchorX", .number, "Anchor across the clip, 0 = left edge, 1 = right.", min: 0, max: 1),
                        EditParamSpec("anchorY", .number, "Anchor down the clip, 0 = top, 1 = bottom.", min: 0, max: 1)
                     ], symbol: "rotate.right"),
        EditToolSpec(id: "transform_crop", category: "Framing", title: "Crop",
                     summary: "Trim the edges of a clip's picture. Each value is the fraction of that side to remove.",
                     params: [
                        .clip(),
                        EditParamSpec("left", .number, "From the left.", min: 0, max: 0.95),
                        EditParamSpec("top", .number, "From the top.", min: 0, max: 0.95),
                        EditParamSpec("right", .number, "From the right.", min: 0, max: 0.95),
                        EditParamSpec("bottom", .number, "From the bottom.", min: 0, max: 0.95)
                     ], symbol: "crop"),
        EditToolSpec(id: "transform_flip", category: "Framing", title: "Flip",
                     summary: "Mirror a clip left-to-right or top-to-bottom.",
                     params: [
                        .clip(),
                        EditParamSpec("horizontal", .boolean, "Mirror left to right."),
                        EditParamSpec("vertical", .boolean, "Mirror top to bottom.")
                     ], symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right"),
        EditToolSpec(id: "transform_fit", category: "Framing", title: "Fit to frame",
                     summary: "How a clip whose shape differs from the frame is placed: fit = all of it visible with bars; fill = frame covered, edges cropped; stretch = distorted to fit; none = original pixel size.",
                     params: [.clip(), EditParamSpec("mode", .choice, "fit, fill, stretch or none.", required: true, options: EditFitMode.allCases.map(\.rawValue))],
                     symbol: "aspectratio"),
        EditToolSpec(id: "transform_reset", category: "Framing", title: "Reset framing",
                     summary: "Put a clip back to its fitted, centred, unrotated, uncropped state and remove its framing keyframes.",
                     params: [.clip()], symbol: "arrow.counterclockwise"),

        // ---- Camera moves ------------------------------------------------
        EditToolSpec(id: "motion_zoom", category: "Camera moves", title: "Zoom",
                     summary: "Animate a zoom in or out across a clip. focusX and focusY (fractions of the picture from its centre) keep that point steady, like zooming toward a face.",
                     params: [
                        .clip(),
                        EditParamSpec("from", .number, "Scale at the start.", default: 1, min: 0.01, max: 20),
                        EditParamSpec("to", .number, "Scale at the end.", required: true, min: 0.01, max: 20),
                        EditParamSpec("focusX", .number, "Point to zoom toward, across.", default: 0, min: -0.5, max: 0.5),
                        EditParamSpec("focusY", .number, "Point to zoom toward, down.", default: 0, min: -0.5, max: 0.5),
                        fromTime, toTime, ease
                     ], symbol: "plus.magnifyingglass"),
        EditToolSpec(id: "motion_pan", category: "Camera moves", title: "Pan",
                     summary: "Animate a sideways move across a clip. Values are horizontal offsets as fractions of the frame; scale the clip above 1 first so the edges stay out of frame.",
                     params: [
                        .clip(),
                        EditParamSpec("from", .number, "Horizontal offset at the start.", required: true, min: -4, max: 4),
                        EditParamSpec("to", .number, "Horizontal offset at the end.", required: true, min: -4, max: 4),
                        fromTime, toTime, ease
                     ], symbol: "arrow.left.and.right.circle"),
        EditToolSpec(id: "motion_tilt", category: "Camera moves", title: "Tilt",
                     summary: "Animate an up-or-down move across a clip. Values are vertical offsets as fractions of the frame; positive is down.",
                     params: [
                        .clip(),
                        EditParamSpec("from", .number, "Vertical offset at the start.", required: true, min: -4, max: 4),
                        EditParamSpec("to", .number, "Vertical offset at the end.", required: true, min: -4, max: 4),
                        fromTime, toTime, ease
                     ], symbol: "arrow.up.and.down.circle"),
        EditToolSpec(id: "motion_rotate", category: "Camera moves", title: "Roll",
                     summary: "Animate a rotation across a clip.",
                     params: [
                        .clip(),
                        EditParamSpec("from", .number, "Angle at the start.", default: 0, unit: "degrees"),
                        EditParamSpec("to", .number, "Angle at the end.", required: true, unit: "degrees"),
                        fromTime, toTime, ease
                     ], symbol: "arrow.triangle.2.circlepath"),
        EditToolSpec(id: "motion_ken_burns", category: "Camera moves", title: "Ken Burns move",
                     summary: "Animate scale and position together from one framing to another: the documentary move across a still or a slow push on a shot.",
                     params: [
                        .clip(),
                        EditParamSpec("fromScale", .number, "Scale at the start.", default: 1, min: 0.01, max: 20),
                        EditParamSpec("toScale", .number, "Scale at the end.", default: 1.2, min: 0.01, max: 20),
                        EditParamSpec("fromX", .number, "Horizontal offset at the start.", default: 0, min: -4, max: 4),
                        EditParamSpec("fromY", .number, "Vertical offset at the start.", default: 0, min: -4, max: 4),
                        EditParamSpec("toX", .number, "Horizontal offset at the end.", default: 0, min: -4, max: 4),
                        EditParamSpec("toY", .number, "Vertical offset at the end.", default: 0, min: -4, max: 4),
                        fromTime, toTime, ease
                     ], symbol: "camera.metering.center.weighted"),
        EditToolSpec(id: "motion_shake", category: "Camera moves", title: "Handheld shake",
                     summary: "Add a handheld wobble to a clip with position keyframes. Scale the clip to about 1.05 first so the edges stay hidden.",
                     params: [
                        .clip(),
                        EditParamSpec("amount", .number, "How far it moves, as a fraction of the frame.", default: 0.006, min: 0.0005, max: 0.1),
                        EditParamSpec("frequency", .number, "Moves per second.", default: 6, min: 0.5, max: 30),
                        EditParamSpec("seed", .integer, "Change for a different wobble.", default: 1)
                     ], symbol: "waveform.path"),

        // ---- Keyframes ---------------------------------------------------
        EditToolSpec(id: "keyframe_set", category: "Keyframes", title: "Set a keyframe",
                     summary: "Animate any numeric property of a clip by setting its value at a time. Properties: transform.x, transform.y, transform.scale, transform.scaleX, transform.scaleY, transform.rotation, transform.anchorX, transform.anchorY, transform.cropLeft/Top/Right/Bottom, opacity, gainDb, pan, title.fontSize, title.tracking, and effect.<effectId>.<param> for any numeric effect parameter.",
                     params: [
                        .clip(),
                        EditParamSpec("property", .string, "Property path.", required: true),
                        EditParamSpec("time", .seconds, "Time from the clip's start.", required: true, min: 0),
                        EditParamSpec("value", .number, "Value at that time.", required: true),
                        EditParamSpec("interpolation", .choice, "How the value travels to the next keyframe.", default: "linear", options: interpolations),
                        EditParamSpec("bezier", .list, "For bezier: [x1, y1, x2, y2] control points.")
                     ], symbol: "diamond"),
        EditToolSpec(id: "keyframe_remove", category: "Keyframes", title: "Remove keyframes",
                     summary: "Remove one keyframe (give its time), all keyframes of a property, or with no property every keyframe on the clip.",
                     params: [
                        .clip(),
                        EditParamSpec("property", .string, "Property path. Omit to clear every property."),
                        EditParamSpec("time", .seconds, "Time of the keyframe to remove. Omit to remove all of the property's keyframes.", min: 0)
                     ], symbol: "diamond.slash"),

        // ---- Compositing -------------------------------------------------
        EditToolSpec(id: "clip_update", category: "Compositing", title: "Clip attributes",
                     summary: "Set a clip's basic attributes: name, enabled, opacity, blend mode, label, notes, colour (solid clips). properties sets any numeric property by path.",
                     params: [
                        .clip(),
                        EditParamSpec("name", .string, "Clip name."),
                        EditParamSpec("enabled", .boolean, "Disabled clips do not render."),
                        EditParamSpec("opacity", .number, "0 = invisible, 1 = solid.", min: 0, max: 1),
                        EditParamSpec("blendMode", .choice, "How it mixes with what is beneath.", options: blendModes),
                        EditParamSpec("color", .color, "Colour of a solid clip."),
                        EditParamSpec("label", .string, "A colour label or tag."),
                        EditParamSpec("notes", .string, "Notes for people."),
                        EditParamSpec("properties", .object, "Numeric properties by path, e.g. {\"transform.scale\": 1.2}.")
                     ], symbol: "square.on.square.dashed"),
        EditToolSpec(id: "comp_picture_in_picture", category: "Compositing", title: "Picture in picture",
                     summary: "Shrink a clip into a corner of the frame over whatever is on the tracks beneath.",
                     params: [
                        .clip(),
                        EditParamSpec("corner", .choice, "Which corner.", default: "bottomRight", options: ["topLeft", "topRight", "bottomLeft", "bottomRight", "center"]),
                        EditParamSpec("size", .number, "Size as a fraction of the frame.", default: 0.3, min: 0.05, max: 1),
                        EditParamSpec("margin", .number, "Gap from the frame edge, as a fraction of the frame.", default: 0.04, min: 0, max: 0.4)
                     ], symbol: "pip"),
        EditToolSpec(id: "comp_split_screen", category: "Compositing", title: "Split screen",
                     summary: "Arrange two to four overlapping clips (on different video tracks) side by side or in a grid.",
                     params: [
                        EditParamSpec("clipIds", .list, "Two to four clip ids, in reading order.", required: true),
                        EditParamSpec("layout", .choice, "Arrangement.", default: "sideBySide", options: ["sideBySide", "stacked", "grid"]),
                        EditParamSpec("gap", .number, "Gap between panels, as a fraction of the frame.", default: 0, min: 0, max: 0.1)
                     ], symbol: "rectangle.split.2x1"),

        // ---- Effects, colour, transitions --------------------------------
        EditToolSpec(id: "effect_add", category: "Effects", title: "Add an effect",
                     summary: "Add an effect to a clip's stack (effects apply in order). type is an id from tools_list — colour, blur, stylize, keying, and installed plug-ins. Returns the effect's id for effect_update and keyframes.",
                     params: [
                        .clip(),
                        EditParamSpec("type", .string, "Effect type id, e.g. color.grade.", required: true),
                        EditParamSpec("params", .object, "Parameter values. Omitted parameters take their defaults."),
                        EditParamSpec("index", .integer, "Position in the stack, 0 = first. Default: last.", min: 0)
                     ], symbol: "sparkles"),
        EditToolSpec(id: "effect_update", category: "Effects", title: "Change an effect",
                     summary: "Change an effect's parameters, switch it on or off, or move it in the stack.",
                     params: [
                        .clip(),
                        EditParamSpec("effectId", .string, "The effect's id.", required: true),
                        EditParamSpec("params", .object, "Parameter values to change."),
                        EditParamSpec("enabled", .boolean, "Switch the effect on or off."),
                        EditParamSpec("index", .integer, "New position in the stack.", min: 0)
                     ], symbol: "slider.horizontal.below.rectangle"),
        EditToolSpec(id: "effect_remove", category: "Effects", title: "Remove an effect",
                     summary: "Remove one effect from a clip, or all of them when effectId is omitted.",
                     params: [.clip(), EditParamSpec("effectId", .string, "The effect's id. Omit to remove all.")],
                     symbol: "sparkles.slash"),
        EditToolSpec(id: "effects_copy", category: "Effects", title: "Copy effects",
                     summary: "Copy one clip's effect stack (and optionally its framing) onto other clips — for matching a grade across a scene.",
                     params: [
                        EditParamSpec("fromClipId", .string, "Clip to copy from.", required: true),
                        EditParamSpec("toClipIds", .list, "Clips to copy onto.", required: true),
                        EditParamSpec("replace", .boolean, "Replace their existing effects.", default: true),
                        EditParamSpec("includeTransform", .boolean, "Also copy framing.", default: false)
                     ], symbol: "doc.on.doc"),
        EditToolSpec(id: "color_grade", category: "Colour", title: "Grade",
                     summary: "Set a clip's primary colour correction in one call. It creates or updates the clip's color.grade effect; omitted values are left as they are.",
                     params: [.clip()] + gradeParams, symbol: "camera.filters"),
        EditToolSpec(id: "transition_add", category: "Transitions", title: "Add a transition",
                     summary: "Add a transition at a clip's start or end. If another clip touches that edge, the transition blends the two and needs spare footage (handles) on both; otherwise it fades the clip in from or out to nothing. type is an id from tools_list (dissolve, dipToBlack, wipeLeft, pushLeft, zoom, blur…; crossfade for audio).",
                     params: [
                        .clip(),
                        EditParamSpec("edge", .choice, "Which end of the clip.", default: "end", options: ["start", "end"]),
                        EditParamSpec("type", .string, "Transition type id.", default: "dissolve"),
                        EditParamSpec("duration", .seconds, "Length of the transition.", default: 0.5, min: 0.04, max: 10),
                        EditParamSpec("params", .object, "Transition parameters.")
                     ], symbol: "rectangle.on.rectangle.angled"),
        EditToolSpec(id: "transition_update", category: "Transitions", title: "Change a transition",
                     summary: "Change a transition's type, length or parameters.",
                     params: [
                        EditParamSpec("transitionId", .string, "The transition's id.", required: true),
                        EditParamSpec("type", .string, "New type id."),
                        EditParamSpec("duration", .seconds, "New length.", min: 0.04, max: 10),
                        EditParamSpec("params", .object, "Transition parameters.")
                     ], symbol: "rectangle.on.rectangle.angled"),
        EditToolSpec(id: "transition_remove", category: "Transitions", title: "Remove a transition",
                     summary: "Remove a transition, leaving a plain cut.",
                     params: [EditParamSpec("transitionId", .string, "The transition's id.", required: true)],
                     symbol: "rectangle.on.rectangle.slash"),

        // ---- Sound ------------------------------------------------------
        EditToolSpec(id: "audio_set_gain", category: "Sound", title: "Volume",
                     summary: "Set the volume of a clip in decibels. 0 = unchanged, -6 = half as loud, -96 = silent.",
                     params: [
                        .clip(),
                        EditParamSpec("gainDb", .number, "Volume.", required: true, min: -96, max: 24, unit: "dB"),
                        EditParamSpec("muted", .boolean, "Silence the clip.")
                     ], symbol: "speaker.wave.2"),
        EditToolSpec(id: "audio_pan", category: "Sound", title: "Pan",
                     summary: "Place a clip's sound between the left and right speakers. -1 = left, 0 = centre, 1 = right. To move a sound across the frame over time, keyframe the property \"pan\" with keyframe_set.",
                     params: [
                        .clip(),
                        EditParamSpec("pan", .number, "Position.", required: true, min: -1, max: 1)
                     ], symbol: "arrow.left.and.right"),
        EditToolSpec(id: "audio_fade", category: "Sound", title: "Fade sound",
                     summary: "Fade a clip's sound in at its start and out at its end.",
                     params: [
                        .clip(),
                        EditParamSpec("fadeIn", .seconds, "Fade-in length.", min: 0, max: 60),
                        EditParamSpec("fadeOut", .seconds, "Fade-out length.", min: 0, max: 60)
                     ], symbol: "speaker.wave.1"),
        EditToolSpec(id: "audio_duck", category: "Sound", title: "Duck music under voice",
                     summary: "Lower a music track wherever clips on a voice track play, with smooth ramps down and back up. It writes ordinary volume keyframes on the music clips, so the result can be read and adjusted.",
                     params: [
                        EditParamSpec("musicTrackId", .string, "Track to lower.", required: true),
                        EditParamSpec("voiceTrackId", .string, "Track whose clips trigger the ducking.", required: true),
                        EditParamSpec("amountDb", .number, "How much to lower the music.", default: -12, min: -60, max: 0, unit: "dB"),
                        EditParamSpec("attack", .seconds, "Ramp-down time before a voice clip.", default: 0.3, min: 0, max: 5),
                        EditParamSpec("release", .seconds, "Ramp-up time after a voice clip.", default: 0.6, min: 0, max: 10)
                     ], symbol: "waveform.badge.minus"),
    ]

    // MARK: Title and grade parameter sets

    private static func titleParams(requireText: Bool) -> [EditParamSpec] {
        [
            EditParamSpec("text", .string, "The words. Use \\n for a new line.", required: requireText),
            EditParamSpec("x", .number, "Centre of the text block, across.", min: -1, max: 1),
            EditParamSpec("y", .number, "Centre of the text block, down. 0.38 = lower third.", min: -1, max: 1),
            EditParamSpec("fontSize", .number, "Text height as a fraction of the frame height.", min: 0.01, max: 0.6),
            EditParamSpec("fontName", .string, "Font family or PostScript name installed on this Mac."),
            EditParamSpec("bold", .boolean, "Bold."),
            EditParamSpec("italic", .boolean, "Italic."),
            EditParamSpec("color", .color, "Text colour."),
            EditParamSpec("alignment", .choice, "Line alignment.", options: ["left", "center", "right"]),
            EditParamSpec("tracking", .number, "Letter spacing, as a fraction of the font size.", min: -0.2, max: 1),
            EditParamSpec("lineSpacing", .number, "Line height multiple.", min: 0.6, max: 3),
            EditParamSpec("maxWidth", .number, "Widest the text may run before wrapping, as a fraction of the frame.", min: 0.1, max: 1),
            EditParamSpec("uppercase", .boolean, "Set in capitals."),
            EditParamSpec("strokeColor", .color, "Outline colour."),
            EditParamSpec("strokeWidth", .number, "Outline width, as a fraction of the font size.", min: 0, max: 0.3),
            EditParamSpec("shadowOpacity", .number, "Drop shadow strength, 0 = none.", min: 0, max: 1),
            EditParamSpec("backgroundColor", .color, "Box behind the text. Empty = none."),
            EditParamSpec("backgroundPadding", .number, "Space between the text and its box edge, as a fraction of the frame height.", min: 0, max: 0.2)
        ]
    }

    public static let gradeParams: [EditParamSpec] = [
        EditParamSpec("exposure", .number, "Brighten or darken in stops.", default: 0, min: -5, max: 5, unit: "stops"),
        EditParamSpec("contrast", .number, "1 = unchanged.", default: 1, min: 0, max: 3),
        EditParamSpec("saturation", .number, "1 = unchanged, 0 = black and white.", default: 1, min: 0, max: 3),
        EditParamSpec("brightness", .number, "Lift or lower everything.", default: 0, min: -1, max: 1),
        EditParamSpec("temperature", .number, "Warmer (positive) or cooler (negative).", default: 0, min: -100, max: 100),
        EditParamSpec("tint", .number, "Magenta (positive) or green (negative).", default: 0, min: -100, max: 100),
        EditParamSpec("highlights", .number, "Recover (negative) or lift (positive) the bright areas.", default: 0, min: -1, max: 1),
        EditParamSpec("shadows", .number, "Open (positive) or deepen (negative) the dark areas.", default: 0, min: -1, max: 1),
        EditParamSpec("vibrance", .number, "Boost muted colours without oversaturating skin.", default: 0, min: -1, max: 1),
        EditParamSpec("gamma", .number, "Midtone brightness; 1 = unchanged.", default: 1, min: 0.1, max: 4),
        EditParamSpec("hue", .number, "Rotate all colours.", default: 0, min: -180, max: 180, unit: "degrees")
    ]

    // MARK: Effects

    private static func fx(_ id: String, _ category: String, _ title: String, _ summary: String,
                           _ symbol: String, _ params: [EditParamSpec]) -> EditToolSpec {
        EditToolSpec(id: id, kind: .effect, category: category, title: title, summary: summary,
                     params: params, symbol: symbol)
    }

    private static func amount(_ summary: String, _ defaultValue: Double, _ min: Double, _ max: Double, name: String = "amount") -> EditParamSpec {
        EditParamSpec(name, .number, summary, default: .number(defaultValue), min: min, max: max)
    }

    public static let effects: [EditToolSpec] = [
        // Colour
        fx("color.grade", "Colour", "Primary grade", "Exposure, contrast, saturation, white balance, highlights and shadows in one effect.", "camera.filters", gradeParams),
        fx("color.cdl", "Colour", "ASC CDL", "The industry-standard grade exchange: out = (in × slope + offset) ^ power per channel, then saturation.", "circle.hexagongrid", [
            EditParamSpec("slopeR", .number, "Red slope.", default: 1, min: 0, max: 4), EditParamSpec("slopeG", .number, "Green slope.", default: 1, min: 0, max: 4), EditParamSpec("slopeB", .number, "Blue slope.", default: 1, min: 0, max: 4),
            EditParamSpec("offsetR", .number, "Red offset.", default: 0, min: -1, max: 1), EditParamSpec("offsetG", .number, "Green offset.", default: 0, min: -1, max: 1), EditParamSpec("offsetB", .number, "Blue offset.", default: 0, min: -1, max: 1),
            EditParamSpec("powerR", .number, "Red power.", default: 1, min: 0.1, max: 4), EditParamSpec("powerG", .number, "Green power.", default: 1, min: 0.1, max: 4), EditParamSpec("powerB", .number, "Blue power.", default: 1, min: 0.1, max: 4),
            EditParamSpec("saturation", .number, "Saturation.", default: 1, min: 0, max: 4)
        ]),
        fx("color.liftGammaGain", "Colour", "Lift, gamma, gain", "Colour wheels: lift moves the shadows, gamma the midtones, gain the highlights. Each takes a red, green and blue amount.", "circle.grid.3x3", [
            EditParamSpec("liftR", .number, "Shadows, red.", default: 0, min: -1, max: 1), EditParamSpec("liftG", .number, "Shadows, green.", default: 0, min: -1, max: 1), EditParamSpec("liftB", .number, "Shadows, blue.", default: 0, min: -1, max: 1),
            EditParamSpec("gammaR", .number, "Midtones, red.", default: 1, min: 0.2, max: 4), EditParamSpec("gammaG", .number, "Midtones, green.", default: 1, min: 0.2, max: 4), EditParamSpec("gammaB", .number, "Midtones, blue.", default: 1, min: 0.2, max: 4),
            EditParamSpec("gainR", .number, "Highlights, red.", default: 1, min: 0, max: 4), EditParamSpec("gainG", .number, "Highlights, green.", default: 1, min: 0, max: 4), EditParamSpec("gainB", .number, "Highlights, blue.", default: 1, min: 0, max: 4)
        ]),
        fx("color.curves", "Colour", "Tone curve", "Reshape brightness with five points from black to white. Each value is the output for inputs 0, 0.25, 0.5, 0.75 and 1; an S-curve (0, 0.2, 0.5, 0.8, 1) adds contrast.", "point.topleft.down.to.point.bottomright.curvepath", [
            EditParamSpec("p0", .number, "Output for black.", default: 0, min: 0, max: 1), EditParamSpec("p1", .number, "Output for dark tones.", default: 0.25, min: 0, max: 1),
            EditParamSpec("p2", .number, "Output for midtones.", default: 0.5, min: 0, max: 1), EditParamSpec("p3", .number, "Output for light tones.", default: 0.75, min: 0, max: 1),
            EditParamSpec("p4", .number, "Output for white.", default: 1, min: 0, max: 1)
        ]),
        fx("color.lut", "Colour", "LUT", "Apply a .cube look-up table: a film look or a camera conversion. lut is the name of an installed LUT or a file path.", "cube", [
            EditParamSpec("lut", .string, "Installed LUT name, or a path to a .cube file.", required: true),
            amount("How strongly the LUT is mixed in.", 1, 0, 1, name: "intensity")
        ]),
        fx("color.blackAndWhite", "Colour", "Black and white", "Remove colour, with control over how bright each colour becomes.", "circle.lefthalf.filled", [
            amount("How much colour is removed.", 1, 0, 1),
            EditParamSpec("tint", .color, "Tone the result, e.g. #704214 for sepia. Empty = neutral.", default: "")
        ]),
        fx("color.invert", "Colour", "Invert", "Turn the picture into its negative.", "circle.righthalf.filled", []),
        fx("color.tint", "Colour", "Colour wash", "Push the whole picture toward one colour.", "paintbrush", [
            EditParamSpec("color", .color, "The colour.", default: "#FF8800"), amount("Strength.", 0.3, 0, 1)
        ]),
        fx("color.duotone", "Colour", "Duotone", "Map shadows to one colour and highlights to another.", "circle.lefthalf.striped.horizontal", [
            EditParamSpec("shadowColor", .color, "Colour for dark areas.", default: "#0B1F3A"),
            EditParamSpec("highlightColor", .color, "Colour for bright areas.", default: "#FFD9A0")
        ]),
        fx("color.posterize", "Colour", "Posterize", "Reduce the picture to a few flat tones.", "square.stack.3d.down.right", [
            EditParamSpec("levels", .number, "Tones per channel.", default: 6, min: 2, max: 30)
        ]),
        // Blur and sharpen
        fx("blur.gaussian", "Blur", "Blur", "Soften the picture. radius is a fraction of the frame height, so the look holds at any size.", "drop", [
            amount("Blur size.", 0.01, 0, 0.3, name: "radius")
        ]),
        fx("blur.motion", "Blur", "Motion blur", "Streak the picture along a direction.", "wind", [
            amount("Streak length.", 0.02, 0, 0.3, name: "radius"),
            EditParamSpec("angle", .number, "Direction.", default: 0, min: -180, max: 180, unit: "degrees")
        ]),
        fx("blur.zoom", "Blur", "Zoom blur", "Streak the picture outward from a point, like a fast push in.", "circle.dotted.circle", [
            amount("Strength.", 0.02, 0, 0.3),
            EditParamSpec("centerX", .number, "Centre across the picture.", default: 0, min: -0.5, max: 0.5),
            EditParamSpec("centerY", .number, "Centre down the picture.", default: 0, min: -0.5, max: 0.5)
        ]),
        fx("blur.sharpen", "Blur", "Sharpen", "Crisp the detail.", "triangle", [
            amount("Strength.", 0.4, 0, 2),
            amount("Size of detail affected.", 0.002, 0.0002, 0.02, name: "radius")
        ]),
        fx("blur.noiseReduction", "Blur", "Reduce noise", "Smooth grain and sensor noise while keeping edges.", "aqi.medium", [
            amount("How much noise to remove.", 0.02, 0, 0.1),
            amount("How much to re-sharpen.", 0.4, 0, 2, name: "sharpness")
        ]),
        // Stylize
        fx("stylize.vignette", "Stylize", "Vignette", "Darken the corners to hold the eye in the middle.", "circle.dashed", [
            amount("Strength.", 0.6, -1, 2, name: "intensity"),
            amount("How far it reaches in.", 1, 0, 3, name: "radius")
        ]),
        fx("stylize.grain", "Stylize", "Film grain", "Add moving grain.", "circle.grid.cross", [
            amount("Strength.", 0.12, 0, 1),
            amount("Grain size.", 1, 0.5, 6, name: "size")
        ]),
        fx("stylize.glow", "Stylize", "Glow", "Bloom the bright areas.", "sun.max", [
            amount("Strength.", 0.5, 0, 2, name: "intensity"),
            amount("Spread.", 0.02, 0, 0.2, name: "radius")
        ]),
        fx("stylize.letterbox", "Stylize", "Letterbox", "Add cinema bars for a wider shape, e.g. 2.39.", "rectangle.compress.vertical", [
            EditParamSpec("aspect", .number, "Width divided by height of the visible picture.", default: 2.39, min: 0.3, max: 4),
            EditParamSpec("color", .color, "Bar colour.", default: "#000000")
        ]),
        fx("stylize.pixellate", "Stylize", "Pixellate", "Turn the picture into blocks — to hide a face or a plate.", "square.grid.3x3", [
            amount("Block size, as a fraction of the frame height.", 0.03, 0.002, 0.3, name: "size")
        ]),
        fx("stylize.chromaticAberration", "Stylize", "Lens fringing", "Split the colours toward the edges like an old lens.", "camera.aperture", [
            amount("Strength.", 0.004, 0, 0.05)
        ]),
        fx("stylize.dropShadow", "Stylize", "Drop shadow", "Cast a soft shadow behind a clip that does not fill the frame.", "shadow", [
            amount("Opacity.", 0.5, 0, 1, name: "opacity"), amount("Blur.", 0.01, 0, 0.1, name: "radius"),
            EditParamSpec("offsetX", .number, "Shift right.", default: 0.005, min: -0.2, max: 0.2),
            EditParamSpec("offsetY", .number, "Shift down.", default: 0.005, min: -0.2, max: 0.2)
        ]),
        fx("stylize.roundedCorners", "Stylize", "Rounded corners", "Round a clip's corners — for picture-in-picture panels.", "app", [
            amount("Corner radius, as a fraction of the clip's height.", 0.05, 0, 0.5, name: "radius")
        ]),
        // Keying and masks
        fx("key.chroma", "Keying", "Chroma key", "Make a colour transparent — green or blue screen.", "person.crop.rectangle", [
            EditParamSpec("color", .color, "The screen colour.", default: "#00FF00"),
            amount("How close to that colour counts.", 0.18, 0.01, 0.6, name: "tolerance"),
            amount("Softness of the edge.", 0.08, 0, 0.4, name: "softness"),
            amount("Remove the screen colour spilling onto the subject.", 0.5, 0, 1, name: "spill")
        ]),
        fx("key.luma", "Keying", "Luma key", "Make dark or bright areas transparent.", "circle.lefthalf.filled.inverse", [
            amount("Brightness where the cut-off sits.", 0.2, 0, 1, name: "threshold"),
            amount("Softness.", 0.1, 0, 1, name: "softness"),
            EditParamSpec("invert", .boolean, "Remove the bright areas instead.", default: false)
        ]),
        fx("mask.shape", "Keying", "Shape mask", "Show the clip only inside an oval or rectangle. x, y, width and height are fractions of the clip.", "oval", [
            EditParamSpec("shape", .choice, "Shape.", default: "ellipse", options: ["ellipse", "rectangle"]),
            EditParamSpec("x", .number, "Centre across.", default: 0, min: -1, max: 1), EditParamSpec("y", .number, "Centre down.", default: 0, min: -1, max: 1),
            EditParamSpec("width", .number, "Width.", default: 0.6, min: 0.01, max: 2), EditParamSpec("height", .number, "Height.", default: 0.6, min: 0.01, max: 2),
            amount("Soft edge.", 0.05, 0, 0.5, name: "feather"),
            EditParamSpec("invert", .boolean, "Show the outside instead.", default: false)
        ]),
    ]

    // MARK: Transitions

    private static func tr(_ id: String, _ title: String, _ summary: String, _ symbol: String,
                           category: String = "Transitions", _ params: [EditParamSpec] = []) -> EditToolSpec {
        EditToolSpec(id: id, kind: .transition, category: category, title: title, summary: summary,
                     params: params, symbol: symbol)
    }

    private static let softness = EditParamSpec("softness", .number, "Softness of the edge.", default: 0.05, min: 0, max: 0.5)

    public static let transitions: [EditToolSpec] = [
        tr("dissolve", "Cross dissolve", "One shot melts into the next.", "square.on.square"),
        tr("dipToBlack", "Dip to black", "Fade out to black, then in.", "moon.fill"),
        tr("dipToWhite", "Dip to white", "Fade out to white, then in.", "sun.max.fill"),
        tr("dipToColor", "Dip to colour", "Fade through a colour of your choice.", "paintpalette", [EditParamSpec("color", .color, "The colour.", default: "#000000")]),
        tr("wipeLeft", "Wipe left", "The new shot wipes in from the right edge toward the left.", "arrow.left.square", [softness]),
        tr("wipeRight", "Wipe right", "The new shot wipes in from the left edge toward the right.", "arrow.right.square", [softness]),
        tr("wipeUp", "Wipe up", "The new shot wipes in from the bottom.", "arrow.up.square", [softness]),
        tr("wipeDown", "Wipe down", "The new shot wipes in from the top.", "arrow.down.square", [softness]),
        tr("pushLeft", "Push left", "The new shot pushes the old one off to the left.", "arrow.left.to.line"),
        tr("pushRight", "Push right", "The new shot pushes the old one off to the right.", "arrow.right.to.line"),
        tr("pushUp", "Push up", "The new shot pushes the old one off the top.", "arrow.up.to.line"),
        tr("pushDown", "Push down", "The new shot pushes the old one off the bottom.", "arrow.down.to.line"),
        tr("slideLeft", "Slide in", "The new shot slides over the old one from the right.", "rectangle.righthalf.inset.filled.arrow.right"),
        tr("zoom", "Zoom through", "Punch into the old shot and out of the new one.", "plus.magnifyingglass"),
        tr("blur", "Blur through", "Blur the old shot away and the new one in.", "drop"),
        tr("iris", "Iris", "The new shot opens from a circle in the middle.", "circle.circle", [softness]),
        tr("flash", "Flash", "A quick burst of white across the cut.", "bolt.fill"),
        tr("crossfade", "Audio crossfade", "One sound fades out as the next fades in.", "waveform", category: "Sound"),
    ]
}
