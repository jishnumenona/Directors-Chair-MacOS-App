import Foundation
import simd

/// Reads glTF 2.0 models: a .glb, or a .gltf with its data inside it or in files beside it.
///
/// Every node's transform is applied to its points, so the result stands where the file put it.
/// glTF is already in metres with Y up, so nothing is turned.
///
/// Left out: animation, skinning and morph targets (the model is shown in its rest shape),
/// vertex colours, cameras and lights, points and lines, texture transforms, and pictures the
/// Mac cannot decode (KTX2). Compressed files (Draco, meshopt) and sparse data are refused.
public enum StageGLBReader {

    /// Reads a .glb or .gltf file. Files a .gltf names are looked for in the same folder.
    public static func read(url: URL) throws -> StageGeometry {
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            throw StageReadError.cannotOpen(url.lastPathComponent)
        }
        return try read(data, folder: url.deletingLastPathComponent())
    }

    /// Reads a .glb held in memory. It must carry its own data: there is no folder to look in.
    public static func read(glb data: Data) throws -> StageGeometry {
        try read(data, folder: nil)
    }

    // MARK: The container

    private static let emptyFile = StageReadError(message: "This file is empty, so there is no model to open. Export it again from your 3D program.")
    private static let notGLTF = StageReadError(message: "This file is not a glTF model, or it is damaged. Export it again as .glb from your 3D program.")

    private static func oldVersion(_ version: String) -> StageReadError {
        StageReadError(message: "This glTF file is version \(version), which cannot be opened here. Export it again as glTF 2.0 (.glb).")
    }

    private static func compressed(_ kind: String) -> StageReadError {
        StageReadError(message: "This model was saved with \(kind) compression, which cannot be opened here. Export it again without compression.")
    }

    private static func missingFile(_ name: String) -> StageReadError {
        StageReadError(message: "This model needs the file “\(name)” beside it, and it is not there. Put the two files in the same folder, or export one .glb file instead.")
    }

    private static let missingData = StageReadError(message: "This model's data is not inside the file. Export it again as one .glb file.")
    private static let packedData = StageReadError(message: "This model stores its points in a packed form (sparse data) that cannot be opened here. Export it again as a plain .glb.")
    private static let wrongTriangles = StageReadError(message: "This model file is damaged: its triangles use points that are not in the file. Export it again from your 3D program.")

    private static func read(_ data: Data, folder: URL?) throws -> StageGeometry {
        guard !data.isEmpty else { throw emptyFile }
        let magic = data.prefix(4).elementsEqual([0x67, 0x6C, 0x54, 0x46])  // "glTF"
        if magic {
            return try read(container: data, folder: folder)
        }
        // A .gltf is JSON text: it starts with "{" after any white space or byte-order mark.
        let start = data.prefix(64).first { !([0x20, 0x09, 0x0A, 0x0D, 0xEF, 0xBB, 0xBF] as [UInt8]).contains($0) }
        guard start == 0x7B else { throw notGLTF }
        return try Document(json: data, binary: nil, folder: folder).geometry()
    }

    private static func read(container data: Data, folder: URL?) throws -> StageGeometry {
        guard data.count >= 12 else { throw cutOff() }
        let version = word(data, at: 4)
        guard version == 2 else { throw oldVersion(String(version)) }
        let declared = Int(word(data, at: 8))
        guard declared <= data.count else { throw cutOff() }
        let end = max(declared, 12)

        var json: Data?
        var binary: Data?
        var offset = 12
        while offset + 8 <= end {
            let length = Int(word(data, at: offset))
            let kind = word(data, at: offset + 4)
            let from = offset + 8
            guard length <= end - from else { throw cutOff() }
            let chunk = data[(data.startIndex + from)..<(data.startIndex + from + length)]
            if kind == 0x4E4F_534A, json == nil {        // "JSON"
                json = chunk
            } else if kind == 0x004E_4942, binary == nil {  // "BIN"
                binary = chunk
            }
            offset = from + length
            offset += (4 - offset % 4) % 4
        }
        guard let json else { throw cutOff() }
        return try Document(json: json, binary: binary, folder: folder).geometry()
    }

    private static func cutOff() -> StageReadError { StageReadError.cutOff }

    /// Four bytes as a little-endian number. The caller has checked they are there.
    private static func word(_ data: Data, at offset: Int) -> UInt32 {
        data.withUnsafeBytes { bytes in
            guard offset >= 0, offset + 4 <= bytes.count else { return 0 }
            return UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
        }
    }

    // MARK: Reading values out of the JSON

    /// A whole number of a sane size, or nil. File numbers never go into sums unchecked.
    private static func whole(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber else { return nil }
        let double = number.doubleValue
        guard double.isFinite, double >= 0, double <= 1_099_511_627_776, double == double.rounded() else { return nil }
        return Int(double)
    }

    private static func floats(_ value: Any?, count: Int) -> [Float]? {
        guard let list = value as? [Any], list.count == count else { return nil }
        var result: [Float] = []
        result.reserveCapacity(count)
        for item in list {
            guard let number = item as? NSNumber else { return nil }
            result.append(number.floatValue)
        }
        return result
    }

    private static func number(_ value: Any?) -> Float? {
        guard let number = value as? NSNumber else { return nil }
        let float = number.floatValue
        return float.isFinite ? float : nil
    }

    private static func table(_ value: Any?) -> [String: Any]? { value as? [String: Any] }

    // MARK: The document

    /// Where one accessor's values lie. `buffer` is nil when the file gives none: the values are zeros.
    private struct Elements {
        var buffer: Data?
        var start = 0
        var stride = 0
        var count = 0
        var componentType = 5126
        var components = 1
        var normalized = false
    }

    /// One primitive as the file holds it, before any node moves it.
    private struct Primitive {
        var positions: [SIMD3<Float>]
        var normals: [SIMD3<Float>]
        var uvs: [SIMD2<Float>]
        var indices: [UInt32]
        var material: Int?
    }

    private final class Document {
        let root: [String: Any]
        let binary: Data?
        let folder: URL?
        let accessors: [Any]
        let views: [Any]
        let nodes: [Any]
        let meshes: [Any]

        private var buffers: [Int: Data] = [:]
        private var primitives: [Int: [Primitive]] = [:]
        private var pictures: [Int: Data?] = [:]
        private var materialPlaces: [Int: Int] = [:]
        private var materials: [StageGeometry.Material] = []

        init(json: Data, binary: Data?, folder: URL?) throws {
            guard let parsed = try? JSONSerialization.jsonObject(with: json),
                  let root = parsed as? [String: Any],
                  let asset = root["asset"] as? [String: Any] else {
                throw StageGLBReader.notGLTF
            }
            let version: String
            if let text = asset["version"] as? String {
                version = text
            } else if let value = asset["version"] as? NSNumber {
                version = value.stringValue
            } else {
                throw StageGLBReader.notGLTF
            }
            guard version == "2" || version.hasPrefix("2.") else { throw StageGLBReader.oldVersion(version) }

            let required = (root["extensionsRequired"] as? [Any])?.compactMap { $0 as? String } ?? []
            if required.contains("KHR_draco_mesh_compression") { throw StageGLBReader.compressed("Draco") }
            if required.contains(where: { $0.hasSuffix("_meshopt_compression") }) { throw StageGLBReader.compressed("meshopt") }

            self.root = root
            self.binary = binary
            self.folder = folder
            accessors = root["accessors"] as? [Any] ?? []
            views = root["bufferViews"] as? [Any] ?? []
            nodes = root["nodes"] as? [Any] ?? []
            meshes = root["meshes"] as? [Any] ?? []
        }

        // MARK: Nodes

        func geometry() throws -> StageGeometry {
            var parts: [StageGeometry.Part] = []
            var waiting: [(node: Int, parent: simd_float4x4)] = roots().reversed().map { ($0, matrix_identity_float4x4) }
            var seen = Set<Int>()

            while let (index, parent) = waiting.popLast() {
                guard index < nodes.count, seen.insert(index).inserted,
                      let node = nodes[index] as? [String: Any] else { continue }
                let world = parent * Self.transform(of: node)

                if let mesh = StageGLBReader.whole(node["mesh"]), mesh < meshes.count {
                    var pieces: [StageGeometry.Piece] = []
                    for primitive in try primitives(ofMesh: mesh) {
                        var positions = primitive.positions
                        var normals = primitive.normals
                        var indices = primitive.indices
                        StageReadSupport.bake(world, positions: &positions, normals: &normals, indices: &indices)
                        pieces.append(StageGeometry.Piece(
                            positions: positions, normals: normals, uvs: primitive.uvs, indices: indices,
                            material: primitive.material.flatMap { place(ofMaterial: $0) }))
                    }
                    if !pieces.isEmpty {
                        let meshName = (meshes[mesh] as? [String: Any])?["name"] as? String
                        let name = [node["name"] as? String, meshName]
                            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .first { !$0.isEmpty } ?? "Part \(parts.count + 1)"
                        parts.append(StageGeometry.Part(name: name, pieces: pieces))
                    }
                }

                if let children = node["children"] as? [Any] {
                    for child in children.reversed() {
                        if let child = StageGLBReader.whole(child) { waiting.append((child, world)) }
                    }
                }
            }

            let result = StageGeometry(parts: parts, materials: materials)
            guard !result.isEmpty else { throw StageReadError.noSurfaces }
            return result
        }

        /// The nodes to start from: the default scene's, else every scene's, else every node nobody owns.
        private func roots() -> [Int] {
            let scenes = root["scenes"] as? [Any] ?? []
            func nodes(ofScene value: Any) -> [Int] {
                ((value as? [String: Any])?["nodes"] as? [Any] ?? []).compactMap { StageGLBReader.whole($0) }
            }
            if let chosen = StageGLBReader.whole(root["scene"]), chosen < scenes.count {
                return nodes(ofScene: scenes[chosen])
            }
            if !scenes.isEmpty {
                return scenes.flatMap { nodes(ofScene: $0) }
            }
            var owned = Set<Int>()
            for node in self.nodes {
                for child in (node as? [String: Any])?["children"] as? [Any] ?? [] {
                    if let child = StageGLBReader.whole(child) { owned.insert(child) }
                }
            }
            return self.nodes.indices.filter { !owned.contains($0) }
        }

        private static func transform(of node: [String: Any]) -> simd_float4x4 {
            if let m = StageGLBReader.floats(node["matrix"], count: 16) {
                return simd_float4x4(columns: (
                    SIMD4(m[0], m[1], m[2], m[3]), SIMD4(m[4], m[5], m[6], m[7]),
                    SIMD4(m[8], m[9], m[10], m[11]), SIMD4(m[12], m[13], m[14], m[15])))
            }
            var result = matrix_identity_float4x4
            if let s = StageGLBReader.floats(node["scale"], count: 3) {
                result = simd_float4x4(diagonal: SIMD4(s[0], s[1], s[2], 1))
            }
            if let r = StageGLBReader.floats(node["rotation"], count: 4) {
                let vector = SIMD4(r[0], r[1], r[2], r[3])
                let length = simd_length(vector)
                if length.isFinite, length > 1e-8 {
                    result = simd_float4x4(simd_quatf(vector: vector / length)) * result
                }
            }
            if let t = StageGLBReader.floats(node["translation"], count: 3) {
                var move = matrix_identity_float4x4
                move.columns.3 = SIMD4(t[0], t[1], t[2], 1)
                result = move * result
            }
            return result
        }

        // MARK: Meshes

        private func primitives(ofMesh index: Int) throws -> [Primitive] {
            if let known = primitives[index] { return known }
            var result: [Primitive] = []
            let list = (meshes[index] as? [String: Any])?["primitives"] as? [Any] ?? []
            for case let primitive as [String: Any] in list {
                if let one = try read(primitive: primitive) { result.append(one) }
            }
            primitives[index] = result
            return result
        }

        private func read(primitive: [String: Any]) throws -> Primitive? {
            let mode = primitive["mode"] == nil ? 4 : (StageGLBReader.whole(primitive["mode"]) ?? -1)
            guard (4...6).contains(mode) else { return nil }  // points and lines are not drawn
            let attributes = primitive["attributes"] as? [String: Any] ?? [:]
            guard let positionAccessor = StageGLBReader.whole(attributes["POSITION"]) else { return nil }

            let position = try elements(positionAccessor)
            if position.buffer == nil,
               (primitive["extensions"] as? [String: Any])?["KHR_draco_mesh_compression"] != nil {
                throw StageGLBReader.compressed("Draco")
            }
            let positions = Self.vectors3(try values(position, components: 3))
            guard !positions.isEmpty else { return nil }

            var normals: [SIMD3<Float>] = []
            if let accessor = StageGLBReader.whole(attributes["NORMAL"]) {
                normals = Self.vectors3(try values(try elements(accessor), components: 3))
                if normals.count != positions.count { normals = [] }
            }

            let material = StageGLBReader.whole(primitive["material"])
            var uvs: [SIMD2<Float>] = []
            let set = material.map { pictureCoordinateSet(ofMaterial: $0) } ?? 0
            if let accessor = StageGLBReader.whole(attributes["TEXCOORD_\(set)"]) {
                let flat = try values(try elements(accessor), components: 2)
                if flat.count == positions.count * 2 {
                    uvs.reserveCapacity(positions.count)
                    flat.withUnsafeBufferPointer { flat in
                        for index in 0..<positions.count {
                            uvs.append(SIMD2(flat[index * 2], flat[index * 2 + 1]))
                        }
                    }
                }
            }

            var order: [UInt32]
            if let accessor = StageGLBReader.whole(primitive["indices"]) {
                order = try indices(try elements(accessor))
            } else {
                order = (0..<UInt32(clamping: positions.count)).map { $0 }
            }
            let limit = UInt32(clamping: positions.count)
            let inRange = order.withUnsafeBufferPointer { list in
                var highest: UInt32 = 0
                for value in list where value > highest { highest = value }
                return list.isEmpty || highest < limit
            }
            guard inRange else { throw StageGLBReader.wrongTriangles }

            let triangles = Self.triangles(order, mode: mode)
            guard !triangles.isEmpty else { return nil }
            return Primitive(positions: positions, normals: normals, uvs: uvs, indices: triangles, material: material)
        }

        /// Turns a strip or a fan into separate triangles, each counter-clockwise like the file's.
        private static func triangles(_ order: [UInt32], mode: Int) -> [UInt32] {
            switch mode {
            case 4:
                return order.count % 3 == 0 ? order : Array(order.prefix(order.count - order.count % 3))
            case 5:
                guard order.count >= 3 else { return [] }
                var result: [UInt32] = []
                result.reserveCapacity((order.count - 2) * 3)
                for index in 0..<(order.count - 2) {
                    let swap = index % 2
                    result.append(order[index + swap])
                    result.append(order[index + 1 - swap])
                    result.append(order[index + 2])
                }
                return result
            case 6:
                guard order.count >= 3 else { return [] }
                var result: [UInt32] = []
                result.reserveCapacity((order.count - 2) * 3)
                for index in 1..<(order.count - 1) {
                    result.append(order[0])
                    result.append(order[index])
                    result.append(order[index + 1])
                }
                return result
            default:
                return []
            }
        }

        private static func vectors3(_ flat: [Float]) -> [SIMD3<Float>] {
            let count = flat.count / 3
            var result: [SIMD3<Float>] = []
            result.reserveCapacity(count)
            flat.withUnsafeBufferPointer { flat in
                for index in 0..<count {
                    result.append(SIMD3(flat[index * 3], flat[index * 3 + 1], flat[index * 3 + 2]))
                }
            }
            return result
        }

        // MARK: Accessors

        private func elements(_ index: Int) throws -> Elements {
            guard index < accessors.count, let accessor = accessors[index] as? [String: Any] else {
                throw StageReadError.damaged()
            }
            if accessor["sparse"] != nil { throw StageGLBReader.packedData }
            guard let count = StageGLBReader.whole(accessor["count"]),
                  let componentType = StageGLBReader.whole(accessor["componentType"]),
                  let componentSize = Self.size(ofComponent: componentType) else {
                throw StageReadError.damaged()
            }
            let components: Int
            switch accessor["type"] as? String {
            case "SCALAR": components = 1
            case "VEC2": components = 2
            case "VEC3": components = 3
            case "VEC4": components = 4
            default: throw StageReadError.damaged()
            }
            var result = Elements()
            result.count = count
            result.componentType = componentType
            result.components = components
            result.normalized = (accessor["normalized"] as? Bool) ?? false
            let elementSize = componentSize * components
            result.stride = elementSize

            guard accessor["bufferView"] != nil else {
                // No data given: the values are all zero. Refuse a count that could not be honest.
                guard count <= 50_000_000 else { throw StageReadError.damaged() }
                return result
            }
            guard let viewIndex = StageGLBReader.whole(accessor["bufferView"]), viewIndex < views.count,
                  let view = views[viewIndex] as? [String: Any],
                  let bufferIndex = StageGLBReader.whole(view["buffer"]),
                  let viewLength = StageGLBReader.whole(view["byteLength"]) else {
                throw StageReadError.damaged()
            }
            let viewOffset = view["byteOffset"] == nil ? 0 : StageGLBReader.whole(view["byteOffset"])
            let accessorOffset = accessor["byteOffset"] == nil ? 0 : StageGLBReader.whole(accessor["byteOffset"])
            let stride = view["byteStride"] == nil ? elementSize : StageGLBReader.whole(view["byteStride"])
            guard let viewOffset, let accessorOffset, let stride, stride >= elementSize, stride <= 4096 else {
                throw StageReadError.damaged()
            }
            let buffer = try self.buffer(bufferIndex)
            guard viewOffset <= buffer.count, viewLength <= buffer.count - viewOffset else {
                throw StageReadError.damaged()
            }
            // Every value below is under 2^40 and the stride under 2^12, so these sums cannot overflow.
            if count > 0 {
                let needed = accessorOffset + (count - 1) * stride + elementSize
                guard needed <= viewLength else { throw StageReadError.damaged() }
            }
            result.buffer = buffer
            result.start = viewOffset + accessorOffset
            result.stride = stride
            return result
        }

        private static func size(ofComponent type: Int) -> Int? {
            switch type {
            case 5120, 5121: return 1
            case 5122, 5123: return 2
            case 5125, 5126: return 4
            default: return nil
            }
        }

        /// The first `wanted` numbers of every element, as floats, one element after another.
        private func values(_ elements: Elements, components wanted: Int) throws -> [Float] {
            guard elements.components >= wanted else { throw StageReadError.damaged() }
            let count = elements.count
            var result = [Float](repeating: 0, count: count * wanted)
            guard let buffer = elements.buffer, count > 0 else { return result }
            let start = elements.start, stride = elements.stride
            let type = elements.componentType, normalized = elements.normalized

            buffer.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                result.withUnsafeMutableBufferPointer { output in
                    // `elements(_:)` checked that start + (count - 1) * stride + size lies inside `bytes`.
                    switch type {
                    case 5126:
                        if stride == wanted * 4 {
                            let source = UnsafeRawBufferPointer(rebasing: bytes[start..<(start + count * stride)])
                            UnsafeMutableRawBufferPointer(output).copyMemory(from: source)
                        } else {
                            for index in 0..<count {
                                let from = start + index * stride
                                for part in 0..<wanted {
                                    output[index * wanted + part] = Float(bitPattern: UInt32(littleEndian:
                                        bytes.loadUnaligned(fromByteOffset: from + part * 4, as: UInt32.self)))
                                }
                            }
                        }
                    case 5120:
                        for index in 0..<count {
                            for part in 0..<wanted {
                                let value = Float(bytes.loadUnaligned(fromByteOffset: start + index * stride + part, as: Int8.self))
                                output[index * wanted + part] = normalized ? max(value / 127, -1) : value
                            }
                        }
                    case 5121:
                        for index in 0..<count {
                            for part in 0..<wanted {
                                let value = Float(bytes[start + index * stride + part])
                                output[index * wanted + part] = normalized ? value / 255 : value
                            }
                        }
                    case 5122:
                        for index in 0..<count {
                            for part in 0..<wanted {
                                let value = Float(Int16(littleEndian: bytes.loadUnaligned(
                                    fromByteOffset: start + index * stride + part * 2, as: Int16.self)))
                                output[index * wanted + part] = normalized ? max(value / 32767, -1) : value
                            }
                        }
                    case 5123:
                        for index in 0..<count {
                            for part in 0..<wanted {
                                let value = Float(UInt16(littleEndian: bytes.loadUnaligned(
                                    fromByteOffset: start + index * stride + part * 2, as: UInt16.self)))
                                output[index * wanted + part] = normalized ? value / 65535 : value
                            }
                        }
                    default:  // 5125
                        for index in 0..<count {
                            for part in 0..<wanted {
                                let value = Double(UInt32(littleEndian: bytes.loadUnaligned(
                                    fromByteOffset: start + index * stride + part * 4, as: UInt32.self)))
                                output[index * wanted + part] = Float(normalized ? value / 4_294_967_295 : value)
                            }
                        }
                    }
                }
            }
            return result
        }

        private func indices(_ elements: Elements) throws -> [UInt32] {
            let count = elements.count
            var result = [UInt32](repeating: 0, count: count)
            guard let buffer = elements.buffer, count > 0 else { return result }
            let start = elements.start, stride = elements.stride
            guard [5121, 5123, 5125].contains(elements.componentType) else { throw StageReadError.damaged() }
            let type = elements.componentType

            buffer.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                result.withUnsafeMutableBufferPointer { output in
                    switch type {
                    case 5121:
                        for index in 0..<count { output[index] = UInt32(bytes[start + index * stride]) }
                    case 5123:
                        for index in 0..<count {
                            output[index] = UInt32(UInt16(littleEndian: bytes.loadUnaligned(
                                fromByteOffset: start + index * stride, as: UInt16.self)))
                        }
                    default:
                        if stride == 4 {
                            let source = UnsafeRawBufferPointer(rebasing: bytes[start..<(start + count * 4)])
                            UnsafeMutableRawBufferPointer(output).copyMemory(from: source)
                        } else {
                            for index in 0..<count {
                                output[index] = UInt32(littleEndian: bytes.loadUnaligned(
                                    fromByteOffset: start + index * stride, as: UInt32.self))
                            }
                        }
                    }
                }
            }
            return result
        }

        // MARK: Buffers and files

        private func buffer(_ index: Int) throws -> Data {
            if let known = buffers[index] { return known }
            let list = root["buffers"] as? [Any] ?? []
            guard index < list.count, let entry = list[index] as? [String: Any] else {
                throw StageReadError.damaged()
            }
            if let extensions = entry["extensions"] as? [String: Any],
               extensions.keys.contains(where: { $0.hasSuffix("_meshopt_compression") }) {
                throw StageGLBReader.compressed("meshopt")
            }
            let data: Data
            if let uri = entry["uri"] as? String {
                data = try bytes(at: uri)
            } else if let binary {
                data = binary
            } else {
                throw StageGLBReader.missingData
            }
            buffers[index] = data
            return data
        }

        /// The bytes a "uri" names: written into the file itself, or a file in the same folder.
        private func bytes(at uri: String) throws -> Data {
            if uri.hasPrefix("data:") {
                guard let comma = uri.firstIndex(of: ",") else { throw StageReadError.damaged() }
                let head = uri[uri.startIndex..<comma]
                let body = String(uri[uri.index(after: comma)...])
                if head.hasSuffix(";base64") {
                    guard let data = Data(base64Encoded: body, options: .ignoreUnknownCharacters) else {
                        throw StageReadError.damaged()
                    }
                    return data
                }
                return Data((body.removingPercentEncoding ?? body).utf8)
            }
            let name = uri.removingPercentEncoding ?? uri
            guard let folder, !name.isEmpty, !name.contains("://") else {
                throw StageGLBReader.missingFile((name as NSString).lastPathComponent)
            }
            // Only files beside the model are read: a model cannot name a file anywhere else on the Mac.
            let file = folder.appendingPathComponent(name)
            guard !name.hasPrefix("/"), let data = try? Data(contentsOf: file, options: .mappedIfSafe) else {
                throw StageGLBReader.missingFile(file.lastPathComponent)
            }
            return data
        }

        // MARK: Materials

        /// Where a file material sits in the result. Only materials that something uses are kept.
        private func place(ofMaterial index: Int) -> Int? {
            if let known = materialPlaces[index] { return known }
            let list = root["materials"] as? [Any] ?? []
            guard index < list.count, let entry = list[index] as? [String: Any] else { return nil }

            var made = StageGeometry.Material(name: (entry["name"] as? String) ?? "Material \(index + 1)",
                                              colour: SIMD4(1, 1, 1, 1), roughness: 1, metallic: 1)
            let old = (entry["extensions"] as? [String: Any])?["KHR_materials_pbrSpecularGlossiness"] as? [String: Any]
            if let pbr = entry["pbrMetallicRoughness"] as? [String: Any] {
                if let c = StageGLBReader.floats(pbr["baseColorFactor"], count: 4) {
                    made.colour = SIMD4(c[0], c[1], c[2], c[3])
                }
                made.roughness = StageGLBReader.number(pbr["roughnessFactor"]) ?? 1
                made.metallic = StageGLBReader.number(pbr["metallicFactor"]) ?? 1
                made.picture = picture(ofTexture: pbr["baseColorTexture"])
            } else if let old {
                if let c = StageGLBReader.floats(old["diffuseFactor"], count: 4) {
                    made.colour = SIMD4(c[0], c[1], c[2], c[3])
                }
                made.roughness = 1 - (StageGLBReader.number(old["glossinessFactor"]) ?? 1)
                made.metallic = 0
                made.picture = picture(ofTexture: old["diffuseTexture"])
            }
            made.colour = simd_clamp(made.colour, SIMD4(repeating: 0), SIMD4(repeating: 1))
            made.roughness = min(max(made.roughness, 0), 1)
            made.metallic = min(max(made.metallic, 0), 1)

            materials.append(made)
            materialPlaces[index] = materials.count - 1
            return materials.count - 1
        }

        /// Which TEXCOORD set the material's base-colour picture is laid out with.
        private func pictureCoordinateSet(ofMaterial index: Int) -> Int {
            let list = root["materials"] as? [Any] ?? []
            guard index < list.count, let entry = list[index] as? [String: Any] else { return 0 }
            let old = (entry["extensions"] as? [String: Any])?["KHR_materials_pbrSpecularGlossiness"] as? [String: Any]
            let texture: Any?
            if let pbr = entry["pbrMetallicRoughness"] as? [String: Any] {
                texture = pbr["baseColorTexture"]
            } else {
                texture = old?["diffuseTexture"]
            }
            return StageGLBReader.whole((texture as? [String: Any])?["texCoord"]) ?? 0
        }

        /// The picture behind a texture reference, as PNG or JPEG bytes.
        ///
        /// A PNG or JPEG is passed on as its own bytes. A picture of another kind the Mac can
        /// decode (WebP, which many exporters now write) is turned into a PNG. One it cannot
        /// decode (KTX2) gives nil.
        private func picture(ofTexture reference: Any?) -> Data? {
            guard let reference = reference as? [String: Any],
                  let textureIndex = StageGLBReader.whole(reference["index"]) else { return nil }
            let textures = root["textures"] as? [Any] ?? []
            guard textureIndex < textures.count, let texture = textures[textureIndex] as? [String: Any] else { return nil }

            // The plain source first, then the ones extensions name (EXT_texture_webp, KHR_texture_basisu).
            var sources: [Int] = []
            if let plain = StageGLBReader.whole(texture["source"]) { sources.append(plain) }
            for (_, value) in (texture["extensions"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
                if let other = StageGLBReader.whole((value as? [String: Any])?["source"]), !sources.contains(other) {
                    sources.append(other)
                }
            }
            for source in sources {
                if let found = picture(ofImage: source) { return found }
            }
            return nil
        }

        private func picture(ofImage imageIndex: Int) -> Data? {
            if let known = pictures[imageIndex] { return known }
            var found: Data?
            let images = root["images"] as? [Any] ?? []
            if imageIndex < images.count, let image = images[imageIndex] as? [String: Any] {
                var data: Data?
                if let uri = image["uri"] as? String {
                    data = try? bytes(at: uri)
                } else if let viewIndex = StageGLBReader.whole(image["bufferView"]), viewIndex < views.count,
                          let view = views[viewIndex] as? [String: Any],
                          let bufferIndex = StageGLBReader.whole(view["buffer"]),
                          let length = StageGLBReader.whole(view["byteLength"]),
                          let buffer = try? buffer(bufferIndex) {
                    let offset = view["byteOffset"] == nil ? 0 : (StageGLBReader.whole(view["byteOffset"]) ?? Int.max)
                    if offset <= buffer.count, length <= buffer.count - offset {
                        // A copy, so the picture does not keep the whole model file in memory.
                        data = buffer.subdata(in: (buffer.startIndex + offset)..<(buffer.startIndex + offset + length))
                    }
                }
                if let data {
                    found = StageReadSupport.pictureBytes(of: data)
                }
            }
            pictures[imageIndex] = .some(found)
            return found
        }
    }
}
