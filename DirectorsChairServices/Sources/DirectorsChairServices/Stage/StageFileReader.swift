import Foundation
import simd

/// The one door the app uses to open a model file of any kind it can read.
public enum StageFileReader {
    /// Lower-case extensions that can be opened, in the order shown to people.
    public static let readable: [String] = [
        "glb", "gltf", "usdz", "usd", "usda", "usdc", "obj", "stl", "ply", "abc", "blend", "fbx",
    ]

    /// Extensions that need Blender on the Mac.
    public static let needsBlender: [String] = ["blend", "fbx"]

    public struct Result: Sendable {
        public var geometry: StageGeometry
        /// The .glb Blender made, when the file went through Blender.
        public var converted: URL?

        public init(geometry: StageGeometry, converted: URL? = nil) {
            self.geometry = geometry
            self.converted = converted
        }
    }

    /// Reads a model file.
    ///
    /// - Parameter scratch: A folder for the .glb Blender writes when the file needs Blender.
    ///   It is made if it is not there, and the .glb is left in it for the caller to keep or remove.
    public static func read(url: URL, scratch: URL) throws -> Result {
        let kind = url.pathExtension.lowercased()
        var result: Result

        switch kind {
        case "glb", "gltf":
            result = Result(geometry: try StageGLBReader.read(url: url))
        case "usdz", "usd", "usda", "usdc", "obj", "stl", "ply", "abc":
            result = Result(geometry: try StageModelIOReader.read(url: url))
        case _ where needsBlender.contains(kind):
            let converted = try StageBlenderConverter.convert(url, into: scratch)
            result = Result(geometry: try StageGLBReader.read(url: converted), converted: converted)
        default:
            let list = readable.map { "." + $0 }.joined(separator: ", ")
            let what = kind.isEmpty ? "A file with no extension" : "A .\(kind) file"
            throw StageReadError(message: "\(what) cannot be opened as a 3D model. These can: \(list).")
        }

        result.geometry = try tidied(result.geometry)
        return result
    }

    /// Drops what cannot be drawn, gives every part its own name, and refuses a model with broken numbers.
    static func tidied(_ geometry: StageGeometry) throws -> StageGeometry {
        var parts: [StageGeometry.Part] = []
        for part in geometry.parts {
            var kept = part
            kept.pieces = part.pieces.filter { $0.indices.count >= 3 && !$0.positions.isEmpty }
            if !kept.pieces.isEmpty { parts.append(kept) }
        }
        guard !parts.isEmpty else { throw StageReadError.noSurfaces }

        for part in parts {
            for piece in part.pieces {
                let sound = piece.positions.withUnsafeBufferPointer { points in
                    points.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }
                }
                guard sound else { throw StageReadError.notNumbers }
            }
        }

        // "Leg", "Leg 2", "Leg 3": a number for each name that is already taken.
        for index in parts.indices {
            let name = parts[index].name.trimmingCharacters(in: .whitespacesAndNewlines)
            parts[index].name = name.isEmpty ? "Part \(index + 1)" : name
        }
        let given = Set(parts.map(\.name))
        var taken = Set<String>()
        for index in parts.indices {
            let name = parts[index].name
            if taken.insert(name).inserted { continue }
            var number = 2
            while given.contains("\(name) \(number)") || taken.contains("\(name) \(number)") { number += 1 }
            parts[index].name = "\(name) \(number)"
            taken.insert(parts[index].name)
        }

        return StageGeometry(parts: parts, materials: geometry.materials)
    }
}
