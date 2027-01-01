// DC-0180: what the pointer, the trackpad and the wheel mean in the Stage
// screen's 3D view, and how its columns are laid out, as plain arithmetic.

import CoreGraphics
import XCTest
import simd
@testable import DirectorsChairServices
@testable import DirectorsChairViews

final class StageInputTests: XCTestCase {

    // MARK: Dragging

    func testTheLeftButtonTurnsTheFreeViewAndSlidesAFlatOne() {
        XCTAssertEqual(StageInput.drag(in: .free, button: .left, option: false), .orbit)
        for view in [StageCamera.View.plan, .front, .side] {
            XCTAssertEqual(StageInput.drag(in: view, button: .left, option: false), .pan, "\(view)")
        }
    }

    func testOptionTheRightButtonAndTheMiddleButtonSlideEveryView() {
        for view in StageCamera.View.allCases {
            XCTAssertEqual(StageInput.drag(in: view, button: .left, option: true), .pan)
            XCTAssertEqual(StageInput.drag(in: view, button: .right, option: false), .pan)
            XCTAssertEqual(StageInput.drag(in: view, button: .other, option: false), .pan)
        }
    }

    func testAPressAndReleaseWithinThreePointsIsAClick() {
        XCTAssertTrue(StageInput.isClick(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 10, y: 10)))
        XCTAssertTrue(StageInput.isClick(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 12, y: 12)))
        XCTAssertFalse(StageInput.isClick(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 13, y: 10)))
        XCTAssertFalse(StageInput.isClick(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 10, y: 6)))
    }

    func testAPlaceIsCountedFromTheTopLeftThoughAppKitCountsFromTheBottom() throws {
        let size = CGSize(width: 800, height: 600)
        let topLeft = try XCTUnwrap(StageInput.place(of: CGPoint(x: 0, y: 600), in: size))
        XCTAssertEqual(topLeft, SIMD2(0, 0))
        let bottomRight = try XCTUnwrap(StageInput.place(of: CGPoint(x: 800, y: 0), in: size))
        XCTAssertEqual(bottomRight, SIMD2(1, 1))
        let quarter = try XCTUnwrap(StageInput.place(of: CGPoint(x: 200, y: 450), in: size))
        XCTAssertEqual(quarter.x, 0.25, accuracy: 0.0001)
        XCTAssertEqual(quarter.y, 0.25, accuracy: 0.0001)
        let outside = try XCTUnwrap(StageInput.place(of: CGPoint(x: -40, y: 900), in: size))
        XCTAssertEqual(outside, SIMD2(0, 0), "a point outside is held to the edge")
        XCTAssertNil(StageInput.place(of: .zero, in: .zero))
        XCTAssertEqual(StageInput.aspect(of: size), 4.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(StageInput.aspect(of: .zero), 1)
    }

    func testADragTurnsOrSlidesTheCamera() {
        let size = CGSize(width: 800, height: 600)
        var camera = StageCamera.framing(StageGeometry.sampleDesk.bounds!)
        let before = camera
        StageInput.apply(.orbit, dx: 100, dy: 40, to: &camera, viewSize: size)
        XCTAssertLessThan(camera.azimuth, before.azimuth, "a drag to the right turns the model to the right")
        XCTAssertGreaterThan(camera.elevation, before.elevation, "a drag down raises the eye")
        XCTAssertEqual(camera.target, before.target)

        var plan = StageCamera.framing(StageGeometry.sampleDesk.bounds!, view: .plan)
        let lens = plan.lens(aspect: StageInput.aspect(of: size))
        StageInput.apply(.pan, dx: 60, dy: 0, to: &plan, viewSize: size)
        // The model follows the pointer: 60 points to the right is 60 points' worth of metres.
        XCTAssertEqual(plan.target.x, before.target.x - lens.span / 600 * 60, accuracy: 0.0001)
        XCTAssertEqual(plan.target.z, before.target.z, accuracy: 0.0001)
        StageInput.apply(.pan, dx: 0, dy: 30, to: &plan, viewSize: size)
        XCTAssertEqual(plan.target.z, before.target.z - lens.span / 600 * 30, accuracy: 0.0001,
                       "in the plan, down the screen is +Z, so the view's middle moves to −Z")
    }

    // MARK: Scrolling and pinching

    func testTwoFingersTurnTheFreeViewAndSlideAFlatOne() {
        XCTAssertEqual(StageInput.scroll(in: .free, deltaX: 12, deltaY: -5, precise: true, shift: false, option: false, command: false),
                       .orbit(12, -5))
        XCTAssertEqual(StageInput.scroll(in: .plan, deltaX: 12, deltaY: -5, precise: true, shift: false, option: false, command: false),
                       .pan(12, -5))
        XCTAssertEqual(StageInput.scroll(in: .free, deltaX: 12, deltaY: -5, precise: true, shift: true, option: false, command: false),
                       .pan(12, -5), "Shift slides the Free view")
        XCTAssertEqual(StageInput.scroll(in: .free, deltaX: 0, deltaY: 0, precise: true, shift: false, option: false, command: false),
                       .nothing)
    }

    func testOptionOrCommandWithTwoFingersMovesCloserAndAway() {
        for (option, command) in [(true, false), (false, true)] {
            guard case .zoom(let closer) = StageInput.scroll(in: .free, deltaX: 0, deltaY: 20, precise: true, shift: false,
                                                             option: option, command: command) else { return XCTFail("not a zoom") }
            XCTAssertLessThan(closer, 1)
            guard case .zoom(let away) = StageInput.scroll(in: .side, deltaX: 0, deltaY: -20, precise: true, shift: false,
                                                           option: option, command: command) else { return XCTFail("not a zoom") }
            XCTAssertGreaterThan(away, 1)
            XCTAssertEqual(closer * away, 1, accuracy: 0.0001, "the same distance back undoes it")
        }
    }

    func testAMouseWheelMovesCloserAndAwayAndOneTurnIsBounded() {
        guard case .zoom(let up) = StageInput.scroll(in: .free, deltaX: 0, deltaY: 1, precise: false, shift: false,
                                                     option: false, command: false) else { return XCTFail("not a zoom") }
        XCTAssertLessThan(up, 1, "wheel up is closer")
        XCTAssertGreaterThan(up, 0.9, "one notch is a small step")
        guard case .zoom(let sideways) = StageInput.scroll(in: .plan, deltaX: -1, deltaY: 0, precise: false, shift: true,
                                                           option: false, command: false) else { return XCTFail("not a zoom") }
        XCTAssertGreaterThan(sideways, 1, "with Shift a wheel's turn arrives sideways and still zooms")
        guard case .zoom(let wild) = StageInput.scroll(in: .free, deltaX: 0, deltaY: 500, precise: false, shift: false,
                                                       option: false, command: false) else { return XCTFail("not a zoom") }
        XCTAssertEqual(wild, StageInput.zoomStep.lowerBound)
        guard case .zoom(let wildBack) = StageInput.scroll(in: .free, deltaX: 0, deltaY: -500, precise: false, shift: false,
                                                           option: false, command: false) else { return XCTFail("not a zoom") }
        XCTAssertEqual(wildBack, StageInput.zoomStep.upperBound)
    }

    func testSpreadingTheFingersMovesCloser() {
        XCTAssertEqual(StageInput.pinch(0.1), 0.9, accuracy: 0.0001)
        XCTAssertEqual(StageInput.pinch(-0.1), 1.1, accuracy: 0.0001)
        XCTAssertEqual(StageInput.pinch(5), StageInput.zoomStep.lowerBound)
        XCTAssertEqual(StageInput.pinch(-5), StageInput.zoomStep.upperBound)
    }

    func testAScrollMovesTheCamera() {
        let size = CGSize(width: 800, height: 600)
        var camera = StageCamera.framing(StageGeometry.sampleDesk.bounds!)
        let before = camera
        StageInput.apply(.zoom(0.5), to: &camera, viewSize: size)
        XCTAssertEqual(camera.zoom, 0.5, accuracy: 0.0001)
        StageInput.apply(.orbit(50, 0), to: &camera, viewSize: size)
        XCTAssertNotEqual(camera.azimuth, before.azimuth)
        StageInput.apply(.pan(40, 0), to: &camera, viewSize: size)
        XCTAssertNotEqual(camera.target, before.target)
        let moved = camera
        StageInput.apply(.nothing, to: &camera, viewSize: size)
        XCTAssertEqual(camera, moved)
    }

    // MARK: Columns

    func testTheShelfAlwaysShowsAndTheSideNarrowsThenGivesWay() {
        let wide = StageLayout.columns(width: 1440)
        XCTAssertEqual(wide.shelf, 248)
        XCTAssertEqual(wide.side, 296)
        XCTAssertTrue(wide.sideHasColumn)
        XCTAssertEqual(wide.view, 1440 - 248 - 296 - 2)

        XCTAssertEqual(StageLayout.columns(width: 1180).side, 296)
        let middling = StageLayout.columns(width: 1179)
        XCTAssertEqual(middling.side, 248)
        XCTAssertTrue(middling.sideHasColumn)
        XCTAssertTrue(StageLayout.columns(width: 980).sideHasColumn)

        let narrow = StageLayout.columns(width: 979)
        XCTAssertFalse(narrow.sideHasColumn, "under 980 the side opens over the view when asked for")
        XCTAssertEqual(narrow.shelf, 248)
        XCTAssertEqual(narrow.view, 979 - 248 - 1)

        for width in stride(from: CGFloat(980), through: 2000, by: 20) {
            XCTAssertGreaterThanOrEqual(StageLayout.columns(width: width).view, StageLayout.minimumView, "at \(width)")
        }
        XCTAssertGreaterThanOrEqual(StageLayout.columns(width: 700).view, StageLayout.minimumView)
    }

    func testTheSmallPlanIsFramedExactlyWhenTheRendererDrawsIt() {
        XCTAssertTrue(StageLayout.showsPlan(view: .free, hasModel: true, canDraw: true, width: 420))
        XCTAssertTrue(StageLayout.showsPlan(view: .front, hasModel: true, canDraw: true, width: 900))
        XCTAssertFalse(StageLayout.showsPlan(view: .plan, hasModel: true, canDraw: true, width: 900), "the plan is the view itself")
        XCTAssertFalse(StageLayout.showsPlan(view: .free, hasModel: false, canDraw: true, width: 900))
        XCTAssertFalse(StageLayout.showsPlan(view: .free, hasModel: true, canDraw: false, width: 900))
        XCTAssertFalse(StageLayout.showsPlan(view: .free, hasModel: true, canDraw: true, width: 419))
    }

    func testTheLineUnderBringInSaysWhatOpensAndWhatNeedsBlender() {
        let readable = ["glb", "usdz", "obj", "blend", "fbx"]
        XCTAssertEqual(StageLayout.opensLine(readable: readable, hasBlender: true), "Opens GLB, USDZ, OBJ, BLEND and FBX files.")
        XCTAssertEqual(StageLayout.opensLine(readable: readable, hasBlender: false),
                       "Opens GLB, USDZ, OBJ, BLEND and FBX files. BLEND and FBX files need Blender on this Mac.")
        XCTAssertEqual(StageLayout.opensLine(readable: ["glb"], hasBlender: false), "Opens GLB files.")
        XCTAssertEqual(StageLayout.opensLine(readable: [], hasBlender: true), "")
        XCTAssertEqual(StageLayout.formats(["glb", "obj"]), "GLB and OBJ")
    }
}
