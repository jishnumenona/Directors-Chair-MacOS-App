import CoreGraphics
import Foundation
import ImageIO
import ModelIO
import simd

/// Reads the files Apple's Model I/O opens: usdz, usd, usda, usdc, obj, stl, ply and abc.
///
/// What was checked on macOS 27.3 with files written by Blender 5.2 (see the tests):
/// - `MDLAsset.upAxis` tells the truth for usdz, usdc and usda (Blender writes Z up; a file
///   written Y up says so), so a Z-up file is turned a quarter turn to stand with Y up.
///   obj and abc from Blender are already Y up and say so. stl and ply cannot say which way
///   is up and Model I/O always reports Y, so they are left as the file has them.
/// - Model I/O does not apply a USD file's `metersPerUnit`: a file in centimetres comes in
///   a hundred times too big. `StageGeometry.scaled(by:)` is there for that.
/// - A USD material carries two base colours: a grey that Model I/O puts in by itself and the
///   file's own, which comes last. The last is the one used.
/// - An OBJ comes back as one mesh whatever it held. Its pieces are named "object_material",
///   which is how the parts are told apart again here. OBJ materials are read from the .mtl
///   beside the file (Kd, d, Ns or Pr, Pm, map_Kd), because Model I/O does not pass on roughness.
/// - stl, ply and abc carry no materials, and a USD mesh may have none bound; Model I/O invents
///   a white one for each, which is dropped, so those pieces have no material.
/// - A part is named after the thing people named: in USD a mesh that sits alone under a
///   transform takes the transform's name (Blender names the transform after the object and the
///   mesh after its mesh data).
/// - Not handled: USD instancing, animation and skinning (the rest shape is shown), vertex
///   colours, and materials that are not UsdPreviewSurface (they keep their name only).
public enum StageModelIOReader {

    public static func read(url: URL) throws -> StageGeometry {
        let name = url.lastPathComponent
        let kind = url.pathExtension.lowercased()
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw StageReadError.cannotOpen(name)
        }
        guard MDLAsset.canImportFileExtension(kind) else {
            throw StageReadError(message: "“\(name)” is not a kind of model this Mac can open. Export it as .glb or .usdz and try again.")
        }
        var problem: NSError?
        let asset = MDLAsset(url: url, vertexDescriptor: nil, bufferAllocator: nil,
                             preserveTopology: false, error: &problem)
        guard asset.count > 0 else {
            throw StageReadError(message: "“\(name)” could not be read as a model. The file may be damaged or cut off. Export it again from your 3D program.")
        }
        return try read(asset: asset, url: url)
    }

    /// The vertex layout every mesh is put into before its points are read.
    static func layout() -> MDLVertexDescriptor {
        let layout = MDLVertexDescriptor()
        layout.attributes[0] = MDLVertexAttribute(name: MDLVertexAttributePosition, format: .float3, offset: 0, bufferIndex: 0)
        layout.attributes[1] = MDLVertexAttribute(name: MDLVertexAttributeNormal, format: .float3, offset: 12, bufferIndex: 0)
        layout.attributes[2] = MDLVertexAttribute(name: MDLVertexAttributeTextureCoordinate, format: .float2, offset: 24, bufferIndex: 0)
        layout.layouts[0] = MDLVertexBufferLayout(stride: 32)
        return layout
    }

    static func read(asset: MDLAsset, url: URL) throws -> StageGeometry {
        let kind = url.pathExtension.lowercased()
        let fileName = url.deletingPathExtension().lastPathComponent
        var materials = Materials(asset: asset, url: url, kind: kind)

        // Z up (Blender's USD) becomes Y up: a quarter turn about X, so (x, y, z) goes to (x, z, -y).
        let up = asset.upAxis
        var upright = matrix_identity_float4x4
        if up.z > 0.5, abs(up.y) < 0.5 {
            upright = simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 0, -1, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 0, 1)))
        }

        var meshes: [MDLMesh] = []
        var waiting: [MDLObject] = (0..<asset.count).reversed().map { asset.object(at: $0) }
        var seen = Set<ObjectIdentifier>()
        while let object = waiting.popLast() {
            guard seen.insert(ObjectIdentifier(object)).inserted else { continue }
            if let mesh = object as? MDLMesh { meshes.append(mesh) }
            waiting.append(contentsOf: object.children.objects.reversed())
        }

        var parts: [StageGeometry.Part] = []
        for mesh in meshes {
            let vertexCount = mesh.vertexCount
            guard vertexCount > 0, let submeshes = mesh.submeshes, submeshes.count > 0 else { continue }

            let had = mesh.vertexDescriptor
            let hadNormals = Self.has(MDLVertexAttributeNormal, in: had)
            let hadUVs = Self.has(MDLVertexAttributeTextureCoordinate, in: had)
            if !hadNormals {
                mesh.addNormals(withAttributeNamed: MDLVertexAttributeNormal, creaseThreshold: 0.5)
            }
            mesh.vertexDescriptor = layout()
            // addNormals may have split points, so count again.
            let count = mesh.vertexCount
            guard count > 0, let buffer = mesh.vertexBuffers.first, buffer.length >= count * 32 else { continue }

            var positions = [SIMD3<Float>](repeating: .zero, count: count)
            var normals = [SIMD3<Float>](repeating: .zero, count: count)
            var uvs = [SIMD2<Float>](repeating: .zero, count: hadUVs ? count : 0)
            do {
                let map = buffer.map()
                let bytes = UnsafeRawBufferPointer(start: map.bytes, count: count * 32)
                for index in 0..<count {
                    let from = index * 32
                    positions[index] = SIMD3(bytes.loadUnaligned(fromByteOffset: from, as: Float.self),
                                             bytes.loadUnaligned(fromByteOffset: from + 4, as: Float.self),
                                             bytes.loadUnaligned(fromByteOffset: from + 8, as: Float.self))
                    normals[index] = SIMD3(bytes.loadUnaligned(fromByteOffset: from + 12, as: Float.self),
                                           bytes.loadUnaligned(fromByteOffset: from + 16, as: Float.self),
                                           bytes.loadUnaligned(fromByteOffset: from + 20, as: Float.self))
                    if hadUVs {
                        // USD and OBJ put (0, 0) at the bottom left; the Stage wants the top left.
                        uvs[index] = SIMD2(bytes.loadUnaligned(fromByteOffset: from + 24, as: Float.self),
                                           1 - bytes.loadUnaligned(fromByteOffset: from + 28, as: Float.self))
                    }
                }
            }

            let world = upright * MDLTransform.globalTransform(with: mesh, atTime: asset.startTime)
            let meshName = Self.name(of: mesh, fallback: fileName)

            // An OBJ's objects all arrive in one mesh; its pieces say which object they came from.
            var order: [String] = []
            var grouped: [String: [StageGeometry.Piece]] = [:]
            for case let submesh as MDLSubmesh in submeshes {
                let triangles = Self.triangles(of: submesh, vertexCount: count)
                guard !triangles.isEmpty else { continue }
                var piece = Self.piece(positions: positions, normals: normals, uvs: uvs, triangles: triangles)
                StageReadSupport.bake(world, positions: &piece.positions, normals: &piece.normals, indices: &piece.indices)
                piece.material = materials.place(of: submesh.material)

                var partName = meshName
                if kind == "obj" {
                    partName = Self.objectName(ofOBJPiece: submesh.name, material: submesh.material?.name) ?? fileName
                }
                if grouped[partName] == nil { order.append(partName) }
                grouped[partName, default: []].append(piece)
            }
            for partName in order {
                parts.append(StageGeometry.Part(name: partName, pieces: grouped[partName] ?? []))
            }
        }

        let result = StageGeometry(parts: parts, materials: materials.list)
        guard !result.isEmpty else { throw StageReadError.noSurfaces }
        return result
    }

    private static func has(_ attribute: String, in descriptor: MDLVertexDescriptor) -> Bool {
        for case let entry as MDLVertexAttribute in descriptor.attributes where entry.name == attribute {
            return entry.format != .invalid
        }
        return false
    }

    // MARK: Names

    /// The name people gave the thing. In USD the mesh often sits alone under a transform that
    /// carries the object's name (Blender names the mesh after its mesh data, which two objects
    /// can share), so a lone mesh takes its parent's name; so does a mesh called only "mesh".
    private static func name(of mesh: MDLMesh, fallback: String) -> String {
        var object: MDLObject? = mesh
        if let parent = mesh.parent, parent.children.objects.count == 1, parent.parent != nil, !isGeneric(parent.name) {
            return parent.name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        while let current = object {
            if !isGeneric(current.name) { return current.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            object = current.parent
        }
        return fallback
    }

    private static func isGeneric(_ name: String) -> Bool {
        let bare = name.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " _.-0123456789\n\t"))
        return ["", "mesh", "geometry", "geom", "submesh"].contains(bare)
    }

    /// Model I/O names an OBJ piece "object_material". Take the material back off.
    private static func objectName(ofOBJPiece piece: String, material: String?) -> String? {
        var name = piece
        if let material, !material.isEmpty, name.hasSuffix("_" + material) {
            name = String(name.dropLast(material.count + 1))
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // "MDL_OBJ" is what Model I/O calls an object the file did not name.
        return name.isEmpty || name == "MDL_OBJ" ? nil : name
    }

    // MARK: Triangles

    /// A submesh's faces as triangles, whatever shape they were stored in. Points and lines give none,
    /// and so does a submesh that names a point the mesh does not have.
    static func triangles(of submesh: MDLSubmesh, vertexCount: Int) -> [UInt32] {
        let count = submesh.indexCount
        guard count >= 3 else { return [] }
        let buffer = submesh.indexBuffer(asIndexType: .uInt32)
        guard buffer.length >= count * 4 else { return [] }
        var order = [UInt32](repeating: 0, count: count)
        do {
            let map = buffer.map()
            order.withUnsafeMutableBytes { $0.copyMemory(from: UnsafeRawBufferPointer(start: map.bytes, count: count * 4)) }
        }
        guard !order.contains(where: { $0 >= UInt32(clamping: vertexCount) }) else { return [] }

        var result: [UInt32] = []
        switch submesh.geometryType {
        case .triangles:
            result = count % 3 == 0 ? order : Array(order.prefix(count - count % 3))
        case .triangleStrips:
            result.reserveCapacity((count - 2) * 3)
            for index in 0..<(count - 2) {
                let a = order[index], b = order[index + 1], c = order[index + 2]
                guard a != b, b != c, a != c else { continue }
                if index % 2 == 0 {
                    result.append(a); result.append(b); result.append(c)
                } else {
                    result.append(b); result.append(a); result.append(c)
                }
            }
        case .quads:
            result.reserveCapacity(count / 4 * 6)
            var first = 0
            while first + 3 < count {
                result.append(order[first]); result.append(order[first + 1]); result.append(order[first + 2])
                result.append(order[first]); result.append(order[first + 2]); result.append(order[first + 3])
                first += 4
            }
        case .variableTopology:
            guard let topology = submesh.topology, let faces = topology.faceTopology,
                  topology.faceCount > 0, faces.length >= topology.faceCount else { return [] }
            let map = faces.map()
            let sizes = UnsafeRawBufferPointer(start: map.bytes, count: topology.faceCount)
            var first = 0
            for size in sizes {
                let corners = Int(size)
                guard first + corners <= count else { break }
                if corners >= 3 {
                    for corner in 1..<(corners - 1) {
                        result.append(order[first]); result.append(order[first + corner]); result.append(order[first + corner + 1])
                    }
                }
                first += corners
            }
        default:
            return []
        }
        return result
    }

    /// The points one set of triangles uses, taken out of the mesh's shared list.
    private static func piece(positions: [SIMD3<Float>], normals: [SIMD3<Float>], uvs: [SIMD2<Float>],
                              triangles: [UInt32]) -> StageGeometry.Piece {
        var place = [UInt32](repeating: .max, count: positions.count)
        var piece = StageGeometry.Piece(positions: [], normals: [], uvs: [], indices: [])
        piece.indices.reserveCapacity(triangles.count)
        for old in triangles {
            let from = Int(old)
            if place[from] == .max {
                place[from] = UInt32(piece.positions.count)
                piece.positions.append(positions[from])
                piece.normals.append(normals[from])
                if !uvs.isEmpty { piece.uvs.append(uvs[from]) }
            }
            piece.indices.append(place[from])
        }
        return piece
    }

    // MARK: Materials

    private struct Materials {
        let asset: MDLAsset
        let url: URL
        let kind: String
        var list: [StageGeometry.Material] = []
        private var places: [ObjectIdentifier: Int] = [:]
        private var namedPlaces: [String: Int] = [:]
        private var fromMTL: [String: StageGeometry.Material]?
        private var pictures: [String: Data?] = [:]
        private var loadedTextures = false

        init(asset: MDLAsset, url: URL, kind: String) {
            self.asset = asset
            self.url = url
            self.kind = kind
        }

        mutating func place(of material: MDLMaterial?) -> Int? {
            guard let material else { return nil }
            // These kinds hold no materials: Model I/O makes up a white one.
            if ["stl", "ply", "abc"].contains(kind) { return nil }
            if let known = places[ObjectIdentifier(material)] { return known }

            let made: StageGeometry.Material
            if kind == "obj" {
                // Faces with no "usemtl" before them come with a material that has no name.
                guard !material.name.isEmpty else { return nil }
                if let known = namedPlaces[material.name] { return known }
                if fromMTL == nil { fromMTL = StageModelIOReader.materials(besideOBJ: url) }
                made = fromMTL?[material.name] ?? StageGeometry.Material(name: material.name)
            } else {
                // A mesh with no material bound gets one from Model I/O called "material" that
                // says nothing of roughness; a material from the file always does.
                if Self.properties(of: material, .roughness).isEmpty {
                    // The same happens to a material Model I/O cannot read (MaterialX, say):
                    // the name is the file's, the values are not. Keep the name, use plain values.
                    guard !material.name.isEmpty, material.name != "material" else { return nil }
                    made = StageGeometry.Material(name: material.name)
                } else {
                    made = read(material)
                }
            }
            // Model I/O hands out a fresh material for each mesh that uses one, so a material
            // shared by ten meshes arrives ten times. Keep one.
            let place: Int
            if let same = list.firstIndex(of: made) {
                place = same
            } else {
                list.append(made)
                place = list.count - 1
            }
            places[ObjectIdentifier(material)] = place
            if kind == "obj" { namedPlaces[material.name] = place }
            return place
        }

        private mutating func read(_ material: MDLMaterial) -> StageGeometry.Material {
            var made = StageGeometry.Material(name: material.name.isEmpty ? "Material \(list.count + 1)" : material.name)

            // The file's own base colour comes after the grey that Model I/O starts every material
            // with, so the last one is the one to believe. When it is a picture that cannot be
            // loaded, the material keeps the plain colour it started with here, not that grey.
            if let property = Self.properties(of: material, .baseColor).last {
                if let colour = StageModelIOReader.colour(of: property) {
                    made.colour = SIMD4(colour.x, colour.y, colour.z, made.colour.w)
                } else if let picture = picture(of: property) {
                    made.picture = picture
                    made.colour = SIMD4(1, 1, 1, made.colour.w)
                }
            }
            if let value = Self.number(material, .roughness) { made.roughness = value }
            if let value = Self.number(material, .metallic) { made.metallic = value }
            if let value = Self.number(material, .opacity) { made.colour.w = value }
            return made
        }

        /// A material's properties of one meaning, in the order the material holds them.
        /// (`properties(with:)` does not keep that order, and the order is what tells the file's
        /// own base colour from the grey Model I/O starts with.)
        private static func properties(of material: MDLMaterial, _ semantic: MDLMaterialSemantic) -> [MDLMaterialProperty] {
            (0..<material.count).compactMap { material[$0] }.filter { $0.semantic == semantic }
        }

        private static func number(_ material: MDLMaterial, _ semantic: MDLMaterialSemantic) -> Float? {
            for property in properties(of: material, semantic).reversed() where property.type == .float {
                let value = property.floatValue
                if value.isFinite { return min(max(value, 0), 1) }
            }
            return nil
        }

        /// The picture a base-colour property points at, as PNG or JPEG bytes.
        private mutating func picture(of property: MDLMaterialProperty) -> Data? {
            guard [.texture, .string, .URL].contains(property.type) else { return nil }
            let key = (property.stringValue ?? "") + "|" + (property.urlValue?.absoluteString ?? "")
            if key != "|", let known = pictures[key] { return known }
            let found = load(pictureOf: property)
            if key != "|" { pictures[key] = .some(found) }
            return found
        }

        private mutating func load(pictureOf property: MDLMaterialProperty) -> Data? {
            let folder = url.deletingLastPathComponent()

            // Inside a usdz the picture is named "archive.usdz[textures/wood.png]".
            if let text = property.stringValue, text.hasSuffix("]"), let open = text.lastIndex(of: "[") {
                let inner = String(text[text.index(after: open)..<text.index(before: text.endIndex)])
                let archive = String(text[text.startIndex..<open])
                let archiveURL = archive.isEmpty ? url : URL(fileURLWithPath: archive, relativeTo: folder)
                if let data = StageModelIOReader.file(named: inner, inArchive: archiveURL),
                   let picture = StageReadSupport.pictureBytes(of: data) {
                    return picture
                }
            }
            var candidates: [URL] = []
            if let file = property.urlValue, file.isFileURL { candidates.append(file) }
            if let text = property.stringValue, !text.isEmpty, !text.hasSuffix("]") {
                candidates.append(text.hasPrefix("/") ? URL(fileURLWithPath: text) : folder.appendingPathComponent(text))
            }
            for file in candidates where !["usdz", "usd", "usda", "usdc"].contains(file.pathExtension.lowercased()) {
                if let data = try? Data(contentsOf: file), let picture = StageReadSupport.pictureBytes(of: data) {
                    return picture
                }
            }
            // Last, whatever Model I/O itself can decode.
            if !loadedTextures {
                asset.loadTextures()
                loadedTextures = true
            }
            if let texture = property.textureSamplerValue?.texture {
                return StageModelIOReader.picture(from: texture)
            }
            return nil
        }
    }

    /// A colour property as linear red, green and blue.
    private static func colour(of property: MDLMaterialProperty) -> SIMD3<Float>? {
        var value: SIMD3<Float>
        switch property.type {
        case .float3:
            value = property.float3Value
        case .float4:
            let four = property.float4Value
            value = SIMD3(four.x, four.y, four.z)
        case .color:
            guard let colour = property.color,
                  let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
                  let converted = colour.converted(to: linear, intent: .defaultIntent, options: nil),
                  let parts = converted.components, parts.count >= 3 else { return nil }
            value = SIMD3(Float(parts[0]), Float(parts[1]), Float(parts[2]))
        default:
            return nil
        }
        guard value.x.isFinite, value.y.isFinite, value.z.isFinite else { return nil }
        return simd_clamp(value, SIMD3(repeating: 0), SIMD3(repeating: 1))
    }

    /// A texture Model I/O loaded for an asset, as PNG bytes, the right way up.
    /// (Checked with a usdz. A bare `MDLURLTexture` made by hand comes out upside down from the
    /// same call, so this is only for textures an asset hands over.)
    static func picture(from texture: MDLTexture) -> Data? {
        guard let image = texture.imageFromTexture()?.takeUnretainedValue() else { return nil }
        return StageReadSupport.png(from: image)
    }

    // MARK: A file inside a usdz

    /// One file out of a usdz, which is a zip whose files are stored without compression.
    /// Returns nil for anything else, such as a compressed entry.
    static func file(named wanted: String, inArchive archive: URL) -> Data? {
        guard let data = try? Data(contentsOf: archive, options: .mappedIfSafe), data.count >= 22 else { return nil }
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Data? in
            func short(_ offset: Int) -> Int? {
                guard offset >= 0, offset + 2 <= bytes.count else { return nil }
                return Int(UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self)))
            }
            func long(_ offset: Int) -> Int? {
                guard offset >= 0, offset + 4 <= bytes.count else { return nil }
                return Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
            }
            // The list of files is named by a record at the very end of the zip.
            var end = bytes.count - 22
            let lowest = max(0, bytes.count - 22 - 65_535)
            while end >= lowest, long(end) != 0x0605_4B50 { end -= 1 }
            guard end >= lowest, let entries = short(end + 10), var offset = long(end + 16) else { return nil }

            for _ in 0..<entries {
                guard long(offset) == 0x0201_4B50,
                      let method = short(offset + 10), let size = long(offset + 20),
                      let nameLength = short(offset + 28), let extraLength = short(offset + 30),
                      let commentLength = short(offset + 32), let header = long(offset + 42),
                      offset + 46 + nameLength <= bytes.count else { return nil }
                let name = String(decoding: UnsafeRawBufferPointer(rebasing: bytes[(offset + 46)..<(offset + 46 + nameLength)]), as: UTF8.self)
                if name == wanted {
                    guard method == 0, long(header) == 0x0403_4B50,
                          let localName = short(header + 26), let localExtra = short(header + 28) else { return nil }
                    let start = header + 30 + localName + localExtra
                    guard start <= bytes.count, size <= bytes.count - start else { return nil }
                    return Data(UnsafeRawBufferPointer(rebasing: bytes[start..<(start + size)]))
                }
                offset += 46 + nameLength + extraLength + commentLength
            }
            return nil
        }
    }

    // MARK: The .mtl beside an OBJ

    /// The materials in the .mtl files an OBJ names (or the one with the OBJ's own name), by name.
    static func materials(besideOBJ url: URL) -> [String: StageGeometry.Material] {
        let folder = url.deletingLastPathComponent()
        var files: [URL] = []
        // "mtllib" lines stand near the top; a big OBJ is not read through twice for them.
        if let handle = try? FileHandle(forReadingFrom: url) {
            let head = (try? handle.read(upToCount: 262_144)) ?? Data()
            try? handle.close()
            for line in String(decoding: head, as: UTF8.self).split(whereSeparator: \.isNewline) {
                let text = line.trimmingCharacters(in: .whitespaces)
                guard text.hasPrefix("mtllib ") else { continue }
                let name = text.dropFirst(7).trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { files.append(folder.appendingPathComponent(name)) }
            }
        }
        files.append(url.deletingPathExtension().appendingPathExtension("mtl"))

        var result: [String: StageGeometry.Material] = [:]
        for file in files {
            guard let data = try? Data(contentsOf: file) else { continue }
            for material in parse(mtl: String(decoding: data, as: UTF8.self), folder: file.deletingLastPathComponent())
            where result[material.name] == nil {
                result[material.name] = material
            }
        }
        return result
    }

    static func parse(mtl text: String, folder: URL) -> [StageGeometry.Material] {
        var result: [StageGeometry.Material] = []
        var current: StageGeometry.Material?
        var hasColour = false, hasRoughness = false

        func close() {
            guard var material = current else { return }
            if material.picture != nil, !hasColour { material.colour = SIMD4(1, 1, 1, material.colour.w) }
            result.append(material)
        }
        func numbers(_ words: ArraySlice<Substring>) -> [Float] {
            words.compactMap { Float($0) }.filter(\.isFinite)
        }

        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            let words = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let key = words.first else { continue }
            let rest = trimmed.dropFirst(key.count).trimmingCharacters(in: .whitespaces)
            let values = numbers(words.dropFirst())

            if key == "newmtl" {
                close()
                current = StageGeometry.Material(name: rest)
                hasColour = false
                hasRoughness = false
                continue
            }
            guard current != nil else { continue }
            switch key {
            case "Kd" where values.count >= 3:
                let opacity = current?.colour.w ?? 1
                current?.colour = SIMD4(min(max(values[0], 0), 1), min(max(values[1], 0), 1), min(max(values[2], 0), 1), opacity)
                hasColour = true
            case "d" where values.count >= 1:
                current?.colour.w = min(max(values[0], 0), 1)
            case "Tr" where values.count >= 1:
                current?.colour.w = 1 - min(max(values[0], 0), 1)
            case "Pr" where values.count >= 1:
                current?.roughness = min(max(values[0], 0), 1)
                hasRoughness = true
            case "Pm" where values.count >= 1:
                current?.metallic = min(max(values[0], 0), 1)
            case "Ns" where values.count >= 1 && !hasRoughness:
                // Shininess 0 to 1000, the way Blender writes it: 1000 x (1 - roughness) squared.
                current?.roughness = 1 - (min(max(values[0], 0), 1000) / 1000).squareRoot()
            case "map_Kd":
                // Options such as "-s 1 1 1" come before the file's name.
                var parts = Array(words.dropFirst())
                while let first = parts.first, first.hasPrefix("-"), parts.count > 1 {
                    parts.removeFirst()
                    while let next = parts.first, parts.count > 1, Float(next) != nil || next == "on" || next == "off" {
                        parts.removeFirst()
                    }
                }
                let name = parts.joined(separator: " ").replacingOccurrences(of: "\\", with: "/")
                guard !name.isEmpty else { break }
                let file = name.hasPrefix("/") ? URL(fileURLWithPath: name) : folder.appendingPathComponent(name)
                if let data = try? Data(contentsOf: file) {
                    current?.picture = StageReadSupport.pictureBytes(of: data)
                }
            default:
                break
            }
        }
        close()
        return result
    }
}
