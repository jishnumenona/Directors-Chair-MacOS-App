// DirectorsChairViews/Sources/DirectorsChairViews/Timeline/PlayheadClock.swift
//
// N-055: where the timeline's playhead is, published on its own.
//
// It used to be a `@Published` of TimelineViewModel. While a film plays the
// playhead moves at every frame, so every view that observed the timeline's
// model was worked out again at every frame: the whole centre of the window
// (the view on screen and the one kept alive behind it), the outline, the
// Playback view. Measured on a 4.5 minute film with 100 sounds: the screen
// managed 4 to 10 frames a second, and 46% of the main thread went to
// decoding the posters of project cards that were not on screen
// (docs/perf/playback-clock.md).
//
// Now only what draws the playhead observes it, through a `PlayheadReader`:
// the timecode beside the timeline's controls, and the playhead itself,
// which is drawn over the two timeline canvases (`PlayheadOverRuler`,
// `PlayheadOverTracks`) instead of in them. Drawn in them, every frame drew
// every block, picture and wave form of the timeline again: 71% of the main
// thread once the first fault was gone. `TimelineViewModel.playheadTime`
// reads and writes this clock, so nothing that moves or reads the playhead
// had to change.

import Combine
import SwiftUI

@MainActor
public final class PlayheadClock: ObservableObject {
    /// Seconds from the film's start; nil while no playhead has been placed.
    @Published public var time: CGFloat?

    public init() {}
}

/// Builds its content again each time the playhead moves, and is the only
/// thing that does.
public struct PlayheadReader<Content: View>: View {
    @ObservedObject private var clock: PlayheadClock
    private let content: (CGFloat?) -> Content

    public init(_ clock: PlayheadClock, @ViewBuilder content: @escaping (CGFloat?) -> Content) {
        self.clock = clock
        self.content = content
    }

    public var body: some View { content(clock.time) }
}

/// The playhead over the timeline's ruler: its handle, the line under it and
/// the time above it, on a small canvas that moves with the playhead.
struct PlayheadOverRuler: View {
    let time: CGFloat?
    let pxPerSec: CGFloat

    /// Wide enough for the time above the handle.
    static let width: CGFloat = 80

    var body: some View {
        if let time {
            Canvas { context, size in
                TimelineHeaderCanvas.drawPlayhead(context: context, size: size, x: size.width / 2, time: time)
            }
            .frame(width: Self.width)
            .offset(x: PlayheadOverTracks.originX + time * pxPerSec - Self.width / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The playhead's line through the timeline's tracks.
struct PlayheadOverTracks: View {
    let time: CGFloat?
    let pxPerSec: CGFloat

    /// Where the film's first moment is drawn: after the row labels.
    static let originX = TimelineLayoutConstants.leftMargin + TimelineLayoutConstants.rowLabelWidth
    static let lineWidth: CGFloat = 1.5

    var body: some View {
        if let time {
            Rectangle()
                .fill(Color(hex: TimelineDefaultColors.playheadColor).opacity(0.8))
                .frame(width: Self.lineWidth)
                .offset(x: Self.originX + time * pxPerSec - Self.lineWidth / 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
