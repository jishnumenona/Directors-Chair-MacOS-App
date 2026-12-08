// DirectorsChairCore/Editing/EditOperations.swift
//
// DC-0137 Editor: every document-level tool in EditCatalog.operations, as a
// pure function on the document. `perform` takes a tool id and JSON
// arguments, changes a copy of the document and returns a JSON result; the
// session decides whether to keep the copy. Times in and out are seconds.

import Foundation

public enum EditOperations {
    /// Tools this file implements. Anything else belongs to the engine
    /// (rendering, importing, exporting) or the session (undo, batch).
    public static let handled: Set<String> = Set(EditCatalog.operations.map(\.id))

    public static func perform(_ tool: String, _ arguments: EditValue?, on doc: inout EditDocument) throws -> EditValue {
        let args = EditArguments(arguments, tool: tool)
        switch tool {
        // Inspect
        case "timeline_get_state": return state(doc, args)
        case "clip_get": return try clipGet(doc, args)
        case "sources_list": return sourcesList(doc, args)
        case "source_get": return try sourceGet(doc, args)
        case "tools_list": return toolsList(args)
        case "timeline_check": return check(doc, args)
        // Timeline
        case "timeline_set_settings": return try setSettings(&doc, args)
        case "track_add": return try trackAdd(&doc, args)
        case "track_update": return try trackUpdate(&doc, args)
        case "track_remove": return try trackRemove(&doc, args)
        case "marker_add": return try markerAdd(&doc, args)
        case "marker_remove": return try markerRemove(&doc, args)
        // Assemble
        case "clip_insert": return try clipInsert(&doc, args)
        case "clip_add_title": return try addGenerated(&doc, args, kind: .title)
        case "clip_add_solid": return try addGenerated(&doc, args, kind: .solid)
        case "clip_add_adjustment": return try addGenerated(&doc, args, kind: .adjustment)
        case "title_update": return try titleUpdate(&doc, args)
        case "clip_split": return try clipSplit(&doc, args)
        case "clip_delete": return try clipDelete(&doc, args)
        case "range_delete": return try rangeDelete(&doc, args)
        case "clip_move": return try clipMove(&doc, args)
        case "clip_duplicate": return try clipDuplicate(&doc, args)
        case "clip_link": return try clipLink(&doc, args)
        // Trim and time
        case "clip_trim": return try clipTrim(&doc, args)
        case "clip_slip": return try clipSlip(&doc, args)
        case "clip_slide": return try clipSlide(&doc, args)
        case "clip_set_speed": return try clipSetSpeed(&doc, args)
        case "clip_speed_ramp": return try clipSpeedRamp(&doc, args)
        case "clip_reverse": return try clipReverse(&doc, args)
        case "clip_stabilize_adjust": return try clipStabilizeAdjust(&doc, args)
        case "clip_freeze_frame": return try clipHoldLength(&doc, args)
        // Framing and motion
        case "transform_resize", "transform_position", "transform_rotate", "transform_crop",
             "transform_flip", "transform_fit", "transform_reset":
            return try transform(&doc, args, tool: tool)
        case "motion_zoom", "motion_pan", "motion_tilt", "motion_rotate", "motion_ken_burns", "motion_shake":
            return try motion(&doc, args, tool: tool)
        case "keyframe_set": return try keyframeSet(&doc, args)
        case "keyframe_remove": return try keyframeRemove(&doc, args)
        // Compositing, effects, transitions
        case "clip_update": return try clipUpdate(&doc, args)
        case "comp_picture_in_picture": return try pictureInPicture(&doc, args)
        case "comp_split_screen": return try splitScreen(&doc, args)
        case "effect_add": return try effectAdd(&doc, args)
        case "effect_update": return try effectUpdate(&doc, args)
        case "effect_remove": return try effectRemove(&doc, args)
        case "effects_copy": return try effectsCopy(&doc, args)
        case "color_grade": return try colorGrade(&doc, args)
        case "transition_add": return try transitionAdd(&doc, args)
        case "transition_update": return try transitionUpdate(&doc, args)
        case "transition_remove": return try transitionRemove(&doc, args)
        // Sound
        case "audio_set_gain": return try audioSetGain(&doc, args)
        case "audio_pan": return try audioPan(&doc, args)
        case "audio_fade": return try audioFade(&doc, args)
        case "audio_duck": return try audioDuck(&doc, args)
        default:
            throw EditError.notFound("There is no edit tool called \"\(tool)\".")
        }
    }

    // MARK: - Result shapes

    static func sec(_ ticks: EditTicks) -> EditValue { EditFormat.value(ticks) }

    static func clipSummary(_ doc: EditDocument, _ clip: EditClip, track: EditTrack) -> EditValue {
        var out: [String: EditValue] = [
            "id": .string(clip.id), "name": .string(clip.name), "kind": .string(clip.kind.rawValue),
            "track": .string(track.id), "start": sec(clip.start), "end": sec(clip.end)
        ]
        if let sourceId = clip.sourceId {
            out["source"] = .string(sourceId)
            if clip.kind == .media, doc.sourceLimit(for: clip) != nil {
                out["sourceIn"] = sec(clip.sourceIn)
                out["sourceOut"] = sec(clip.sourceOut)
            }
        }
        if clip.speed != 1 { out["speed"] = .number((clip.speed * 1000).rounded() / 1000) }
        if clip.isRamped { out["speedRamp"] = true }
        if clip.isReversed { out["reversed"] = true }
        if clip.stabilization != nil { out["stabilized"] = true }
        if !clip.enabled { out["enabled"] = false }
        if let link = clip.linkId { out["link"] = .string(link) }
        if !clip.effects.isEmpty { out["effects"] = .array(clip.effects.map { .string($0.type) }) }
        if clip.isAnimated { out["animated"] = .array(clip.keyframes.filter { !$0.value.isEmpty }.keys.sorted().map { .string($0) }) }
        if let title = clip.title { out["text"] = .string(title.text) }
        return .object(out)
    }

    static func clipDetail(_ doc: EditDocument, _ clip: EditClip, track: EditTrack) -> EditValue {
        guard case .object(var out) = clipSummary(doc, clip, track: track) else { return .null }
        out["duration"] = sec(clip.duration)
        out["trackName"] = .string(track.name)
        if let handles = doc.handles(for: clip) {
            out["handles"] = ["head": sec(handles.head), "tail": sec(handles.tail)]
        }
        let t = clip.transform
        out["transform"] = [
            "x": .number(t.x), "y": .number(t.y), "scale": .number(t.scale), "scaleX": .number(t.scaleX),
            "scaleY": .number(t.scaleY), "rotation": .number(t.rotation), "anchorX": .number(t.anchorX),
            "anchorY": .number(t.anchorY), "cropLeft": .number(t.cropLeft), "cropTop": .number(t.cropTop),
            "cropRight": .number(t.cropRight), "cropBottom": .number(t.cropBottom),
            "flipHorizontal": .bool(t.flipHorizontal), "flipVertical": .bool(t.flipVertical), "fit": .string(t.fit.rawValue)
        ]
        out["opacity"] = .number(clip.opacity)
        out["blendMode"] = .string(clip.blendMode)
        out["effects"] = .array(clip.effects.map {
            ["id": .string($0.id), "type": .string($0.type), "enabled": .bool($0.enabled), "params": .object($0.params)]
        })
        out["keyframes"] = .object(clip.keyframes.filter { !$0.value.isEmpty }.mapValues { frames in
            .array(frames.map { ["time": sec($0.time), "value": .number($0.value), "interpolation": .string($0.interpolation.rawValue)] })
        })
        if track.kind == .audio || doc.source(clip.sourceId)?.hasAudio == true {
            out["audio"] = ["gainDb": .number(clip.gainDb), "pan": .number(clip.pan), "muted": .bool(clip.muted),
                            "fadeIn": sec(clip.fadeIn), "fadeOut": sec(clip.fadeOut)]
        }
        if let title = clip.title, let data = try? JSONEncoder().encode(title), let value = try? EditValue.parse(data) {
            out["title"] = value
        }
        if clip.kind == .solid { out["color"] = .string(clip.color) }
        if clip.isRamped {
            out["speedRamp"] = .array(clip.speedCurve.map {
                ["time": sec($0.time), "speed": .number((clip.speed(at: $0.time) * 1000).rounded() / 1000),
                 "interpolation": .string($0.interpolation.rawValue)]
            })
        }
        if let steady = clip.stabilization {
            out["stabilization"] = ["strength": .number(steady.strength), "smoothing": .number(steady.smoothing), "zoom": .number(steady.zoom)]
        }
        if !clip.notes.isEmpty { out["notes"] = .string(clip.notes) }
        if !clip.label.isEmpty { out["label"] = .string(clip.label) }
        out["transitions"] = .array(track.transitions.filter { $0.fromClipId == clip.id || $0.toClipId == clip.id }.map(transitionSummary))
        return .object(out)
    }

    static func transitionSummary(_ transition: EditTransition) -> EditValue {
        var out: [String: EditValue] = ["id": .string(transition.id), "type": .string(transition.type), "duration": sec(transition.duration)]
        if let from = transition.fromClipId { out["from"] = .string(from) }
        if let to = transition.toClipId { out["to"] = .string(to) }
        if !transition.params.isEmpty { out["params"] = .object(transition.params) }
        return .object(out)
    }

    // MARK: - Inspect

    static func state(_ doc: EditDocument, _ args: EditArguments) -> EditValue {
        let full = args.string("detail") == "full"
        let from = args.double("from").map { EditClock.ticks(seconds: $0) }
        let to = args.double("to").map { EditClock.ticks(seconds: $0) }
        let onlyTrack = args.string("trackId")
        let tracks: [EditValue] = doc.tracks.filter { onlyTrack == nil || $0.id == onlyTrack }.map { track in
            let clips = track.clips.filter { clip in
                if let from, clip.end <= from { return false }
                if let to, clip.start >= to { return false }
                return true
            }
            var out: [String: EditValue] = [
                "id": .string(track.id), "kind": .string(track.kind.rawValue), "name": .string(track.name),
                "clips": .array(clips.map { full ? clipDetail(doc, $0, track: track) : clipSummary(doc, $0, track: track) })
            ]
            if !track.enabled { out["enabled"] = false }
            if track.locked { out["locked"] = true }
            if track.muted { out["muted"] = true }
            if track.solo { out["solo"] = true }
            if track.gainDb != 0 { out["gainDb"] = .number(track.gainDb) }
            if !track.transitions.isEmpty { out["transitions"] = .array(track.transitions.map(transitionSummary)) }
            return .object(out)
        }
        var out: [String: EditValue] = [
            "name": .string(doc.name), "revision": .number(Double(doc.revision)),
            "settings": ["width": .number(Double(doc.settings.width)), "height": .number(Double(doc.settings.height)),
                         "fps": .number((doc.settings.frameRate.fps * 1000).rounded() / 1000),
                         "backgroundColor": .string(doc.settings.backgroundColor),
                         "dynamicRange": .string(doc.settings.range)],
            "duration": sec(doc.duration), "clipCount": .number(Double(doc.clipCount)),
            "sourceCount": .number(Double(doc.sources.count)),
            "tracks": .array(tracks)
        ]
        if !doc.brief.isEmpty { out["brief"] = .string(doc.brief) }
        if !doc.markers.isEmpty {
            out["markers"] = .array(doc.markers.sorted { $0.time < $1.time }.map {
                ["id": .string($0.id), "time": sec($0.time), "name": .string($0.name), "note": .string($0.note)]
            })
        }
        return .object(out)
    }

    static func clipGet(_ doc: EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        return clipDetail(doc, doc.tracks[place.track].clips[place.clip], track: doc.tracks[place.track])
    }

    public static func sourceSummary(_ source: EditSource, detailed: Bool = false) -> EditValue {
        var out: [String: EditValue] = ["id": .string(source.id), "kind": .string(source.kind.rawValue),
                                        "name": .string(source.name), "role": .string(source.role)]
        if source.duration > 0 { out["duration"] = sec(source.duration) }
        if source.width > 0 { out["size"] = .string("\(source.width)x\(source.height)") }
        if source.hasAudio && source.kind == .video { out["hasAudio"] = true }
        if !source.context.isEmpty { out["context"] = .object(source.context.mapValues { .string($0) }) }
        if source.missing { out["missing"] = true }
        if detailed {
            out["path"] = .string(source.path)
            out["origin"] = .string(source.origin)
            if source.frameRate > 0 { out["fps"] = .number((source.frameRate * 1000).rounded() / 1000) }
            if source.audioChannels > 0 { out["audioChannels"] = .number(Double(source.audioChannels)) }
            if !source.tags.isEmpty { out["tags"] = .array(source.tags.map { .string($0) }) }
            if !source.text.isEmpty { out["text"] = .string(source.text) }
        } else if !source.text.isEmpty {
            out["text"] = .string(String(source.text.prefix(160)))
        }
        return .object(out)
    }

    static func sourcesList(_ doc: EditDocument, _ args: EditArguments) -> EditValue {
        let kind = args.string("kind"), role = args.string("role")?.lowercased()
        let words = (args.string("search") ?? "").lowercased().split(separator: " ").map(String.init)
        let matches = doc.sources.filter { source in
            if let kind, source.kind.rawValue != kind { return false }
            if let role, source.role.lowercased() != role { return false }
            guard !words.isEmpty else { return true }
            let haystack = ([source.name, source.role, source.origin, source.text] + source.tags + Array(source.context.values))
                .joined(separator: " ").lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
        let offset = max(0, args.int("offset") ?? 0), limit = min(300, max(1, args.int("limit") ?? 60))
        let page = matches.dropFirst(offset).prefix(limit)
        var out: [String: EditValue] = ["total": .number(Double(matches.count)), "sources": .array(page.map { sourceSummary($0) })]
        if offset + page.count < matches.count { out["nextOffset"] = .number(Double(offset + page.count)) }
        return .object(out)
    }

    static func sourceGet(_ doc: EditDocument, _ args: EditArguments) throws -> EditValue {
        let source = try doc.requireSource(try args.requireString("sourceId"))
        guard case .object(var out) = sourceSummary(source, detailed: true) else { return .null }
        let uses = doc.tracks.flatMap { track in track.clips.filter { $0.sourceId == source.id }.map { clipSummary(doc, $0, track: track) } }
        out["usedBy"] = .array(uses)
        return .object(out)
    }

    static func toolsList(_ args: EditArguments) -> EditValue {
        let kind = args.string("kind"), category = args.string("category")?.lowercased()
        let specs = (EditCatalog.effects + EditCatalog.transitions + EditCatalog.installed).filter { spec in
            if spec.kind == .operation { return false }
            if let kind, spec.kind.rawValue != kind { return false }
            if let category, spec.category.lowercased() != category { return false }
            return true
        }
        return ["tools": .array(specs.map { spec in
            var out: [String: EditValue] = ["type": .string(spec.id), "kind": .string(spec.kind.rawValue),
                                            "category": .string(spec.category), "title": .string(spec.title),
                                            "summary": .string(spec.summary)]
            if !spec.params.isEmpty {
                out["params"] = .array(spec.params.map { param in
                    var p: [String: EditValue] = ["name": .string(param.name), "type": .string(param.type.rawValue), "summary": .string(param.summary)]
                    if let value = param.defaultValue { p["default"] = value }
                    if let min = param.min { p["min"] = .number(min) }
                    if let max = param.max { p["max"] = .number(max) }
                    if !param.options.isEmpty { p["options"] = .array(param.options.map { .string($0) }) }
                    return .object(p)
                })
            }
            if spec.origin != .builtIn { out["plugin"] = .string(spec.pack) }
            return .object(out)
        })]
    }

    /// What an editor would catch on a watch-through, found without watching.
    public static func check(_ doc: EditDocument, _ args: EditArguments) -> EditValue {
        var issues: [EditValue] = []
        func issue(_ severity: String, _ kind: String, _ text: String, at time: EditTicks? = nil, clip: String? = nil) {
            var out: [String: EditValue] = ["severity": .string(severity), "kind": .string(kind), "message": .string(text)]
            if let time { out["at"] = sec(time) }
            if let clip { out["clipId"] = .string(clip) }
            issues.append(.object(out))
        }
        let flash = EditTicks(max(1, args.int("flashFrames") ?? 6)) * doc.frame
        let end = doc.duration
        if end == 0 { issue("error", "empty", "The timeline has no clips.") }

        // Picture gaps: moments no enabled video track covers.
        let picture = doc.videoTracks.filter(\.enabled).flatMap { track in
            track.clips.filter { $0.enabled && $0.kind != .adjustment }.map { ($0.start, $0.end) }
        }.sorted { $0.0 < $1.0 }
        var cursor: EditTicks = 0
        for (start, stop) in picture {
            if start > cursor { issue("warning", "pictureGap", "No picture from \(EditFormat.seconds(cursor)) s to \(EditFormat.seconds(start)) s; the background colour shows.", at: cursor) }
            cursor = max(cursor, stop)
        }
        if !picture.isEmpty, cursor < end {
            issue("info", "pictureGap", "Sound continues after the picture ends at \(EditFormat.seconds(cursor)) s.", at: cursor)
        }

        var shotLengths: [Double] = []
        for track in doc.tracks {
            for clip in track.clips {
                if clip.kind == .media {
                    if let source = doc.source(clip.sourceId) {
                        if source.missing { issue("error", "missingMedia", "Clip \(clip.name) uses a file that is missing: \(source.path).", at: clip.start, clip: clip.id) }
                    } else {
                        issue("error", "missingSource", "Clip \(clip.name) refers to a source that is no longer in the edit.", at: clip.start, clip: clip.id)
                    }
                }
                if clip.duration < flash, clip.kind != .solid {
                    issue("warning", "flashFrame", "Clip \(clip.name) on \(track.name) is only \(doc.settings.frameRate.frames(clip.duration)) frames long.", at: clip.start, clip: clip.id)
                }
                if track.kind == .video, clip.kind == .media, clip.enabled { shotLengths.append(EditClock.seconds(clip.duration)) }
                if track.kind == .audio, clip.gainDb > 6 {
                    issue("warning", "loudClip", "Clip \(clip.name) is raised by \(clip.gainDb) dB and may distort.", at: clip.start, clip: clip.id)
                }
                // Linked picture and sound that no longer line up.
                if track.kind == .video, let link = clip.linkId {
                    for other in doc.allClips where other.linkId == link && other.id != clip.id {
                        let offset = (other.start - clip.start) - EditTicks(Double(other.sourceIn - clip.sourceIn) / max(0.0001, clip.speed))
                        if abs(offset) >= doc.frame {
                            issue("warning", "outOfSync", "Sound for \(clip.name) is \(doc.settings.frameRate.frames(abs(offset))) frames \(offset > 0 ? "late" : "early").", at: clip.start, clip: clip.id)
                        }
                    }
                }
            }
            for transition in track.transitions {
                let from = transition.fromClipId.flatMap { id in track.clips.first { $0.id == id } }
                let to = transition.toClipId.flatMap { id in track.clips.first { $0.id == id } }
                let longest = doc.maxTransitionDuration(from: from, to: to)
                if transition.duration > longest + doc.frame {
                    issue("error", "transitionHandles", "Transition \(transition.id) is \(EditFormat.seconds(transition.duration)) s but the footage allows \(EditFormat.seconds(longest)) s.", at: from?.end ?? to?.start)
                }
            }
            if track.kind == .audio, track.enabled, !track.muted {
                // Overlapping loud material across audio tracks is checked by audio_measure_loudness.
            }
        }

        var out: [String: EditValue] = ["ok": .bool(!issues.contains { $0["severity"]?.stringValue == "error" }),
                                        "issueCount": .number(Double(issues.count)), "issues": .array(issues),
                                        "duration": sec(end)]
        if !shotLengths.isEmpty {
            let sorted = shotLengths.sorted()
            let mean = shotLengths.reduce(0, +) / Double(shotLengths.count)
            out["shots"] = ["count": .number(Double(sorted.count)),
                            "averageSeconds": .number((mean * 100).rounded() / 100),
                            "medianSeconds": .number((sorted[sorted.count / 2] * 100).rounded() / 100),
                            "shortestSeconds": .number((sorted.first! * 100).rounded() / 100),
                            "longestSeconds": .number((sorted.last! * 100).rounded() / 100)]
        }
        return .object(out)
    }

    // MARK: - Timeline

    static func setSettings(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        if let width = args.int("width") { doc.settings.width = max(64, width / 2 * 2) }
        if let height = args.int("height") { doc.settings.height = max(64, height / 2 * 2) }
        if let fps = args.double("fps") {
            let rate = EditFrameRate(fps: fps)
            if rate != doc.settings.frameRate {
                doc.settings.frameRate = rate
                // Re-seat every clip on the new frame grid.
                for t in doc.tracks.indices {
                    for c in doc.tracks[t].clips.indices {
                        let start = rate.snap(doc.tracks[t].clips[c].start)
                        let end = max(start + rate.ticksPerFrame, rate.snap(doc.tracks[t].clips[c].end))
                        doc.tracks[t].clips[c].start = start
                        doc.tracks[t].clips[c].duration = end - start
                    }
                    for c in doc.tracks[t].clips.indices.dropFirst()
                    where doc.tracks[t].clips[c].start < doc.tracks[t].clips[c - 1].end {
                        let overlap = doc.tracks[t].clips[c - 1].end - doc.tracks[t].clips[c].start
                        doc.tracks[t].clips[c - 1].duration -= overlap
                    }
                }
            }
        }
        if let color = args.string("backgroundColor") { doc.settings.backgroundColor = color }
        if let range = args.string("dynamicRange") {
            guard ["sdr", "hlg", "pq"].contains(range) else {
                throw EditError.invalid("timeline_set_settings: dynamicRange must be sdr, hlg or pq.")
            }
            doc.settings.dynamicRange = range == "sdr" ? nil : range
        }
        if let name = args.string("name") { doc.name = name }
        if let brief = args.string("brief") { doc.brief = brief }
        return ["ok": true, "settings": state(doc, EditArguments(nil, tool: "timeline_get_state"))["settings"] ?? .null]
    }

    static func nextTrackName(_ doc: EditDocument, _ kind: EditTrackKind) -> String {
        let prefix = kind == .video ? "V" : "A"
        var number = doc.tracks.filter { $0.kind == kind }.count + 1
        while doc.tracks.contains(where: { $0.name == "\(prefix)\(number)" }) { number += 1 }
        return "\(prefix)\(number)"
    }

    /// Inserts a track at a position among tracks of its kind (nil = on top).
    @discardableResult
    static func insertTrack(_ doc: inout EditDocument, kind: EditTrackKind, name: String? = nil, index: Int? = nil) -> Int {
        let track = EditTrack(kind: kind, name: name ?? nextTrackName(doc, kind))
        let sameKind = doc.tracks.indices.filter { doc.tracks[$0].kind == kind }
        let position: Int
        if let index, index < sameKind.count { position = sameKind[max(0, index)] }
        else if let last = sameKind.last { position = last + 1 }
        else { position = kind == .video ? 0 : doc.tracks.count }
        doc.tracks.insert(track, at: position)
        return position
    }

    static func trackAdd(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        guard let kind = EditTrackKind(rawValue: try args.requireString("kind")) else {
            throw EditError.invalid("track_add: kind must be \"video\" or \"audio\".")
        }
        let position = insertTrack(&doc, kind: kind, name: args.string("name"), index: args.int("index"))
        return ["ok": true, "trackId": .string(doc.tracks[position].id), "name": .string(doc.tracks[position].name)]
    }

    static func trackUpdate(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let index = try doc.requireTrack(try args.requireString("trackId"))
        if let name = args.string("name") { doc.tracks[index].name = name }
        if let value = args.bool("enabled") { doc.tracks[index].enabled = value }
        if let value = args.bool("locked") { doc.tracks[index].locked = value }
        if let value = args.bool("muted") { doc.tracks[index].muted = value }
        if let value = args.bool("solo") { doc.tracks[index].solo = value }
        if let value = args.double("gainDb") { doc.tracks[index].gainDb = min(24, max(-96, value)) }
        return ["ok": true, "trackId": .string(doc.tracks[index].id)]
    }

    static func trackRemove(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let index = try doc.requireTrack(try args.requireString("trackId"))
        try doc.requireUnlocked(index)
        let kind = doc.tracks[index].kind
        guard doc.tracks.filter({ $0.kind == kind }).count > 1 else {
            throw EditError.conflict("The edit must keep at least one \(kind.rawValue) track.")
        }
        let removed = doc.tracks.remove(at: index)
        return ["ok": true, "removedClips": .number(Double(removed.clips.count))]
    }

    static func markerAdd(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let marker = EditMarker(time: doc.ticks(try args.requireDouble("time")), name: try args.requireString("name"),
                                color: args.string("color") ?? "blue", note: args.string("note") ?? "")
        doc.markers.append(marker)
        return ["ok": true, "markerId": .string(marker.id)]
    }

    static func markerRemove(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let id = try args.requireString("markerId")
        guard doc.markers.contains(where: { $0.id == id }) else {
            throw EditError.notFound("No marker has the id \"\(id)\".")
        }
        doc.markers.removeAll { $0.id == id }
        return ["ok": true]
    }

    // MARK: - Assemble

    /// The track a new clip should go on: the one asked for, else the first of its kind.
    static func targetTrack(_ doc: EditDocument, _ args: EditArguments, key: String = "trackId", kind: EditTrackKind) throws -> Int {
        if let id = args.string(key) {
            let index = try doc.requireTrack(id)
            guard doc.tracks[index].kind == kind else {
                throw EditError.invalid("\(args.tool): track \(doc.tracks[index].name) is \(doc.tracks[index].kind.rawValue); this needs a \(kind.rawValue) track.")
            }
            return index
        }
        guard let index = doc.tracks.firstIndex(where: { $0.kind == kind }) else {
            throw EditError.conflict("The edit has no \(kind.rawValue) track. Add one with track_add.")
        }
        return index
    }

    /// An audio track free over a range, creating one when all are busy.
    static func freeAudioTrack(_ doc: inout EditDocument, from: EditTicks, to: EditTicks) -> Int {
        if let index = doc.tracks.indices.first(where: {
            doc.tracks[$0].kind == .audio && !doc.tracks[$0].locked && doc.isFree(track: $0, from: from, to: to)
        }) { return index }
        return insertTrack(&doc, kind: .audio)
    }

    /// The lowest video track that is clear — along with every track above
    /// it — over a range, so a new title or overlay sits on top of the picture.
    static func overlayTrack(_ doc: inout EditDocument, from: EditTicks, to: EditTicks) -> Int {
        let video = doc.tracks.indices.filter { doc.tracks[$0].kind == .video }
        var candidate: Int?
        for index in video.reversed() {
            if !doc.tracks[index].locked, doc.isFree(track: index, from: from, to: to) { candidate = index } else { break }
        }
        // Keep the base picture track for footage when anything else is available.
        if let candidate, candidate != video.first || doc.tracks[candidate].clips.isEmpty && video.count == 1 && doc.clipCount == 0 {
            return candidate
        }
        if let candidate, video.count > 1 { return candidate }
        return insertTrack(&doc, kind: .video)
    }

    static func put(_ doc: inout EditDocument, _ clip: EditClip, on trackIndex: Int) {
        doc.tracks[trackIndex].clips.append(clip)
        doc.sortClips(trackIndex)
    }

    static func clipInsert(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let source = try doc.requireSource(try args.requireString("sourceId"))
        let mode = args.string("mode") ?? "append"
        guard ["append", "overwrite", "insert"].contains(mode) else {
            throw EditError.invalid("clip_insert: mode must be append, overwrite or insert.")
        }
        if source.missing {
            throw EditError.conflict("The file for source \(source.name) is missing (\(source.path)). Pick another source.")
        }
        if source.kind == .text {
            // Script text becomes a title.
            let forwarded = EditArguments(.object(args.values.merging(["text": .string(source.text)]) { current, _ in current }), tool: "clip_add_title")
            return try addGenerated(&doc, forwarded, kind: .title, name: source.name)
        }

        // Source range.
        let sourceIn = EditClock.ticks(seconds: max(0, args.double("sourceIn") ?? 0))
        var length: EditTicks
        if source.isTimeless {
            length = doc.ticks(args.double("duration") ?? 4)
        } else {
            guard sourceIn < source.duration else {
                throw EditError.invalid("clip_insert: sourceIn \(args.double("sourceIn") ?? 0) s is past the end of \(source.name), which is \(EditFormat.seconds(source.duration)) s long.")
            }
            var sourceOut = source.duration
            if let out = args.double("sourceOut") { sourceOut = min(source.duration, EditClock.ticks(seconds: out)) }
            if let duration = args.double("duration") { sourceOut = min(source.duration, sourceIn + EditClock.ticks(seconds: duration)) }
            guard sourceOut > sourceIn else {
                throw EditError.invalid("clip_insert: sourceOut must be after sourceIn.")
            }
            length = doc.settings.frameRate.snap(sourceOut - sourceIn)
            // Snapping up must not read past the source.
            while length > doc.frame, sourceIn + length > source.duration { length -= doc.frame }
        }
        length = max(doc.frame, length)

        let isPicture = source.kind == .video || source.kind == .image
        let trackIndex = try targetTrack(doc, args, kind: isPicture ? .video : .audio)
        try doc.requireUnlocked(trackIndex)
        let trackId = doc.tracks[trackIndex].id

        var at: EditTicks
        switch mode {
        case "append":
            at = doc.tracks[trackIndex].end
        default:
            guard let seconds = args.double("at") else {
                throw EditError.invalid("clip_insert: mode \(mode) needs \"at\", the timeline time in seconds.")
            }
            at = doc.ticks(seconds)
        }
        if mode == "insert" { doc.openGap(at: at, length: length) }
        if mode == "overwrite" { doc.clearRange(track: doc.trackIndex(trackId)!, from: at, to: at + length) }

        var clip = EditClip(kind: .media, sourceId: source.id, name: args.string("name") ?? source.name,
                            start: at, duration: length, sourceIn: source.isTimeless ? 0 : sourceIn)
        var result: [String: EditValue] = ["ok": true]

        // Linked sound for a video source.
        var audioClip: EditClip?
        if source.kind == .video, source.hasAudio, args.bool("withAudio") ?? true {
            let audioIndex: Int
            if let id = args.string("audioTrackId") {
                audioIndex = try targetTrack(doc, args, key: "audioTrackId", kind: .audio)
                try doc.requireUnlocked(audioIndex)
                _ = id
                doc.clearRange(track: audioIndex, from: at, to: at + length)
            } else {
                audioIndex = freeAudioTrack(&doc, from: at, to: at + length)
            }
            let link = EditID.make("link")
            clip.linkId = link
            var sound = EditClip(kind: .media, sourceId: source.id, name: clip.name, start: at, duration: length, sourceIn: sourceIn)
            sound.linkId = link
            let audioTrackId = doc.tracks[audioIndex].id
            put(&doc, sound, on: audioIndex)
            audioClip = sound
            result["audioClipId"] = .string(sound.id)
            result["audioTrackId"] = .string(audioTrackId)
        }
        let finalIndex = doc.trackIndex(trackId)!
        put(&doc, clip, on: finalIndex)
        doc.pruneAllTransitions()
        result["clipId"] = .string(clip.id)
        result["trackId"] = .string(trackId)
        result["start"] = sec(clip.start)
        result["end"] = sec(clip.end)
        if let handles = doc.handles(for: clip) { result["handles"] = ["head": sec(handles.head), "tail": sec(handles.tail)] }
        _ = audioClip
        return .object(result)
    }

    static func applyTitle(_ args: EditArguments, to title: inout EditTitle, transform: inout EditTransform) {
        if let value = args.string("text") { title.text = value.replacingOccurrences(of: "\\n", with: "\n") }
        if let value = args.double("fontSize") { title.fontSize = value }
        if let value = args.string("fontName") { title.fontName = value }
        if let value = args.bool("bold") { title.bold = value }
        if let value = args.bool("italic") { title.italic = value }
        if let value = args.string("color") { title.color = value }
        if let value = args.string("alignment") { title.alignment = value }
        if let value = args.double("tracking") { title.tracking = value }
        if let value = args.double("lineSpacing") { title.lineSpacing = value }
        if let value = args.double("maxWidth") { title.maxWidth = value }
        if let value = args.bool("uppercase") { title.uppercase = value }
        if let value = args.string("strokeColor") { title.strokeColor = value }
        if let value = args.double("strokeWidth") { title.strokeWidth = value }
        if let value = args.double("shadowOpacity") { title.shadowOpacity = value }
        if let value = args.string("backgroundColor") { title.backgroundColor = value }
        if let value = args.double("backgroundPadding") { title.backgroundPadding = value }
        if let value = args.double("x") { transform.x = value }
        if let value = args.double("y") { transform.y = value }
    }

    static func addGenerated(_ doc: inout EditDocument, _ args: EditArguments, kind: EditClipKind, name: String? = nil) throws -> EditValue {
        let defaults: [EditClipKind: Double] = [.title: 4, .solid: 2]
        guard let seconds = args.double("duration") ?? defaults[kind] else {
            throw EditError.invalid("\(args.tool): \"duration\" is required, in seconds.")
        }
        let length = max(doc.frame, doc.ticks(seconds))
        var trackIndex: Int
        var at: EditTicks
        if args.has("trackId") {
            trackIndex = try targetTrack(doc, args, kind: .video)
            try doc.requireUnlocked(trackIndex)
            at = args.double("at").map { doc.ticks($0) } ?? doc.tracks[trackIndex].end
            guard doc.isFree(track: trackIndex, from: at, to: at + length) else {
                throw EditError.conflict("\(args.tool): track \(doc.tracks[trackIndex].name) already has a clip between \(EditFormat.seconds(at)) s and \(EditFormat.seconds(at + length)) s. Choose another track or time, or omit trackId to use a free track.")
            }
        } else {
            at = args.double("at").map { doc.ticks($0) } ?? 0
            trackIndex = overlayTrack(&doc, from: at, to: at + length)
        }
        var clip = EditClip(kind: kind, name: name ?? "", start: at, duration: length)
        switch kind {
        case .title:
            var title = EditTitle(text: try args.requireString("text"))
            applyTitle(args, to: &title, transform: &clip.transform)
            clip.title = title
            if clip.name.isEmpty { clip.name = String(title.text.split(separator: "\n").first ?? "Title").prefix(40).description }
        case .solid:
            clip.color = args.string("color") ?? "#000000"
            clip.name = "Colour \(clip.color)"
        case .adjustment:
            clip.name = "Adjustment"
        case .media:
            break
        }
        let trackId = doc.tracks[trackIndex].id
        put(&doc, clip, on: trackIndex)
        return ["ok": true, "clipId": .string(clip.id), "trackId": .string(trackId), "start": sec(clip.start), "end": sec(clip.end)]
    }

    static func titleUpdate(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        guard var title = clip.title else {
            throw EditError.invalid("title_update: clip \(clip.id) is not a title.")
        }
        applyTitle(args, to: &title, transform: &clip.transform)
        clip.title = title
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "clipId": .string(clip.id)]
    }

    static func clipSplit(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let at = doc.ticks(try args.requireDouble("at"))
        var targets: [String]
        if let clipId = args.string("clipId") {
            _ = try doc.requireClip(clipId)
            targets = doc.linkedClipIds(clipId)
        } else {
            let onlyTrack = try args.string("trackId").map { try doc.requireTrack($0) }
            targets = doc.tracks.enumerated().filter { index, track in
                !track.locked && (onlyTrack == nil || onlyTrack == index)
            }.compactMap { $0.element.clip(at: at)?.id }
        }
        var pairs: [EditValue] = []
        var newLinks: [String: String] = [:]
        for id in targets {
            guard let place = doc.locate(clip: id) else { continue }
            try doc.requireUnlocked(place.track)
            let link = doc.tracks[place.track].clips[place.clip].linkId
            guard let rightId = doc.split(track: place.track, clip: place.clip, at: at) else { continue }
            if let link {
                let fresh = newLinks[link] ?? EditID.make("link")
                newLinks[link] = fresh
                if let right = doc.locate(clip: rightId) { doc.tracks[right.track].clips[right.clip].linkId = fresh }
            }
            pairs.append(["left": .string(id), "right": .string(rightId), "track": .string(doc.tracks[place.track].id)])
        }
        guard !pairs.isEmpty else {
            throw EditError.invalid("clip_split: no clip is under \(EditFormat.seconds(at)) s (a cut must fall strictly inside a clip).")
        }
        return ["ok": true, "at": sec(at), "cuts": .array(pairs)]
    }

    static func clipDelete(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        var ids = Set(args.strings("clipIds") + args.strings("clipId"))
        guard !ids.isEmpty else { throw EditError.invalid("clip_delete: \"clipIds\" must list at least one clip id.") }
        for id in ids { _ = try doc.requireClip(id) }
        if !(args.bool("keepLinked") ?? false) {
            for id in ids { ids.formUnion(doc.linkedClipIds(id)) }
        }
        var ranges: [(EditTicks, EditTicks)] = []
        for id in ids {
            guard let place = doc.locate(clip: id) else { continue }
            try doc.requireUnlocked(place.track)
            let clip = doc.tracks[place.track].clips.remove(at: place.clip)
            ranges.append((clip.start, clip.end))
        }
        doc.pruneAllTransitions()
        var skipped: [String] = []
        if args.bool("ripple") ?? false {
            // Merge the removed spans, then close them from the end backwards.
            var merged: [(EditTicks, EditTicks)] = []
            for range in ranges.sorted(by: { $0.0 < $1.0 }) {
                if let last = merged.last, range.0 <= last.1 { merged[merged.count - 1].1 = max(last.1, range.1) }
                else { merged.append(range) }
            }
            for range in merged.reversed() { skipped += doc.closeGap(from: range.0, to: range.1) }
        }
        var out: [String: EditValue] = ["ok": true, "removed": .array(ids.sorted().map { .string($0) }), "duration": sec(doc.duration)]
        if !skipped.isEmpty {
            out["notRippled"] = .array(Array(Set(skipped)).sorted().map { .string($0) })
            out["note"] = "Some tracks have clips across the removed range and were left in place; check sync with timeline_check."
        }
        return .object(out)
    }

    static func rangeDelete(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let from = doc.ticks(try args.requireDouble("from")), to = doc.ticks(try args.requireDouble("to"))
        guard to > from else { throw EditError.invalid("range_delete: \"to\" must be after \"from\".") }
        let only = args.strings("trackIds")
        for id in only { _ = try doc.requireTrack(id) }
        var removed = 0
        for index in doc.tracks.indices where !doc.tracks[index].locked && (only.isEmpty || only.contains(doc.tracks[index].id)) {
            removed += doc.clearRange(track: index, from: from, to: to).count
        }
        var skipped: [String] = []
        if args.bool("ripple") ?? true {
            skipped = doc.closeGap(from: from, to: to, tracks: only.isEmpty ? nil : Set(only))
        }
        var out: [String: EditValue] = ["ok": true, "removedClips": .number(Double(removed)), "duration": sec(doc.duration)]
        if !skipped.isEmpty { out["notRippled"] = .array(skipped.map { .string($0) }) }
        return .object(out)
    }

    static func clipMove(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let clipId = try args.requireString("clipId")
        let place = try doc.requireClip(clipId)
        let original = doc.tracks[place.track].clips[place.clip]
        let newStart = args.double("to").map { doc.ticks($0) } ?? original.start
        let delta = newStart - original.start
        let overwrite = args.bool("overwrite") ?? false
        var destinationTrackId = doc.tracks[place.track].id
        if let trackId = args.string("trackId") {
            let index = try doc.requireTrack(trackId)
            guard doc.tracks[index].kind == doc.tracks[place.track].kind else {
                throw EditError.invalid("clip_move: a \(doc.tracks[place.track].kind.rawValue) clip cannot move to a \(doc.tracks[index].kind.rawValue) track.")
            }
            destinationTrackId = trackId
        }
        let group = doc.linkedClipIds(clipId)
        // Lift the whole group out, then set each member down.
        var lifted: [(clip: EditClip, trackId: String)] = []
        for id in group {
            guard let memberPlace = doc.locate(clip: id) else { continue }
            try doc.requireUnlocked(memberPlace.track)
            let trackId = id == clipId ? destinationTrackId : doc.tracks[memberPlace.track].id
            lifted.append((doc.tracks[memberPlace.track].clips.remove(at: memberPlace.clip), trackId))
        }
        for var member in lifted {
            member.clip.start += delta
            guard member.clip.start >= 0 else {
                throw EditError.invalid("clip_move: that would put \(member.clip.name) before the start of the timeline.")
            }
            let index = doc.trackIndex(member.trackId)!
            try doc.requireUnlocked(index)
            if !doc.isFree(track: index, from: member.clip.start, to: member.clip.end) {
                guard overwrite else {
                    throw EditError.conflict("clip_move: track \(doc.tracks[index].name) already has a clip between \(EditFormat.seconds(member.clip.start)) s and \(EditFormat.seconds(member.clip.end)) s. Pass overwrite true to replace it, or pick a free time or track.")
                }
                doc.clearRange(track: index, from: member.clip.start, to: member.clip.end)
            }
            put(&doc, member.clip, on: index)
        }
        doc.pruneAllTransitions()
        return ["ok": true, "clipId": .string(clipId), "start": sec(newStart), "end": sec(newStart + original.duration), "trackId": .string(destinationTrackId)]
    }

    static func clipDuplicate(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var copy = doc.tracks[place.track].clips[place.clip]
        copy.id = EditID.make("clip")
        copy.linkId = nil
        copy.effects = copy.effects.map { effect in
            var fresh = effect
            fresh.id = EditID.make("fx")
            // Re-point keyframes at the copied effect.
            for (path, frames) in copy.keyframes where path.hasPrefix("effect.\(effect.id).") {
                copy.keyframes["effect.\(fresh.id)." + path.dropFirst("effect.\(effect.id).".count)] = frames
                copy.keyframes[path] = nil
            }
            return fresh
        }
        copy.start = args.double("at").map { doc.ticks($0) } ?? copy.end
        var index = place.track
        if let trackId = args.string("trackId") {
            index = try doc.requireTrack(trackId)
            guard doc.tracks[index].kind == doc.tracks[place.track].kind else {
                throw EditError.invalid("clip_duplicate: the copy must go on a \(doc.tracks[place.track].kind.rawValue) track.")
            }
        }
        try doc.requireUnlocked(index)
        if !doc.isFree(track: index, from: copy.start, to: copy.end) {
            guard args.bool("overwrite") ?? false else {
                throw EditError.conflict("clip_duplicate: track \(doc.tracks[index].name) is occupied between \(EditFormat.seconds(copy.start)) s and \(EditFormat.seconds(copy.end)) s. Pass overwrite true, or pick a free time or track.")
            }
            doc.clearRange(track: index, from: copy.start, to: copy.end)
        }
        let trackId = doc.tracks[index].id
        put(&doc, copy, on: index)
        return ["ok": true, "clipId": .string(copy.id), "trackId": .string(trackId), "start": sec(copy.start), "end": sec(copy.end)]
    }

    static func clipLink(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let ids = args.strings("clipIds")
        guard !ids.isEmpty else { throw EditError.invalid("clip_link: \"clipIds\" must list the clips.") }
        let linked = args.bool("linked") ?? true
        if linked, ids.count < 2 { throw EditError.invalid("clip_link: linking needs at least two clips.") }
        let link = linked ? EditID.make("link") : nil
        for id in ids {
            let place = try doc.requireClip(id)
            doc.tracks[place.track].clips[place.clip].linkId = link
        }
        return ["ok": true, "link": link.map { .string($0) } ?? .null]
    }

    // MARK: - Trim and time

    static func clipTrim(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let clipId = try args.requireString("clipId")
        let edge = try args.requireString("edge")
        guard edge == "start" || edge == "end" else { throw EditError.invalid("clip_trim: edge must be \"start\" or \"end\".") }
        let mode = args.string("mode") ?? "normal"
        guard ["normal", "ripple", "roll"].contains(mode) else { throw EditError.invalid("clip_trim: mode must be normal, ripple or roll.") }
        let place = try doc.requireClip(clipId)
        let reference = doc.tracks[place.track].clips[place.clip]
        var delta: EditTicks
        if let to = args.double("to") {
            delta = doc.ticks(to) - (edge == "start" ? reference.start : reference.end)
        } else if let amount = args.double("delta") {
            delta = doc.ticks(amount)
        } else {
            throw EditError.invalid("clip_trim: give \"delta\" (seconds to move the edge) or \"to\" (a timeline time).")
        }
        guard delta != 0 else { return ["ok": true, "clipId": .string(clipId), "note": "The edge is already there."] }

        var rippleFrom: EditTicks?
        var rippleBy: EditTicks = 0
        var touchedTracks: Set<String> = []
        for id in doc.linkedClipIds(clipId) {
            guard let memberPlace = doc.locate(clip: id) else { continue }
            try doc.requireUnlocked(memberPlace.track)
            let trackIndex = memberPlace.track
            var clip = doc.tracks[trackIndex].clips[memberPlace.clip]
            touchedTracks.insert(doc.tracks[trackIndex].id)
            let previous = memberPlace.clip > 0 ? doc.tracks[trackIndex].clips[memberPlace.clip - 1] : nil
            let next = memberPlace.clip + 1 < doc.tracks[trackIndex].clips.count ? doc.tracks[trackIndex].clips[memberPlace.clip + 1] : nil
            let limit = doc.sourceLimit(for: clip)
            let speed = max(0.0001, clip.speed)

            switch (edge, mode) {
            case ("end", "normal"), ("end", "ripple"):
                var newEnd = clip.end + delta
                if let limit { newEnd = min(newEnd, clip.start + EditTicks(Double(limit - clip.sourceIn) / speed)) }
                if mode == "normal", let next { newEnd = min(newEnd, next.start) }
                newEnd = max(clip.start + doc.frame, doc.settings.frameRate.snap(newEnd))
                let applied = newEnd - clip.end
                clip.duration = newEnd - clip.start
                clip.fadeOut = min(clip.fadeOut, clip.duration)
                doc.tracks[trackIndex].clips[memberPlace.clip] = clip
                if mode == "ripple", id == clipId { rippleFrom = reference.end; rippleBy = applied }
            case ("start", "normal"):
                var newStart = clip.start + delta
                if limit != nil || clip.kind == .media { newStart = max(newStart, clip.start - EditTicks(Double(clip.sourceIn) / speed)) }
                if let previous { newStart = max(newStart, previous.end) }
                newStart = min(clip.end - doc.frame, max(0, doc.settings.frameRate.snap(newStart)))
                EditDocument.retimeStart(&clip, to: newStart)
                doc.tracks[trackIndex].clips[memberPlace.clip] = clip
            case ("start", "ripple"):
                // The clip keeps its place; its first frames go (or return) and later clips follow.
                var change = delta
                if clip.kind == .media { change = max(change, -EditTicks(Double(clip.sourceIn) / speed)) }
                change = min(change, clip.duration - doc.frame)
                let oldStart = clip.start
                EditDocument.retimeStart(&clip, to: clip.start + change)
                clip.start = oldStart
                doc.tracks[trackIndex].clips[memberPlace.clip] = clip
                if id == clipId { rippleFrom = reference.end; rippleBy = -change }
            case ("end", "roll"):
                guard var neighbour = next, neighbour.start == clip.end else {
                    throw EditError.conflict("clip_trim: a roll needs a clip touching the \(edge) of \(clip.name). Use mode normal or ripple here.")
                }
                var change = delta
                if let limit { change = min(change, EditTicks(Double(limit - clip.sourceOut) / speed)) }
                change = min(change, neighbour.duration - doc.frame)
                change = max(change, -(clip.duration - doc.frame))
                if neighbour.kind == .media { change = max(change, -EditTicks(Double(neighbour.sourceIn) / max(0.0001, neighbour.speed))) }
                clip.duration += change
                EditDocument.retimeStart(&neighbour, to: neighbour.start + change)
                doc.tracks[trackIndex].clips[memberPlace.clip] = clip
                doc.tracks[trackIndex].clips[memberPlace.clip + 1] = neighbour
            case ("start", "roll"):
                guard var neighbour = previous, neighbour.end == clip.start else {
                    throw EditError.conflict("clip_trim: a roll needs a clip touching the \(edge) of \(clip.name). Use mode normal or ripple here.")
                }
                var change = delta
                if clip.kind == .media { change = max(change, -EditTicks(Double(clip.sourceIn) / speed)) }
                change = min(change, clip.duration - doc.frame)
                change = max(change, -(neighbour.duration - doc.frame))
                if let neighbourLimit = doc.sourceLimit(for: neighbour) {
                    change = min(change, EditTicks(Double(neighbourLimit - neighbour.sourceOut) / max(0.0001, neighbour.speed)))
                }
                neighbour.duration += change
                EditDocument.retimeStart(&clip, to: clip.start + change)
                doc.tracks[trackIndex].clips[memberPlace.clip - 1] = neighbour
                doc.tracks[trackIndex].clips[memberPlace.clip] = clip
            default:
                break
            }
        }
        var skipped: [String] = []
        if let rippleFrom, rippleBy != 0 {
            let group = Set(doc.linkedClipIds(clipId))
            for index in doc.tracks.indices where !doc.tracks[index].locked {
                let isOwn = touchedTracks.contains(doc.tracks[index].id)
                if rippleBy < 0, !isOwn, !doc.isFree(track: index, from: rippleFrom + rippleBy, to: rippleFrom) {
                    if doc.tracks[index].clips.contains(where: { $0.start >= rippleFrom }) { skipped.append(doc.tracks[index].name) }
                    continue
                }
                if rippleBy > 0, !isOwn, let straddler = doc.tracks[index].clips.firstIndex(where: { $0.start < rippleFrom && $0.end > rippleFrom }) {
                    doc.split(track: index, clip: straddler, at: rippleFrom)
                }
                doc.shift(track: index, from: rippleFrom, by: rippleBy, except: group)
            }
        }
        doc.pruneAllTransitions()
        let updated = doc.clip(clipId) ?? reference
        var out: [String: EditValue] = ["ok": true, "clipId": .string(clipId), "start": sec(updated.start), "end": sec(updated.end),
                                        "duration": sec(updated.duration), "timelineDuration": sec(doc.duration)]
        if let handles = doc.handles(for: updated) { out["handles"] = ["head": sec(handles.head), "tail": sec(handles.tail)] }
        let moved = edge == "start" && mode != "ripple" ? updated.start - reference.start : updated.end - reference.end
        let asked = delta
        if mode != "ripple", moved != asked || (mode == "ripple" && false) {
            out["note"] = .string("Asked to move the edge \(EditFormat.seconds(asked)) s; it moved \(EditFormat.seconds(moved)) s because the source or a neighbouring clip stopped it.")
        }
        if !skipped.isEmpty { out["notRippled"] = .array(skipped.map { .string($0) }) }
        return .object(out)
    }

    static func clipSlip(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let clipId = try args.requireString("clipId")
        let delta = EditClock.ticks(seconds: try args.requireDouble("delta"))
        _ = try doc.requireClip(clipId)
        var applied: EditTicks = 0
        for id in doc.linkedClipIds(clipId) {
            guard let place = doc.locate(clip: id) else { continue }
            try doc.requireUnlocked(place.track)
            var clip = doc.tracks[place.track].clips[place.clip]
            guard let limit = doc.sourceLimit(for: clip) else {
                if id == clipId { throw EditError.invalid("clip_slip: \(clip.name) is not a video or audio clip, so there is nothing to slip.") }
                continue
            }
            let newIn = min(max(0, clip.sourceIn + delta), max(0, limit - clip.sourceDuration))
            if id == clipId { applied = newIn - clip.sourceIn }
            clip.sourceIn = newIn
            doc.tracks[place.track].clips[place.clip] = clip
        }
        let clip = doc.clip(clipId)!
        var out: [String: EditValue] = ["ok": true, "clipId": .string(clipId), "sourceIn": sec(clip.sourceIn), "sourceOut": sec(clip.sourceOut), "slipped": sec(applied)]
        if let handles = doc.handles(for: clip) { out["handles"] = ["head": sec(handles.head), "tail": sec(handles.tail)] }
        return .object(out)
    }

    static func clipSlide(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let clipId = try args.requireString("clipId")
        let place = try doc.requireClip(clipId)
        try doc.requireUnlocked(place.track)
        var delta = doc.ticks(try args.requireDouble("delta"))
        let clips = doc.tracks[place.track].clips
        var clip = clips[place.clip]
        var previous = place.clip > 0 && clips[place.clip - 1].end == clip.start ? clips[place.clip - 1] : nil
        var next = place.clip + 1 < clips.count && clips[place.clip + 1].start == clip.end ? clips[place.clip + 1] : nil
        // How far each neighbour can give or take.
        if delta < 0 {
            if let previous { delta = max(delta, -(previous.duration - doc.frame)) }
            else { delta = max(delta, -(clip.start - (place.clip > 0 ? clips[place.clip - 1].end : 0))) }
            if let next, next.kind == .media { delta = max(delta, -EditTicks(Double(next.sourceIn) / max(0.0001, next.speed))) }
        } else {
            if let next { delta = min(delta, next.duration - doc.frame) }
            else if place.clip + 1 < clips.count { delta = min(delta, clips[place.clip + 1].start - clip.end) }
            if let previous, let limit = doc.sourceLimit(for: previous) {
                delta = min(delta, EditTicks(Double(limit - previous.sourceOut) / max(0.0001, previous.speed)))
            }
        }
        clip.start += delta
        if previous != nil { previous!.duration += delta; doc.tracks[place.track].clips[place.clip - 1] = previous! }
        if next != nil { EditDocument.retimeStart(&next!, to: next!.start + delta); doc.tracks[place.track].clips[place.clip + 1] = next! }
        doc.tracks[place.track].clips[place.clip] = clip
        // Linked sound follows as a plain move when it has room.
        for id in doc.linkedClipIds(clipId) where id != clipId {
            guard let other = doc.locate(clip: id) else { continue }
            let member = doc.tracks[other.track].clips[other.clip]
            if doc.isFree(track: other.track, from: member.start + delta, to: member.end + delta, ignoring: [id]) {
                doc.tracks[other.track].clips[other.clip].start += delta
                doc.sortClips(other.track)
            }
        }
        doc.pruneAllTransitions()
        return ["ok": true, "clipId": .string(clipId), "start": sec(clip.start), "end": sec(clip.end), "slid": sec(delta)]
    }

    static func clipSetSpeed(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let clipId = try args.requireString("clipId")
        let speed = try args.requireDouble("speed")
        guard speed >= 0.05, speed <= 20 else { throw EditError.invalid("clip_set_speed: speed must be between 0.05 and 20.") }
        _ = try doc.requireClip(clipId)
        let ripple = args.bool("ripple") ?? true
        var out: [String: EditValue] = ["ok": true, "clipId": .string(clipId), "speed": .number(speed)]
        for id in doc.linkedClipIds(clipId) {
            guard let place = doc.locate(clip: id) else { continue }
            try doc.requireUnlocked(place.track)
            var clip = doc.tracks[place.track].clips[place.clip]
            guard doc.sourceLimit(for: clip) != nil else {
                if id == clipId { throw EditError.invalid("clip_set_speed: \(clip.name) has no running time to speed up. Use clip_freeze_frame to set its length.") }
                continue
            }
            let sourceSpan = clip.sourceDuration
            let oldEnd = clip.end
            var newDuration = max(doc.frame, doc.settings.frameRate.snap(EditTicks(Double(sourceSpan) / speed)))
            if !ripple, place.clip + 1 < doc.tracks[place.track].clips.count {
                newDuration = min(newDuration, doc.tracks[place.track].clips[place.clip + 1].start - clip.start)
            }
            // Time-scale keyframes with the clip.
            let ratio = Double(newDuration) / Double(max(1, clip.duration))
            for key in clip.keyframes.keys {
                clip.keyframes[key] = clip.keyframes[key]?.map {
                    EditKeyframe(time: EditTicks(Double($0.time) * ratio), value: $0.value, interpolation: $0.interpolation, bezier: $0.bezier)
                }
            }
            clip.duration = newDuration
            clip.speed = Double(sourceSpan) / Double(newDuration)
            doc.tracks[place.track].clips[place.clip] = clip
            if ripple { doc.shift(track: place.track, from: oldEnd, by: clip.end - oldEnd, except: [id]) }
            if id == clipId {
                out["start"] = sec(clip.start); out["end"] = sec(clip.end); out["duration"] = sec(clip.duration)
            }
        }
        doc.pruneAllTransitions()
        out["timelineDuration"] = sec(doc.duration)
        return .object(out)
    }

    static func clipSpeedRamp(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let clipId = try args.requireString("clipId")
        _ = try doc.requireClip(clipId)
        let raw = args.value("points")?.arrayValue ?? []
        var points: [(time: Double, speed: Double, interpolation: EditInterpolation)] = []
        for item in raw {
            guard let time = item["time"]?.doubleValue, let speed = item["speed"]?.doubleValue else {
                throw EditError.invalid("clip_speed_ramp: every point needs \"time\" (seconds from the clip's start) and \"speed\" (1 = normal).")
            }
            guard speed >= 0.05, speed <= 20 else { throw EditError.invalid("clip_speed_ramp: each speed must be between 0.05 and 20.") }
            let interpolation = item["interpolation"]?.stringValue.flatMap(EditInterpolation.init(rawValue:)) ?? .easeInOut
            points.append((max(0, time), speed, interpolation))
        }
        guard raw.isEmpty || points.count >= 2 else {
            throw EditError.invalid("clip_speed_ramp: give at least two points, or an empty list to remove the ramp.")
        }
        points.sort { $0.time < $1.time }
        var out: [String: EditValue] = ["ok": true, "clipId": .string(clipId)]
        for id in doc.linkedClipIds(clipId) {
            guard let place = doc.locate(clip: id) else { continue }
            try doc.requireUnlocked(place.track)
            var clip = doc.tracks[place.track].clips[place.clip]
            guard let limit = doc.sourceLimit(for: clip) else {
                if id == clipId { throw EditError.invalid("clip_speed_ramp: \(clip.name) has no running time to ramp.") }
                continue
            }
            if points.isEmpty {
                clip.keyframes["speed"] = nil
            } else {
                var trial = clip
                trial.keyframes["speed"] = points.map {
                    EditKeyframe(time: min(clip.duration, EditClock.ticks(seconds: $0.time)), value: $0.speed, interpolation: $0.interpolation)
                }
                // With absolute speeds the average is the mean of the curve.
                trial.speed = 1
                let step = EditClock.timescale / 60
                var area = 0.0, time: EditTicks = 0
                while time < trial.duration {
                    let next = min(trial.duration, time + step)
                    let a = EditCurve.value(of: trial.speedCurve, at: time) ?? 1, b = EditCurve.value(of: trial.speedCurve, at: next) ?? 1
                    area += (a + b) / 2 * Double(next - time)
                    time = next
                }
                trial.speed = max(0.0001, area / Double(max(1, trial.duration)))
                if trial.sourceOut > limit {
                    let have = EditClock.seconds(limit - trial.sourceIn), need = EditClock.seconds(trial.sourceDuration)
                    throw EditError.invalid(String(format: "clip_speed_ramp: this ramp plays %.2f s of %@ but only %.2f s is left after its in point. Use lower speeds, shorten the clip, or slip it earlier with clip_slip.", need, clip.name, have))
                }
                clip = trial
            }
            doc.tracks[place.track].clips[place.clip] = clip
            if id == clipId {
                out["averageSpeed"] = .number((clip.speed * 1000).rounded() / 1000)
                out["sourceIn"] = sec(clip.sourceIn); out["sourceOut"] = sec(clip.sourceOut)
                out["ramped"] = .bool(clip.isRamped)
            }
        }
        return .object(out)
    }

    static func clipReverse(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let clipId = try args.requireString("clipId")
        _ = try doc.requireClip(clipId)
        var result = false
        for id in doc.linkedClipIds(clipId) {
            guard let place = doc.locate(clip: id) else { continue }
            try doc.requireUnlocked(place.track)
            var clip = doc.tracks[place.track].clips[place.clip]
            guard let limit = doc.sourceLimit(for: clip) else {
                if id == clipId { throw EditError.invalid("clip_reverse: \(clip.name) is not running footage or sound, so there is nothing to play backwards.") }
                continue
            }
            let wanted = args.bool("reversed") ?? !clip.isReversed
            if wanted != clip.isReversed {
                // The same stretch of source, read from the other end.
                clip.sourceIn = max(0, limit - clip.sourceOut)
                clip.reversed = wanted ? true : nil
                if clip.isRamped {
                    clip.keyframes["speed"] = clip.speedCurve.reversed().map {
                        EditKeyframe(time: clip.duration - $0.time, value: $0.value, interpolation: $0.interpolation, bezier: $0.bezier)
                    }
                }
            }
            doc.tracks[place.track].clips[place.clip] = clip
            if id == clipId { result = clip.isReversed }
        }
        return ["ok": true, "clipId": .string(clipId), "reversed": .bool(result)]
    }

    static func clipStabilizeAdjust(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        try doc.requireUnlocked(place.track)
        var clip = doc.tracks[place.track].clips[place.clip]
        if args.bool("remove") == true {
            clip.stabilization = nil
        } else {
            // clip_stabilize passes the analysis it has just made.
            if let analysisId = args.string("analysisId") { clip.stabilization = EditStabilization(analysisId: analysisId) }
            guard var steady = clip.stabilization else {
                throw EditError.invalid("clip_stabilize_adjust: \(clip.name) has not been analysed. Call clip_stabilize first.")
            }
            if let value = args.double("strength") { steady.strength = min(1, max(0, value)) }
            if let value = args.double("smoothing") { steady.smoothing = min(5, max(0.1, value)) }
            if let value = args.double("zoom") { steady.zoom = min(2, max(0, value)) }
            clip.stabilization = steady
        }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "clipId": .string(clip.id), "stabilized": .bool(clip.stabilization != nil)]
    }

    static func clipHoldLength(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        try doc.requireUnlocked(place.track)
        var clip = doc.tracks[place.track].clips[place.clip]
        guard doc.sourceLimit(for: clip) == nil else {
            throw EditError.invalid("clip_freeze_frame: \(clip.name) is running footage; change its length with clip_trim or clip_set_speed.")
        }
        let oldEnd = clip.end
        clip.duration = max(doc.frame, doc.ticks(try args.requireDouble("duration")))
        if args.bool("ripple") ?? true {
            doc.tracks[place.track].clips[place.clip] = clip
            doc.shift(track: place.track, from: oldEnd, by: clip.end - oldEnd, except: [clip.id])
        } else {
            if place.clip + 1 < doc.tracks[place.track].clips.count {
                clip.duration = min(clip.duration, doc.tracks[place.track].clips[place.clip + 1].start - clip.start)
            }
            doc.tracks[place.track].clips[place.clip] = clip
        }
        doc.pruneAllTransitions()
        return ["ok": true, "clipId": .string(clip.id), "start": sec(clip.start), "end": sec(clip.end)]
    }

    // MARK: - Framing and motion

    static func transform(_ doc: inout EditDocument, _ args: EditArguments, tool: String) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        switch tool {
        case "transform_resize":
            guard args.has("scale") || args.has("scaleX") || args.has("scaleY") else {
                throw EditError.invalid("transform_resize: give scale, scaleX or scaleY.")
            }
            if let value = args.double("scale") { clip.transform.scale = value }
            if let value = args.double("scaleX") { clip.transform.scaleX = value }
            if let value = args.double("scaleY") { clip.transform.scaleY = value }
        case "transform_position":
            guard args.has("x") || args.has("y") else { throw EditError.invalid("transform_position: give x, y or both.") }
            if let value = args.double("x") { clip.transform.x = value }
            if let value = args.double("y") { clip.transform.y = value }
        case "transform_rotate":
            clip.transform.rotation = try args.requireDouble("degrees")
            if let value = args.double("anchorX") { clip.transform.anchorX = value }
            if let value = args.double("anchorY") { clip.transform.anchorY = value }
        case "transform_crop":
            if let value = args.double("left") { clip.transform.cropLeft = min(0.95, max(0, value)) }
            if let value = args.double("top") { clip.transform.cropTop = min(0.95, max(0, value)) }
            if let value = args.double("right") { clip.transform.cropRight = min(0.95, max(0, value)) }
            if let value = args.double("bottom") { clip.transform.cropBottom = min(0.95, max(0, value)) }
            guard clip.transform.cropLeft + clip.transform.cropRight < 0.99, clip.transform.cropTop + clip.transform.cropBottom < 0.99 else {
                throw EditError.invalid("transform_crop: the crop would remove the whole picture.")
            }
        case "transform_flip":
            if let value = args.bool("horizontal") { clip.transform.flipHorizontal = value }
            if let value = args.bool("vertical") { clip.transform.flipVertical = value }
        case "transform_fit":
            guard let mode = EditFitMode(rawValue: try args.requireString("mode")) else {
                throw EditError.invalid("transform_fit: mode must be fit, fill, stretch or none.")
            }
            clip.transform.fit = mode
        case "transform_reset":
            clip.transform = EditTransform()
            for key in clip.keyframes.keys where key.hasPrefix("transform.") { clip.keyframes[key] = nil }
        default: break
        }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "clipId": .string(clip.id)]
    }

    static func setRamp(_ clip: inout EditClip, _ path: String, from: Double, to: Double, start: EditTicks, end: EditTicks, ease: EditInterpolation) {
        clip.keyframes[path] = [EditKeyframe(time: start, value: from, interpolation: ease), EditKeyframe(time: end, value: to, interpolation: .linear)]
    }

    static func motion(_ doc: inout EditDocument, _ args: EditArguments, tool: String) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        let start = EditClock.ticks(seconds: max(0, args.double("start") ?? 0))
        let end = args.double("end").map { EditClock.ticks(seconds: $0) } ?? clip.duration
        guard end > start else { throw EditError.invalid("\(tool): \"end\" must be after \"start\" (both are seconds from the clip's start).") }
        let ease = EditInterpolation(rawValue: args.string("ease") ?? "easeInOut") ?? .easeInOut
        var animated: [String] = []
        func ramp(_ path: String, _ from: Double, _ to: Double) {
            setRamp(&clip, path, from: from, to: to, start: start, end: end, ease: ease)
            animated.append(path)
        }
        switch tool {
        case "motion_zoom":
            let from = args.double("from") ?? clip.transform.scale, to = try args.requireDouble("to")
            ramp("transform.scale", from, to)
            let focusX = args.double("focusX") ?? 0, focusY = args.double("focusY") ?? 0
            if focusX != 0 || focusY != 0 {
                // Hold the focus point still while the picture grows around it.
                ramp("transform.x", clip.transform.x, clip.transform.x + focusX * (from - to))
                ramp("transform.y", clip.transform.y, clip.transform.y + focusY * (from - to))
            }
        case "motion_pan": ramp("transform.x", try args.requireDouble("from"), try args.requireDouble("to"))
        case "motion_tilt": ramp("transform.y", try args.requireDouble("from"), try args.requireDouble("to"))
        case "motion_rotate": ramp("transform.rotation", args.double("from") ?? clip.transform.rotation, try args.requireDouble("to"))
        case "motion_ken_burns":
            ramp("transform.scale", args.double("fromScale") ?? 1, args.double("toScale") ?? 1.2)
            ramp("transform.x", args.double("fromX") ?? 0, args.double("toX") ?? 0)
            ramp("transform.y", args.double("fromY") ?? 0, args.double("toY") ?? 0)
        case "motion_shake":
            let amount = args.double("amount") ?? 0.006, frequency = max(0.5, args.double("frequency") ?? 6)
            var seed = UInt64(truncatingIfNeeded: (args.int("seed") ?? 1) &* 2_654_435_761 &+ 12345)
            func random() -> Double {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double((seed >> 33) % 20_001) / 10_000 - 1
            }
            let step = max(doc.frame, EditClock.ticks(seconds: 1 / frequency))
            var xs: [EditKeyframe] = [], ys: [EditKeyframe] = []
            var time: EditTicks = 0
            while time <= clip.duration {
                xs.append(EditKeyframe(time: time, value: clip.transform.x + random() * amount, interpolation: .easeInOut))
                ys.append(EditKeyframe(time: time, value: clip.transform.y + random() * amount, interpolation: .easeInOut))
                time += step
            }
            clip.keyframes["transform.x"] = xs
            clip.keyframes["transform.y"] = ys
            animated = ["transform.x", "transform.y"]
        default: break
        }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "clipId": .string(clip.id), "animated": .array(animated.map { .string($0) })]
    }

    static func keyframeSet(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        let path = try args.requireString("property")
        guard clip.baseValue(path) != nil else {
            let effects = clip.effects.map { "effect.\($0.id).<param>" }
            throw EditError.invalid("keyframe_set: \"\(path)\" is not an animatable property of this clip. Properties: \((EditClip.numericPaths + effects).joined(separator: ", ")).")
        }
        let time = EditClock.ticks(seconds: max(0, try args.requireDouble("time")))
        let interpolation = EditInterpolation(rawValue: args.string("interpolation") ?? "linear") ?? .linear
        let bezier = args.value("bezier")?.arrayValue?.compactMap(\.doubleValue)
        if interpolation == .bezier, bezier?.count != 4 {
            throw EditError.invalid("keyframe_set: bezier interpolation needs \"bezier\": [x1, y1, x2, y2].")
        }
        var frames = clip.keyframes[path] ?? []
        frames.removeAll { abs($0.time - time) < doc.frame / 2 }
        frames.append(EditKeyframe(time: time, value: try args.requireDouble("value"), interpolation: interpolation, bezier: bezier))
        frames.sort { $0.time < $1.time }
        clip.keyframes[path] = frames
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "clipId": .string(clip.id), "property": .string(path), "keyframeCount": .number(Double(frames.count))]
    }

    static func keyframeRemove(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        var removed = 0
        if let path = args.string("property") {
            if let seconds = args.double("time") {
                let time = EditClock.ticks(seconds: seconds)
                let before = clip.keyframes[path]?.count ?? 0
                clip.keyframes[path]?.removeAll { abs($0.time - time) < doc.frame / 2 }
                removed = before - (clip.keyframes[path]?.count ?? 0)
                if clip.keyframes[path]?.isEmpty == true { clip.keyframes[path] = nil }
            } else {
                removed = clip.keyframes[path]?.count ?? 0
                clip.keyframes[path] = nil
            }
        } else {
            removed = clip.keyframes.values.reduce(0) { $0 + $1.count }
            clip.keyframes = [:]
        }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "removed": .number(Double(removed))]
    }

    // MARK: - Compositing

    static func clipUpdate(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        if let value = args.string("name") { clip.name = value }
        if let value = args.bool("enabled") { clip.enabled = value }
        if let value = args.double("opacity") { clip.opacity = min(1, max(0, value)) }
        if let value = args.string("blendMode") {
            guard EditCatalog.blendModes.contains(value) else {
                throw EditError.invalid("clip_update: blendMode must be one of: \(EditCatalog.blendModes.joined(separator: ", ")).")
            }
            clip.blendMode = value
        }
        if let value = args.string("color") { clip.color = value }
        if let value = args.string("label") { clip.label = value }
        if let value = args.string("notes") { clip.notes = value }
        if let properties = args.value("properties")?.objectValue {
            for (path, value) in properties {
                guard let number = value.doubleValue, clip.setBaseValue(path, number) else {
                    throw EditError.invalid("clip_update: \"\(path)\" is not a numeric property of this clip. Properties: \(EditClip.numericPaths.joined(separator: ", ")).")
                }
            }
        }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "clipId": .string(clip.id)]
    }

    static func pictureInPicture(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        let size = args.double("size") ?? 0.3, margin = args.double("margin") ?? 0.04
        let offset = 0.5 - size / 2 - margin
        var transform = doc.tracks[place.track].clips[place.clip].transform
        transform.scale = size
        switch args.string("corner") ?? "bottomRight" {
        case "topLeft": transform.x = -offset; transform.y = -offset
        case "topRight": transform.x = offset; transform.y = -offset
        case "bottomLeft": transform.x = -offset; transform.y = offset
        case "center": transform.x = 0; transform.y = 0
        default: transform.x = offset; transform.y = offset
        }
        doc.tracks[place.track].clips[place.clip].transform = transform
        return ["ok": true, "clipId": .string(doc.tracks[place.track].clips[place.clip].id)]
    }

    static func splitScreen(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let ids = args.strings("clipIds")
        guard (2...4).contains(ids.count) else { throw EditError.invalid("comp_split_screen: give two to four clip ids.") }
        let layout = args.string("layout") ?? "sideBySide", gap = args.double("gap") ?? 0
        let count = Double(ids.count)
        for (index, id) in ids.enumerated() {
            let place = try doc.requireClip(id)
            var transform = EditTransform()
            transform.fit = .fill
            let slot = Double(index)
            switch layout {
            case "stacked":
                let crop = (1 - 1 / count) / 2 + gap / 2
                transform.cropTop = crop; transform.cropBottom = crop
                transform.y = (slot + 0.5) / count - 0.5
            case "grid":
                transform.scale = 0.5 - gap / 2
                transform.x = (index % 2 == 0 ? -0.25 : 0.25)
                transform.y = (index < 2 ? -0.25 : 0.25)
            default:
                let crop = (1 - 1 / count) / 2 + gap / 2
                transform.cropLeft = crop; transform.cropRight = crop
                transform.x = (slot + 0.5) / count - 0.5
            }
            doc.tracks[place.track].clips[place.clip].transform = transform
        }
        return ["ok": true, "layout": .string(layout)]
    }

    // MARK: - Effects and colour

    static func effectAdd(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        let type = try args.requireString("type")
        guard let spec = EditCatalog.effect(type) else {
            throw EditError.notFound("effect_add: there is no effect type \"\(type)\". Call tools_list with kind effect for the available types.")
        }
        if spec.kind == .preset {
            // A preset is a saved stack: add each of its effects.
            let effects = (EditCatalog.presetEffects[type] ?? []).map { EditEffect(type: $0.type, enabled: $0.enabled, params: $0.params) }
            guard !effects.isEmpty else { throw EditError.conflict("effect_add: the preset \"\(type)\" has no effects to add.") }
            doc.tracks[place.track].clips[place.clip].effects += effects
            return ["ok": true, "preset": .string(type),
                    "effects": .array(effects.map { ["effectId": .string($0.id), "type": .string($0.type)] })]
        }
        let given = args.value("params")?.objectValue ?? [:]
        try spec.validate(given)
        if let missing = spec.params.first(where: { $0.required && given[$0.name] == nil }) {
            throw EditError.invalid("effect_add: \(type) needs the parameter \"\(missing.name)\": \(missing.summary)")
        }
        let effect = EditEffect(type: type, params: spec.defaults.merging(given) { _, new in new })
        var effects = doc.tracks[place.track].clips[place.clip].effects
        let index = min(effects.count, max(0, args.int("index") ?? effects.count))
        effects.insert(effect, at: index)
        doc.tracks[place.track].clips[place.clip].effects = effects
        return ["ok": true, "effectId": .string(effect.id), "type": .string(type), "params": .object(effect.params)]
    }

    static func requireEffect(_ clip: EditClip, _ id: String, tool: String) throws -> Int {
        guard let index = clip.effects.firstIndex(where: { $0.id == id }) else {
            let known = clip.effects.map { "\($0.id) (\($0.type))" }.joined(separator: ", ")
            throw EditError.notFound("\(tool): clip \(clip.id) has no effect \"\(id)\". Its effects: \(known.isEmpty ? "none" : known).")
        }
        return index
    }

    static func effectUpdate(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        var index = try requireEffect(clip, try args.requireString("effectId"), tool: "effect_update")
        if let given = args.value("params")?.objectValue {
            if let spec = EditCatalog.effect(clip.effects[index].type) { try spec.validate(given) }
            clip.effects[index].params.merge(given) { _, new in new }
        }
        if let enabled = args.bool("enabled") { clip.effects[index].enabled = enabled }
        if let position = args.int("index") {
            let effect = clip.effects.remove(at: index)
            index = min(clip.effects.count, max(0, position))
            clip.effects.insert(effect, at: index)
        }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "effectId": .string(clip.effects[index].id), "params": .object(clip.effects[index].params)]
    }

    static func effectRemove(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        if let effectId = args.string("effectId") {
            let index = try requireEffect(clip, effectId, tool: "effect_remove")
            clip.effects.remove(at: index)
            for key in clip.keyframes.keys where key.hasPrefix("effect.\(effectId).") { clip.keyframes[key] = nil }
        } else {
            clip.effects = []
            for key in clip.keyframes.keys where key.hasPrefix("effect.") { clip.keyframes[key] = nil }
        }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "remaining": .number(Double(clip.effects.count))]
    }

    static func effectsCopy(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let fromPlace = try doc.requireClip(try args.requireString("fromClipId"))
        let from = doc.tracks[fromPlace.track].clips[fromPlace.clip]
        let targets = args.strings("toClipIds")
        guard !targets.isEmpty else { throw EditError.invalid("effects_copy: \"toClipIds\" must list the clips to copy onto.") }
        let replace = args.bool("replace") ?? true
        for id in targets {
            let place = try doc.requireClip(id)
            let copies = from.effects.map { EditEffect(type: $0.type, enabled: $0.enabled, params: $0.params) }
            if replace {
                for key in doc.tracks[place.track].clips[place.clip].keyframes.keys where key.hasPrefix("effect.") {
                    doc.tracks[place.track].clips[place.clip].keyframes[key] = nil
                }
                doc.tracks[place.track].clips[place.clip].effects = copies
            } else {
                doc.tracks[place.track].clips[place.clip].effects += copies
            }
            if args.bool("includeTransform") ?? false { doc.tracks[place.track].clips[place.clip].transform = from.transform }
        }
        return ["ok": true, "copied": .number(Double(from.effects.count)), "onto": .number(Double(targets.count))]
    }

    static func colorGrade(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        let spec = EditCatalog.effect("color.grade")!
        var given: [String: EditValue] = [:]
        for param in spec.params { if let value = args.value(param.name) { given[param.name] = value } }
        guard !given.isEmpty else {
            throw EditError.invalid("color_grade: give at least one of: \(spec.params.map(\.name).joined(separator: ", ")).")
        }
        try spec.validate(given)
        let effectId: String
        if let index = clip.effects.firstIndex(where: { $0.type == "color.grade" }) {
            clip.effects[index].params.merge(given) { _, new in new }
            clip.effects[index].enabled = true
            effectId = clip.effects[index].id
        } else {
            let effect = EditEffect(type: "color.grade", params: spec.defaults.merging(given) { _, new in new })
            clip.effects.insert(effect, at: 0)
            effectId = effect.id
        }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "clipId": .string(clip.id), "effectId": .string(effectId)]
    }

    // MARK: - Transitions

    static func transitionAdd(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        try doc.requireUnlocked(place.track)
        let track = doc.tracks[place.track]
        let clip = track.clips[place.clip]
        let edge = args.string("edge") ?? "end"
        guard edge == "start" || edge == "end" else { throw EditError.invalid("transition_add: edge must be \"start\" or \"end\".") }
        var type = args.string("type") ?? "dissolve"
        if track.kind == .audio { type = "crossfade" }
        guard let spec = EditCatalog.transition(type) else {
            throw EditError.notFound("transition_add: there is no transition type \"\(type)\". Call tools_list with kind transition for the available types.")
        }
        if track.kind == .video, type == "crossfade" {
            throw EditError.invalid("transition_add: crossfade is for audio clips; use dissolve on picture.")
        }
        let params = args.value("params")?.objectValue ?? [:]
        try spec.validate(params)

        var from: EditClip?, to: EditClip?
        if edge == "end" {
            from = clip
            if place.clip + 1 < track.clips.count, track.clips[place.clip + 1].start == clip.end { to = track.clips[place.clip + 1] }
        } else {
            to = clip
            if place.clip > 0, track.clips[place.clip - 1].end == clip.start { from = track.clips[place.clip - 1] }
        }
        let asked = max(doc.frame * 2, doc.ticks(args.double("duration") ?? 0.5))
        let longest = doc.maxTransitionDuration(from: from, to: to)
        guard longest >= doc.frame * 2 else {
            throw EditError.conflict("transition_add: there is no spare footage for a transition here. The outgoing clip needs unused source after its out point and the incoming clip needs unused source before its in point; trim the clips back first, or leave it as a cut.")
        }
        let duration = min(asked, longest)
        doc.tracks[place.track].transitions.removeAll { $0.fromClipId == from?.id && $0.toClipId == to?.id }
        let transition = EditTransition(type: type, fromClipId: from?.id, toClipId: to?.id, duration: duration,
                                        params: spec.defaults.merging(params) { _, new in new })
        doc.tracks[place.track].transitions.append(transition)
        var out: [String: EditValue] = ["ok": true, "transitionId": .string(transition.id), "type": .string(type), "duration": sec(duration),
                                        "between": .string(from != nil && to != nil ? "two clips" : (from != nil ? "fade out" : "fade in"))]
        if duration < asked {
            out["note"] = .string("Shortened from \(EditFormat.seconds(asked)) s to \(EditFormat.seconds(duration)) s: that is all the spare footage the clips have.")
        }
        return .object(out)
    }

    static func locateTransition(_ doc: EditDocument, _ id: String) throws -> (track: Int, index: Int) {
        for (trackIndex, track) in doc.tracks.enumerated() {
            if let index = track.transitions.firstIndex(where: { $0.id == id }) { return (trackIndex, index) }
        }
        throw EditError.notFound("No transition has the id \"\(id)\". Call timeline_get_state for the current ids.")
    }

    static func transitionUpdate(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try locateTransition(doc, try args.requireString("transitionId"))
        var transition = doc.tracks[place.track].transitions[place.index]
        if let type = args.string("type") {
            guard EditCatalog.transition(type) != nil else {
                throw EditError.notFound("transition_update: there is no transition type \"\(type)\".")
            }
            transition.type = type
        }
        if let params = args.value("params")?.objectValue { transition.params.merge(params) { _, new in new } }
        if let seconds = args.double("duration") {
            let track = doc.tracks[place.track]
            let from = transition.fromClipId.flatMap { id in track.clips.first { $0.id == id } }
            let to = transition.toClipId.flatMap { id in track.clips.first { $0.id == id } }
            transition.duration = min(max(doc.frame * 2, doc.ticks(seconds)), doc.maxTransitionDuration(from: from, to: to))
        }
        doc.tracks[place.track].transitions[place.index] = transition
        return ["ok": true, "transitionId": .string(transition.id), "type": .string(transition.type), "duration": sec(transition.duration)]
    }

    static func transitionRemove(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try locateTransition(doc, try args.requireString("transitionId"))
        doc.tracks[place.track].transitions.remove(at: place.index)
        return ["ok": true]
    }

    // MARK: - Sound

    static func audioSetGain(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        doc.tracks[place.track].clips[place.clip].gainDb = min(24, max(-96, try args.requireDouble("gainDb")))
        if let muted = args.bool("muted") { doc.tracks[place.track].clips[place.clip].muted = muted }
        return ["ok": true, "clipId": .string(doc.tracks[place.track].clips[place.clip].id)]
    }

    static func audioPan(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        try doc.requireUnlocked(place.track)
        let pan = min(1, max(-1, try args.requireDouble("pan")))
        doc.tracks[place.track].clips[place.clip].pan = pan
        doc.tracks[place.track].clips[place.clip].keyframes["pan"] = nil
        return ["ok": true, "clipId": .string(doc.tracks[place.track].clips[place.clip].id), "pan": .number(pan)]
    }

    static func audioFade(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let place = try doc.requireClip(try args.requireString("clipId"))
        var clip = doc.tracks[place.track].clips[place.clip]
        guard args.has("fadeIn") || args.has("fadeOut") else { throw EditError.invalid("audio_fade: give fadeIn, fadeOut or both, in seconds.") }
        if let value = args.double("fadeIn") { clip.fadeIn = min(clip.duration, EditClock.ticks(seconds: max(0, value))) }
        if let value = args.double("fadeOut") { clip.fadeOut = min(clip.duration, EditClock.ticks(seconds: max(0, value))) }
        doc.tracks[place.track].clips[place.clip] = clip
        return ["ok": true, "clipId": .string(clip.id), "fadeIn": sec(clip.fadeIn), "fadeOut": sec(clip.fadeOut)]
    }

    static func audioDuck(_ doc: inout EditDocument, _ args: EditArguments) throws -> EditValue {
        let musicIndex = try doc.requireTrack(try args.requireString("musicTrackId"))
        let voiceIndex = try doc.requireTrack(try args.requireString("voiceTrackId"))
        guard musicIndex != voiceIndex else { throw EditError.invalid("audio_duck: the music and voice tracks must be different.") }
        let amount = args.double("amountDb") ?? -12
        let attack = EditClock.ticks(seconds: args.double("attack") ?? 0.3)
        let release = EditClock.ticks(seconds: args.double("release") ?? 0.6)
        // Voice spans, merged when the music would not have time to come back up.
        var spans: [(EditTicks, EditTicks)] = []
        for clip in doc.tracks[voiceIndex].clips where clip.enabled && !clip.muted {
            if let last = spans.last, clip.start - last.1 <= attack + release { spans[spans.count - 1].1 = max(last.1, clip.end) }
            else { spans.append((clip.start, clip.end)) }
        }
        var ducked = 0
        for index in doc.tracks[musicIndex].clips.indices {
            var clip = doc.tracks[musicIndex].clips[index]
            var frames: [EditKeyframe] = []
            for (start, end) in spans where start < clip.end && end > clip.start {
                let down = max(0, start - attack - clip.start), low = max(0, start - clip.start)
                let hold = min(clip.duration, end - clip.start), up = min(clip.duration, end + release - clip.start)
                if frames.last.map({ $0.time < down }) ?? true { frames.append(EditKeyframe(time: down, value: clip.gainDb, interpolation: .easeInOut)) }
                frames.append(EditKeyframe(time: max(low, frames.last?.time ?? 0), value: clip.gainDb + amount))
                frames.append(EditKeyframe(time: hold, value: clip.gainDb + amount, interpolation: .easeInOut))
                if up > hold { frames.append(EditKeyframe(time: up, value: clip.gainDb)) }
            }
            if frames.isEmpty { clip.keyframes["gainDb"] = nil } else { clip.keyframes["gainDb"] = frames; ducked += 1 }
            doc.tracks[musicIndex].clips[index] = clip
        }
        return ["ok": true, "duckedClips": .number(Double(ducked)), "voiceSpans": .number(Double(spans.count)), "amountDb": .number(amount)]
    }
}
