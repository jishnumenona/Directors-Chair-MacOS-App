// DirectorsChairServices/Editing/EditVideoCompositor.swift
//
// DC-0137 Editor: the one custom compositor. AVFoundation hands it the
// source frames for a moment plus the instruction covering that moment; it
// asks EditFrameRenderer for the picture and renders it into the output
// buffer. The player, the still-frame generator and the exporter each get
// their own instance of this same class, so they cannot disagree.

import AVFoundation
import CoreImage
import CoreVideo
import DirectorsChairCore
import Foundation

/// The layer stack for one gap-free stretch of the timeline.
public final class EditInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    public let timeRange: CMTimeRange
    public let enablePostProcessing = false
    public let containsTweening = true
    public let requiredSourceTrackIDs: [NSValue]?
    public let passthroughTrackID = kCMPersistentTrackID_Invalid

    let layers: [EditRenderLayer]
    let settings: EditSettings
    let renderSize: CGSize
    let resources: EditRenderResources
    let trackIDs: [Int32]

    init(timeRange: CMTimeRange, layers: [EditRenderLayer], settings: EditSettings, renderSize: CGSize,
         resources: EditRenderResources, trackIDs: [Int32]) {
        self.timeRange = timeRange
        self.layers = layers
        self.settings = settings
        self.renderSize = renderSize
        self.resources = resources
        self.trackIDs = trackIDs
        self.requiredSourceTrackIDs = trackIDs.map { NSNumber(value: $0) }
    }

    func extended(to end: CMTime) -> EditInstruction {
        EditInstruction(timeRange: CMTimeRange(start: timeRange.start, end: end), layers: layers, settings: settings,
                        renderSize: renderSize, resources: resources, trackIDs: trackIDs)
    }
}

public final class EditVideoCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.directorschair.editor.compositor", qos: .userInitiated)
    private var cancelled = false

    public var sourcePixelBufferAttributes: [String: any Sendable]? {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
         kCVPixelBufferMetalCompatibilityKey as String: true]
    }

    public var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
         kCVPixelBufferMetalCompatibilityKey as String: true]
    }

    public func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    public func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        queue.async { [weak self] in
            guard let self else { return }
            if self.cancelled { request.finishCancelledRequest(); return }
            guard let instruction = request.videoCompositionInstruction as? EditInstruction,
                  let output = request.renderContext.newPixelBuffer() else {
                request.finish(with: NSError(domain: "DirectorsChairEditor", code: 1,
                                             userInfo: [NSLocalizedDescriptionKey: "The Editor could not prepare a frame."]))
                return
            }
            let size = CGSize(width: CVPixelBufferGetWidth(output), height: CVPixelBufferGetHeight(output))
            let image = EditFrameRenderer.render(
                layers: instruction.layers, at: request.compositionTime.editTicks, settings: instruction.settings,
                renderSize: size, resources: instruction.resources,
                source: { clip in
                    guard clip.trackID != 0, let buffer = request.sourceFrame(byTrackID: clip.trackID) else { return nil }
                    return EditVideoCompositor.image(from: buffer)
                })
            EditFrameRenderer.context.render(image, to: output, bounds: CGRect(origin: .zero, size: size),
                                             colorSpace: CGColorSpace(name: CGColorSpace.itur_709))
            request.finish(withComposedVideoFrame: output)
        }
    }

    /// Wraps a decoded frame for Core Image.
    ///
    /// The frame goes in as an IOSurface with an explicit Rec. 709 colour
    /// space, NOT through CIImage(cvPixelBuffer:). On macOS 15.0, two decoded
    /// frames wrapped the pixel-buffer way and given different transforms in
    /// one render made the lower layer sample the upper layer's texture (the
    /// track beneath a picture-in-picture went black or showed the wrong
    /// clip). EditRenderTests.testFramingPicturesInPictureAndOpacity pins it.
    static func image(from buffer: CVPixelBuffer) -> CIImage {
        let space = CGColorSpace(name: CGColorSpace.itur_709)!
        if let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue() {
            return CIImage(ioSurface: surface, options: [.colorSpace: space])
        }
        return CIImage(cvPixelBuffer: buffer, options: [.colorSpace: space])
    }

    public func cancelAllPendingVideoCompositionRequests() {
        cancelled = true
        queue.async(flags: .barrier) { [weak self] in self?.cancelled = false }
    }
}
