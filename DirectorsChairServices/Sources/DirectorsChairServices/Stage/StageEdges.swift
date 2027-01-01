import Foundation
import simd

/// The lines the Outline look draws: the rims of a model and its creases.
public enum StageEdges {
    /// Two faces that meet at more than this angle show a line between them (24 degrees, as in the design).
    public static let creaseAngle: Float = 24 * .pi / 180

    /// Pairs of points, two for each line, in the model's own space.
    ///
    /// An edge is drawn when only one face uses it, or when the faces on its two sides turn
    /// away from each other by more than `creaseAngle`. Points that sit in the same place are
    /// treated as one, because a file usually splits a corner into several points.
    public static func lines(for geometry: StageGeometry, creaseAngle: Float = StageEdges.creaseAngle) -> [SIMD3<Float>] {
        var lines: [SIMD3<Float>] = []
        let threshold = cos(creaseAngle)
        for part in geometry.parts {
            appendLines(of: part, threshold: threshold, to: &lines)
        }
        return lines
    }

    private struct Entry {
        var key: UInt64
        var normal: SIMD3<Float>
        var a: SIMD3<Float>
        var b: SIMD3<Float>
    }

    private static func appendLines(of part: StageGeometry.Part, threshold: Float, to lines: inout [SIMD3<Float>]) {
        // One number for each place in the part, whichever piece the point belongs to.
        var places: [SIMD3<Int32>: UInt32] = [:]
        var entries: [Entry] = []
        entries.reserveCapacity(part.triangles * 3)
        guard let bounds = part.bounds else { return }
        // A ten-thousandth of the part's size, and never coarser than a tenth of a millimetre on a small part.
        let grain = max(bounds.radius * 2 / 100_000, 1e-6)
        for piece in part.pieces {
            let count = piece.positions.count
            guard count > 0 else { continue }
            var ids = [UInt32](repeating: 0, count: count)
            piece.positions.withUnsafeBufferPointer { positions in
                for index in 0..<count {
                    let p = positions[index] / grain
                    let cell = SIMD3<Int32>(Int32(clamping: Int(p.x.rounded())), Int32(clamping: Int(p.y.rounded())),
                                            Int32(clamping: Int(p.z.rounded())))
                    if let known = places[cell] {
                        ids[index] = known
                    } else {
                        let made = UInt32(places.count)
                        places[cell] = made
                        ids[index] = made
                    }
                }
            }
            piece.positions.withUnsafeBufferPointer { positions in
                piece.indices.withUnsafeBufferPointer { indices in
                    var triangle = 0
                    while triangle + 2 < indices.count {
                        let i0 = Int(indices[triangle]), i1 = Int(indices[triangle + 1]), i2 = Int(indices[triangle + 2])
                        triangle += 3
                        guard i0 < count, i1 < count, i2 < count else { continue }
                        let p0 = positions[i0], p1 = positions[i1], p2 = positions[i2]
                        let cross = simd_cross(p1 - p0, p2 - p0)
                        let length = simd_length(cross)
                        guard length > 0, length.isFinite else { continue }
                        let normal = cross / length
                        let corners = [(i0, i1, p0, p1), (i1, i2, p1, p2), (i2, i0, p2, p0)]
                        for (from, to, a, b) in corners {
                            let x = ids[from], y = ids[to]
                            guard x != y else { continue }
                            let key = x < y ? UInt64(x) << 32 | UInt64(y) : UInt64(y) << 32 | UInt64(x)
                            entries.append(Entry(key: key, normal: normal, a: a, b: b))
                        }
                    }
                }
            }
        }
        entries.sort { $0.key < $1.key }
        var start = 0
        while start < entries.count {
            var end = start + 1
            while end < entries.count, entries[end].key == entries[start].key { end += 1 }
            var drawn = end - start == 1
            if !drawn {
                // A crease between any two of the faces that share the edge.
                let first = entries[start].normal
                for other in (start + 1)..<end where simd_dot(first, entries[other].normal) < threshold {
                    drawn = true
                    break
                }
            }
            if drawn {
                lines.append(entries[start].a)
                lines.append(entries[start].b)
            }
            start = end
        }
    }
}

/// Finding what is under the pointer.
public enum StagePick {
    public struct Hit: Equatable, Sendable {
        /// The index of the part in `StageGeometry.parts`.
        public var part: Int
        /// Where the line of sight meets it.
        public var point: SIMD3<Float>
        /// Metres from the eye.
        public var distance: Float
    }

    /// The nearest part that a line of sight meets, or nil when it meets nothing.
    public static func hit(origin: SIMD3<Float>, direction: SIMD3<Float>, in geometry: StageGeometry) -> Hit? {
        var best: Hit?
        for (index, part) in geometry.parts.enumerated() {
            guard let bounds = part.bounds, crosses(bounds, origin: origin, direction: direction) else { continue }
            for piece in part.pieces {
                let count = piece.positions.count
                piece.positions.withUnsafeBufferPointer { positions in
                    piece.indices.withUnsafeBufferPointer { indices in
                        var triangle = 0
                        while triangle + 2 < indices.count {
                            let i0 = Int(indices[triangle]), i1 = Int(indices[triangle + 1]), i2 = Int(indices[triangle + 2])
                            triangle += 3
                            guard i0 < count, i1 < count, i2 < count else { continue }
                            guard let t = distance(origin: origin, direction: direction,
                                                   positions[i0], positions[i1], positions[i2]) else { continue }
                            if best == nil || t < best!.distance {
                                best = Hit(part: index, point: origin + direction * t, distance: t)
                            }
                        }
                    }
                }
            }
        }
        return best
    }

    /// Whether a line of sight passes through a box.
    static func crosses(_ bounds: StageBounds, origin: SIMD3<Float>, direction: SIMD3<Float>) -> Bool {
        var near = -Float.infinity, far = Float.infinity
        for axis in 0..<3 {
            let o = origin[axis], d = direction[axis]
            let low = bounds.low[axis] - 1e-4, high = bounds.high[axis] + 1e-4
            if abs(d) < 1e-9 {
                if o < low || o > high { return false }
                continue
            }
            var t0 = (low - o) / d, t1 = (high - o) / d
            if t0 > t1 { swap(&t0, &t1) }
            near = max(near, t0)
            far = min(far, t1)
            if near > far { return false }
        }
        return far >= 0
    }

    /// How far along a line of sight a triangle is met, from either side. Nil when it is missed.
    static func distance(origin: SIMD3<Float>, direction: SIMD3<Float>,
                         _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) -> Float? {
        let e1 = b - a, e2 = c - a
        let p = simd_cross(direction, e2)
        let det = simd_dot(e1, p)
        guard abs(det) > 1e-12 else { return nil }
        let inverse = 1 / det
        let s = origin - a
        let u = simd_dot(s, p) * inverse
        guard u >= 0, u <= 1 else { return nil }
        let q = simd_cross(s, e1)
        let v = simd_dot(direction, q) * inverse
        guard v >= 0, u + v <= 1 else { return nil }
        let t = simd_dot(e2, q) * inverse
        return t > 1e-5 ? t : nil
    }
}
