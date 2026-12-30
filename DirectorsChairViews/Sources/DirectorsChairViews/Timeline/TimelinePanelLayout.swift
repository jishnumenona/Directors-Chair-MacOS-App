// DirectorsChairViews/Sources/DirectorsChairViews/Timeline/TimelinePanelLayout.swift
//
// How the timeline panel's height is shared between its header (the marker
// band, the time ruler, the Shots track, music and cue lanes) and the tracks
// under it, and how tall each track is (DC-0189).
//
// The header used to be given a shorter frame whenever the panel was short,
// and was centred in it, which cut the ruler off at the top and the Shots
// track's resize grip at the bottom. The rule here keeps the ruler whole at
// every panel height and gives up the least useful thing first.

import Foundation
import CoreGraphics

/// The heights the timeline panel gives its header and its tracks.
public struct TimelinePanelSplit: Equatable, Sendable {
    /// Height of the header's frame
    public var header: CGFloat
    /// How much of the top of the header (the marker band above the ruler) is cut off
    public var topCrop: CGFloat
    /// Height of the tracks under the header
    public var tracks: CGFloat
    /// Height of one row of the Shots track
    public var shotLaneHeight: CGFloat

    /// The marker band, the ruler and the gap under it
    public static let rulerBlock: CGFloat = TimelineLayoutConstants.topMargin
        + TimelineLayoutConstants.rulerHeight + TimelineLayoutConstants.rulerGap

    /// The ruler and the gap under it: what is never cut off
    public static let rulerRow: CGFloat = TimelineLayoutConstants.rulerHeight + TimelineLayoutConstants.rulerGap

    /// The height the tracks are given while there is room for it
    public static let comfortableTracks: CGFloat = 100

    /// The least the tracks are given before the header starts to lose height: one track
    public static let oneTrack: CGFloat = TimelineLayoutConstants.baseRowHeight

    /// Height of the Shots track when it is hidden (its collapsed strip)
    public static let collapsedShotLane: CGFloat = 24

    /// Shares `available` between the header and the tracks.
    ///
    /// As the panel gets shorter, in this order: the tracks come down to 100
    /// points; the Shots track comes down to its smallest height; the tracks
    /// come down to one track; the lanes under the ruler are cut from the
    /// bottom; the marker band above the ruler is cut from the top. The ruler
    /// row is the last thing left.
    ///
    /// - Parameters:
    ///   - available: the panel's height under its controls
    ///   - showsShots: whether the Shots track is shown (hidden, it is a 24-point strip)
    ///   - shotRows: how many rows the Shots track has
    ///   - shotLaneHeight: the height the user chose for one row of the Shots track
    ///   - otherLanes: the height of the music and cue lanes under the Shots track
    public static func make(available: CGFloat,
                            showsShots: Bool,
                            shotRows: Int,
                            shotLaneHeight: CGFloat,
                            otherLanes: CGFloat) -> TimelinePanelSplit {
        let height = max(0, available.isFinite ? available : 0)
        let rows = CGFloat(max(1, shotRows))
        let chosen = TimelineLayoutConstants.clampedShotLaneHeight(shotLaneHeight)
        let others = max(0, otherLanes)

        // The Shots track gives way before the tracks go under 100 points.
        var row = chosen
        if showsShots {
            let room = (height - comfortableTracks - rulerBlock - others) / rows
            row = min(chosen, max(TimelineLayoutConstants.minShotLaneHeight, room))
        }
        let shots = showsShots ? rows * row : collapsedShotLane
        let wholeHeader = rulerBlock + shots + others

        if height >= wholeHeader + oneTrack {
            return TimelinePanelSplit(header: wholeHeader, topCrop: 0, tracks: height - wholeHeader, shotLaneHeight: row)
        }
        if height >= rulerBlock + oneTrack {
            // The lanes under the ruler lose their bottom edge; the ruler is whole.
            return TimelinePanelSplit(header: height - oneTrack, topCrop: 0, tracks: oneTrack, shotLaneHeight: row)
        }
        // Too short for the marker band: keep the ruler row and what tracks fit.
        let tracks = max(0, min(oneTrack, height - rulerRow))
        let header = height - tracks
        // Under the ruler row's own height the gap below it goes, not the readings.
        let crop = max(0, min(TimelineLayoutConstants.topMargin, rulerBlock - header))
        return TimelinePanelSplit(header: header, topCrop: crop, tracks: tracks, shotLaneHeight: row)
    }

    /// The tallest one row of the Shots track can be dragged to in a panel of
    /// this height, so the tracks keep 100 points. Never under the smallest height.
    public static func tallestShotLane(available: CGFloat, shotRows: Int, otherLanes: CGFloat) -> CGFloat {
        let rows = CGFloat(max(1, shotRows))
        let room = (available - comfortableTracks - rulerBlock - max(0, otherLanes)) / rows
        return TimelineLayoutConstants.clampedShotLaneHeight(max(TimelineLayoutConstants.minShotLaneHeight, room))
    }
}

/// The heights the user has dragged the timeline's tracks to, by track name
/// ("Narration", "Action", "Sound", or a character's name). A track that was
/// never dragged has the default height.
public enum TimelineTrackHeights {
    /// The UserDefaults key the heights are remembered under
    public static let storageKey = "timeline.trackHeights"

    /// The height of one row of a track, in points
    public static func rowHeight(of track: String, in heights: [String: CGFloat]) -> CGFloat {
        guard let height = heights[track] else { return TimelineLayoutConstants.subLaneHeight }
        return clamped(height)
    }

    /// A requested row height brought into the supported range
    public static func clamped(_ height: CGFloat) -> CGFloat {
        guard height.isFinite else { return TimelineLayoutConstants.subLaneHeight }
        return min(TimelineLayoutConstants.maxTrackRowHeight, max(TimelineLayoutConstants.minTrackRowHeight, height))
    }

    /// The heights with one track set, or put back to the default with `nil`
    public static func setting(_ height: CGFloat?, for track: String, in heights: [String: CGFloat]) -> [String: CGFloat] {
        var result = heights
        if let height, abs(clamped(height) - TimelineLayoutConstants.subLaneHeight) >= 0.5 {
            result[track] = clamped(height).rounded()
        } else {
            result[track] = nil
        }
        return result
    }

    /// The heights as the text kept in UserDefaults
    public static func encode(_ heights: [String: CGFloat]) -> String {
        let plain = heights.mapValues { Double($0) }
        guard !plain.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: plain, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }

    /// The heights read back from that text; anything unreadable is no heights
    public static func decode(_ text: String) -> [String: CGFloat] {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        var result: [String: CGFloat] = [:]
        for (track, value) in object {
            if let number = value as? NSNumber { result[track] = clamped(CGFloat(truncating: number)) }
        }
        return result
    }
}
