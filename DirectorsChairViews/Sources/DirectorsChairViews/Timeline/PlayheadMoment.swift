// DirectorsChairViews/Timeline/PlayheadMoment.swift
//
// N-047 (owner, 28 Dec 2026): "When the playhead is moving in the timeline,
// I want to see the corresponding element in all the views, according to
// which view is active currently. If I opened the shots view, I want to see
// the corresponding shot that the playhead is over. If I open the sound
// view, I want to see the corresponding dialogue that the playhead is over,
// and vice versa for all the views."
//
// One answer to "what is the playhead over", read from what the timeline
// itself has drawn (so a line dragged to another place is found where it
// is shown), and one place that publishes it only when it changes. The
// views never watch the playhead's time, which moves sixty times a second.

import AppKit
import Combine
import DirectorsChairCore
import Foundation

/// What the playhead is over: the scene, the shot on screen, and the line,
/// action or narration playing. Any of them can be missing.
public struct PlayheadMoment: Equatable, Sendable {
    /// The scene's id (`Scene.uuid`).
    public var sceneId: String?
    /// The shot's id (`Shot.id`, its uuid) and its number.
    public var shotId: String?
    public var shotNumber: Int?
    /// The line, action or narration: its id and which of the three it is.
    public var itemId: String?
    public var itemKind: TimelineSegment.ContentType?

    public init(sceneId: String? = nil, shotId: String? = nil, shotNumber: Int? = nil,
                itemId: String? = nil, itemKind: TimelineSegment.ContentType? = nil) {
        self.sceneId = sceneId
        self.shotId = shotId
        self.shotNumber = shotNumber
        self.itemId = itemId
        self.itemKind = itemKind
    }

    /// The line being spoken, when the playhead is over a line.
    public var dialogueId: String? { itemKind == .dialogue ? itemId : nil }

    public var isEmpty: Bool { sceneId == nil && shotId == nil && itemId == nil }

    /// What is under `time`, from a timeline's own layout.
    ///
    /// - The scene is the last one that has begun (scene names can repeat,
    ///   so scenes are matched by their place in the order, never by name).
    /// - The shot is the one whose span holds the time; where shots overlap,
    ///   the one that began last; in a gap between spans, the last one that
    ///   began in this scene (it is still on screen in Playback).
    /// - A line wins over an action or a narration that plays with it.
    public static func at(_ time: CGFloat, segments: [TimelineSegment], shotLabels: [TimelineShotLabel],
                          sceneBoundaries: [TimelineBoundary], scenes: [DCScene]) -> PlayheadMoment {
        var moment = PlayheadMoment()

        var sceneStart: CGFloat = 0
        var sceneEnd = CGFloat.greatestFiniteMagnitude
        var scene: DCScene?
        if sceneBoundaries.count == scenes.count, !scenes.isEmpty {
            var index = 0
            for (position, boundary) in sceneBoundaries.enumerated() where boundary.time <= time + 0.0005 { index = position }
            scene = scenes[index]
            sceneStart = sceneBoundaries[index].time
            if index + 1 < sceneBoundaries.count { sceneEnd = sceneBoundaries[index + 1].time }
            moment.sceneId = scenes[index].uuid
        }

        var best: TimelineShotLabel?
        var holds = false
        for label in shotLabels where label.time <= time + 0.0005 && label.time >= sceneStart - 0.0005 && label.time < sceneEnd {
            let inside = time < label.end
            if best == nil || (inside && !holds) || (inside == holds && label.time >= best!.time) {
                best = label
                holds = inside
            }
        }
        if let best {
            moment.shotNumber = best.shotId
            let owner = scene ?? scenes.first { $0.shots.contains { $0.shotId == best.shotId } }
            moment.shotId = owner?.shots.first { $0.shotId == best.shotId }?.id
        }

        func rank(_ type: TimelineSegment.ContentType) -> Int? {
            switch type {
            case .dialogue: return 0
            case .action: return 1
            case .narration: return 2
            default: return nil
            }
        }
        var chosen: TimelineSegment?
        for segment in segments {
            guard let order = rank(segment.contentType), segment.sourceItemId != nil,
                  segment.start <= time + 0.0005, time < segment.end else { continue }
            if let current = chosen, let currentOrder = rank(current.contentType) {
                if order < currentOrder || (order == currentOrder && segment.start >= current.start) { chosen = segment }
            } else {
                chosen = segment
            }
        }
        if let chosen {
            moment.itemId = chosen.sourceItemId
            moment.itemKind = chosen.contentType
        }
        return moment
    }
}

public extension TimelineViewModel {

    /// What the playhead would be over at `time`.
    func moment(at time: CGFloat) -> PlayheadMoment {
        PlayheadMoment.at(time, segments: segments, shotLabels: shotLabels,
                          sceneBoundaries: sceneBoundaries, scenes: allScenesInScope)
    }

    /// When a line, an action or a narration begins on the timeline.
    func startTime(ofItem id: String) -> CGFloat? {
        segments.filter { $0.sourceItemId == id }.map(\.start).min()
    }

    /// When a shot comes on screen. Shots are found by their id (uuid), so
    /// two scenes that both have a "shot 1" cannot be confused.
    func startTime(ofShot id: String) -> CGFloat? {
        guard sceneBoundaries.count == allScenesInScope.count else { return nil }
        for (index, scene) in allScenesInScope.enumerated() {
            guard let shot = scene.shots.first(where: { $0.id == id }) else { continue }
            let start = sceneBoundaries[index].time
            let end = index + 1 < sceneBoundaries.count ? sceneBoundaries[index + 1].time : CGFloat.greatestFiniteMagnitude
            return shotLabels.filter { $0.shotId == shot.shotId && $0.time >= start - 0.0005 && $0.time < end }.map(\.time).min()
        }
        return nil
    }

    /// When a scene begins.
    func startTime(ofScene id: String) -> CGFloat? {
        guard sceneBoundaries.count == allScenesInScope.count,
              let index = allScenesInScope.firstIndex(where: { $0.uuid == id }) else { return nil }
        return sceneBoundaries[index].time
    }

    /// Puts the playhead at a time because the user chose something in a
    /// view (a shot, a line, a scene), and tells whoever is playing the film
    /// to go there too: the same thing a click on the ruler does.
    func seekPlayhead(to time: CGFloat) {
        let target = max(0, totalDuration > 0 ? min(time, totalDuration) : time)
        playheadActive = true
        playheadTime = target
        onPlayheadSeeked?(target)
        playheadSeeks.send(target)
    }
}

/// Publishes what the playhead is over, and only when that changes.
@MainActor
public final class PlayheadFollower: ObservableObject {
    @Published public private(set) var moment = PlayheadMoment()

    /// The timeline being followed. Views take it from here when they only
    /// need to tell it something: observing it would redraw them sixty
    /// times a second while the playhead moves.
    public private(set) weak var timeline: TimelineViewModel?
    private var watching: AnyCancellable?
    private var pending = false

    /// What the user last chose in a view, and where that put the playhead.
    /// While the playhead rests there, what they chose is what it is over,
    /// even when something else shares that moment (two shots that begin
    /// together, a line and an action that play at once): a click on a shot
    /// must never end with another shot selected.
    private var chosen: (time: CGFloat, shotId: String?, itemId: String?)?

    public init() {}

    /// True while the user is typing in a field of the front window. A view
    /// that follows the playhead holds still then: changing what it shows
    /// would take the field away from under the words.
    public static var userIsTyping: Bool {
        NSApp?.keyWindow?.firstResponder is NSTextView
    }

    /// Starts following a timeline's playhead. The answer is worked out
    /// once per turn of the run loop however many times the timeline
    /// changed in it, and after the change has landed.
    public func attach(to timeline: TimelineViewModel) {
        guard self.timeline !== timeline else { return }
        self.timeline = timeline
        // The playhead has a clock of its own (N-055): what it is over can
        // change because it moved, or because the timeline under it did.
        watching = timeline.objectWillChange.merge(with: timeline.playhead.objectWillChange)
            .sink { [weak self] _ in self?.schedule() }
        refresh()
    }

    private func schedule() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.async { [weak self] in
            self?.pending = false
            self?.refresh()
        }
    }

    // MARK: The other way round: a view chose something

    /// Moves the playhead to where a shot comes on screen. False when the
    /// shot is not on the timeline (it is linked to nothing and has no span).
    @discardableResult
    public func seek(toShot id: String) -> Bool {
        guard let timeline, let time = timeline.startTime(ofShot: id) else { return false }
        timeline.seekPlayhead(to: time)
        chosen = (timeline.playheadTime ?? time, id, nil)
        refresh()
        return true
    }

    /// Moves the playhead to where a line, an action or a narration begins.
    @discardableResult
    public func seek(toItem id: String) -> Bool {
        guard let timeline, let time = timeline.startTime(ofItem: id) else { return false }
        timeline.seekPlayhead(to: time)
        chosen = (timeline.playheadTime ?? time, nil, id)
        refresh()
        return true
    }

    /// Moves the playhead to where a scene begins.
    @discardableResult
    public func seek(toScene id: String) -> Bool {
        guard let timeline, let time = timeline.startTime(ofScene: id) else { return false }
        timeline.seekPlayhead(to: time)
        chosen = nil
        refresh()
        return true
    }

    /// Works the answer out now (tests call this; the app lets `attach` do it).
    public func refresh() {
        guard let timeline, let time = timeline.playheadTime else {
            chosen = nil
            if !moment.isEmpty { moment = PlayheadMoment() }
            return
        }
        var now = timeline.moment(at: time)
        if let chosen, abs(chosen.time - time) < 0.0005 {
            if let id = chosen.shotId,
               let shot = timeline.allScenesInScope.lazy.flatMap(\.shots).first(where: { $0.id == id }) {
                now.shotId = id
                now.shotNumber = shot.shotId
            }
            if let id = chosen.itemId, let segment = timeline.segments.first(where: { $0.sourceItemId == id }) {
                now.itemId = id
                now.itemKind = segment.contentType
            }
        } else {
            chosen = nil
        }
        if now != moment { moment = now }
    }
}
