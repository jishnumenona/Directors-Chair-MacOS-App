import CoreGraphics
import Foundation
import ImageIO
import simd
import XCTest
@testable import DirectorsChairServices

/// The models Blender wrote: see Tests/Fixtures/make_fixtures.py.
enum StageFixture {
    static func url(_ name: String) throws -> URL {
        let folder = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures", withExtension: nil),
                                   "the Fixtures folder is not in the test bundle")
        let file = folder.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: file.path) else {
            throw XCTSkip("fixture \(name) is missing: run make_fixtures.py")
        }
        return file
    }

    /// A fresh folder that is removed when the test ends.
    static func scratch(_ test: XCTestCase) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StageReadersTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        test.addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }
}

/// Builds small glTF files in memory.
final class StageGLBBuilder {
    private(set) var bin = Data()
    private(set) var views: [[String: Any]] = []
    private(set) var accessors: [[String: Any]] = []

    /// Adds raw bytes as a bufferView and returns its index.
    @discardableResult
    func view(_ bytes: Data, stride: Int? = nil) -> Int {
        while bin.count % 4 != 0 { bin.append(0) }
        var view: [String: Any] = ["buffer": 0, "byteOffset": bin.count, "byteLength": bytes.count]
        if let stride { view["byteStride"] = stride }
        bin.append(bytes)
        views.append(view)
        return views.count - 1
    }

    /// Adds numbers as an accessor over its own bufferView and returns the accessor's index.
    func accessor<T>(_ values: [T], componentType: Int, type: String, normalized: Bool = false) -> Int {
        let bytes = values.withUnsafeBytes { Data($0) }
        let parts = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4][type] ?? 1
        return accessor(view: view(bytes), count: values.count / parts, componentType: componentType,
                        type: type, normalized: normalized)
    }

    func accessor(view: Int, offset: Int = 0, count: Int, componentType: Int, type: String, normalized: Bool = false) -> Int {
        var accessor: [String: Any] = ["bufferView": view, "byteOffset": offset, "count": count,
                                       "componentType": componentType, "type": type]
        if normalized { accessor["normalized"] = true }
        accessors.append(accessor)
        return accessors.count - 1
    }

    func floats(_ values: [Float], type: String = "VEC3") -> Int {
        accessor(values, componentType: 5126, type: type)
    }

    /// The JSON with the buffer, views and accessors filled in.
    func document(_ rest: [String: Any], uri: String? = nil) -> [String: Any] {
        var json = rest
        if json["asset"] == nil { json["asset"] = ["version": "2.0"] }
        var buffer: [String: Any] = ["byteLength": bin.count]
        if let uri { buffer["uri"] = uri }
        json["buffers"] = [buffer]
        json["bufferViews"] = views
        json["accessors"] = accessors
        return json
    }

    func glb(_ rest: [String: Any]) throws -> Data {
        try Self.container(json: JSONSerialization.data(withJSONObject: document(rest)), bin: bin)
    }

    /// A .gltf as text, with the buffer written into it as base64.
    func gltf(_ rest: [String: Any]) throws -> Data {
        let uri = "data:application/octet-stream;base64," + bin.base64EncodedString()
        return try JSONSerialization.data(withJSONObject: document(rest, uri: uri))
    }

    static func container(json: Data, bin: Data?, version: UInt32 = 2, magic: [UInt8] = [0x67, 0x6C, 0x54, 0x46]) -> Data {
        var json = json
        while json.count % 4 != 0 { json.append(0x20) }
        var bin = bin
        while let count = bin?.count, count % 4 != 0 { bin?.append(0) }
        var data = Data(magic)
        func word(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
        data.append(word(Int(version)))
        data.append(word(12 + 8 + json.count + (bin.map { 8 + $0.count } ?? 0)))
        data.append(word(json.count))
        data.append(word(0x4E4F_534A))
        data.append(json)
        if let bin {
            data.append(word(bin.count))
            data.append(word(0x004E_4942))
            data.append(bin)
        }
        return data
    }

    /// One scene with one node that holds one mesh with these primitives.
    static func scene(primitives: [[String: Any]], node: [String: Any] = [:], rest: [String: Any] = [:]) -> [String: Any] {
        var node = node
        node["mesh"] = 0
        var json = rest
        json["scene"] = 0
        json["scenes"] = [["nodes": [0]]]
        json["nodes"] = [node]
        json["meshes"] = [["primitives": primitives]]
        return json
    }
}

extension XCTestCase {
    /// Checks what every model must satisfy, whichever reader made it.
    func assertSound(_ geometry: StageGeometry, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThan(geometry.triangles, 0, "no triangles", file: file, line: line)
        for part in geometry.parts {
            XCTAssertFalse(part.name.isEmpty, "a part has no name", file: file, line: line)
            for piece in part.pieces {
                XCTAssertEqual(piece.indices.count % 3, 0, "\(part.name): indices are not in threes", file: file, line: line)
                XCTAssertEqual(piece.normals.count, piece.positions.count, "\(part.name): a normal for each point", file: file, line: line)
                XCTAssertTrue(piece.uvs.isEmpty || piece.uvs.count == piece.positions.count, "\(part.name): uvs", file: file, line: line)
                let limit = UInt32(piece.positions.count)
                XCTAssertTrue(piece.indices.allSatisfy { $0 < limit }, "\(part.name): an index is out of range", file: file, line: line)
                let worst = piece.normals.map { abs(simd_length($0) - 1) }.max() ?? 0
                XCTAssertLessThan(worst, 1e-3, "\(part.name): a normal is not one long", file: file, line: line)
                XCTAssertTrue(piece.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, file: file, line: line)
                if let material = piece.material {
                    XCTAssertTrue(geometry.materials.indices.contains(material), "\(part.name): material index", file: file, line: line)
                }
            }
        }
    }

    func assertClose(_ a: SIMD3<Float>, _ b: SIMD3<Float>, within tolerance: Float, _ what: String = "",
                     file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThanOrEqual(simd_reduce_max(simd_abs(a - b)), tolerance, "\(what): \(a) is not \(b)", file: file, line: line)
    }

    func assertClose(_ a: SIMD4<Float>, _ b: SIMD4<Float>, within tolerance: Float, _ what: String = "",
                     file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThanOrEqual(simd_reduce_max(simd_abs(a - b)), tolerance, "\(what): \(a) is not \(b)", file: file, line: line)
    }

    /// How many of a part's triangles face away from the part's middle, and how many do not.
    func facing(_ part: StageGeometry.Part) -> (out: Int, inward: Int) {
        guard let centre = part.bounds?.centre else { return (0, 0) }
        var out = 0, inward = 0
        for piece in part.pieces {
            for first in stride(from: 0, to: piece.indices.count - 2, by: 3) {
                let a = piece.positions[Int(piece.indices[first])]
                let b = piece.positions[Int(piece.indices[first + 1])]
                let c = piece.positions[Int(piece.indices[first + 2])]
                let normal = simd_cross(b - a, c - a)
                let agrees = simd_dot(normal, piece.normals[Int(piece.indices[first])]) > 0
                if simd_dot(normal, (a + b + c) / 3 - centre) > 0, agrees { out += 1 } else { inward += 1 }
            }
        }
        return (out, inward)
    }

    /// The desk from make_fixtures.py: 1.8 wide, 0.9 deep, 0.75 tall, standing on the floor with Y up.
    func assertDesk(_ geometry: StageGeometry, named: Bool = true, coloured: Bool = true,
                    roughness: Bool = true, metallic: Bool = true,
                    file: StaticString = #filePath, line: UInt = #line) throws {
        assertSound(geometry, file: file, line: line)
        let bounds = try XCTUnwrap(geometry.bounds, file: file, line: line)
        assertClose(bounds.size, SIMD3(1.8, 0.75, 0.9), within: 0.002, "size", file: file, line: line)
        XCTAssertEqual(bounds.low.y, 0, accuracy: 0.002, "the floor", file: file, line: line)
        XCTAssertEqual(geometry.triangles, 72, "6 boxes of 12 triangles", file: file, line: line)
        guard named else { return }

        XCTAssertEqual(Set(geometry.parts.map(\.name)), ["Top", "Legs", "Drawer"], file: file, line: line)
        let expected: [(name: String, triangles: Int, colour: SIMD3<Float>, roughness: Float, metallic: Float)] = [
            ("Top", 12, SIMD3(0.55, 0.27, 0.07), 0.65, 0),
            ("Legs", 48, SIMD3(0.05, 0.05, 0.06), 0.35, 1),
            ("Drawer", 12, SIMD3(0.10, 0.30, 0.60), 0.50, 0),
        ]
        for want in expected {
            let part = try XCTUnwrap(geometry.parts.first { $0.name == want.name }, file: file, line: line)
            XCTAssertEqual(part.triangles, want.triangles, want.name, file: file, line: line)
            XCTAssertEqual(part.pieces.count, 1, want.name, file: file, line: line)
            guard coloured else {
                XCTAssertNil(part.pieces[0].material, "\(want.name): this kind of file holds no materials", file: file, line: line)
                continue
            }
            let index = try XCTUnwrap(part.pieces.first?.material, "\(want.name) has no material", file: file, line: line)
            let material = geometry.materials[index]
            assertClose(SIMD4(material.colour.x, material.colour.y, material.colour.z, material.colour.w),
                        SIMD4(want.colour, 1), within: 0.02, "\(want.name) colour", file: file, line: line)
            if roughness {
                XCTAssertEqual(material.roughness, want.roughness, accuracy: 0.02, "\(want.name) roughness", file: file, line: line)
            }
            if metallic {
                XCTAssertEqual(material.metallic, want.metallic, accuracy: 0.02, "\(want.name) metallic", file: file, line: line)
            }
            XCTAssertNil(material.picture, file: file, line: line)
        }
        // Where things stand: the top is on top, and the drawer is off-centre towards +X and +Z
        // (Blender's -Y), which a mirrored or wrongly turned model would not show.
        let top = try XCTUnwrap(geometry.parts.first { $0.name == "Top" }?.bounds, file: file, line: line)
        XCTAssertEqual(top.low.y, 0.70, accuracy: 0.002, file: file, line: line)
        let drawer = try XCTUnwrap(geometry.parts.first { $0.name == "Drawer" }?.bounds, file: file, line: line)
        assertClose(drawer.centre, SIMD3(0.4, 0.625, 0.1), within: 0.002, "drawer centre", file: file, line: line)
        assertClose(drawer.size, SIMD3(0.5, 0.15, 0.6), within: 0.002, "drawer size", file: file, line: line)
        for name in ["Top", "Drawer"] {
            let part = try XCTUnwrap(geometry.parts.first { $0.name == name }, file: file, line: line)
            let faces = facing(part)
            XCTAssertEqual(faces.inward, 0, "\(name): triangles face inwards", file: file, line: line)
            XCTAssertEqual(faces.out, 12, name, file: file, line: line)
        }
    }

    /// The crate scene from make_fixtures.py.
    func assertCrate(_ geometry: StageGeometry, file: StaticString = #filePath, line: UInt = #line) throws {
        assertSound(geometry, file: file, line: line)
        XCTAssertEqual(Set(geometry.parts.map(\.name)), ["Crate", "Mirror"], file: file, line: line)

        // A box 1.0 x 0.6 x 0.4 at (0.5, 0, 0.2) under a parent at (1, 2, 0.5), turned a quarter
        // turn about Blender's Z and doubled: 1.2 x 2.0 x 0.8 about (1, 3, 0.9) in Blender,
        // which is 1.2 x 0.8 x 2.0 about (1, 0.9, -3) with Y up.
        let crate = try XCTUnwrap(geometry.parts.first { $0.name == "Crate" }, file: file, line: line)
        let crateBounds = try XCTUnwrap(crate.bounds, file: file, line: line)
        assertClose(crateBounds.size, SIMD3(1.2, 0.8, 2.0), within: 0.002, "crate size", file: file, line: line)
        assertClose(crateBounds.centre, SIMD3(1, 0.9, -3), within: 0.002, "crate centre", file: file, line: line)
        XCTAssertEqual(crate.triangles, 12, file: file, line: line)
        XCTAssertEqual(facing(crate).inward, 0, "crate triangles face inwards", file: file, line: line)

        let piece = try XCTUnwrap(crate.pieces.first, file: file, line: line)
        XCTAssertEqual(piece.uvs.count, piece.positions.count, "the crate has picture coordinates", file: file, line: line)
        XCTAssertTrue(piece.uvs.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) }, "uvs in 0...1", file: file, line: line)
        let material = geometry.materials[try XCTUnwrap(piece.material, file: file, line: line)]
        XCTAssertEqual(material.name, "Printed", file: file, line: line)
        XCTAssertEqual(material.roughness, 0.6, accuracy: 0.02, file: file, line: line)
        let picture = try XCTUnwrap(material.picture, "the crate's picture", file: file, line: line)
        XCTAssertTrue(StageReadSupport.isPNGOrJPEG(picture), file: file, line: line)
        let size = try XCTUnwrap(pictureSize(picture), "the picture does not decode", file: file, line: line)
        XCTAssertEqual(size.width, 64, file: file, line: line)
        XCTAssertEqual(size.height, 64, file: file, line: line)

        // A 0.5 box at (-2, 0, 0.25) scaled (-1, 1.5, 1): 0.5 x 0.75 x 0.5 in Blender.
        let mirror = try XCTUnwrap(geometry.parts.first { $0.name == "Mirror" }, file: file, line: line)
        let mirrorBounds = try XCTUnwrap(mirror.bounds, file: file, line: line)
        assertClose(mirrorBounds.size, SIMD3(0.5, 0.5, 0.75), within: 0.002, "mirror size", file: file, line: line)
        assertClose(mirrorBounds.centre, SIMD3(-2, 0.25, 0), within: 0.002, "mirror centre", file: file, line: line)
        let faces = facing(mirror)
        XCTAssertEqual(faces.inward, 0, "the mirrored box is inside out", file: file, line: line)
        XCTAssertEqual(faces.out, 12, file: file, line: line)
        let plain = geometry.materials[try XCTUnwrap(mirror.pieces.first?.material, file: file, line: line)]
        assertClose(plain.colour, SIMD4(0.2, 0.7, 0.3, 1), within: 0.02, "mirror colour", file: file, line: line)
        XCTAssertNil(plain.picture, file: file, line: line)
    }

    func pictureSize(_ data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return (image.width, image.height)
    }

    /// The red, green and blue (0...255) of one pixel, counted from the top left.
    func pixel(of data: Data, x: Int, y: Int) -> SIMD3<Int>? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                          bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn, x < image.width, y < image.height else { return nil }
        let at = (y * image.width + x) * 4
        return SIMD3(Int(bytes[at]), Int(bytes[at + 1]), Int(bytes[at + 2]))
    }

    /// Every point's picture coordinate, keyed by where the point is and which way it faces.
    func uvTable(_ part: StageGeometry.Part) -> [String: SIMD2<Float>] {
        var table: [String: SIMD2<Float>] = [:]
        for piece in part.pieces where piece.uvs.count == piece.positions.count {
            for index in piece.positions.indices {
                let p = piece.positions[index], n = piece.normals[index]
                let key = [p.x, p.y, p.z, n.x, n.y, n.z].map { String(format: "%.2f", $0 + 0.0) }
                    .joined(separator: ",").replacingOccurrences(of: "-0.00", with: "0.00")
                table[key] = piece.uvs[index]
            }
        }
        return table
    }

    func assertThrowsReadError(_ work: @autoclosure () throws -> StageGeometry, containing words: String? = nil,
                               file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try work(), file: file, line: line) { error in
            guard let read = error as? StageReadError else {
                return XCTFail("threw \(type(of: error)), not a StageReadError: \(error)", file: file, line: line)
            }
            XCTAssertFalse(read.message.isEmpty, file: file, line: line)
            XCTAssertEqual(read.localizedDescription, read.message, file: file, line: line)
            if let words {
                XCTAssertTrue(read.message.localizedCaseInsensitiveContains(words),
                              "“\(read.message)” does not mention “\(words)”", file: file, line: line)
            }
        }
    }
}
