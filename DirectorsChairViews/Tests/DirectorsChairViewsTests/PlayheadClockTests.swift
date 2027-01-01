// DirectorsChairViews/Tests/DirectorsChairViewsTests/PlayheadClockTests.swift
//
// N-055: the playhead has a clock of its own, and is drawn over the
// timeline's canvases instead of in them. While a film plays the playhead
// moves at every frame; these pin that moving it does not announce a
// change of the timeline's model (which made every view that observes the
// timeline work itself out again at every frame), that what follows the
// playhead still hears it move, and that the playhead drawn over the
// canvases is where the canvases used to draw it.

import AppKit
import Combine
import SwiftUI
import XCTest
@testable import DirectorsChairViews

@MainActor
final class PlayheadClockTests: XCTestCase {

    func testMovingThePlayheadDoesNotAnnounceAChangeOfTheTimeline() {
        let timeline = TimelineViewModel()
        var timelineChanges = 0, playheadMoves = 0
        let watching = [timeline.objectWillChange.sink { timelineChanges += 1 },
                        timeline.playhead.objectWillChange.sink { playheadMoves += 1 }]
        defer { watching.forEach { $0.cancel() } }

        timeline.playheadTime = 1
        timeline.playheadTime = 1.5
        timeline.playheadTime = 2
        XCTAssertEqual(timeline.playheadTime, 2)
        XCTAssertEqual(timeline.playhead.time, 2)
        XCTAssertEqual(playheadMoves, 3)
        XCTAssertEqual(timelineChanges, 0, "a film that plays must not redraw every view that observes the timeline")

        // Put where it already is: nothing is announced at all.
        timeline.playheadTime = 2
        XCTAssertEqual(playheadMoves, 3)

        // Everything else the timeline publishes still does.
        timeline.playheadActive.toggle()
        XCTAssertEqual(timelineChanges, 1)
    }

    func testWhatFollowsThePlayheadStillHearsItMove() async throws {
        let timeline = TimelineViewModel()
        let follower = PlayheadFollower()
        follower.attach(to: timeline)
        var heard = 0
        let watching = timeline.playhead.objectWillChange.sink { heard += 1 }
        defer { watching.cancel() }

        timeline.playheadTime = 3
        XCTAssertEqual(heard, 1)
        // The follower works its answer out on the next turn of the run loop.
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNotNil(follower.timeline)
        XCTAssertEqual(follower.timeline?.playheadTime, 3)
    }

    // MARK: - Drawn over the canvases, where the canvases drew it

    private func bitmap<V: View>(_ view: V) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.nsImage)
        return try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
    }

    /// Whether the pixel is the playhead's colour (it is the only thing drawn).
    private func inked(_ bitmap: NSBitmapImageRep, x: CGFloat, y: CGFloat) -> Bool {
        (bitmap.colorAt(x: Int(x), y: Int(y))?.alphaComponent ?? 0) > 0.3
    }

    func testThePlayheadsLineCrossesTheTracksAtItsMoment() throws {
        let origin = TimelineLayoutConstants.leftMargin + TimelineLayoutConstants.rowLabelWidth
        let width = origin + 400
        let tracks = Color.clear.frame(width: width, height: 120)
            .overlay(alignment: .topLeading) { PlayheadOverTracks(time: 2, pxPerSec: 100) }
        let drawn = try bitmap(tracks)
        XCTAssertEqual(drawn.pixelsWide, Int(width))

        let x = origin + 200   // 2 s at 100 points a second
        for y in [2, 60, 117] as [CGFloat] {
            XCTAssertTrue(inked(drawn, x: x - 0.5, y: y) || inked(drawn, x: x, y: y), "the line runs the full height (y \(y))")
            XCTAssertFalse(inked(drawn, x: x - 6, y: y))
            XCTAssertFalse(inked(drawn, x: x + 6, y: y))
        }
        XCTAssertFalse(inked(drawn, x: origin + 100, y: 60), "nowhere else")
    }

    func testNoPlayheadIsDrawnBeforeOneIsPlaced() throws {
        let tracks = Color.clear.frame(width: 500, height: 60)
            .overlay(alignment: .topLeading) { PlayheadOverTracks(time: nil, pxPerSec: 100) }
            .overlay(alignment: .topLeading) { PlayheadOverRuler(time: nil, pxPerSec: 100) }
        let drawn = try bitmap(tracks)
        for x in stride(from: 5, to: 495, by: 7) {
            XCTAssertFalse(inked(drawn, x: CGFloat(x), y: 30))
        }
    }

    func testThePlayheadsHandleSitsOnTheRulerAtItsMoment() throws {
        let origin = TimelineLayoutConstants.leftMargin + TimelineLayoutConstants.rowLabelWidth
        let width = origin + 400
        let ruler = Color.clear.frame(width: width, height: 120)
            .overlay(alignment: .topLeading) { PlayheadOverRuler(time: 1.5, pxPerSec: 100) }
        let drawn = try bitmap(ruler)

        let x = origin + 150
        let top = TimelineLayoutConstants.topMargin
        // Inside the handle (a triangle 12 wide and 10 high, point down, from 2 above the ruler's top).
        XCTAssertTrue(inked(drawn, x: x, y: top + 1), "the handle")
        XCTAssertTrue(inked(drawn, x: x - 3, y: top - 1))
        XCTAssertFalse(inked(drawn, x: x - 10, y: top + 1), "beside the handle")
        // The line under it, to the bottom.
        XCTAssertTrue(inked(drawn, x: x - 0.5, y: 100) || inked(drawn, x: x, y: 100))
        XCTAssertFalse(inked(drawn, x: x - 6, y: 100))
        // The time above the handle is written, and nothing is drawn far from the playhead.
        XCTAssertTrue((Int(x) - 22...Int(x) + 22).contains { inked(drawn, x: CGFloat($0), y: top - 11) }, "the time above the handle")
        XCTAssertFalse(inked(drawn, x: x + 80, y: top + 1))
        XCTAssertFalse(inked(drawn, x: x - 80, y: 100))
    }

    func testTheRulersPlayheadIsTheOneTheRulerUsedToDraw() {
        XCTAssertEqual(TimelineHeaderCanvas.formatPlayheadTime(0), "00:00.0")
        XCTAssertEqual(TimelineHeaderCanvas.formatPlayheadTime(83.46), "01:23.4")
    }
}
