// DC-0189: the timeline's ruler is whole at every panel height, the Shots
// track's resize grip stays in reach, and every lower track can be dragged
// taller or shorter.
//
// With DC_TIMELINE_SNAPSHOT=<folder> the panel is also drawn at several
// heights and written there as PNGs, to be looked at. DC_TIMELINE_PROJECT=
// <path to a project.json> draws that project in place of the fixture.

import XCTest
import SwiftUI
import DirectorsChairCore
@testable import DirectorsChairViews

@MainActor
final class TimelinePanelLayoutTests: XCTestCase {

    private let ruler = TimelinePanelSplit.rulerBlock          // 48 + 24 + 10
    private let shots = TimelineLayoutConstants.shotLaneHeight  // 80

    private func split(_ available: CGFloat, rows: Int = 1, shotLane: CGFloat? = nil,
                       showsShots: Bool = true, other: CGFloat = 0) -> TimelinePanelSplit {
        TimelinePanelSplit.make(available: available, showsShots: showsShots, shotRows: rows,
                                shotLaneHeight: shotLane ?? shots, otherLanes: other)
    }

    // MARK: - Sharing the panel's height

    func testARoomyPanelShowsTheWholeHeaderAndGivesTheRestToTheTracks() {
        let s = split(500)
        XCTAssertEqual(s.header, ruler + shots)
        XCTAssertEqual(s.topCrop, 0)
        XCTAssertEqual(s.tracks, 500 - ruler - shots)
        XCTAssertEqual(s.shotLaneHeight, shots)
    }

    func testTheRulerIsNeverCutOffAtAnyPanelHeight() {
        // The readings are drawn in the ruler row, which starts at topMargin.
        // Whatever the height, the header's frame must show that row from its top.
        for rows in [1, 2, 3] {
            for available in stride(from: CGFloat(34), through: 900, by: 1) {
                let s = split(available, rows: rows, shotLane: 220, other: 96)
                XCTAssertLessThanOrEqual(s.topCrop, TimelineLayoutConstants.topMargin,
                                         "ruler cut at \(available) with \(rows) shot rows")
                let rulerBottom = TimelineLayoutConstants.topMargin + TimelineLayoutConstants.rulerHeight
                XCTAssertGreaterThanOrEqual(s.topCrop + s.header, rulerBottom,
                                            "ruler not fully inside the header frame at \(available)")
                XCTAssertEqual(s.header + s.tracks, available, accuracy: 0.001)
                XCTAssertGreaterThanOrEqual(s.tracks, 0)
            }
        }
    }

    func testTheOldCentredHeaderWouldHaveHiddenTheReadingsHere() {
        // Two shot rows in a 225-point panel: the old rule gave the header
        // 125 points and centred a 242-point canvas in it, showing 58...183.
        // The readings sit at 52...64. Now the header starts at the top.
        let s = split(225, rows: 2)
        XCTAssertEqual(s.topCrop, 0)
        XCTAssertGreaterThanOrEqual(s.header, ruler)
    }

    func testTheShotsTrackGivesWayBeforeTheTracksGoUnderAHundredPoints() {
        // 82 ruler + 200 shots + 100 tracks needs 382; at 350 the Shots row is 168.
        let s = split(350, shotLane: 200)
        XCTAssertEqual(s.shotLaneHeight, 168)
        XCTAssertEqual(s.tracks, 100)
        XCTAssertEqual(s.header, ruler + 168)
    }

    func testTheShotsTrackStopsAtItsSmallestHeightAndThenTheTracksComeDownToOne() {
        let smallest = TimelineLayoutConstants.minShotLaneHeight
        let s = split(220)
        XCTAssertEqual(s.shotLaneHeight, smallest)
        XCTAssertEqual(s.header, ruler + smallest, "the Shots track's bottom edge, and its grip, are still inside the header")
        XCTAssertEqual(s.tracks, 220 - ruler - smallest)
        XCTAssertGreaterThanOrEqual(s.tracks, TimelinePanelSplit.oneTrack)
    }

    func testAShortPanelCutsTheLanesFromTheBottomAndKeepsOneTrack() {
        let s = split(180)
        XCTAssertEqual(s.tracks, TimelinePanelSplit.oneTrack)
        XCTAssertEqual(s.header, 180 - TimelinePanelSplit.oneTrack)
        XCTAssertEqual(s.topCrop, 0)
    }

    func testThePanelAtItsDefaultSizeShowsTheRulerRowAndOneTrack() {
        // About 92 points are left under the controls when the panel is 20% of the window.
        let s = split(92)
        XCTAssertEqual(s.tracks, TimelinePanelSplit.oneTrack)
        XCTAssertEqual(s.header, 36)
        XCTAssertEqual(s.topCrop, ruler - 36, "the marker band above the ruler is what goes")
    }

    func testAHiddenShotsTrackCountsAsItsCollapsedStrip() {
        let s = split(500, showsShots: false)
        XCTAssertEqual(s.header, ruler + TimelinePanelSplit.collapsedShotLane)
    }

    func testADragOnTheShotsGripStopsWhereTheTracksWouldGoUnderAHundredPoints() {
        XCTAssertEqual(TimelinePanelSplit.tallestShotLane(available: 400, shotRows: 1, otherLanes: 0), 218)
        XCTAssertEqual(TimelinePanelSplit.tallestShotLane(available: 400, shotRows: 2, otherLanes: 0), 109)
        XCTAssertEqual(TimelinePanelSplit.tallestShotLane(available: 120, shotRows: 1, otherLanes: 0),
                       TimelineLayoutConstants.minShotLaneHeight)
        XCTAssertEqual(TimelinePanelSplit.tallestShotLane(available: 5_000, shotRows: 1, otherLanes: 0),
                       TimelineLayoutConstants.maxShotLaneHeight)
    }

    // MARK: - Track heights

    func testATrackNobodyDraggedHasTheDefaultHeight() {
        XCTAssertEqual(TimelineTrackHeights.rowHeight(of: "Narration", in: [:]), TimelineLayoutConstants.subLaneHeight)
    }

    func testADraggedHeightIsKeptInRangeAndRemembered() {
        var heights = TimelineTrackHeights.setting(130, for: "Narration", in: [:])
        XCTAssertEqual(TimelineTrackHeights.rowHeight(of: "Narration", in: heights), 130)
        heights = TimelineTrackHeights.setting(10_000, for: "Action", in: heights)
        XCTAssertEqual(TimelineTrackHeights.rowHeight(of: "Action", in: heights), TimelineLayoutConstants.maxTrackRowHeight)
        heights = TimelineTrackHeights.setting(1, for: "Asha", in: heights)
        XCTAssertEqual(TimelineTrackHeights.rowHeight(of: "Asha", in: heights), TimelineLayoutConstants.minTrackRowHeight)

        let text = TimelineTrackHeights.encode(heights)
        XCTAssertEqual(TimelineTrackHeights.decode(text), heights)
    }

    func testResettingATrackForgetsIt() {
        let heights = TimelineTrackHeights.setting(130, for: "Narration", in: [:])
        XCTAssertEqual(TimelineTrackHeights.setting(nil, for: "Narration", in: heights), [:])
        XCTAssertEqual(TimelineTrackHeights.setting(TimelineLayoutConstants.subLaneHeight, for: "Narration", in: heights), [:],
                       "dragging a track back to the default height is the same as resetting it")
        XCTAssertEqual(TimelineTrackHeights.encode([:]), "")
    }

    func testUnreadableRememberedHeightsAreNoHeights() {
        XCTAssertEqual(TimelineTrackHeights.decode(""), [:])
        XCTAssertEqual(TimelineTrackHeights.decode("not json"), [:])
        XCTAssertEqual(TimelineTrackHeights.decode("{\"Narration\":\"tall\"}"), [:])
        XCTAssertEqual(TimelineTrackHeights.decode("{\"Narration\":9999}"),
                       ["Narration": TimelineLayoutConstants.maxTrackRowHeight])
    }

    func testATrackWithSeveralRowsSharesTheDragBetweenThem() {
        XCTAssertEqual(TrackResizeHandle.rowHeight(from: 56, dragged: 40, rows: 1), 96)
        XCTAssertEqual(TrackResizeHandle.rowHeight(from: 56, dragged: 40, rows: 2), 76)
        XCTAssertEqual(TrackResizeHandle.rowHeight(from: 56, dragged: -400, rows: 1), TimelineLayoutConstants.minTrackRowHeight)
    }

    // MARK: - The lower canvas

    private func segment(_ character: String, _ text: String, start: CGFloat,
                         kind: TimelineSegment.ContentType) -> TimelineSegment {
        TimelineSegment(start: start, duration: 4, character: character, color: "#3A6EA5", text: text,
                        sceneName: "The Lamp", contentType: kind)
    }

    /// One set of blocks for every canvas in a test, so two canvases differ only in what the test changes
    private lazy var segments: [TimelineSegment] = [
        segment("Narrator", "Once, at the edge of the forest", start: 0, kind: .dialogue),
        segment("Narration", "The lamp is lit behind the screen", start: 5, kind: .narration),
        segment("Action", "The puppeteer raises the first figure", start: 10, kind: .action),
    ]

    private func canvas(heights: [String: CGFloat], hidden: Set<String> = [], offset: CGFloat = 0,
                        available: CGFloat = 400) -> TimelineCanvas {
        var canvas = TimelineCanvas(
            segments: segments, hiddenTracks: hidden, verticalOffset: offset, availableHeight: available,
            selectedSegmentIds: .constant([]), viewportOffset: .constant(.zero)
        )
        canvas.trackHeights = heights
        return canvas
    }

    func testATallerTrackPushesTheTracksUnderItDownAndGrowsItsBlocks() throws {
        let plain = canvas(heights: [:])
        let tall = canvas(heights: ["Narration": 140])

        XCTAssertEqual(plain.laneHeights, [56, 56, 56])
        XCTAssertEqual(tall.laneHeights, [56, 140, 56])
        XCTAssertEqual(tall.laneTopYs()["Action"], try XCTUnwrap(plain.laneTopYs()["Action"]) + 84)

        let narration = try XCTUnwrap(tall.segments.first { $0.character == "Narration" })
        let rect = try XCTUnwrap(tall.bubbleRect(for: narration, laneTops: tall.laneTopYs()))
        XCTAssertEqual(rect.height, 140 - 12)
        XCTAssertEqual(tall.findSegment(at: CGPoint(x: rect.midX, y: rect.maxY - 2))?.id, narration.id,
                       "the whole taller block is clickable")
        XCTAssertEqual(tall.totalHeight, max(TimelineLayoutConstants.minCanvasHeight, 56 + 140 + 56 + 24 + 28))
    }

    func testEveryShownTrackHasADragStripInTheGapUnderIt() {
        let strips = canvas(heights: ["Narration": 140]).trackResizeStrips()
        XCTAssertEqual(strips.map(\.name), ["Narrator", "Narration", "Action"])
        XCTAssertEqual(strips.map(\.rowHeight), [56, 140, 56] as [CGFloat])
        // 12-point gap, 8-point strip: 2 points clear of the track above and the one below.
        let expected: [CGFloat] = [56 + 2, 56 + 12 + 140 + 2, 56 + 12 + 140 + 12 + 56 + 2]
        XCTAssertEqual(strips.map(\.y), expected)
    }

    func testAHiddenTrackAndATrackScrolledOutOfViewHaveNoStrip() {
        XCTAssertEqual(canvas(heights: [:], hidden: ["Narration"]).trackResizeStrips().map(\.name), ["Narrator", "Action"])
        XCTAssertEqual(canvas(heights: [:], offset: 70).trackResizeStrips().map(\.name), ["Narration", "Action"])
        XCTAssertEqual(canvas(heights: [:], available: 100).trackResizeStrips().map(\.name), ["Narrator"])
    }

    func testCanvasesWithDifferentTrackHeightsAreNotEqual() {
        XCTAssertFalse(canvas(heights: [:]) == canvas(heights: ["Narration": 140]))
        XCTAssertTrue(canvas(heights: ["Narration": 140]) == canvas(heights: ["Narration": 140]))
    }

    // MARK: - Looking at it

    func testThePanelDrawsAtEveryHeight() throws {
        let environment = ProcessInfo.processInfo.environment
        let project: Project
        if let path = environment["DC_TIMELINE_PROJECT"] {
            project = try JSONDecoder().decode(Project.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        } else {
            project = Self.fixtureProject()
        }
        let viewModel = TimelineViewModel()
        viewModel.setProject(project)
        viewModel.showShotLabels = true
        viewModel.showGlobal()
        XCTAssertFalse(viewModel.visibleSegments.isEmpty)

        let defaults = UserDefaults.standard
        let rememberedTracks = defaults.string(forKey: TimelineTrackHeights.storageKey)
        let rememberedShots = defaults.object(forKey: "timeline.shotsTrackHeight")
        defer {
            defaults.set(rememberedTracks, forKey: TimelineTrackHeights.storageKey)
            defaults.set(rememberedShots, forKey: "timeline.shotsTrackHeight")
        }

        // (panel height, Shots row, track heights, zoom, name)
        let looks: [(CGFloat, Double, [String: CGFloat], CGFloat, String)] = [
            (176, 80, [:], 60, "1-default-panel-176"),
            (260, 80, [:], 60, "2-panel-260"),
            (330, 80, [:], 60, "3-panel-330"),
            (330, 200, [:], 60, "4-panel-330-shots-200"),
            (520, 140, ["Narration": 150, "Narrator": 110], 60, "5-panel-520-tall-narration"),
            (760, 64, ["Narration": 150, "Narrator": 90, "Action": 40], 24, "6-panel-760-zoomed-out"),
        ]
        for (height, shotLane, tracks, zoom, name) in looks {
            viewModel.pxPerSec = zoom
            defaults.set(shotLane, forKey: "timeline.shotsTrackHeight")
            defaults.set(TimelineTrackHeights.encode(tracks), forKey: TimelineTrackHeights.storageKey)

            let size = NSSize(width: 1680, height: height)
            let view = TimelineView(viewModel: viewModel).frame(width: size.width, height: size.height)
            let hosting = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = hosting
            hosting.frame = NSRect(origin: .zero, size: size)
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            XCTAssertEqual(hosting.bounds.height, height, accuracy: 1)

            guard let out = environment["DC_TIMELINE_SNAPSHOT"] else { continue }
            let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
            hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: out).appendingPathComponent("timeline-\(name).png"))
        }
    }

    private static func fixtureProject() -> Project {
        var scene = DCScene(name: "The Lamp")
        scene.dialogues = [
            Dialogue(character: "Narrator", text: "Once, at the edge of the forest, a lamp was lit behind a white cloth.", chronologyNumber: 1),
            Dialogue(character: "Forest Goddess", text: "Who wakes the shadows before the rains have come?", chronologyNumber: 3),
        ]
        scene.narrations = [
            Narration(text: "The puppeteer's hands rise into the light, and the first figure trembles onto the screen, taller than the trees painted behind it.", chronologyNumber: 2),
        ]
        scene.actions = [Action(description: "The lamp flares. The goddess turns her head.", chronologyNumber: 4)]
        scene.shots = [Shot(shotId: 1, description: "Wide on the screen"), Shot(shotId: 2, description: "Close on the lamp")]
        return Project(
            name: "Shadow Fixture",
            characters: [Character(name: "Narrator"), Character(name: "Forest Goddess")],
            sequences: [Sequence(name: "One", scenes: [scene])]
        )
    }
}
