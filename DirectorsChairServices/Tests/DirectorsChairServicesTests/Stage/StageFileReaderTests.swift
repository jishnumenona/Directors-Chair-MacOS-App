import Foundation
import simd
import XCTest
@testable import DirectorsChairServices

final class StageFileReaderTests: XCTestCase {

    private func piece(_ points: [SIMD3<Float>] = [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                       indices: [UInt32] = [0, 1, 2]) -> StageGeometry.Piece {
        StageGeometry.Piece(positions: points, normals: [SIMD3<Float>](repeating: SIMD3(0, 0, 1), count: points.count), indices: indices)
    }

    func testTheListsOfKinds() {
        XCTAssertEqual(StageFileReader.readable, ["glb", "gltf", "usdz", "usd", "usda", "usdc", "obj", "stl", "ply", "abc", "blend", "fbx"])
        XCTAssertEqual(StageFileReader.needsBlender, ["blend", "fbx"])
        XCTAssertTrue(StageFileReader.needsBlender.allSatisfy(StageFileReader.readable.contains))
    }

    func testTidyingNamesAndEmptyPieces() throws {
        let geometry = StageGeometry(parts: [
            .init(name: "Leg", pieces: [piece()]),
            .init(name: "Leg", pieces: [piece(), piece(indices: [])]),
            .init(name: "Leg 2", pieces: [piece()]),
            .init(name: "Empty", pieces: [piece(indices: []), piece(indices: [0, 1])]),
            .init(name: "  ", pieces: [piece()]),
            .init(name: "Leg", pieces: [piece()]),
            .init(name: "Nothing", pieces: []),
        ], materials: [.init(name: "Kept")])
        let tidy = try StageFileReader.tidied(geometry)
        XCTAssertEqual(tidy.parts.map(\.name), ["Leg", "Leg 3", "Leg 2", "Part 4", "Leg 4"],
                       "a name that is taken gets the next free number; a part with no triangles goes")
        XCTAssertEqual(tidy.parts[1].pieces.count, 1, "the piece with no triangles goes")
        XCTAssertEqual(Set(tidy.parts.map(\.name)).count, tidy.parts.count)
        XCTAssertEqual(tidy.materials.map(\.name), ["Kept"])
    }

    func testPointsThatAreNotNumbersAreRefused() {
        for bad in [Float.nan, .infinity, -.infinity] {
            let geometry = StageGeometry(parts: [.init(name: "A", pieces: [piece([SIMD3(0, 0, 0), SIMD3(1, bad, 0), SIMD3(0, 1, 0)])])])
            XCTAssertThrowsError(try StageFileReader.tidied(geometry)) { error in
                XCTAssertEqual((error as? StageReadError)?.message.contains("points that are not numbers"), true, "\(error)")
            }
        }
    }

    func testNothingLeftIsRefused() {
        XCTAssertThrowsError(try StageFileReader.tidied(StageGeometry())) { XCTAssertTrue($0 is StageReadError) }
        let hollow = StageGeometry(parts: [.init(name: "A", pieces: [piece(indices: [])])])
        XCTAssertThrowsError(try StageFileReader.tidied(hollow)) { error in
            XCTAssertEqual(error as? StageReadError, StageReadError.noSurfaces)
        }
    }

    func testAGLBWithNaNPointsIsRefusedAtTheDoor() throws {
        let builder = StageGLBBuilder()
        let json = StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": builder.floats([0, 0, 0, 1, .nan, 0, 0, 1, 0])]]])
        let folder = try StageFixture.scratch(self)
        let file = folder.appendingPathComponent("nan.glb")
        try builder.glb(json).write(to: file)
        XCTAssertNoThrow(try StageGLBReader.read(url: file), "the reader itself passes the numbers on")
        XCTAssertThrowsError(try StageFileReader.read(url: file, scratch: folder)) { error in
            XCTAssertEqual(error as? StageReadError, StageReadError.notNumbers)
        }
    }

    /// Every kind that needs no Blender goes through the one door and comes out the same desk.
    func testTheDoorReadsEveryDeskThatNeedsNoBlender() throws {
        let scratch = try StageFixture.scratch(self)
        for name in ["desk.glb", "desk.gltf", "desk.usdz", "desk.usdc", "desk.usda", "desk.obj", "desk.stl", "desk.ply", "desk.abc"] {
            let result = try StageFileReader.read(url: StageFixture.url(name), scratch: scratch)
            XCTAssertNil(result.converted, name)
            let bounds = try XCTUnwrap(result.geometry.bounds, name)
            assertClose(bounds.size, SIMD3(1.8, 0.75, 0.9), within: 0.002, name)
            XCTAssertEqual(bounds.low.y, 0, accuracy: 0.002, name)
            XCTAssertEqual(result.geometry.triangles, 72, name)
            assertSound(result.geometry)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scratch.path), [], "nothing is written when Blender is not needed")
    }

    func testTheExtensionMayBeInCapitals() throws {
        let scratch = try StageFixture.scratch(self)
        let copy = scratch.appendingPathComponent("DESK.GLB")
        try FileManager.default.copyItem(at: StageFixture.url("desk.glb"), to: copy)
        XCTAssertEqual(try StageFileReader.read(url: copy, scratch: scratch).geometry.triangles, 72)
    }

    /// A way to try the readers on real files without writing code:
    ///
    ///     STAGE_SMOKE_FILES="/path/a.glb:/path/b.usdz" swift test --filter testFilesNamedInTheEnvironment
    ///
    /// It prints what each file came out as and fails only if a reader throws something other than
    /// a StageReadError. It is skipped when the variable is not set.
    func testFilesNamedInTheEnvironment() throws {
        guard let list = ProcessInfo.processInfo.environment["STAGE_SMOKE_FILES"], !list.isEmpty else {
            throw XCTSkip("set STAGE_SMOKE_FILES to a colon-separated list of model files to try them")
        }
        let scratch = try StageFixture.scratch(self)
        for path in list.split(separator: ":").map(String.init) {
            let url = URL(fileURLWithPath: path)
            let start = Date()
            do {
                let geometry = try StageFileReader.read(url: url, scratch: scratch).geometry
                let took = Date().timeIntervalSince(start)
                assertSound(geometry)
                let bounds = geometry.bounds
                let pictures = geometry.materials.filter { $0.picture != nil }.count
                let uvs = geometry.parts.flatMap(\.pieces).filter { !$0.uvs.isEmpty }.count
                print(String(format: "STAGE-SMOKE %@: %d parts, %d pieces (%d with uvs), %d triangles, %d materials (%d with pictures), size %@, low y %.3f, %.3f s",
                             url.lastPathComponent, geometry.parts.count, geometry.drawCalls, uvs, geometry.triangles,
                             geometry.materials.count, pictures, "\(bounds?.size ?? .zero)", bounds?.low.y ?? 0, took))
                print("STAGE-SMOKE   parts: \(geometry.parts.prefix(8).map(\.name))  materials: \(geometry.materials.prefix(6).map { "\($0.name) \($0.colour) r\($0.roughness) m\($0.metallic)" })")
            } catch let error as StageReadError {
                print("STAGE-SMOKE \(url.lastPathComponent): refused: \(error.message)")
            }
        }
    }

    func testKindsThatCannotBeOpened() throws {
        let scratch = try StageFixture.scratch(self)
        let text = scratch.appendingPathComponent("notes.txt")
        try Data("hello".utf8).write(to: text)
        XCTAssertThrowsError(try StageFileReader.read(url: text, scratch: scratch)) { error in
            let message = (error as? StageReadError)?.message ?? ""
            XCTAssertTrue(message.contains("A .txt file cannot be opened"), message)
            XCTAssertTrue(message.contains(".glb") && message.contains(".fbx"), message)
        }
        XCTAssertThrowsError(try StageFileReader.read(url: scratch.appendingPathComponent("README"), scratch: scratch)) { error in
            XCTAssertEqual((error as? StageReadError)?.message.contains("no extension"), true)
        }
    }
}
