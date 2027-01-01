import Foundation
import simd

/// A 3D model as the Stage view draws it.
///
/// Everything is in metres, with Y up and the model's front towards +Z left as the
/// file had it. Every transform in the file is already applied, so a part's points
/// are where they stand in the model. A reader turns a file into this; the renderer,
/// the check and the agent tools only ever see this.
public struct StageGeometry: Sendable, Equatable {
    /// The named parts, in the file's order.
    public var parts: [Part]
    /// The materials the pieces point at.
    public var materials: [Material]

    public init(parts: [Part] = [], materials: [Material] = []) {
        self.parts = parts
        self.materials = materials
    }

    /// One named thing in the model, such as the drawer of a desk.
    public struct Part: Sendable, Equatable {
        public var name: String
        /// One piece for each material the part uses.
        public var pieces: [Piece]

        public init(name: String, pieces: [Piece]) {
            self.name = name
            self.pieces = pieces
        }
    }

    /// Triangles that share one material.
    public struct Piece: Sendable, Equatable {
        /// Points in metres.
        public var positions: [SIMD3<Float>]
        /// One unit normal for each point.
        public var normals: [SIMD3<Float>]
        /// One picture coordinate for each point, or empty. (0, 0) is the picture's top left.
        public var uvs: [SIMD2<Float>]
        /// Three for each triangle, counter-clockwise seen from the front.
        public var indices: [UInt32]
        /// The index of this piece's material in `StageGeometry.materials`, when it has one.
        public var material: Int?

        public init(positions: [SIMD3<Float>], normals: [SIMD3<Float>], uvs: [SIMD2<Float>] = [],
                    indices: [UInt32], material: Int? = nil) {
            self.positions = positions
            self.normals = normals
            self.uvs = uvs
            self.indices = indices
            self.material = material
        }
    }

    /// What a surface is made of, as far as the Stage view draws it.
    public struct Material: Sendable, Equatable {
        public var name: String
        /// Base colour and opacity, linear (not sRGB-encoded), each 0 to 1.
        public var colour: SIMD4<Float>
        /// 0 is a mirror, 1 is chalk.
        public var roughness: Float
        /// 0 is not a metal, 1 is a metal.
        public var metallic: Float
        /// The base-colour picture as PNG or JPEG bytes, when the material has one.
        public var picture: Data?

        public init(name: String, colour: SIMD4<Float> = SIMD4(0.8, 0.8, 0.8, 1),
                    roughness: Float = 0.8, metallic: Float = 0, picture: Data? = nil) {
            self.name = name
            self.colour = colour
            self.roughness = roughness
            self.metallic = metallic
            self.picture = picture
        }
    }
}

/// A box in metres that holds a model or one of its parts.
public struct StageBounds: Sendable, Equatable {
    public var low: SIMD3<Float>
    public var high: SIMD3<Float>

    public init(low: SIMD3<Float>, high: SIMD3<Float>) {
        self.low = low
        self.high = high
    }

    /// The box around these points, or nil when there are none.
    public init?(around points: [SIMD3<Float>]) {
        guard var low = points.first else { return nil }
        var high = low
        for point in points {
            low = simd_min(low, point)
            high = simd_max(high, point)
        }
        self.low = low
        self.high = high
    }

    /// Width (X), height (Y) and depth (Z) in metres.
    public var size: SIMD3<Float> { high - low }
    public var centre: SIMD3<Float> { (low + high) / 2 }
    /// Half the length of the box's diagonal: the radius of a ball that holds it.
    public var radius: Float { simd_length(size) / 2 }

    public func joined(with other: StageBounds) -> StageBounds {
        StageBounds(low: simd_min(low, other.low), high: simd_max(high, other.high))
    }
}

public extension StageGeometry.Piece {
    var triangles: Int { indices.count / 3 }
    var bounds: StageBounds? { StageBounds(around: positions) }
}

public extension StageGeometry.Part {
    var triangles: Int { pieces.reduce(0) { $0 + $1.triangles } }
    var bounds: StageBounds? {
        pieces.compactMap(\.bounds).reduce(nil) { $0?.joined(with: $1) ?? $1 }
    }
}

public extension StageGeometry {
    var triangles: Int { parts.reduce(0) { $0 + $1.triangles } }
    /// How many separate draws the model costs: one for each piece that has triangles.
    var drawCalls: Int { parts.reduce(0) { $0 + $1.pieces.filter { !$0.indices.isEmpty }.count } }
    var bounds: StageBounds? {
        parts.compactMap(\.bounds).reduce(nil) { $0?.joined(with: $1) ?? $1 }
    }
    var isEmpty: Bool { triangles == 0 }

    /// The same model with every point multiplied by `factor`, for a file that came in the wrong unit.
    func scaled(by factor: Float) -> StageGeometry {
        var copy = self
        for part in copy.parts.indices {
            for piece in copy.parts[part].pieces.indices {
                copy.parts[part].pieces[piece].positions = copy.parts[part].pieces[piece].positions.map { $0 * factor }
            }
        }
        return copy
    }
}

public extension StageGeometry.Piece {
    /// A box between two corners, with flat faces, for tests and for the shapes a later build will make.
    static func box(low: SIMD3<Float>, high: SIMD3<Float>, material: Int? = nil) -> StageGeometry.Piece {
        // Each face: its outward direction and its four corners, counter-clockwise seen from outside.
        let faces: [(SIMD3<Float>, [SIMD3<Float>])] = [
            (SIMD3(0, 0, 1), [SIMD3(low.x, low.y, high.z), SIMD3(high.x, low.y, high.z), SIMD3(high.x, high.y, high.z), SIMD3(low.x, high.y, high.z)]),
            (SIMD3(0, 0, -1), [SIMD3(high.x, low.y, low.z), SIMD3(low.x, low.y, low.z), SIMD3(low.x, high.y, low.z), SIMD3(high.x, high.y, low.z)]),
            (SIMD3(1, 0, 0), [SIMD3(high.x, low.y, high.z), SIMD3(high.x, low.y, low.z), SIMD3(high.x, high.y, low.z), SIMD3(high.x, high.y, high.z)]),
            (SIMD3(-1, 0, 0), [SIMD3(low.x, low.y, low.z), SIMD3(low.x, low.y, high.z), SIMD3(low.x, high.y, high.z), SIMD3(low.x, high.y, low.z)]),
            (SIMD3(0, 1, 0), [SIMD3(low.x, high.y, high.z), SIMD3(high.x, high.y, high.z), SIMD3(high.x, high.y, low.z), SIMD3(low.x, high.y, low.z)]),
            (SIMD3(0, -1, 0), [SIMD3(low.x, low.y, low.z), SIMD3(high.x, low.y, low.z), SIMD3(high.x, low.y, high.z), SIMD3(low.x, low.y, high.z)])
        ]
        var piece = StageGeometry.Piece(positions: [], normals: [], uvs: [], indices: [], material: material)
        for (normal, corners) in faces {
            let base = UInt32(piece.positions.count)
            piece.positions.append(contentsOf: corners)
            piece.normals.append(contentsOf: [normal, normal, normal, normal])
            piece.uvs.append(contentsOf: [SIMD2(0, 1), SIMD2(1, 1), SIMD2(1, 0), SIMD2(0, 0)])
            piece.indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }
        return piece
    }
}

public extension StageGeometry {
    /// A desk 1.8 m wide, 0.75 m tall and 0.9 m deep in three named parts, standing on the floor.
    /// The same desk the Blender import check used, for tests and empty-state pictures.
    static var sampleDesk: StageGeometry {
        let wood = Material(name: "Oak", colour: SIMD4(0.42, 0.26, 0.15, 1), roughness: 0.6)
        let dark = Material(name: "Dark oak", colour: SIMD4(0.2, 0.12, 0.07, 1), roughness: 0.7)
        let brass = Material(name: "Brass", colour: SIMD4(0.78, 0.57, 0.11, 1), roughness: 0.35, metallic: 1)
        let top = Part(name: "Top", pieces: [.box(low: SIMD3(-0.9, 0.7, -0.45), high: SIMD3(0.9, 0.75, 0.45), material: 0)])
        let legs = Part(name: "Legs", pieces: [
            .box(low: SIMD3(-0.85, 0, -0.4), high: SIMD3(-0.8, 0.7, 0.4), material: 1),
            .box(low: SIMD3(0.8, 0, -0.4), high: SIMD3(0.85, 0.7, 0.4), material: 1)
        ])
        let drawer = Part(name: "Drawer", pieces: [
            .box(low: SIMD3(0.2, 0.5, -0.35), high: SIMD3(0.8, 0.7, 0.42), material: 1),
            .box(low: SIMD3(0.45, 0.58, 0.42), high: SIMD3(0.55, 0.62, 0.45), material: 2)
        ])
        return StageGeometry(parts: [top, legs, drawer], materials: [wood, dark, brass])
    }
}
