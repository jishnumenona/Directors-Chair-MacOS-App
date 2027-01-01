// DirectorsChairCore/Editing/EditDocument+Editing.swift
//
// DC-0137 Editor: the small set of moves every edit tool is built from —
// find, split, clear a range, shift what follows, keep transitions honest.
// Tools in EditOperations compose these; nothing else touches clip arrays.

import Foundation

extension EditDocument {
    // MARK: Time helpers

    /// Seconds → ticks on the frame grid.
    public func ticks(_ seconds: Double) -> EditTicks {
        settings.frameRate.snap(EditClock.ticks(seconds: seconds))
    }

    public var frame: EditTicks { settings.frameRate.ticksPerFrame }

    // MARK: Lookup that explains itself

    public func requireClip(_ id: String) throws -> (track: Int, clip: Int) {
        guard let place = locate(clip: id) else {
            throw EditError.notFound("No clip has the id \"\(id)\". Call timeline_get_state for the current ids.")
        }
        return place
    }

    public func requireTrack(_ id: String) throws -> Int {
        guard let index = trackIndex(id) else {
            let known = tracks.map { "\($0.id) (\($0.name))" }.joined(separator: ", ")
            throw EditError.notFound("No track has the id \"\(id)\". Tracks: \(known).")
        }
        return index
    }

    public func requireUnlocked(_ trackIndex: Int) throws {
        if tracks[trackIndex].locked {
            throw EditError.conflict("Track \(tracks[trackIndex].name) is locked. Unlock it with track_update first.")
        }
    }

    public func requireSource(_ id: String) throws -> EditSource {
        guard let found = source(id) else {
            throw EditError.notFound("No source has the id \"\(id)\". Call sources_list for the available sources.")
        }
        return found
    }

    /// Ids of every clip linked to this one, itself included.
    public func linkedClipIds(_ id: String) -> [String] {
        guard let clip = clip(id), let link = clip.linkId else { return [id] }
        let ids = allClips.filter { $0.linkId == link }.map(\.id)
        return ids.isEmpty ? [id] : ids
    }

    /// The source's length for a media clip; nil when the clip can be any length.
    public func sourceLimit(for clip: EditClip) -> EditTicks? {
        guard clip.kind == .media, let source = source(clip.sourceId), !source.isTimeless, source.duration > 0 else {
            return nil
        }
        return source.duration
    }

    /// Spare source before the clip's in point and after its out point, in timeline time.
    public func handles(for clip: EditClip) -> (head: EditTicks, tail: EditTicks)? {
        guard let limit = sourceLimit(for: clip) else { return nil }
        let speed = max(0.0001, clip.speed)
        let head = EditTicks(Double(clip.sourceIn) / speed)
        let tail = EditTicks(Double(max(0, limit - clip.sourceOut)) / speed)
        return (max(0, head), max(0, tail))
    }

    public func isFree(track index: Int, from: EditTicks, to: EditTicks, ignoring ids: Set<String> = []) -> Bool {
        !tracks[index].clips.contains { !ids.contains($0.id) && $0.start < to && $0.end > from }
    }

    // MARK: Primitive mutations

    public mutating func sortClips(_ trackIndex: Int) {
        tracks[trackIndex].clips.sort { $0.start < $1.start }
    }

    /// Moves a clip's start edge to a new time, keeping its end where it is.
    static func retimeStart(_ clip: inout EditClip, to newStart: EditTicks) {
        let delta = newStart - clip.start
        if clip.kind == .media {
            clip.sourceIn += EditTicks((Double(delta) * clip.speed).rounded())
        }
        clip.duration -= delta
        clip.start = newStart
        clip.fadeIn = min(clip.fadeIn, max(0, clip.duration))
        for key in clip.keyframes.keys {
            clip.keyframes[key] = clip.keyframes[key]?.map {
                EditKeyframe(time: $0.time - delta, value: $0.value, interpolation: $0.interpolation, bezier: $0.bezier)
            }
        }
    }

    /// Cuts a clip in two at a timeline time. Returns the new right half's id,
    /// or nil when the time is not strictly inside the clip.
    @discardableResult
    public mutating func split(track trackIndex: Int, clip clipIndex: Int, at time: EditTicks) -> String? {
        var left = tracks[trackIndex].clips[clipIndex]
        guard time > left.start, time < left.end else { return nil }
        let ramped = left.isRamped && left.kind == .media
        let span = left.sourceDuration
        let consumed = ramped ? left.sourceOffset(at: time - left.start) : 0
        var right = left
        right.id = EditID.make("clip")
        EditDocument.retimeStart(&right, to: time)
        right.fadeIn = 0
        left.duration = time - left.start
        left.fadeOut = 0
        if ramped {
            // Each half keeps the stretch of source the ramp had given it.
            left.speed = max(0.0001, Double(consumed) / Double(max(1, left.duration)))
            right.sourceIn = left.sourceIn + consumed
            right.speed = max(0.0001, Double(span - consumed) / Double(max(1, right.duration)))
        }
        tracks[trackIndex].clips[clipIndex] = left
        tracks[trackIndex].clips.insert(right, at: clipIndex + 1)
        // A transition leaving the old clip now leaves its right half.
        for index in tracks[trackIndex].transitions.indices
        where tracks[trackIndex].transitions[index].fromClipId == left.id {
            tracks[trackIndex].transitions[index].fromClipId = right.id
        }
        return right.id
    }

    /// Empties [from, to) on a track: clips inside go, clips across an edge are cut back.
    @discardableResult
    public mutating func clearRange(track trackIndex: Int, from: EditTicks, to: EditTicks) -> [String] {
        guard to > from else { return [] }
        if let index = tracks[trackIndex].clips.firstIndex(where: { $0.start < from && $0.end > from }) {
            split(track: trackIndex, clip: index, at: from)
        }
        if let index = tracks[trackIndex].clips.firstIndex(where: { $0.start < to && $0.end > to }) {
            split(track: trackIndex, clip: index, at: to)
        }
        let removed = tracks[trackIndex].clips.filter { $0.start >= from && $0.end <= to }.map(\.id)
        tracks[trackIndex].clips.removeAll { removed.contains($0.id) }
        pruneTransitions(trackIndex)
        return removed
    }

    /// Moves every clip starting at or after `time` by `delta`.
    public mutating func shift(track trackIndex: Int, from time: EditTicks, by delta: EditTicks, except ids: Set<String> = []) {
        for index in tracks[trackIndex].clips.indices
        where tracks[trackIndex].clips[index].start >= time && !ids.contains(tracks[trackIndex].clips[index].id) {
            tracks[trackIndex].clips[index].start += delta
        }
    }

    /// Opens `length` of room at `time` on every unlocked track (an insert
    /// edit): clips across the point are cut, everything later moves down.
    public mutating func openGap(at time: EditTicks, length: EditTicks, tracks only: Set<String>? = nil) {
        for index in tracks.indices where !tracks[index].locked {
            if let only, !only.contains(tracks[index].id) { continue }
            if let clipIndex = tracks[index].clips.firstIndex(where: { $0.start < time && $0.end > time }) {
                split(track: index, clip: clipIndex, at: time)
            }
            shift(track: index, from: time, by: length)
        }
    }

    /// Closes [from, to) on unlocked tracks by pulling later clips earlier.
    /// A track with a clip still inside the range is left alone and named in
    /// the result, because closing it would put picture and sound out of step.
    public mutating func closeGap(from: EditTicks, to: EditTicks, tracks only: Set<String>? = nil) -> [String] {
        var skipped: [String] = []
        guard to > from else { return skipped }
        for index in tracks.indices where !tracks[index].locked {
            if let only, !only.contains(tracks[index].id) { continue }
            if isFree(track: index, from: from, to: to) {
                shift(track: index, from: to, by: -(to - from))
            } else if tracks[index].clips.contains(where: { $0.start >= to }) {
                skipped.append(tracks[index].name)
            }
            pruneTransitions(index)
        }
        return skipped
    }

    /// Drops transitions whose clips are gone or no longer touch.
    public mutating func pruneTransitions(_ trackIndex: Int) {
        let clips = tracks[trackIndex].clips
        tracks[trackIndex].transitions.removeAll { transition in
            let from = transition.fromClipId.flatMap { id in clips.first { $0.id == id } }
            let to = transition.toClipId.flatMap { id in clips.first { $0.id == id } }
            if transition.fromClipId != nil && from == nil { return true }
            if transition.toClipId != nil && to == nil { return true }
            if let from, let to { return from.end != to.start }
            return from == nil && to == nil
        }
    }

    public mutating func pruneAllTransitions() {
        for index in tracks.indices { pruneTransitions(index) }
    }

    /// The longest transition the footage allows on a cut or a clip edge.
    public func maxTransitionDuration(from: EditClip?, to: EditClip?) -> EditTicks {
        if let from, let to {
            var half = min(from.duration, to.duration) / 2
            if let handles = handles(for: from) { half = min(half, handles.tail) }
            if let handles = handles(for: to) { half = min(half, handles.head) }
            return settings.frameRate.snap(max(0, half) * 2)
        }
        return (from ?? to)?.duration ?? 0
    }

    /// The time window a transition occupies on the timeline.
    public func window(of transition: EditTransition, on track: EditTrack) -> (start: EditTicks, end: EditTicks)? {
        let from = transition.fromClipId.flatMap { id in track.clips.first { $0.id == id } }
        let to = transition.toClipId.flatMap { id in track.clips.first { $0.id == id } }
        if let from, to != nil {
            let half = transition.duration / 2
            return (from.end - half, from.end + (transition.duration - half))
        }
        if let from { return (from.end - transition.duration, from.end) }
        if let to { return (to.start, to.start + transition.duration) }
        return nil
    }

    /// Fails loudly if a tool left a track in an impossible state. Tools are
    /// applied to a copy, so a failure here discards the change.
    public func checkInvariants() throws {
        for track in tracks {
            var cursor: EditTicks = .min
            for clip in track.clips {
                if clip.duration <= 0 {
                    throw EditError.conflict("Clip \(clip.id) would have no length.")
                }
                if clip.start < 0 {
                    throw EditError.conflict("Clip \(clip.id) would start before the beginning of the timeline.")
                }
                if clip.start < cursor {
                    throw EditError.conflict("Clip \(clip.id) would overlap another clip on track \(track.name).")
                }
                if clip.kind == .media, clip.sourceIn < 0 {
                    throw EditError.conflict("Clip \(clip.id) would start before the beginning of its source.")
                }
                if let limit = sourceLimit(for: clip), clip.sourceOut > limit + frame {
                    throw EditError.conflict("Clip \(clip.id) would run past the end of its source by \(EditFormat.seconds(clip.sourceOut - limit)) s.")
                }
                cursor = clip.end
            }
        }
    }
}

public enum EditFormat {
    /// Seconds with millisecond precision, for tool results.
    public static func seconds(_ ticks: EditTicks) -> Double {
        (EditClock.seconds(ticks) * 1000).rounded() / 1000
    }

    public static func value(_ ticks: EditTicks) -> EditValue { .number(seconds(ticks)) }

    /// 00:01:23:14 style timecode at a frame rate.
    public static func timecode(_ ticks: EditTicks, rate: EditFrameRate) -> String {
        let totalFrames = rate.frames(max(0, ticks))
        let nominal = max(1, Int(rate.fps.rounded()))
        let frames = totalFrames % nominal
        let totalSeconds = totalFrames / nominal
        return String(format: "%02d:%02d:%02d:%02d", totalSeconds / 3600, (totalSeconds / 60) % 60, totalSeconds % 60, frames)
    }
}
