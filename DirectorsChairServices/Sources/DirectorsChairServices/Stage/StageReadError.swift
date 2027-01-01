import CoreGraphics
import Foundation
import ImageIO
import simd

/// Why a model file could not be opened, in words for the person who chose the file.
public struct StageReadError: LocalizedError, Equatable {
    public var message: String
    public var errorDescription: String? { message }

    public init(message: String) {
        self.message = message
    }
}

extension StageReadError {
    static func cannotOpen(_ name: String) -> StageReadError {
        StageReadError(message: "“\(name)” could not be opened. Check that the file is still there and that you are allowed to read it.")
    }

    static func damaged(_ name: String? = nil) -> StageReadError {
        let file = name.map { "“\($0)”" } ?? "This model file"
        return StageReadError(message: "\(file) is damaged: part of it points past the end of the file. Export it again from your 3D program.")
    }

    static let cutOff = StageReadError(message: "This model file is cut off before its end, so it cannot be opened. Copy it or export it again.")

    static let noSurfaces = StageReadError(message: "This file holds no surfaces to show. It may hold only points, lines, cameras or lights. Export the model itself again.")

    static let notNumbers = StageReadError(message: "The file holds points that are not numbers, so the model cannot be drawn. Export it again from your 3D program.")
}

/// The sums the readers share: baking a transform into points, and making normals for a mesh that has none.
enum StageReadSupport {

    /// Moves points and normals by `matrix`. Normals go by the inverse transpose and come out one long;
    /// when the transform mirrors, each triangle is turned round so its front still faces out.
    static func bake(_ matrix: simd_float4x4, positions: inout [SIMD3<Float>],
                     normals: inout [SIMD3<Float>], indices: inout [UInt32]) {
        let linear = simd_float3x3(columns: (
            SIMD3(matrix.columns.0.x, matrix.columns.0.y, matrix.columns.0.z),
            SIMD3(matrix.columns.1.x, matrix.columns.1.y, matrix.columns.1.z),
            SIMD3(matrix.columns.2.x, matrix.columns.2.y, matrix.columns.2.z)))
        let move = SIMD3(matrix.columns.3.x, matrix.columns.3.y, matrix.columns.3.z)
        let unturned = linear == matrix_identity_float3x3

        if !(unturned && move == .zero) {
            positions.withUnsafeMutableBufferPointer { points in
                for index in points.indices {
                    points[index] = linear * points[index] + move
                }
            }
        }

        let determinant = simd_determinant(linear)
        if determinant < 0 {
            indices.withUnsafeMutableBufferPointer { list in
                var first = 0
                while first + 2 < list.count {
                    list.swapAt(first + 1, first + 2)
                    first += 3
                }
            }
        }

        var needsRepair = normals.count != positions.count
        if !needsRepair {
            let forNormals = unturned ? linear : linear.inverse.transpose
            normals.withUnsafeMutableBufferPointer { list in
                for index in list.indices {
                    let turned = unturned ? list[index] : forNormals * list[index]
                    let square = simd_length_squared(turned)
                    if square.isFinite, square > 1e-12 {
                        list[index] = turned / square.squareRoot()
                    } else {
                        list[index] = .zero
                        needsRepair = true
                    }
                }
            }
        }
        if needsRepair {
            let made = smoothNormals(positions: positions, indices: indices)
            if normals.count != positions.count {
                normals = made
            } else {
                for index in normals.indices where normals[index] == .zero {
                    normals[index] = made[index]
                }
            }
        }
    }

    /// One unit normal for each point: the triangles round a point each pull with their area.
    /// A mesh whose triangles share no points comes out flat-shaded.
    static func smoothNormals(positions: [SIMD3<Float>], indices: [UInt32]) -> [SIMD3<Float>] {
        var sums = [SIMD3<Float>](repeating: .zero, count: positions.count)
        let count = positions.count
        positions.withUnsafeBufferPointer { points in
            sums.withUnsafeMutableBufferPointer { sums in
                indices.withUnsafeBufferPointer { list in
                    var first = 0
                    while first + 2 < list.count {
                        let a = Int(list[first]), b = Int(list[first + 1]), c = Int(list[first + 2])
                        first += 3
                        guard a < count, b < count, c < count else { continue }
                        let face = simd_cross(points[b] - points[a], points[c] - points[a])
                        guard face.x.isFinite, face.y.isFinite, face.z.isFinite else { continue }
                        sums[a] += face
                        sums[b] += face
                        sums[c] += face
                    }
                }
                for index in sums.indices {
                    let square = simd_length_squared(sums[index])
                    sums[index] = square.isFinite && square > 1e-30
                        ? sums[index] / square.squareRoot()
                        : SIMD3(0, 1, 0)
                }
            }
        }
        return sums
    }

    // MARK: Pictures

    /// True when the bytes start the way a PNG or a JPEG does.
    static func isPNGOrJPEG(_ data: Data) -> Bool {
        guard data.count >= 8 else { return false }
        return data.withUnsafeBytes { bytes in
            let png: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            if zip(bytes.prefix(8), png).allSatisfy({ $0 == $1 }) { return true }
            return bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF
        }
    }

    /// A picture file's bytes as PNG or JPEG: the file as it is when it already is one,
    /// or a PNG made from it when the Mac can read its kind (TIFF, BMP, TGA and so on).
    static func pictureBytes(of data: Data) -> Data? {
        if isPNGOrJPEG(data) { return data }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return png(from: image)
    }

    static func png(from image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
