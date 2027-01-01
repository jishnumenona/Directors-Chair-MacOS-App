// DirectorsChairServices/Editing/EditStabilizer.swift
//
// DC-0137 Editor: steadying a shaky shot. Analysis reads the clip's frames
// once (small), asks Vision how each frame sits against the one before, and
// adds those steps up into the camera's path: where it drifted and how it
// turned. The path is saved beside the edit. At render time the path is
// smoothed, and each frame is moved by the difference between the smooth
// path and the real one — the shake goes, the intended move stays — then
// zoomed just enough to hide the edges that moved in.

import AVFoundation
import CoreImage
import DirectorsChairCore
import Foundation
import Vision

/// The measured camera path of a stretch of one source file.
public struct EditStabilizationAnalysis: Codable, Equatable, Sendable {
    public var sourcePath: String
    /// Source time of each sample, seconds.
    public var times: [Double]
    /// Accumulated shift that lines each frame up with the first one, as
    /// fractions of the frame's width and height (Core Image axes: +y up).
    public var x: [Double]
    public var y: [Double]
    /// Accumulated turn, radians.
    public var rotation: [Double]

    public init(sourcePath: String, times: [Double] = [], x: [Double] = [], y: [Double] = [], rotation: [Double] = []) {
        self.sourcePath = sourcePath
        self.times = times
        self.x = x
        self.y = y
        self.rotation = rotation
    }

    public static func folder(projectFolder: URL?) -> URL {
        if let projectFolder { return projectFolder.appendingPathComponent("editor/analysis", isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectorsChair/Editor/analysis", isDirectory: true)
    }

    public func save(id: String, projectFolder: URL?) throws {
        let folder = EditStabilizationAnalysis.folder(projectFolder: projectFolder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: folder.appendingPathComponent(id + ".json"), options: .atomic)
    }

    public static func load(id: String, projectFolder: URL?) -> EditStabilizationAnalysis? {
        let url = folder(projectFolder: projectFolder).appendingPathComponent(id + ".json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(EditStabilizationAnalysis.self, from: data)
    }
}

public enum EditStabilizer {
    /// Measures the camera path of `[start, end]` seconds of a movie.
    public static func analyze(_ url: URL, start: Double, end: Double,
                               progress: (@Sendable (Double) -> Void)? = nil) async throws -> EditStabilizationAnalysis {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw EditProxyError.failed("\(url.lastPathComponent) has no picture to steady.")
        }
        let natural = try await track.load(.naturalSize)
        // Always measured 640 wide: enough detail for Vision, quick to read.
        let scale = 640 / max(1, Double(abs(natural.width)))
        let width = 640
        let height = max(64, Int(Double(abs(natural.height)) * scale) / 2 * 2)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        let from = max(0, start), to = max(from + 0.05, end)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: from, preferredTimescale: 240_000),
                                       end: CMTime(seconds: to, preferredTimescale: 240_000))
        guard reader.startReading() else {
            throw reader.error ?? EditProxyError.failed("Could not read \(url.lastPathComponent) to steady it.")
        }
        var analysis = EditStabilizationAnalysis(sourcePath: url.path)
        var previous: CVPixelBuffer?
        var sumX = 0.0, sumY = 0.0, sumRotation = 0.0
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
            if let previous {
                // How to move THIS frame so it lies on the previous one. The
                // shift comes from the translational match (exact to the
                // pixel at any size); the turn from the homographic one.
                let shift = VNTranslationalImageRegistrationRequest(targetedCVPixelBuffer: buffer)
                let warp = VNHomographicImageRegistrationRequest(targetedCVPixelBuffer: buffer)
                let handler = VNImageRequestHandler(cvPixelBuffer: previous, options: [:])
                try? handler.perform([shift, warp])
                if let observation = shift.results?.first as? VNImageTranslationAlignmentObservation {
                    let dx = Double(observation.alignmentTransform.tx), dy = Double(observation.alignmentTransform.ty)
                    // Ignore a match that makes no sense (a cut, a flash).
                    if dx.isFinite, dy.isFinite, abs(dx) < Double(width) * 0.25, abs(dy) < Double(height) * 0.25 {
                        sumX += dx / Double(width); sumY += dy / Double(height)
                    }
                }
                if let observation = warp.results?.first as? VNImageHomographicAlignmentObservation {
                    let m = observation.warpTransform
                    let angle = Double(atan2(m.columns.0.y, m.columns.0.x))
                    if angle.isFinite, abs(angle) < 0.2 { sumRotation += angle }
                }
            }
            analysis.times.append(time)
            analysis.x.append(sumX); analysis.y.append(sumY); analysis.rotation.append(sumRotation)
            previous = buffer
            progress?(min(1, (time - from) / (to - from)))
        }
        guard analysis.times.count >= 3 else {
            throw EditProxyError.failed("That stretch of \(url.lastPathComponent) is too short to steady.")
        }
        return analysis
    }
}

/// The correction for every moment of one clip, ready for the renderer.
public struct EditSteadyPath: @unchecked Sendable {
    let times: [Double]
    let dx: [Double], dy: [Double], angle: [Double]
    public let zoom: Double
    let clip: EditClip
    let sourceDuration: EditTicks

    public init(analysis: EditStabilizationAnalysis, settings: EditStabilization, clip: EditClip, sourceDuration: EditTicks) {
        self.clip = clip
        self.sourceDuration = sourceDuration
        times = analysis.times
        let count = analysis.times.count
        let interval = count > 1 ? max(0.001, (analysis.times[count - 1] - analysis.times[0]) / Double(count - 1)) : 1.0 / 24
        let radius = max(1, Int((settings.smoothing / interval / 2).rounded()))
        let sigma = Double(radius) / 2
        let weights = (-radius...radius).map { exp(-Double($0 * $0) / (2 * sigma * sigma)) }
        func smooth(_ values: [Double]) -> [Double] {
            values.indices.map { index in
                var total = 0.0, weight = 0.0
                for offset in -radius...radius {
                    let at = min(count - 1, max(0, index + offset))
                    total += values[at] * weights[offset + radius]; weight += weights[offset + radius]
                }
                return total / weight
            }
        }
        let strength = min(1, max(0, settings.strength))
        // Lined up with frame 0, then given back the smooth part of the move.
        func correction(_ values: [Double]) -> [Double] {
            let smoothed = smooth(values)
            return values.indices.map { (values[$0] - smoothed[$0]) * strength }
        }
        var x = correction(analysis.x), y = correction(analysis.y)
        let turn = correction(analysis.rotation)
        if settings.zoom > 0 {
            zoom = max(1, settings.zoom)
        } else {
            let reach = max(x.map(abs).max() ?? 0, y.map(abs).max() ?? 0) + (turn.map(abs).max() ?? 0) * 0.6
            zoom = min(1.35, 1 + 2 * reach + 0.005)
        }
        // Never move further than the zoom can hide.
        let limit = (zoom - 1) / 2
        x = x.map { min(limit, max(-limit, $0)) }
        y = y.map { min(limit, max(-limit, $0)) }
        dx = x; dy = y; angle = turn
    }

    /// The file time shown at a moment of the clip.
    func sourceSeconds(at local: EditTicks) -> Double {
        let within = clip.sourceIn + clip.sourceOffset(at: local)
        return EditClock.seconds(clip.isReversed ? sourceDuration - within : within)
    }

    func sample(_ values: [Double], _ seconds: Double) -> Double {
        guard let first = times.first, let last = times.last else { return 0 }
        if seconds <= first { return values[0] }
        if seconds >= last { return values[values.count - 1] }
        var low = 0, high = times.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if times[middle] <= seconds { low = middle } else { high = middle }
        }
        // The correction belongs to the frame on screen, so it is held, not blended.
        return times[high] <= seconds + 0.0005 ? values[high] : values[low]
    }

    /// Moves, turns and zooms a decoded frame (before any rotation metadata is applied).
    public func apply(to image: CIImage, at local: EditTicks) -> CIImage {
        let extent = image.extent
        guard !extent.isInfinite, extent.width > 0 else { return image }
        let seconds = sourceSeconds(at: local)
        let x = sample(dx, seconds) * extent.width, y = sample(dy, seconds) * extent.height
        let turn = sample(angle, seconds)
        var matrix = CGAffineTransform(translationX: -extent.midX, y: -extent.midY)
        matrix = matrix.concatenating(CGAffineTransform(rotationAngle: turn))
        matrix = matrix.concatenating(CGAffineTransform(scaleX: zoom, y: zoom))
        matrix = matrix.concatenating(CGAffineTransform(translationX: extent.midX + x * zoom, y: extent.midY + y * zoom))
        return image.clampedToExtent().transformed(by: matrix).cropped(to: extent)
    }
}
