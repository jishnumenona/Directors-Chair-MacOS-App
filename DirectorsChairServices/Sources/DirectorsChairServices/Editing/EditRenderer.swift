// DirectorsChairServices/Editing/EditRenderer.swift
//
// DC-0137 Editor: what can be made from a compiled edit without a player —
// a still of any timeline moment, a contact sheet, an exported movie, a
// loudness reading. These are the agent's eyes and ears (it looks at the
// stills, reads the numbers) and the user's delivery path, and they render
// through the same compositor as the on-screen preview.

import AVFoundation
import VideoToolbox
import CoreImage
import CoreText
import DirectorsChairCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum EditRenderError: Error, LocalizedError {
    case emptyTimeline
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .emptyTimeline: return "The timeline is empty, so there is nothing to render."
        case .failed(let reason): return reason
        }
    }
}

public struct EditExportPreset: Sendable {
    public let id: String
    public let title: String
    public let avPreset: String
    public let fileType: AVFileType
    public let fileExtension: String

    public static let all: [EditExportPreset] = [
        EditExportPreset(id: "h264", title: "H.264 (MP4) — web and sharing", avPreset: AVAssetExportPresetHighestQuality, fileType: .mp4, fileExtension: "mp4"),
        EditExportPreset(id: "hevc", title: "HEVC (MP4) — smaller files", avPreset: AVAssetExportPresetHEVCHighestQuality, fileType: .mp4, fileExtension: "mp4"),
        EditExportPreset(id: "prores422", title: "Apple ProRes 422 (MOV) — finishing", avPreset: AVAssetExportPresetAppleProRes422LPCM, fileType: .mov, fileExtension: "mov"),
        EditExportPreset(id: "prores4444", title: "Apple ProRes 4444 (MOV) — with transparency", avPreset: AVAssetExportPresetAppleProRes4444LPCM, fileType: .mov, fileExtension: "mov"),
        EditExportPreset(id: "audio", title: "Audio only (M4A)", avPreset: AVAssetExportPresetAppleM4A, fileType: .m4a, fileExtension: "m4a")
    ]

    public static func named(_ id: String) -> EditExportPreset? { all.first { $0.id == id } }
}

public enum EditRenderer {
    // MARK: Stills

    /// The composited timeline frame at a moment.
    public static func frame(of compiled: EditCompiled, at seconds: Double) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: compiled.composition)
        generator.videoComposition = compiled.videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.appliesPreferredTrackTransform = false
        let last = max(0, CMTimeGetSeconds(compiled.duration) - CMTimeGetSeconds(compiled.videoComposition.frameDuration))
        let time = CMTime(seconds: min(max(0, seconds), last), preferredTimescale: CMTimeScale(EditClock.timescale))
        do {
            return viewable(try await generator.image(at: time).image, range: compiled.dynamicRange)
        } catch {
            throw EditRenderError.failed("Could not render the frame at \(seconds) s: \(error.localizedDescription)")
        }
    }

    /// A frame from an HDR edit as an ordinary sRGB picture (for the app's
    /// lists and for an agent to look at): HDR reference white becomes
    /// white, brighter highlights clip.
    static func viewable(_ image: CGImage, range: String) -> CGImage {
        guard range != "sdr" else { return image }
        var source = CIImage(cgImage: image)
        // The image generator hands HLG back as scene light, where reference white is 26.5 %.
        if range == "hlg" { source = EditHDR.gain(source, 1 / 0.2646) }
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        return EditFrameRenderer.context.createCGImage(source, from: source.extent, format: .RGBA8, colorSpace: srgb) ?? image
    }

    /// Compiles at a preview size and renders one frame.
    public static func frame(_ document: EditDocument, at seconds: Double, maxWidth: Int = 960,
                             resources: EditRenderResources, resolve: (EditSource) -> URL?) async throws -> CGImage {
        let scale = min(1, Double(maxWidth) / Double(max(1, document.settings.width)))
        let compiled = try await EditCompiler.compile(document, renderScale: scale, resources: resources, resolve: resolve)
        return try await frame(of: compiled, at: seconds)
    }

    /// Several moments tiled into one picture, each labelled with its time —
    /// a way to see a whole sequence at a glance.
    public static func contactSheet(_ document: EditDocument, times: [Double], columns: Int = 4, cellWidth: Int = 480,
                                    resources: EditRenderResources, resolve: (EditSource) -> URL?) async throws -> CGImage {
        guard !times.isEmpty else { throw EditRenderError.failed("A contact sheet needs at least one time.") }
        let scale = min(1, Double(cellWidth) / Double(max(1, document.settings.width)))
        let compiled = try await EditCompiler.compile(document, renderScale: scale, resources: resources, resolve: resolve)
        var cells: [(Double, CGImage)] = []
        for time in times { cells.append((time, try await frame(of: compiled, at: time))) }
        let width = cells[0].1.width, height = cells[0].1.height
        let columnCount = max(1, min(columns, cells.count)), rows = Int(ceil(Double(cells.count) / Double(columnCount)))
        let gap = 6, label = 22
        let sheetWidth = columnCount * width + (columnCount + 1) * gap
        let sheetHeight = rows * (height + label) + (rows + 1) * gap
        guard let context = CGContext(data: nil, width: sheetWidth, height: sheetHeight, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw EditRenderError.failed("Could not allocate the contact sheet.")
        }
        context.setFillColor(CGColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: sheetWidth, height: sheetHeight))
        let font = CTFontCreateWithName("Menlo" as CFString, 13, nil)
        for (index, cell) in cells.enumerated() {
            let column = index % columnCount, row = index / columnCount
            let x = gap + column * (width + gap)
            let y = sheetHeight - (gap + (row + 1) * (height + label) + row * gap)
            context.draw(cell.1, in: CGRect(x: x, y: y + label, width: width, height: height))
            let text = NSAttributedString(string: String(format: "%.2f s  %@", cell.0, EditFormat.timecode(EditClock.ticks(seconds: cell.0), rate: document.settings.frameRate)),
                                          attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                       NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.85, green: 0.85, blue: 0.85, alpha: 1)])
            context.textPosition = CGPoint(x: x + 2, y: y + 6)
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
        guard let image = context.makeImage() else { throw EditRenderError.failed("Could not finish the contact sheet.") }
        return image
    }

    public static func jpeg(_ image: CGImage, quality: Double = 0.8) -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    public static func png(_ image: CGImage) -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    // MARK: Export

    /// Renders the whole edit to a movie file. Replaces a file already there.
    public static func export(_ document: EditDocument, to url: URL, preset: EditExportPreset,
                              resources: EditRenderResources, resolve: (EditSource) -> URL?,
                              progress: (@Sendable (Double) -> Void)? = nil) async throws -> [String] {
        guard document.duration > 0 else { throw EditRenderError.emptyTimeline }
        let compiled = try await EditCompiler.compile(document, resources: resources, resolve: resolve)
        // Apple's HEVC preset writes 8 bits; an HDR edit needs 10, so it is written directly.
        if document.settings.isHDR, preset.id == "hevc" {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: url)
            try await exportHDR(compiled, document: document, to: url, fileType: preset.fileType, progress: progress)
            progress?(1)
            return compiled.warnings
        }
        guard let session = AVAssetExportSession(asset: compiled.composition, presetName: preset.avPreset) else {
            throw EditRenderError.failed("This Mac cannot export with the \(preset.title) preset.")
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: url)
        session.outputURL = url
        session.outputFileType = preset.fileType
        if preset.id != "audio" { session.videoComposition = compiled.videoComposition }
        session.audioMix = compiled.audioMix
        session.timeRange = CMTimeRange(start: .zero, duration: CMTime(ticks: document.duration))
        let watcher = Task {
            while !Task.isCancelled {
                progress?(Double(session.progress))
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        await session.export()
        watcher.cancel()
        guard session.status == .completed else {
            throw EditRenderError.failed("The export failed: \(session.error?.localizedDescription ?? "unknown reason").")
        }
        progress?(1)
        return compiled.warnings
    }

    /// HEVC Main 10 with the edit's HDR colour, read frame by frame from the
    /// same compositor and audio mix as every other render.
    private static func exportHDR(_ compiled: EditCompiled, document: EditDocument, to url: URL, fileType: AVFileType,
                                  progress: (@Sendable (Double) -> Void)?) async throws {
        let reader = try AVAssetReader(asset: compiled.composition)
        let end = CMTime(ticks: document.duration)
        reader.timeRange = CMTimeRange(start: .zero, duration: end)
        let videoTracks = try await compiled.composition.loadTracks(withMediaType: .video)
        let videoOutput = AVAssetReaderVideoCompositionOutput(videoTracks: videoTracks, videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        ])
        videoOutput.videoComposition = compiled.videoComposition
        videoOutput.alwaysCopiesSampleData = false
        reader.add(videoOutput)
        let audioTracks = try await compiled.composition.loadTracks(withMediaType: .audio)
        var audioOutput: AVAssetReaderAudioMixOutput?
        if !audioTracks.isEmpty {
            let output = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false,
                AVLinearPCMIsBigEndianKey: false
            ])
            output.audioMix = compiled.audioMix
            reader.add(output)
            audioOutput = output
        }
        let writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        let pixels = compiled.renderSize.width * compiled.renderSize.height
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: Int(compiled.renderSize.width), AVVideoHeightKey: Int(compiled.renderSize.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
                AVVideoTransferFunctionKey: document.settings.range == "pq" ? AVVideoTransferFunction_SMPTE_ST_2084_PQ : AVVideoTransferFunction_ITU_R_2100_HLG,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel as String,
                AVVideoAverageBitRateKey: max(2_000_000, Int(pixels * 12))
            ]
        ])
        videoInput.expectsMediaDataInRealTime = false
        writer.add(videoInput)
        var audioInput: AVAssetWriterInput?
        if audioOutput != nil {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000
            ])
            input.expectsMediaDataInRealTime = false
            writer.add(input)
            audioInput = input
        }
        guard reader.startReading() else {
            throw EditRenderError.failed("The export could not read the edit: \(reader.error?.localizedDescription ?? "unknown reason").")
        }
        guard writer.startWriting() else {
            throw EditRenderError.failed("The export could not start: \(writer.error?.localizedDescription ?? "unknown reason").")
        }
        writer.startSession(atSourceTime: .zero)
        let total = max(0.001, CMTimeGetSeconds(end))
        while let sample = videoOutput.copyNextSampleBuffer() {
            try Task.checkCancellation()
            while !videoInput.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            guard videoInput.append(sample) else { break }
            progress?(min(0.95, CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)) / total))
        }
        videoInput.markAsFinished()
        if let audioOutput, let audioInput {
            while let sample = audioOutput.copyNextSampleBuffer() {
                while !audioInput.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
                guard audioInput.append(sample) else { break }
            }
            audioInput.markAsFinished()
        }
        await writer.finishWriting()
        guard writer.status == .completed, reader.status != .failed else {
            let reason = writer.error?.localizedDescription ?? reader.error?.localizedDescription ?? "unknown reason"
            throw EditRenderError.failed("The export failed: \(reason).")
        }
    }

    // MARK: Loudness

    public struct Loudness: Sendable {
        /// Integrated programme loudness, LUFS (ITU-R BS.1770 gating).
        public let integrated: Double
        /// Highest sample peak, dBFS.
        public let peak: Double
        public let seconds: Double
        public let silent: Bool
    }

    /// Measures the edit's mixed sound the way delivery specs do.
    public static func loudness(_ document: EditDocument, resources: EditRenderResources,
                                resolve: (EditSource) -> URL?) async throws -> Loudness {
        let compiled = try await EditCompiler.compile(document, renderScale: 0.1, resources: resources, resolve: resolve)
        let audioTracks = try await compiled.composition.loadTracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else { return Loudness(integrated: -.infinity, peak: -.infinity, seconds: 0, silent: true) }
        let reader = try AVAssetReader(asset: compiled.composition)
        let output = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false
        ])
        output.audioMix = compiled.audioMix
        reader.add(output)
        guard reader.startReading() else {
            throw EditRenderError.failed("Could not read the edit's sound: \(reader.error?.localizedDescription ?? "unknown reason").")
        }
        var meter = EditLoudnessMeter(sampleRate: 48_000, channels: 2)
        while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
            var length = 0
            var pointer: UnsafeMutablePointer<Int8>?
            guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer) == noErr,
                  let pointer else { continue }
            pointer.withMemoryRebound(to: Float.self, capacity: length / 4) { floats in
                meter.process(UnsafeBufferPointer(start: floats, count: length / 4))
            }
        }
        return meter.result()
    }
}

/// ITU-R BS.1770 integrated loudness for interleaved 48 kHz float audio.
struct EditLoudnessMeter {
    private struct Biquad {
        let b0, b1, b2, a1, a2: Double
        var z1 = 0.0, z2 = 0.0
        mutating func process(_ x: Double) -> Double {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }
    }

    private let channels: Int
    private var shelves: [Biquad], highpasses: [Biquad]
    private let blockSize: Int, hop: Int
    private var window: [Double] = []      // per-frame summed squares across channels
    private var blocks: [Double] = []      // mean square per 400 ms block
    private var peak: Double = 0
    private var frames = 0

    init(sampleRate: Double, channels: Int) {
        self.channels = channels
        // K-weighting coefficients for 48 kHz (BS.1770-4, Annex 1).
        let shelf = Biquad(b0: 1.53512485958697, b1: -2.69169618940638, b2: 1.19839281085285, a1: -1.69065929318241, a2: 0.73248077421585)
        let highpass = Biquad(b0: 1.0, b1: -2.0, b2: 1.0, a1: -1.99004745483398, a2: 0.99007225036621)
        shelves = Array(repeating: shelf, count: channels)
        highpasses = Array(repeating: highpass, count: channels)
        blockSize = Int(sampleRate * 0.4)
        hop = Int(sampleRate * 0.1)
    }

    mutating func process(_ samples: UnsafeBufferPointer<Float>) {
        var index = 0
        while index + channels <= samples.count {
            var sum = 0.0
            for channel in 0..<channels {
                let x = Double(samples[index + channel])
                peak = max(peak, abs(x))
                let weighted = highpasses[channel].process(shelves[channel].process(x))
                sum += weighted * weighted
            }
            window.append(sum)
            frames += 1
            if window.count == blockSize {
                blocks.append(window.reduce(0, +) / Double(blockSize))
                window.removeFirst(hop)
            }
            index += channels
        }
    }

    func result() -> EditRenderer.Loudness {
        func lufs(_ meanSquare: Double) -> Double { -0.691 + 10 * log10(max(meanSquare, 1e-12)) }
        let seconds = Double(frames) / 48_000
        let peakDb = peak > 0 ? 20 * log10(peak) : -.infinity
        let audible = blocks.filter { lufs($0) > -70 }
        guard !audible.isEmpty else { return EditRenderer.Loudness(integrated: -.infinity, peak: peakDb, seconds: seconds, silent: true) }
        let relative = lufs(audible.reduce(0, +) / Double(audible.count)) - 10
        let gated = audible.filter { lufs($0) > relative }
        let integrated = gated.isEmpty ? lufs(audible.reduce(0, +) / Double(audible.count)) : lufs(gated.reduce(0, +) / Double(gated.count))
        return EditRenderer.Loudness(integrated: integrated, peak: peakDb, seconds: seconds, silent: false)
    }
}

// MARK: - Probing media

public enum EditMediaProbe {
    public static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "avi", "mxf", "mkv", "webm"]
    public static let audioExtensions: Set<String> = ["wav", "aif", "aiff", "mp3", "m4a", "aac", "flac", "caf", "ogg"]
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "webp", "bmp"]

    public static func kind(of url: URL) -> EditSourceKind? {
        let ext = url.pathExtension.lowercased()
        if videoExtensions.contains(ext) { return .video }
        if audioExtensions.contains(ext) { return .audio }
        if imageExtensions.contains(ext) { return .image }
        return nil
    }

    /// Project-relative when inside the project folder, absolute otherwise.
    public static func storedPath(for url: URL, projectFolder: URL?) -> String {
        let path = url.standardizedFileURL.path
        if let folder = projectFolder?.standardizedFileURL.path, path.hasPrefix(folder + "/") {
            return String(path.dropFirst(folder.count + 1))
        }
        return path
    }

    /// Reads a file's facts into a source. Returns nil for unsupported files.
    public static func source(for url: URL, projectFolder: URL?, role: String = "", origin: String = "import",
                              name: String? = nil, context: [String: String] = [:]) async -> EditSource? {
        guard let kind = kind(of: url) else { return nil }
        var source = EditSource(kind: kind, name: name ?? url.deletingPathExtension().lastPathComponent,
                                path: storedPath(for: url, projectFolder: projectFolder), role: role, origin: origin, context: context)
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        source.fileSize = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        guard FileManager.default.fileExists(atPath: url.path) else {
            source.missing = true
            return source
        }
        switch kind {
        case .image:
            source.hasVideo = true
            if let image = CGImageSourceCreateWithURL(url as CFURL, nil),
               let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any] {
                var width = properties[kCGImagePropertyPixelWidth] as? Int ?? 0
                var height = properties[kCGImagePropertyPixelHeight] as? Int ?? 0
                if let orientation = properties[kCGImagePropertyOrientation] as? Int, orientation >= 5 { swap(&width, &height) }
                source.width = width
                source.height = height
            }
            if source.role.isEmpty { source.role = "still" }
        case .video, .audio:
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            if let duration = try? await asset.load(.duration), duration.isNumeric { source.duration = duration.editTicks }
            if let video = try? await asset.loadTracks(withMediaType: .video).first {
                source.hasVideo = true
                if let size = try? await video.load(.naturalSize), let transform = try? await video.load(.preferredTransform) {
                    let oriented = size.applying(transform)
                    source.width = Int(abs(oriented.width).rounded())
                    source.height = Int(abs(oriented.height).rounded())
                }
                if let rate = try? await video.load(.nominalFrameRate) { source.frameRate = Double(rate) }
            }
            if let audio = try? await asset.loadTracks(withMediaType: .audio).first {
                source.hasAudio = true
                if let formats = try? await audio.load(.formatDescriptions), let format = formats.first,
                   let description = CMAudioFormatDescriptionGetStreamBasicDescription(format) {
                    source.audioChannels = Int(description.pointee.mChannelsPerFrame)
                }
            }
            if kind == .video, !source.hasVideo { source.kind = .audio }
            if source.duration <= 0 { source.missing = true }
            if source.role.isEmpty { source.role = source.kind == .video ? "footage" : "sound" }
        case .text:
            break
        }
        return source
    }

    /// A small picture of a source for lists: a video frame, or the still itself.
    public static func thumbnail(for url: URL, at seconds: Double = 0.5, maxSize: CGFloat = 320) async -> CGImage? {
        guard let kind = kind(of: url) else { return nil }
        switch kind {
        case .image:
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxSize
            ] as CFDictionary)
        case .video:
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxSize, height: maxSize)
            return try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        default:
            return nil
        }
    }

    /// Peak levels across a sound, for drawing a waveform (values 0…1).
    public static func waveform(for url: URL, buckets: Int = 240) async -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let duration = try? await asset.load(.duration), duration.seconds > 0,
              let reader = try? AVAssetReader(asset: asset) else { return [] }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 8_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false
        ])
        reader.add(output)
        guard reader.startReading() else { return [] }
        let total = max(1, Int(duration.seconds * 8_000))
        var peaks = [Float](repeating: 0, count: buckets)
        var position = 0
        while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
            var length = 0
            var pointer: UnsafeMutablePointer<Int8>?
            guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer) == noErr,
                  let pointer else { continue }
            pointer.withMemoryRebound(to: Float.self, capacity: length / 4) { floats in
                for index in 0..<(length / 4) {
                    let bucket = min(buckets - 1, (position + index) * buckets / total)
                    peaks[bucket] = max(peaks[bucket], abs(floats[index]))
                }
            }
            position += length / 4
        }
        return peaks.map { min(1, $0) }
    }
}
