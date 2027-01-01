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

public class EditVideoCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.directorschair.editor.compositor", qos: .userInitiated)
    private var cancelled = false

    /// 8-bit for ordinary edits; the HDR subclass asks for half-float.
    class var pixelFormat: OSType { kCVPixelFormatType_32BGRA }
    class var isHDR: Bool { false }

    public var sourcePixelBufferAttributes: [String: any Sendable]? {
        [kCVPixelBufferPixelFormatTypeKey as String: type(of: self).pixelFormat,
         kCVPixelBufferMetalCompatibilityKey as String: true]
    }

    public var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: type(of: self).pixelFormat,
         kCVPixelBufferMetalCompatibilityKey as String: true]
    }

    public var supportsWideColorSourceFrames: Bool { type(of: self).isHDR }
    public var supportsHDRSourceFrames: Bool { type(of: self).isHDR }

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
                    if type(of: self).isHDR { return EditHDR.image(from: buffer, settings: instruction.settings) }
                    return EditVideoCompositor.image(from: buffer)
                })
            let space = type(of: self).isHDR ? EditHDR.outputSpace(instruction.settings) : CGColorSpace(name: CGColorSpace.itur_709)
            EditFrameRenderer.context.render(image, to: output, bounds: CGRect(origin: .zero, size: size), colorSpace: space)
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

/// The compositor for HDR edits: half-float frames in and out, Rec. 2020.
public final class EditHDRVideoCompositor: EditVideoCompositor, @unchecked Sendable {
    override class var pixelFormat: OSType { kCVPixelFormatType_64RGBAHalf }
    override class var isHDR: Bool { true }
}

/// HDR colour handling shared by the compositor and the frame renderer.
public enum EditHDR {
    public static func outputSpace(_ settings: EditSettings) -> CGColorSpace? {
        CGColorSpace(name: settings.range == "pq" ? CGColorSpace.itur_2100_PQ : CGColorSpace.itur_2100_HLG)
    }

    /// How much brighter SDR white is drawn in an HDR edit so it lands on
    /// HDR reference white (203 nits: 75 % signal in HLG, 58 % in PQ)
    /// rather than wherever plain colour matching leaves it.
    public static func sdrGain(_ settings: EditSettings) -> Double {
        switch settings.range {
        case "hlg": return hlgGain
        case "pq": return pqGain
        default: return 1
        }
    }

    static let hlgGain = 1.0
    static let pqGain = 1.0

    static func gain(_ image: CIImage, _ amount: Double) -> CIImage {
        let g = CGFloat(amount)
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: g, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: g, w: 0)
        ])
    }

    /// Wraps a decoded frame with the colour space it was delivered in. An
    /// SDR frame is lifted to reference white; an HDR one is used as it is.
    static func image(from buffer: CVPixelBuffer, settings: EditSettings) -> CIImage {
        let attachments = CVBufferCopyAttachments(buffer, .shouldPropagate)
        let tagged = attachments.flatMap { CVImageBufferCreateColorSpaceFromAttachments($0)?.takeRetainedValue() }
        let space = tagged ?? CGColorSpace(name: CGColorSpace.itur_709)!
        let transfer = (attachments as? [String: Any])?[kCVImageBufferTransferFunctionKey as String] as? String
        let isHDRSource = transfer == (kCVImageBufferTransferFunction_ITU_R_2100_HLG as String)
            || transfer == (kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String)
        var image: CIImage
        if let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue() {
            image = CIImage(ioSurface: surface, options: [.colorSpace: space])
        } else {
            image = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: space])
        }
        if !isHDRSource {
            let lift = sdrGain(settings)
            if lift != 1 { image = gain(image, lift) }
        }
        return image
    }
}
