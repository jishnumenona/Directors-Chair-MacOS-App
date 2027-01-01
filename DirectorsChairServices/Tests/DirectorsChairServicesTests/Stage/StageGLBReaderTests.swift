import CoreGraphics
import Foundation
import ImageIO
import simd
import XCTest
@testable import DirectorsChairServices

final class StageGLBReaderTests: XCTestCase {

    // One triangle in the floor plane, counter-clockwise seen from +Z.
    private let corners: [Float] = [0, 0, 0, 1, 0, 0, 0, 1, 0]

    private func triangle(indexType: Int?) throws -> Data {
        let builder = StageGLBBuilder()
        var primitive: [String: Any] = ["attributes": ["POSITION": builder.floats(corners)]]
        switch indexType {
        case 5121: primitive["indices"] = builder.accessor([UInt8](arrayLiteral: 0, 1, 2), componentType: 5121, type: "SCALAR")
        case 5123: primitive["indices"] = builder.accessor([UInt16](arrayLiteral: 0, 1, 2), componentType: 5123, type: "SCALAR")
        case 5125: primitive["indices"] = builder.accessor([UInt32](arrayLiteral: 0, 1, 2), componentType: 5125, type: "SCALAR")
        default: break
        }
        return try builder.glb(StageGLBBuilder.scene(primitives: [primitive]))
    }

    // MARK: Files written by hand

    func testSingleTriangleWithEveryIndexSize() throws {
        for indexType in [5121, 5123, 5125, nil] as [Int?] {
            let geometry = try StageGLBReader.read(glb: triangle(indexType: indexType))
            assertSound(geometry)
            XCTAssertEqual(geometry.parts.count, 1)
            XCTAssertEqual(geometry.parts[0].name, "Part 1", "no node or mesh name")
            let piece = geometry.parts[0].pieces[0]
            XCTAssertEqual(piece.indices, [0, 1, 2], "index type \(String(describing: indexType))")
            XCTAssertEqual(piece.positions, [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)])
            XCTAssertEqual(piece.normals, [SIMD3<Float>](repeating: SIMD3(0, 0, 1), count: 3), "normals are made when the file has none")
            XCTAssertTrue(piece.uvs.isEmpty)
            XCTAssertNil(piece.material)
            XCTAssertTrue(geometry.materials.isEmpty)
        }
    }

    func testStripAndFan() throws {
        // A unit square as a strip, then as a fan.
        let square: [Float] = [0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 1, 0]
        let strip = StageGLBBuilder()
        let stripData = try strip.glb(StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": strip.floats(square)], "mode": 5]]))
        let stripPiece = try StageGLBReader.read(glb: stripData).parts[0].pieces[0]
        XCTAssertEqual(stripPiece.indices, [0, 1, 2, 2, 1, 3])
        XCTAssertEqual(stripPiece.normals, [SIMD3<Float>](repeating: SIMD3(0, 0, 1), count: 4), "both triangles face +Z")

        let fan = StageGLBBuilder()
        let order = fan.accessor([UInt16](arrayLiteral: 0, 1, 3, 2), componentType: 5123, type: "SCALAR")
        let fanData = try fan.glb(StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": fan.floats(square)], "indices": order, "mode": 6]]))
        let fanPiece = try StageGLBReader.read(glb: fanData).parts[0].pieces[0]
        XCTAssertEqual(fanPiece.indices, [0, 1, 3, 0, 3, 2])
        XCTAssertEqual(fanPiece.normals, [SIMD3<Float>](repeating: SIMD3(0, 0, 1), count: 4))
    }

    func testPointsAndLinesAreSkipped() throws {
        let builder = StageGLBBuilder()
        let position = builder.floats(corners)
        let onlyLines = try builder.glb(StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": position], "mode": 1]]))
        assertThrowsReadError(try StageGLBReader.read(glb: onlyLines), containing: "no surfaces")

        let mixed = try builder.glb(StageGLBBuilder.scene(primitives: [
            ["attributes": ["POSITION": position], "mode": 0],
            ["attributes": ["POSITION": position]],
            ["attributes": ["POSITION": position], "mode": 3],
        ]))
        let geometry = try StageGLBReader.read(glb: mixed)
        XCTAssertEqual(geometry.parts[0].pieces.count, 1)
        XCTAssertEqual(geometry.triangles, 1)
    }

    func testNodeTransformsAreBakedDownTheTree() throws {
        let builder = StageGLBBuilder()
        let primitive: [String: Any] = ["attributes": ["POSITION": builder.floats(corners)]]
        // Parent: move (10, 0, 0), quarter turn about Y, double. Child: move (1, 0, 0).
        let half = Float(0.5).squareRoot()
        let json: [String: Any] = [
            "scenes": [["nodes": [0]]],
            "nodes": [
                ["name": "Rig", "children": [1], "translation": [10, 0, 0], "rotation": [0, half, 0, half], "scale": [2, 2, 2]],
                ["name": "Leaf", "mesh": 0, "translation": [1, 0, 0]],
            ],
            "meshes": [["name": "MeshName", "primitives": [primitive]]],
        ]
        let geometry = try StageGLBReader.read(glb: builder.glb(json))
        assertSound(geometry)
        XCTAssertEqual(geometry.parts.map(\.name), ["Leaf"])
        let piece = geometry.parts[0].pieces[0]
        // A quarter turn about Y takes +X to -Z. Child point p -> 10 + 2 * R(p + (1, 0, 0)).
        let expected: [SIMD3<Float>] = [SIMD3(10, 0, -2), SIMD3(10, 0, -4), SIMD3(10, 2, -2)]
        for (got, want) in zip(piece.positions, expected) { assertClose(got, want, within: 1e-5) }
        for normal in piece.normals { assertClose(normal, SIMD3(1, 0, 0), within: 1e-5, "+Z turns to +X") }
        XCTAssertEqual(piece.indices, [0, 1, 2], "no mirror, so the order stays")
    }

    func testMatrixNodeThatMirrorsReversesTheTriangles() throws {
        let builder = StageGLBBuilder()
        let position = builder.floats(corners)
        let normal = builder.floats([0, 0, 1, 0, 0, 1, 0, 0, 1])
        // Column-major: scale (-1, 3, 1), then move (5, 0, 0).
        let matrix: [Float] = [-1, 0, 0, 0, 0, 3, 0, 0, 0, 0, 1, 0, 5, 0, 0, 1]
        let json = StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": position, "NORMAL": normal]]],
                                         node: ["name": "Flipped", "matrix": matrix])
        let piece = try StageGLBReader.read(glb: builder.glb(json)).parts[0].pieces[0]
        XCTAssertEqual(piece.positions, [SIMD3(5, 0, 0), SIMD3(4, 0, 0), SIMD3(5, 3, 0)])
        XCTAssertEqual(piece.indices, [0, 2, 1])
        let a = piece.positions[0], b = piece.positions[2], c = piece.positions[1]
        XCTAssertGreaterThan(simd_cross(b - a, c - a).z, 0, "the front still faces +Z")
        for normal in piece.normals { assertClose(normal, SIMD3(0, 0, 1), within: 1e-6) }
    }

    func testNormalsGoByTheInverseTranspose() throws {
        // A slope facing (1, 1, 0); stretched 4x along X its normal leans towards Y.
        let builder = StageGLBBuilder()
        let position = builder.floats([1, 0, 0, 0, 1, 0, 1, 0, 1])
        let tilt = Float(0.5).squareRoot()
        let normal = builder.floats([tilt, tilt, 0, tilt, tilt, 0, tilt, tilt, 0])
        let json = StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": position, "NORMAL": normal]]],
                                         node: ["scale": [4, 1, 1]])
        let piece = try StageGLBReader.read(glb: builder.glb(json)).parts[0].pieces[0]
        let a = piece.positions[0], b = piece.positions[1], c = piece.positions[2]
        let face = simd_normalize(simd_cross(b - a, c - a))
        for normal in piece.normals {
            XCTAssertEqual(abs(simd_dot(normal, face)), 1, accuracy: 1e-4, "the normal is still square to the face")
            XCTAssertEqual(simd_length(normal), 1, accuracy: 1e-5)
        }
    }

    func testInterleavedStrideOffsetsAndNormalisedNumbers() throws {
        // Position (3 floats) + normal (3 floats) interleaved with 4 spare bytes: a stride of 28.
        let builder = StageGLBBuilder()
        var interleaved = Data([0xAA, 0xBB, 0xCC, 0xDD])  // four bytes the accessors skip
        let points: [[Float]] = [[0, 0, 0], [2, 0, 0], [0, 2, 0]]
        for point in points {
            interleaved.append(point.withUnsafeBytes { Data($0) })
            interleaved.append(([0, 0, 1] as [Float]).withUnsafeBytes { Data($0) })
            interleaved.append(Data([1, 2, 3, 4]))
        }
        let view = builder.view(interleaved, stride: 28)
        let position = builder.accessor(view: view, offset: 4, count: 3, componentType: 5126, type: "VEC3")
        let normal = builder.accessor(view: view, offset: 16, count: 3, componentType: 5126, type: "VEC3")
        let uvBytes = builder.accessor([UInt8](arrayLiteral: 0, 0, 255, 0, 0, 255), componentType: 5121, type: "VEC2", normalized: true)
        let uvShorts = builder.accessor([UInt16](arrayLiteral: 0, 0, 65535, 0, 0, 32768), componentType: 5123, type: "VEC2", normalized: true)

        let json: [String: Any] = [
            "scenes": [["nodes": [0]]],
            "nodes": [["mesh": 0]],
            "meshes": [["primitives": [
                ["attributes": ["POSITION": position, "NORMAL": normal, "TEXCOORD_0": uvBytes], "material": 0],
                ["attributes": ["POSITION": position, "NORMAL": normal, "TEXCOORD_0": uvBytes, "TEXCOORD_1": uvShorts], "material": 1],
            ]]],
            "materials": [
                ["name": "First"],
                ["name": "Second", "pbrMetallicRoughness": ["baseColorTexture": ["index": 0, "texCoord": 1]]],
            ],
            "textures": [["source": 0]],
            "images": [["uri": "data:image/webp;base64,UklGRg=="]],
        ]
        let geometry = try StageGLBReader.read(glb: builder.glb(json))
        assertSound(geometry)
        let first = geometry.parts[0].pieces[0], second = geometry.parts[0].pieces[1]
        XCTAssertEqual(first.positions, [SIMD3(0, 0, 0), SIMD3(2, 0, 0), SIMD3(0, 2, 0)])
        XCTAssertEqual(first.normals, [SIMD3<Float>](repeating: SIMD3(0, 0, 1), count: 3))
        XCTAssertEqual(first.uvs, [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1)], "bytes 0...255 become 0...1, not flipped")
        XCTAssertEqual(second.uvs[1], SIMD2(1, 0))
        XCTAssertEqual(second.uvs[2].y, 32768.0 / 65535.0, accuracy: 1e-6, "the set the picture names is used")

        // glTF's defaults when a material says nothing: white, fully rough, fully metal.
        XCTAssertEqual(geometry.materials.map(\.name), ["First", "Second"])
        XCTAssertEqual(geometry.materials[0].colour, SIMD4(1, 1, 1, 1))
        XCTAssertEqual(geometry.materials[0].roughness, 1)
        XCTAssertEqual(geometry.materials[0].metallic, 1)
        XCTAssertNil(geometry.materials[1].picture, "a picture that does not decode is left out")
    }

    func testMaterialValuesPictureAndOldSpecularGlossiness() throws {
        let png = try Data(contentsOf: StageFixture.url("checker.png"))
        let builder = StageGLBBuilder()
        let position = builder.floats(corners)
        let pictureView = builder.view(png)
        let json: [String: Any] = [
            "scene": 0,
            "scenes": [["nodes": [0]]],
            "nodes": [["mesh": 0, "name": "Thing"]],
            "meshes": [["primitives": [
                ["attributes": ["POSITION": position], "material": 2],
                ["attributes": ["POSITION": position], "material": 1],
                ["attributes": ["POSITION": position], "material": 2],
                ["attributes": ["POSITION": position], "material": 99],
            ]]],
            "materials": [
                ["name": "Unused"],
                ["name": "Old", "extensions": ["KHR_materials_pbrSpecularGlossiness": [
                    "diffuseFactor": [0.1, 0.2, 0.3, 0.5], "glossinessFactor": 0.75, "diffuseTexture": ["index": 1]]]],
                ["name": "New", "pbrMetallicRoughness": [
                    "baseColorFactor": [0.25, 0.5, 0.75, 1], "roughnessFactor": 0.4, "metallicFactor": 0.1,
                    "baseColorTexture": ["index": 0]]],
            ],
            "textures": [["source": 0], ["source": 1]],
            "images": [
                ["bufferView": pictureView, "mimeType": "image/png"],
                ["uri": "data:image/png;base64," + png.base64EncodedString()],
            ],
        ]
        let geometry = try StageGLBReader.read(glb: builder.glb(json))
        XCTAssertEqual(geometry.materials.map(\.name), ["New", "Old"], "only the materials in use, in the order first met")
        XCTAssertEqual(geometry.parts[0].pieces.map(\.material), [0, 1, 0, nil])
        let new = geometry.materials[0], old = geometry.materials[1]
        XCTAssertEqual(new.colour, SIMD4(0.25, 0.5, 0.75, 1))
        XCTAssertEqual(new.roughness, 0.4, accuracy: 1e-6)
        XCTAssertEqual(new.metallic, 0.1, accuracy: 1e-6)
        XCTAssertEqual(new.picture, png, "the picture's own bytes, from inside the file")
        XCTAssertEqual(old.colour, SIMD4(0.1, 0.2, 0.3, 0.5))
        XCTAssertEqual(old.roughness, 0.25, accuracy: 1e-6)
        XCTAssertEqual(old.metallic, 0)
        XCTAssertEqual(old.picture, png, "the picture's own bytes, from a data URI")
    }

    /// Exporters now often write WebP pictures (EXT_texture_webp), with or without a PNG to fall back on.
    func testWebPPicturesComeOutAsPNG() throws {
        let png = try Data(contentsOf: StageFixture.url("checker.png"))
        // This Mac reads WebP but does not write it, so the WebP is the one Blender put in crate_webp.glb.
        let webp = try webpPicture(inGLB: Data(contentsOf: StageFixture.url("crate_webp.glb")))
        XCTAssertEqual(String(decoding: webp.prefix(4), as: UTF8.self), "RIFF")
        XCTAssertFalse(StageReadSupport.isPNGOrJPEG(webp))

        let builder = StageGLBBuilder()
        let position = builder.floats(corners)
        let webpView = builder.view(webp)
        let pngView = builder.view(png)
        let ktxView = builder.view(Data([0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0]))
        let json: [String: Any] = [
            "scenes": [["nodes": [0]]],
            "nodes": [["mesh": 0]],
            "meshes": [["primitives": [
                ["attributes": ["POSITION": position], "material": 0],
                ["attributes": ["POSITION": position], "material": 1],
                ["attributes": ["POSITION": position], "material": 2],
            ]]],
            "materials": [
                ["name": "OnlyWebP", "pbrMetallicRoughness": ["baseColorTexture": ["index": 0]]],
                ["name": "WebPWithPNG", "pbrMetallicRoughness": ["baseColorTexture": ["index": 1]]],
                ["name": "KTX", "pbrMetallicRoughness": ["baseColorTexture": ["index": 2]]],
            ],
            "textures": [
                ["extensions": ["EXT_texture_webp": ["source": 0]]],
                ["source": 1, "extensions": ["EXT_texture_webp": ["source": 0]]],
                ["extensions": ["KHR_texture_basisu": ["source": 2]]],
            ],
            "images": [
                ["bufferView": webpView, "mimeType": "image/webp"],
                ["bufferView": pngView, "mimeType": "image/png"],
                ["bufferView": ktxView, "mimeType": "image/ktx2"],
            ],
            "extensionsUsed": ["EXT_texture_webp", "KHR_texture_basisu"],
            "extensionsRequired": ["EXT_texture_webp"],
        ]
        let geometry = try StageGLBReader.read(glb: builder.glb(json))
        let made = try XCTUnwrap(geometry.materials[0].picture, "the WebP picture was not turned into a PNG")
        XCTAssertTrue(StageReadSupport.isPNGOrJPEG(made))
        let size = try XCTUnwrap(pictureSize(made))
        XCTAssertEqual(size.width, 64)
        XCTAssertEqual(size.height, 64)
        for (x, y, want) in [(2, 2, SIMD3(200, 60, 40)), (61, 2, SIMD3(40, 90, 200)), (2, 61, SIMD3(40, 90, 200))] {
            let got = try XCTUnwrap(pixel(of: made, x: x, y: y))
            XCTAssertLessThanOrEqual(simd_reduce_max(simd_abs(got &- want)), 12, "pixel \(x),\(y): \(got) is not \(want)")
        }
        XCTAssertEqual(geometry.materials[1].picture, png, "the PNG beside a WebP is used as it is")
        XCTAssertNil(geometry.materials[2].picture, "KTX2 cannot be decoded, so there is no picture")
    }

    /// The bytes of the first picture inside a .glb, found by reading the container by hand.
    private func webpPicture(inGLB data: Data) throws -> Data {
        func word(_ offset: Int) -> Int { Int(data[offset]) | Int(data[offset + 1]) << 8 | Int(data[offset + 2]) << 16 | Int(data[offset + 3]) << 24 }
        let jsonLength = word(12)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data.subdata(in: 20..<(20 + jsonLength))) as? [String: Any])
        let image = try XCTUnwrap((json["images"] as? [[String: Any]])?.first)
        let view = try XCTUnwrap((json["bufferViews"] as? [[String: Any]])?[try XCTUnwrap(image["bufferView"] as? Int)])
        let binStart = 20 + jsonLength + 8
        let offset = binStart + (view["byteOffset"] as? Int ?? 0)
        return data.subdata(in: offset..<(offset + (try XCTUnwrap(view["byteLength"] as? Int))))
    }

    /// The crate as Blender writes it with "WebP" chosen for pictures.
    func testCrateGLBWithAWebPPicture() throws {
        let geometry = try StageGLBReader.read(url: StageFixture.url("crate_webp.glb"))
        try assertCrate(geometry)
        let picture = try XCTUnwrap(geometry.materials.first { $0.name == "Printed" }?.picture)
        XCTAssertEqual(Array(picture.prefix(4)), [0x89, 0x50, 0x4E, 0x47], "it comes out as a PNG")
        for (x, y, want) in [(2, 2, SIMD3(200, 60, 40)), (61, 2, SIMD3(40, 90, 200)), (2, 61, SIMD3(40, 90, 200)), (61, 61, SIMD3(40, 90, 200))] {
            let got = try XCTUnwrap(pixel(of: picture, x: x, y: y))
            XCTAssertLessThanOrEqual(simd_reduce_max(simd_abs(got &- want)), 12, "pixel \(x),\(y): \(got) is not \(want)")
        }
    }

    /// A real Draco file, as Blender writes it with compression switched on.
    func testDracoFileFromBlenderIsRefused() throws {
        assertThrowsReadError(try StageGLBReader.read(url: StageFixture.url("desk_draco.glb")), containing: "Export it again without compression")
    }

    /// A .gltf whose data and picture are both files beside it.
    func testGLTFWithItsPictureInAFileBeside() throws {
        let folder = try StageFixture.scratch(self)
        let png = try Data(contentsOf: StageFixture.url("checker.png"))
        try png.write(to: folder.appendingPathComponent("wood grain.png"))
        let builder = StageGLBBuilder()
        let position = builder.floats(corners)
        let uv = builder.floats([0, 0, 1, 0, 0, 1], type: "VEC2")
        var json = StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": position, "TEXCOORD_0": uv], "material": 0]])
        json["materials"] = [["name": "Wood", "pbrMetallicRoughness": ["baseColorTexture": ["index": 0]]],
                             ["name": "Spare"]]
        json["textures"] = [["source": 0], ["source": 1]]
        json["images"] = [["uri": "wood%20grain.png"], ["uri": "not there.png"]]
        try builder.bin.write(to: folder.appendingPathComponent("data.bin"))
        let file = folder.appendingPathComponent("model.gltf")
        try JSONSerialization.data(withJSONObject: builder.document(json, uri: "data.bin")).write(to: file)

        let geometry = try StageGLBReader.read(url: file)
        XCTAssertEqual(geometry.materials.map(\.name), ["Wood"])
        XCTAssertEqual(geometry.materials[0].picture, png)
        XCTAssertEqual(geometry.parts[0].pieces[0].uvs, [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1)])

        // A picture file that is missing costs the picture, not the model.
        json["images"] = [["uri": "not there.png"]]
        try JSONSerialization.data(withJSONObject: builder.document(json, uri: "data.bin")).write(to: file)
        let without = try StageGLBReader.read(url: file)
        XCTAssertNil(without.materials[0].picture)
        XCTAssertEqual(without.triangles, 1)
    }

    func testGLTFTextWithItsDataInside() throws {
        let builder = StageGLBBuilder()
        let order = builder.accessor([UInt16](arrayLiteral: 0, 1, 2), componentType: 5123, type: "SCALAR")
        let json = StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": builder.floats(corners)], "indices": order]],
                                         node: ["name": "Inline"])
        let text = try builder.gltf(json)
        XCTAssertEqual(try StageGLBReader.read(glb: text).parts.map(\.name), ["Inline"], "JSON text is accepted in memory too")

        let folder = try StageFixture.scratch(self)
        let file = folder.appendingPathComponent("inline.gltf")
        try text.write(to: file)
        XCTAssertEqual(try StageGLBReader.read(url: file).triangles, 1)
    }

    func testScenesAndRoots() throws {
        let builder = StageGLBBuilder()
        let primitive: [String: Any] = ["attributes": ["POSITION": builder.floats(corners)]]
        let nodes: [[String: Any]] = [["name": "A", "mesh": 0], ["name": "B", "mesh": 0], ["name": "C", "mesh": 0, "children": [0, 7]]]
        let meshes = [["primitives": [primitive]]]

        let chosen = try StageGLBReader.read(glb: builder.glb(["scene": 1, "scenes": [["nodes": [0]], ["nodes": [1]]], "nodes": nodes, "meshes": meshes]))
        XCTAssertEqual(chosen.parts.map(\.name), ["B"], "only the default scene")

        let every = try StageGLBReader.read(glb: builder.glb(["scenes": [["nodes": [0]], ["nodes": [1]]], "nodes": nodes, "meshes": meshes]))
        XCTAssertEqual(every.parts.map(\.name), ["A", "B"], "every scene when none is the default")

        // No scenes at all: start from the nodes nobody owns. C names a child that is not there.
        let none = try StageGLBReader.read(glb: builder.glb(["nodes": nodes, "meshes": meshes]))
        XCTAssertEqual(none.parts.map(\.name), ["B", "C", "A"])

        // Nodes that name each other in a ring are each read once, and the read ends.
        let ring: [[String: Any]] = [["name": "A", "mesh": 0, "children": [1]], ["name": "B", "mesh": 0, "children": [0, 1]]]
        let looped = try StageGLBReader.read(glb: builder.glb(["scenes": [["nodes": [0, 0]]], "nodes": ring, "meshes": meshes]))
        XCTAssertEqual(looped.parts.map(\.name), ["A", "B"])
    }

    // MARK: Broken files

    func testBrokenContainersThrow() throws {
        let good = try triangle(indexType: 5123)
        XCTAssertNoThrow(try StageGLBReader.read(glb: good))

        assertThrowsReadError(try StageGLBReader.read(glb: Data()), containing: "empty")
        assertThrowsReadError(try StageGLBReader.read(glb: Data([1, 2, 3])), containing: "not a glTF")
        assertThrowsReadError(try StageGLBReader.read(glb: Data("PK\u{3}\u{4} this is a zip, not a model".utf8)), containing: "not a glTF")

        var wrongMagic = good
        wrongMagic[0] = 0x58
        assertThrowsReadError(try StageGLBReader.read(glb: wrongMagic), containing: "not a glTF")

        var versionOne = good
        versionOne[4] = 1
        assertThrowsReadError(try StageGLBReader.read(glb: versionOne), containing: "version 1")

        var longChunk = good
        longChunk.replaceSubrange(12..<16, with: withUnsafeBytes(of: UInt32(good.count * 2).littleEndian) { Data($0) })
        assertThrowsReadError(try StageGLBReader.read(glb: longChunk), containing: "cut off")

        assertThrowsReadError(try StageGLBReader.read(glb: good.prefix(good.count - 10)), containing: "cut off")
        assertThrowsReadError(try StageGLBReader.read(glb: good.prefix(16)), containing: "cut off")

        let noAsset = StageGLBBuilder.container(json: Data(#"{"scenes":[]}"#.utf8), bin: nil)
        assertThrowsReadError(try StageGLBReader.read(glb: noAsset), containing: "not a glTF")
        let notJSON = StageGLBBuilder.container(json: Data("{{{{ nothing".utf8), bin: nil)
        assertThrowsReadError(try StageGLBReader.read(glb: notJSON), containing: "not a glTF")
        let oldText = Data(#"{"asset":{"version":"1.0"}}"#.utf8)
        assertThrowsReadError(try StageGLBReader.read(glb: oldText), containing: "version 1.0")
    }

    func testAccessorReachingPastItsBufferThrows() throws {
        let builder = StageGLBBuilder()
        let view = builder.view(corners.withUnsafeBytes { Data($0) })
        // The view holds three points; this asks for four.
        let tooMany = builder.accessor(view: view, count: 4, componentType: 5126, type: "VEC3")
        assertThrowsReadError(try StageGLBReader.read(glb: builder.glb(StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": tooMany]]]))), containing: "damaged")

        let offsetPastEnd = builder.accessor(view: view, offset: 30, count: 3, componentType: 5126, type: "VEC3")
        assertThrowsReadError(try StageGLBReader.read(glb: builder.glb(StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": offsetPastEnd]]]))), containing: "damaged")

        // A view that itself runs off the end of the file's data.
        var json = builder.document(StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": 0]]]))
        json["bufferViews"] = [["buffer": 0, "byteOffset": 0, "byteLength": 4096]]
        json["accessors"] = [["bufferView": 0, "count": 300, "componentType": 5126, "type": "VEC3"]]
        let data = StageGLBBuilder.container(json: try JSONSerialization.data(withJSONObject: json), bin: builder.bin)
        assertThrowsReadError(try StageGLBReader.read(glb: data), containing: "damaged")

        // Numbers too big to be honest, a negative count, and the wrong kinds of value.
        for bad in [1e300, -3, 2.5] as [Double] {
            json["accessors"] = [["bufferView": 0, "count": bad, "componentType": 5126, "type": "VEC3"]]
            let data = StageGLBBuilder.container(json: try JSONSerialization.data(withJSONObject: json), bin: builder.bin)
            assertThrowsReadError(try StageGLBReader.read(glb: data), containing: "damaged")
        }
        json["accessors"] = [["bufferView": "zero", "count": 3, "componentType": 5126, "type": "VEC3"]]
        assertThrowsReadError(try StageGLBReader.read(glb: StageGLBBuilder.container(json: try JSONSerialization.data(withJSONObject: json), bin: builder.bin)))
    }

    func testIndexThatNamesNoPointThrows() throws {
        let builder = StageGLBBuilder()
        let order = builder.accessor([UInt16](arrayLiteral: 0, 1, 3), componentType: 5123, type: "SCALAR")
        let json = StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": builder.floats(corners)], "indices": order]])
        assertThrowsReadError(try StageGLBReader.read(glb: builder.glb(json)), containing: "points that are not in the file")
    }

    func testCompressedAndPackedFilesSayWhatToDo() throws {
        let builder = StageGLBBuilder()
        let position = builder.floats(corners)
        var json = StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": position]]])
        json["extensionsRequired"] = ["KHR_draco_mesh_compression"]
        json["extensionsUsed"] = ["KHR_draco_mesh_compression"]
        assertThrowsReadError(try StageGLBReader.read(glb: builder.glb(json)), containing: "without compression")
        assertThrowsReadError(try StageGLBReader.read(glb: builder.glb(json)), containing: "Draco")

        json["extensionsRequired"] = ["EXT_meshopt_compression"]
        assertThrowsReadError(try StageGLBReader.read(glb: builder.glb(json)), containing: "without compression")

        // Draco that is used but not marked as required, with no plain copy of the points.
        var draco = builder.document(StageGLBBuilder.scene(primitives: [[
            "attributes": ["POSITION": 0],
            "extensions": ["KHR_draco_mesh_compression": ["bufferView": 0, "attributes": ["POSITION": 0]]],
        ]]))
        draco["accessors"] = [["count": 3, "componentType": 5126, "type": "VEC3"]]
        let dracoData = StageGLBBuilder.container(json: try JSONSerialization.data(withJSONObject: draco), bin: builder.bin)
        assertThrowsReadError(try StageGLBReader.read(glb: dracoData), containing: "without compression")

        var sparse = builder.document(StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": 0]]]))
        sparse["accessors"] = [["count": 3, "componentType": 5126, "type": "VEC3",
                                "sparse": ["count": 1, "indices": ["bufferView": 0, "componentType": 5121], "values": ["bufferView": 0]]]]
        let sparseData = StageGLBBuilder.container(json: try JSONSerialization.data(withJSONObject: sparse), bin: builder.bin)
        assertThrowsReadError(try StageGLBReader.read(glb: sparseData), containing: "plain .glb")
    }

    func testMissingBufferSaysWhichFile() throws {
        let builder = StageGLBBuilder()
        let json = StageGLBBuilder.scene(primitives: [["attributes": ["POSITION": builder.floats(corners)]]])
        let text = try JSONSerialization.data(withJSONObject: builder.document(json, uri: "lost%20data.bin"))
        let folder = try StageFixture.scratch(self)
        let file = folder.appendingPathComponent("model.gltf")
        try text.write(to: file)
        assertThrowsReadError(try StageGLBReader.read(url: file), containing: "“lost data.bin”")
        assertThrowsReadError(try StageGLBReader.read(glb: text), containing: "lost data.bin")

        // Once the file is there, the same model opens.
        try builder.bin.write(to: folder.appendingPathComponent("lost data.bin"))
        XCTAssertEqual(try StageGLBReader.read(url: file).triangles, 1)

        // A .glb whose JSON expects data inside the file, with none there.
        let hollow = StageGLBBuilder.container(json: try JSONSerialization.data(withJSONObject: builder.document(json)), bin: nil)
        assertThrowsReadError(try StageGLBReader.read(glb: hollow), containing: "not inside the file")

        assertThrowsReadError(try StageGLBReader.read(url: folder.appendingPathComponent("nothing.glb")), containing: "could not be opened")
    }

    /// Every shorter copy of a real file, and copies with bytes changed, must throw or read: never crash.
    func testCutAndScrambledFilesNeverCrash() throws {
        let good = try Data(contentsOf: StageFixture.url("crate.glb"))
        var thrown = 0
        for length in 0..<good.count {
            do { _ = try StageGLBReader.read(glb: good.prefix(length)) } catch is StageReadError { thrown += 1 }
        }
        XCTAssertEqual(thrown, good.count, "every cut-off copy is refused")

        var state: UInt64 = 0x5DEECE66D
        func next() -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int(state >> 33)
        }
        var read = 0, refused = 0
        for _ in 0..<1500 {
            var bad = good
            for _ in 0..<(1 + next() % 3) {
                let at = 20 + next() % (bad.count - 20)  // past the header, so the JSON and the data take the damage
                let digits = Array("0123456789".utf8)
                bad[at] = next() % 2 == 0 ? digits[next() % 10] : UInt8(truncatingIfNeeded: next())
            }
            do {
                _ = try StageGLBReader.read(glb: bad)
                read += 1
            } catch is StageReadError {
                refused += 1
            }
        }
        XCTAssertEqual(read + refused, 1500, "only StageReadError is thrown")
        XCTAssertGreaterThan(refused, 0)
    }

    // MARK: Files from Blender

    func testDeskGLB() throws {
        try assertDesk(StageGLBReader.read(url: StageFixture.url("desk.glb")))
    }

    func testDeskGLTFWithItsBinBeside() throws {
        let geometry = try StageGLBReader.read(url: StageFixture.url("desk.gltf"))
        try assertDesk(geometry)
        XCTAssertEqual(geometry, try StageGLBReader.read(url: StageFixture.url("desk.glb")), "the two spellings of one export read the same")
    }

    func testCrateGLB() throws {
        let geometry = try StageGLBReader.read(url: StageFixture.url("crate.glb"))
        try assertCrate(geometry)
        let picture = try XCTUnwrap(geometry.materials.first { $0.name == "Printed" }?.picture)
        XCTAssertEqual(pixel(of: picture, x: 2, y: 2), SIMD3(200, 60, 40), "the top left quarter is red")
        XCTAssertEqual(pixel(of: picture, x: 2, y: 61), SIMD3(40, 90, 200), "bottom left")
        XCTAssertEqual(pixel(of: picture, x: 61, y: 2), SIMD3(40, 90, 200), "top right")
    }

    func testStripGLBHasTwoPieces() throws {
        let geometry = try StageGLBReader.read(url: StageFixture.url("strip.glb"))
        assertSound(geometry)
        XCTAssertEqual(geometry.parts.map(\.name), ["Strip"])
        let pieces = geometry.parts[0].pieces
        XCTAssertEqual(pieces.count, 2)
        XCTAssertEqual(pieces.map(\.triangles), [4, 4])
        let names = pieces.compactMap { $0.material.map { geometry.materials[$0].name } }
        XCTAssertEqual(Set(names), ["Red", "Blue"])
        let red = try XCTUnwrap(geometry.materials.first { $0.name == "Red" })
        assertClose(red.colour, SIMD4(0.8, 0.1, 0.1, 1), within: 0.02)
        assertClose(try XCTUnwrap(geometry.bounds).size, SIMD3(2.0, 0, 0.5), within: 0.002, "flat on the floor")
        for piece in pieces {
            for normal in piece.normals { assertClose(normal, SIMD3(0, 1, 0), within: 1e-4, "facing up") }
        }
    }

    func testTwinsGLBAreNamedAfterTheirObjects() throws {
        let geometry = try StageGLBReader.read(url: StageFixture.url("twins.glb"))
        assertSound(geometry)
        XCTAssertEqual(Set(geometry.parts.map(\.name)), ["Left", "Right"], "the object's name, not the shared mesh's")
        for part in geometry.parts {
            let bounds = try XCTUnwrap(part.bounds)
            assertClose(bounds.centre, SIMD3(part.name == "Left" ? -1 : 1, 0.2, 0), within: 0.002)
            XCTAssertNil(part.pieces[0].material)
        }
    }

    // MARK: Speed

    func testTimeToReadTwoHundredThousandTriangles() throws {
        // A bumpy sheet of 317 x 317 squares: 200,978 triangles with normals and picture coordinates,
        // on a turned node so every point and normal is also moved.
        // STAGE_TIMING_SIDE=501 in the environment gives 502,002 triangles, for a one-off measurement.
        let side = ProcessInfo.processInfo.environment["STAGE_TIMING_SIDE"].flatMap { Int($0) } ?? 317
        var positions: [Float] = [], normals: [Float] = [], uvs: [Float] = []
        var order: [UInt32] = []
        for row in 0...side {
            for column in 0...side {
                let x = Float(column) / Float(side), z = Float(row) / Float(side)
                positions += [x * 10, sin(x * 20) * cos(z * 20) * 0.2, z * 10]
                normals += [0, 1, 0]
                uvs += [x, z]
            }
        }
        for row in 0..<side {
            for column in 0..<side {
                let a = UInt32(row * (side + 1) + column), b = a + 1
                let c = a + UInt32(side + 1), d = c + 1
                order += [a, c, b, b, c, d]
            }
        }
        let builder = StageGLBBuilder()
        let primitive: [String: Any] = [
            "attributes": ["POSITION": builder.floats(positions), "NORMAL": builder.floats(normals),
                           "TEXCOORD_0": builder.floats(uvs, type: "VEC2")],
            "indices": builder.accessor(order, componentType: 5125, type: "SCALAR"),
        ]
        let data = try builder.glb(StageGLBBuilder.scene(primitives: [primitive], node: ["name": "Sheet", "rotation": [0, 0.6, 0, 0.8]]))

        var best = Double.infinity
        var geometry = StageGeometry()
        for _ in 0..<3 {
            let start = Date()
            geometry = try StageGLBReader.read(glb: data)
            best = min(best, Date().timeIntervalSince(start))
        }
        XCTAssertEqual(geometry.triangles, side * side * 2)
        XCTAssertEqual(geometry.parts[0].pieces[0].positions.count, (side + 1) * (side + 1))
        #if DEBUG
        let build = "debug"
        #else
        let build = "release"
        #endif
        print(String(format: "STAGE-TIMING read %d triangles (%.1f MB glb) in %.3f s, best of 3, %@ build",
                     geometry.triangles, Double(data.count) / 1_048_576, best, build))
        XCTAssertLessThan(best, 5, "far too slow even for a debug build")
    }
}
