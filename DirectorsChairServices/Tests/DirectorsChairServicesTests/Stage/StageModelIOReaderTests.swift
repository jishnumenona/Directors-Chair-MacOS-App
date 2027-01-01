import Foundation
import ModelIO
import simd
import XCTest
@testable import DirectorsChairServices

final class StageModelIOReaderTests: XCTestCase {

    // MARK: The desk, in every kind Model I/O reads

    func testDeskUSDZ() throws {
        try assertDesk(StageModelIOReader.read(url: StageFixture.url("desk.usdz")))
    }

    func testDeskUSDC() throws {
        try assertDesk(StageModelIOReader.read(url: StageFixture.url("desk.usdc")))
    }

    func testDeskUSDA() throws {
        try assertDesk(StageModelIOReader.read(url: StageFixture.url("desk.usda")))
    }

    func testEveryUSDSpellingReadsTheSame() throws {
        let usdz = try StageModelIOReader.read(url: StageFixture.url("desk.usdz"))
        XCTAssertEqual(usdz, try StageModelIOReader.read(url: StageFixture.url("desk.usdc")))
        XCTAssertEqual(usdz, try StageModelIOReader.read(url: StageFixture.url("desk.usda")))
    }

    /// Blender wrote this one with Y up. It must be left standing, not turned again.
    func testDeskUSDCThatIsAlreadyYUp() throws {
        let url = try StageFixture.url("desk_yup.usdc")
        let asset = MDLAsset(url: url)
        XCTAssertEqual(asset.upAxis, SIMD3(0, 1, 0), "Model I/O reports the file's own up axis")
        try assertDesk(StageModelIOReader.read(url: url))
    }

    func testModelIOReportsZUpForBlenderUSD() throws {
        for name in ["desk.usdz", "desk.usdc", "desk.usda"] {
            XCTAssertEqual(MDLAsset(url: try StageFixture.url(name)).upAxis, SIMD3(0, 0, 1), name)
        }
        for name in ["desk.obj", "desk.stl", "desk.ply", "desk.abc"] {
            XCTAssertEqual(MDLAsset(url: try StageFixture.url(name)).upAxis, SIMD3(0, 1, 0), name)
        }
    }

    /// Model I/O hands an OBJ back as one mesh; the parts are told apart by the pieces' names.
    /// Roughness comes from the .mtl's Ns the way Blender writes it; an OBJ says nothing of metal.
    func testDeskOBJ() throws {
        let geometry = try StageModelIOReader.read(url: StageFixture.url("desk.obj"))
        try assertDesk(geometry, metallic: false)
        XCTAssertEqual(geometry.materials.map(\.metallic), [0, 0, 0])
    }

    /// STL holds triangles and nothing else: one part named after the file, no materials.
    func testDeskSTL() throws {
        let geometry = try StageModelIOReader.read(url: StageFixture.url("desk.stl"))
        try assertDesk(geometry, named: false)
        XCTAssertEqual(geometry.parts.map(\.name), ["desk"])
        XCTAssertTrue(geometry.materials.isEmpty)
        XCTAssertNil(geometry.parts[0].pieces[0].material)
    }

    /// This PLY has no normals: Model I/O is asked to make them.
    func testDeskPLY() throws {
        let geometry = try StageModelIOReader.read(url: StageFixture.url("desk.ply"))
        try assertDesk(geometry, named: false)
        XCTAssertEqual(geometry.parts.map(\.name), ["desk"])
        XCTAssertTrue(geometry.materials.isEmpty)
        let piece = geometry.parts[0].pieces[0]
        // Every made normal leans the way its triangle faces.
        for first in stride(from: 0, to: piece.indices.count, by: 3) {
            let a = piece.positions[Int(piece.indices[first])]
            let b = piece.positions[Int(piece.indices[first + 1])]
            let c = piece.positions[Int(piece.indices[first + 2])]
            let face = simd_normalize(simd_cross(b - a, c - a))
            for corner in 0..<3 {
                XCTAssertGreaterThan(simd_dot(face, piece.normals[Int(piece.indices[first + corner])]), 0.3)
            }
        }
    }

    /// Alembic keeps the names and the places but not the materials.
    func testDeskAlembic() throws {
        let geometry = try StageModelIOReader.read(url: StageFixture.url("desk.abc"))
        try assertDesk(geometry, coloured: false)
        XCTAssertTrue(geometry.materials.isEmpty)
    }

    // MARK: The crate

    func testCrateUSDZ() throws {
        let geometry = try StageModelIOReader.read(url: StageFixture.url("crate.usdz"))
        try assertCrate(geometry)
        let picture = try XCTUnwrap(geometry.materials.first { $0.name == "Printed" }?.picture)
        XCTAssertEqual(picture, try Data(contentsOf: StageFixture.url("checker.png")), "the picture's own bytes, out of the usdz")
    }

    func testCrateOBJWithItsPictureBeside() throws {
        let geometry = try StageModelIOReader.read(url: StageFixture.url("crate.obj"))
        try assertCrate(geometry)
        let printed = try XCTUnwrap(geometry.materials.first { $0.name == "Printed" })
        XCTAssertEqual(printed.picture, try Data(contentsOf: StageFixture.url("checker.png")))
        assertClose(printed.colour, SIMD4(1, 1, 1, 1), within: 1e-6, "a picture with no Kd is not tinted")
    }

    /// glTF has (0, 0) at the picture's top left; USD and OBJ at the bottom left. After reading,
    /// the same corner of the same box must carry the same coordinate whichever file it came from.
    func testPictureCoordinatesAgreeAcrossFormats() throws {
        let fromGLB = try StageGLBReader.read(url: StageFixture.url("crate.glb"))
        let reference = uvTable(try XCTUnwrap(fromGLB.parts.first { $0.name == "Crate" }))
        XCTAssertEqual(reference.count, 24, "four corners on each of six faces")
        XCTAssertGreaterThan(Set(reference.values.map { "\($0)" }).count, 8, "the layout is not all one point")

        for name in ["crate.usdz", "crate.obj"] {
            let other = try StageModelIOReader.read(url: StageFixture.url(name))
            let table = uvTable(try XCTUnwrap(other.parts.first { $0.name == "Crate" }))
            XCTAssertEqual(Set(table.keys), Set(reference.keys), "\(name): the same corners")
            for (key, uv) in table {
                let want = try XCTUnwrap(reference[key], "\(name): \(key)")
                XCTAssertEqual(uv.x, want.x, accuracy: 1e-3, "\(name) u at \(key)")
                XCTAssertEqual(uv.y, want.y, accuracy: 1e-3, "\(name) v at \(key)")
            }
        }
    }

    /// The way of last resort for a picture: what Model I/O decoded for the asset, written out again as a PNG.
    func testPictureFromModelIOTextureIsTheRightWayUp() throws {
        let asset = MDLAsset(url: try StageFixture.url("crate.usdz"))
        asset.loadTextures()
        var textures: [MDLTexture] = []
        var waiting = (0..<asset.count).map { asset.object(at: $0) }
        while let object = waiting.popLast() {
            waiting += object.children.objects
            for case let submesh as MDLSubmesh in (object as? MDLMesh)?.submeshes ?? [] {
                guard let material = submesh.material else { continue }
                textures += (0..<material.count).compactMap { material[$0]?.textureSamplerValue?.texture }
            }
        }
        let texture = try XCTUnwrap(textures.first, "Model I/O loaded no texture for the crate")
        let png = try XCTUnwrap(StageModelIOReader.picture(from: texture))
        XCTAssertTrue(StageReadSupport.isPNGOrJPEG(png))
        let size = try XCTUnwrap(pictureSize(png))
        XCTAssertEqual(size.width, 64)
        XCTAssertEqual(size.height, 64)
        let original = try Data(contentsOf: StageFixture.url("checker.png"))
        XCTAssertEqual(pixel(of: original, x: 2, y: 2), SIMD3(200, 60, 40), "only the top left quarter is red")
        for (x, y) in [(2, 2), (61, 2), (2, 61), (61, 61)] {
            let got = try XCTUnwrap(pixel(of: png, x: x, y: y)), want = try XCTUnwrap(pixel(of: original, x: x, y: y))
            XCTAssertLessThanOrEqual(simd_reduce_max(simd_abs(got &- want)), 12, "pixel \(x),\(y): \(got) is not \(want)")
        }
    }

    func testFileInsideAUSDZ() throws {
        let archive = try StageFixture.url("crate.usdz")
        XCTAssertEqual(StageModelIOReader.file(named: "textures/checker.png", inArchive: archive),
                       try Data(contentsOf: StageFixture.url("checker.png")))
        XCTAssertNil(StageModelIOReader.file(named: "textures/missing.png", inArchive: archive))
        XCTAssertNil(StageModelIOReader.file(named: "x", inArchive: try StageFixture.url("desk.obj")), "not a zip")

        // Cut-off and scrambled archives give nil, never a crash.
        let good = try Data(contentsOf: archive)
        let folder = try StageFixture.scratch(self)
        let file = folder.appendingPathComponent("bad.usdz")
        var state: UInt64 = 42
        for round in 0..<300 {
            var bad = round < 100 ? good.prefix(good.count * round / 100) : good
            if round >= 100 {
                for _ in 0..<4 {
                    state = state &* 6364136223846793005 &+ 1442695040888963407
                    let at = bad.count - 1 - Int(state >> 33) % 200
                    bad[at] = UInt8(truncatingIfNeeded: state >> 24)
                }
            }
            try Data(bad).write(to: file)
            _ = StageModelIOReader.file(named: "textures/checker.png", inArchive: file)
        }
    }

    // MARK: Pieces, names

    func testStripHasTwoPieces() throws {
        for name in ["strip.usdz", "strip.obj"] {
            let geometry = try StageModelIOReader.read(url: StageFixture.url(name))
            assertSound(geometry)
            XCTAssertEqual(geometry.parts.map(\.name), ["Strip"], name)
            let pieces = geometry.parts[0].pieces
            XCTAssertEqual(pieces.map(\.triangles), [4, 4], name)
            let names = pieces.compactMap { $0.material.map { geometry.materials[$0].name } }
            XCTAssertEqual(names, ["Red", "Blue"], name)
            assertClose(geometry.materials[0].colour, SIMD4(0.8, 0.1, 0.1, 1), within: 0.02, name)
            assertClose(geometry.materials[1].colour, SIMD4(0.1, 0.1, 0.8, 1), within: 0.02, name)
            assertClose(try XCTUnwrap(geometry.bounds).size, SIMD3(2.0, 0, 0.5), within: 0.002, name)
            for piece in pieces {
                XCTAssertEqual(piece.positions.count, 8, "\(name): each piece carries only its own points")
                for normal in piece.normals { assertClose(normal, SIMD3(0, 1, 0), within: 1e-4, "\(name) faces up") }
            }
        }
    }

    func testTwinsUSDAreNamedAfterTheirObjects() throws {
        let geometry = try StageModelIOReader.read(url: StageFixture.url("twins.usda"))
        assertSound(geometry)
        XCTAssertEqual(Set(geometry.parts.map(\.name)), ["Left", "Right"], "the object's name, not the shared mesh's (“Box”)")
        for part in geometry.parts {
            assertClose(try XCTUnwrap(part.bounds).centre, SIMD3(part.name == "Left" ? -1 : 1, 0.2, 0), within: 0.002)
            XCTAssertNil(part.pieces[0].material)
        }
    }

    func testBareOBJWithSquaresAndNoNormals() throws {
        let folder = try StageFixture.scratch(self)
        let file = folder.appendingPathComponent("floor tile.obj")
        try Data("v 0 0 0\nv 1 0 0\nv 1 0 -1\nv 0 0 -1\nf 1 2 3 4\n".utf8).write(to: file)
        let geometry = try StageModelIOReader.read(url: file)
        assertSound(geometry)
        XCTAssertEqual(geometry.parts.map(\.name), ["floor tile"], "named after the file when the OBJ names nothing")
        XCTAssertEqual(geometry.triangles, 2)
        XCTAssertTrue(geometry.materials.isEmpty)
        let piece = geometry.parts[0].pieces[0]
        XCTAssertNil(piece.material)
        XCTAssertTrue(piece.uvs.isEmpty)
        for normal in piece.normals { assertClose(normal, SIMD3(0, 1, 0), within: 1e-4) }
    }

    func testSubmeshShapesBecomeTriangles() throws {
        let allocator = MDLMeshBufferDataAllocator()
        func submesh(_ order: [UInt16], _ type: MDLGeometryType) -> MDLSubmesh {
            let buffer = allocator.newBuffer(with: order.withUnsafeBytes { Data($0) }, type: .index)
            return MDLSubmesh(indexBuffer: buffer, indexCount: order.count, indexType: .uInt16, geometryType: type, material: nil)
        }
        XCTAssertEqual(StageModelIOReader.triangles(of: submesh([0, 1, 2, 3, 4, 5, 6, 7], .quads), vertexCount: 8),
                       [0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7])
        XCTAssertEqual(StageModelIOReader.triangles(of: submesh([0, 1, 2, 3, 4], .triangleStrips), vertexCount: 5),
                       [0, 1, 2, 2, 1, 3, 2, 3, 4])
        XCTAssertEqual(StageModelIOReader.triangles(of: submesh([0, 1, 2, 2, 1, 3, 9], .triangles), vertexCount: 10),
                       [0, 1, 2, 2, 1, 3], "a stray index at the end is dropped")
        XCTAssertEqual(StageModelIOReader.triangles(of: submesh([0, 1, 2, 3], .lines), vertexCount: 4), [])
        XCTAssertEqual(StageModelIOReader.triangles(of: submesh([0, 1, 2], .points), vertexCount: 3), [])
        XCTAssertEqual(StageModelIOReader.triangles(of: submesh([0, 1, 8], .triangles), vertexCount: 8), [], "an index with no point")
        XCTAssertEqual(StageModelIOReader.triangles(of: submesh([0, 1], .triangles), vertexCount: 8), [])
    }

    // MARK: The .mtl reader

    func testMTLValues() throws {
        let folder = try StageFixture.scratch(self)
        try Data(contentsOf: StageFixture.url("checker.png")).write(to: folder.appendingPathComponent("my picture.png"))
        let text = """
        # a comment
        newmtl Painted Wood
        Kd 0.5 0.25 0.125
        d 0.75
        Ns 250
        map_Kd -s 1 1 1 -clamp on my picture.png

        newmtl Metal
        \tKd 2 -1 0.5
        Pr 0.2
        Ns 1000
        Pm 0.9
        Tr 0.1
        map_Kd gone.png
        newmtl Bare
        map_Kd my picture.png
        """
        let materials = StageModelIOReader.parse(mtl: text, folder: folder)
        XCTAssertEqual(materials.map(\.name), ["Painted Wood", "Metal", "Bare"])
        XCTAssertEqual(materials[0].colour, SIMD4(0.5, 0.25, 0.125, 0.75))
        XCTAssertEqual(materials[0].roughness, 0.5, accuracy: 1e-5, "Ns 250 is roughness 0.5 the way Blender writes it")
        XCTAssertEqual(materials[0].metallic, 0)
        XCTAssertNotNil(materials[0].picture, "options before the name are stepped over, and the name may hold a space")
        XCTAssertEqual(materials[1].colour, SIMD4(1, 0, 0.5, 0.9), "kept within 0...1")
        XCTAssertEqual(materials[1].roughness, 0.2, accuracy: 1e-6, "Pr wins over Ns")
        XCTAssertEqual(materials[1].metallic, 0.9, accuracy: 1e-6)
        XCTAssertNil(materials[1].picture, "a picture that is not there is left out")
        XCTAssertEqual(materials[2].colour, SIMD4(1, 1, 1, 1), "a picture with no colour is shown as it is")
        XCTAssertTrue(StageModelIOReader.parse(mtl: "Kd 1 1 1\nnonsense\n\u{0}\u{1}", folder: folder).isEmpty)
    }

    // MARK: Files that cannot be read

    func testBrokenFilesThrowInPlainWords() throws {
        let folder = try StageFixture.scratch(self)
        var generator = SystemRandomNumberGenerator()
        let noise = Data((0..<3000).map { _ in UInt8.random(in: 0...255, using: &generator) })

        for kind in ["usdz", "usdc", "usda", "usd", "obj", "stl", "abc"] {
            let file = folder.appendingPathComponent("noise.\(kind)")
            try noise.write(to: file)
            assertThrowsReadError(try StageModelIOReader.read(url: file), containing: "noise.\(kind)")
        }
        let empty = folder.appendingPathComponent("empty.usda")
        try Data().write(to: empty)
        assertThrowsReadError(try StageModelIOReader.read(url: empty), containing: "could not be read")

        let cut = folder.appendingPathComponent("cut.usdc")
        try Data(contentsOf: StageFixture.url("desk.usdc")).prefix(2000).write(to: cut)
        assertThrowsReadError(try StageModelIOReader.read(url: cut), containing: "damaged or cut off")

        assertThrowsReadError(try StageModelIOReader.read(url: folder.appendingPathComponent("nothing.usdz")), containing: "could not be opened")

        let other = folder.appendingPathComponent("notes.txt")
        try Data("hello".utf8).write(to: other)
        assertThrowsReadError(try StageModelIOReader.read(url: other), containing: "not a kind of model")

        // Points and no faces: nothing to draw.
        let points = folder.appendingPathComponent("points.obj")
        try Data("v 0 0 0\nv 1 0 0\nv 0 1 0\n".utf8).write(to: points)
        assertThrowsReadError(try StageModelIOReader.read(url: points))
    }
}
