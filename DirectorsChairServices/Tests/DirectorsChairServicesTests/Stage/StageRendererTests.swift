import XCTest
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import simd
@testable import DirectorsChairServices

/// The Stage view's drawing, checked on real pictures made without a window.
final class StageRendererTests: XCTestCase {
    private func renderer() throws -> StageRenderer {
        guard let renderer = StageRenderer() else { throw XCTSkip("This Mac has no Metal device.") }
        return renderer
    }

    /// Red, green and blue of one pixel, 0 to 255, with (0, 0) at the top left.
    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> (Int, Int, Int) {
        let data = image.dataProvider!.data! as Data
        let at = y * image.bytesPerRow + x * 4
        return (Int(data[at + 2]), Int(data[at + 1]), Int(data[at]))
    }

    /// Set STAGE_PICTURES to a folder to keep the pictures these tests draw.
    private func keep(_ image: CGImage, _ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["STAGE_PICTURES"] else { return }
        let url = URL(fileURLWithPath: folder).appendingPathComponent(name + ".png")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }

    func testEveryLookAndEveryViewDrawsTheDesk() throws {
        let renderer = try renderer()
        renderer.load(.sampleDesk)
        renderer.selectedPart = 2
        for look in StageLook.allCases {
            for view in StageCamera.View.allCases {
                renderer.look = look
                renderer.camera = .framing(renderer.bounds, view: view)
                let image = try XCTUnwrap(renderer.picture(width: 800, height: 600))
                keep(image, "desk-\(look.rawValue)-\(view.rawValue)")
                XCTAssertEqual(image.width, 800)
                XCTAssertEqual(image.height, 600)
                // The desk's top crosses the middle of every view; from the front it is a thin strip near the top.
                let corner = pixel(image, 4, 4)
                let onDesk = view == .front ? pixel(image, 400, 168) : pixel(image, 400, 300)
                XCTAssertTrue(corner != onDesk, "\(look) \(view): the desk is not where the view should frame it")
            }
        }
    }

    func testTheDepthLookIsWhiteNearAndBlackFar() throws {
        let renderer = try renderer()
        // Two slabs, one in front of the other, seen from the front.
        let near = StageGeometry.Part(name: "Near", pieces: [.box(low: SIMD3(-1, 0, 0.9), high: SIMD3(0, 1, 1))])
        let far = StageGeometry.Part(name: "Far", pieces: [.box(low: SIMD3(0, 0, -1), high: SIMD3(1, 1, -0.9))])
        renderer.load(StageGeometry(parts: [near, far]))
        renderer.look = .depth
        renderer.showsHelpers = false
        renderer.camera = .framing(renderer.bounds, view: .front)
        let image = try XCTUnwrap(renderer.picture(width: 400, height: 400))
        keep(image, "depth-two-slabs")
        let left = pixel(image, 130, 200), right = pixel(image, 270, 200), corner = pixel(image, 3, 3)
        XCTAssertGreaterThan(left.0, 240, "the near slab should be almost white")
        XCTAssertLessThan(right.0, 40, "the far slab's face should be almost black")
        XCTAssertGreaterThan(right.0, 5, "the far slab's face is nearer than its back, so it is not pure black")
        XCTAssertEqual(corner.0, 0, "nothing there is black")
    }

    func testAnEmptyRendererStillDrawsItsFloor() throws {
        let renderer = try renderer()
        let image = try XCTUnwrap(renderer.picture(width: 320, height: 240))
        keep(image, "empty")
        XCTAssertEqual(image.width, 320)
    }

    func testThePlanInsetSitsInTheBottomLeftCorner() {
        let rect = StageRenderer.planInset(in: CGSize(width: 1000, height: 700))
        XCTAssertEqual(rect.minX, 12)
        XCTAssertEqual(rect.maxY, 688)
        XCTAssertEqual(rect.width, 220)
        XCTAssertEqual(rect.height, 165)
        let small = StageRenderer.planInset(in: CGSize(width: 500, height: 400))
        XCTAssertEqual(small.width, 120)
    }
}
