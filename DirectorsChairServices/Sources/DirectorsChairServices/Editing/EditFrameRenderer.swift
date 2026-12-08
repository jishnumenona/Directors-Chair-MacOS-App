// DirectorsChairServices/Editing/EditFrameRenderer.swift
//
// DC-0137 Editor: one timeline frame, as a pure function. Given the layers
// active at a moment and a way to fetch each clip's source picture, it fits,
// crops, grades, transforms, fades and blends them bottom to top and returns
// a Core Image recipe for the frame. The compositor calls it for playback,
// stills and export alike.

import CoreImage
import CoreImage.CIFilterBuiltins
import CoreText
import AppKit
import CoreGraphics
import DirectorsChairCore
import Foundation
import ImageIO

/// A clip as the renderer needs it: the document's clip plus where its
/// pixels come from.
public struct EditRenderClip: @unchecked Sendable {
    public var clip: EditClip
    /// Composition track carrying its video frames (0 = none).
    public var trackID: Int32
    /// Rotation metadata of the source video.
    public var preferredTransform: CGAffineTransform
    /// File for still images.
    public var imageURL: URL?
    /// Steadying for this clip, when it has been analysed.
    public var steady: EditSteadyPath?

    public init(clip: EditClip, trackID: Int32 = 0, preferredTransform: CGAffineTransform = .identity, imageURL: URL? = nil) {
        self.clip = clip
        self.trackID = trackID
        self.preferredTransform = preferredTransform
        self.imageURL = imageURL
    }
}

/// What one video track contributes during one stretch of the timeline.
public struct EditRenderLayer: @unchecked Sendable {
    public var outgoing: EditRenderClip?
    public var incoming: EditRenderClip?
    /// Set while a transition is running on this track.
    public var transition: EditTransition?
    public var transitionStart: EditTicks = 0
    public var transitionEnd: EditTicks = 0

    /// A plain clip.
    public init(clip: EditRenderClip) {
        self.outgoing = clip
    }

    /// A transition from one clip to another (either side may be nothing).
    public init(from: EditRenderClip?, to: EditRenderClip?, transition: EditTransition, start: EditTicks, end: EditTicks) {
        self.outgoing = from
        self.incoming = to
        self.transition = transition
        self.transitionStart = start
        self.transitionEnd = end
    }

    public var trackIDs: [Int32] { [outgoing?.trackID, incoming?.trackID].compactMap { $0 }.filter { $0 != 0 } }
}

/// Shared, thread-safe caches for stills, titles and LUTs.
public final class EditRenderResources: @unchecked Sendable {
    private let lock = NSLock()
    private var images: [URL: CIImage] = [:]
    private var titles: [String: CIImage] = [:]
    private var luts: [String: EditLUT] = [:]
    private var analyses: [String: EditStabilizationAnalysis] = [:]
    /// Folders searched for a LUT given by name.
    public var lutFolders: [URL] = []
    public var projectFolder: URL?
    /// Installed plug-in shaders, by effect type.
    public var pluginEffect: ((String, CIImage, [String: EditValue], EditEffectContext) -> CIImage?)?
    /// Installed plug-in transitions, by type: (from, to, progress, params, canvas).
    public var pluginTransition: ((String, CIImage, CIImage, Double, [String: EditValue], CGRect) -> CIImage?)?

    public init() {}

    public func image(at url: URL) -> CIImage? {
        lock.lock(); defer { lock.unlock() }
        if let cached = images[url] { return cached }
        guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else { return nil }
        let normalised = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        if images.count > 64 { images.removeAll() }
        images[url] = normalised
        return normalised
    }

    public func title(_ title: EditTitle, canvas: CGSize) -> CIImage? {
        let key = "\(title.hashKey)|\(Int(canvas.width))x\(Int(canvas.height))"
        lock.lock()
        if let cached = titles[key] { lock.unlock(); return cached }
        lock.unlock()
        guard let rendered = EditTitleRenderer.render(title, canvas: canvas) else { return nil }
        lock.lock(); defer { lock.unlock() }
        if titles.count > 128 { titles.removeAll() }
        titles[key] = rendered
        return rendered
    }

    public func lut(_ name: String) -> EditLUT? {
        lock.lock()
        if let cached = luts[name] { lock.unlock(); return cached }
        lock.unlock()
        var candidates: [URL] = []
        if name.hasPrefix("/") { candidates.append(URL(fileURLWithPath: name)) }
        if let projectFolder { candidates.append(projectFolder.appendingPathComponent(name)) }
        for folder in lutFolders {
            candidates.append(folder.appendingPathComponent(name))
            candidates.append(folder.appendingPathComponent(name + ".cube"))
        }
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let lut = EditLUT.load(url) else { return nil }
        lock.lock(); defer { lock.unlock() }
        luts[name] = lut
        return lut
    }

    public func stabilization(_ id: String) -> EditStabilizationAnalysis? {
        lock.lock()
        if let cached = analyses[id] { lock.unlock(); return cached }
        lock.unlock()
        guard let loaded = EditStabilizationAnalysis.load(id: id, projectFolder: projectFolder) else { return nil }
        lock.lock(); defer { lock.unlock() }
        analyses[id] = loaded
        return loaded
    }

    public func forgetCaches() {
        lock.lock(); defer { lock.unlock() }
        images.removeAll(); titles.removeAll(); luts.removeAll(); analyses.removeAll()
    }
}

extension EditTitle {
    var hashKey: String {
        guard let data = try? JSONEncoder().encode(self) else { return text }
        return String(data.hashValue) + "|" + String(data.count) + "|" + text
    }
}

public enum EditFrameRenderer {
    /// The Core Image context every render path shares.
    public static let context: CIContext = {
        CIContext(options: [.cacheIntermediates: false, .name: "DirectorsChairEditor"])
    }()

    /// Renders the frame at `time`. `source` returns a clip's video frame for
    /// this moment (nil when it has none, e.g. titles).
    public static func render(layers: [EditRenderLayer], at time: EditTicks, settings: EditSettings, renderSize: CGSize,
                              resources: EditRenderResources, source: (EditRenderClip) -> CIImage?) -> CIImage {
        let canvas = CGRect(origin: .zero, size: renderSize)
        // In an HDR edit, ordinary (SDR) pictures sit at reference white, not peak.
        let lift = EditHDR.sdrGain(settings)
        func lifted(_ image: CIImage) -> CIImage { lift == 1 ? image : EditHDR.gain(image, lift) }
        var frame = lifted(EditColor.image(settings.backgroundColor, extent: canvas))
        let seconds = EditClock.seconds(time)

        func effectContext() -> EditEffectContext {
            EditEffectContext(canvas: canvas, time: seconds, lut: { resources.lut($0) },
                              plugin: { type, image, params, context in resources.pluginEffect?(type, image, params, context) })
        }

        /// One clip, fully treated, on a transparent canvas.
        func picture(_ item: EditRenderClip?) -> CIImage? {
            guard let item, item.clip.enabled, item.clip.kind != .adjustment else { return nil }
            let clip = item.clip
            let local = time - clip.start
            var image: CIImage
            var fit = clip.transform.fit
            switch clip.kind {
            case .media:
                if let url = item.imageURL {
                    guard let still = resources.image(at: url) else { return nil }
                    image = lifted(still)
                } else {
                    guard var frame = source(item) else { return nil }
                    if let steady = item.steady { frame = steady.apply(to: frame, at: local) }
                    image = orient(frame, item.preferredTransform)
                }
            case .title:
                guard let title = clip.title else { return nil }
                var live = title
                live.fontSize = clip.value("title.fontSize", at: local, fallback: title.fontSize)
                live.tracking = clip.value("title.tracking", at: local, fallback: title.tracking)
                guard let text = resources.title(live, canvas: renderSize) else { return nil }
                image = lifted(text)
                fit = .none
            case .solid:
                image = lifted(EditColor.image(clip.color, extent: canvas))
                fit = .stretch
            case .adjustment:
                return nil
            }
            let transform = clip.transform(at: local)
            image = fitted(image, mode: fit, canvas: canvas, native: clip.kind == .title)
            image = cropped(image, transform)
            let context = effectContext()
            for effect in clip.effects where effect.enabled {
                image = EditEffectRenderer.apply(effect.type, params: clip.params(of: effect, at: local), to: image, context: context)
            }
            image = placed(image, transform, canvas: canvas)
            return EditEffectRenderer.opacity(image, min(1, max(0, clip.value("opacity", at: local, fallback: 1))))
        }

        for layer in layers {
            // Adjustment layers treat everything beneath them.
            if layer.transition == nil, let item = layer.outgoing, item.clip.kind == .adjustment {
                guard item.clip.enabled else { continue }
                let local = time - item.clip.start
                var treated = frame
                let context = effectContext()
                for effect in item.clip.effects where effect.enabled {
                    treated = EditEffectRenderer.apply(effect.type, params: item.clip.params(of: effect, at: local), to: treated, context: context)
                }
                frame = EditEffectRenderer.mix(frame, treated.cropped(to: canvas), min(1, max(0, item.clip.value("opacity", at: local, fallback: 1))))
                continue
            }
            if let transition = layer.transition {
                let span = Double(max(1, layer.transitionEnd - layer.transitionStart))
                let progress = min(1, max(0, Double(time - layer.transitionStart) / span))
                let clear = CIImage(color: .clear).cropped(to: canvas)
                let from = picture(layer.outgoing)?.cropped(to: canvas) ?? clear
                let to = picture(layer.incoming)?.cropped(to: canvas) ?? clear
                let mixed = EditTransitionRenderer.render(transition, from: from, to: to, progress: progress, canvas: canvas, resources: resources)
                let mode = (layer.incoming ?? layer.outgoing)?.clip.blendMode ?? "normal"
                frame = EditEffectRenderer.blend(mixed.cropped(to: canvas), over: frame, mode: mode)
            } else if let image = picture(layer.outgoing) {
                frame = EditEffectRenderer.blend(image.cropped(to: canvas), over: frame, mode: layer.outgoing?.clip.blendMode ?? "normal")
            }
        }
        return frame.cropped(to: canvas)
    }

    // MARK: Geometry

    /// Applies a video track's rotation metadata and moves the result to the origin.
    static func orient(_ image: CIImage, _ transform: CGAffineTransform) -> CIImage {
        guard !transform.isIdentity else {
            return image.extent.origin == .zero ? image : image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        }
        // preferredTransform is in a top-left-origin space; Core Image is bottom-left.
        let flipped = CGAffineTransform(a: transform.a, b: -transform.b, c: -transform.c, d: transform.d, tx: 0, ty: 0)
        let turned = image.transformed(by: flipped)
        return turned.transformed(by: CGAffineTransform(translationX: -turned.extent.minX, y: -turned.extent.minY))
    }

    /// Scales a picture to the frame per its fit mode and centres it on the frame's centre.
    static func fitted(_ image: CIImage, mode: EditFitMode, canvas: CGRect, native: Bool) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0, !extent.isInfinite else { return image }
        var sx: CGFloat = 1, sy: CGFloat = 1
        switch mode {
        case .fit:
            let s = min(canvas.width / extent.width, canvas.height / extent.height); sx = s; sy = s
        case .fill:
            let s = max(canvas.width / extent.width, canvas.height / extent.height); sx = s; sy = s
        case .stretch:
            sx = canvas.width / extent.width; sy = canvas.height / extent.height
        case .none:
            // Pixel-for-pixel at the document's resolution; titles are already rendered at render size.
            break
        }
        var out = image
        if sx != 1 || sy != 1 { out = out.transformed(by: CGAffineTransform(scaleX: sx, y: sy)) }
        let scaled = out.extent
        return out.transformed(by: CGAffineTransform(translationX: canvas.midX - scaled.midX, y: canvas.midY - scaled.midY))
    }

    static func cropped(_ image: CIImage, _ t: EditTransform) -> CIImage {
        guard t.cropLeft > 0 || t.cropTop > 0 || t.cropRight > 0 || t.cropBottom > 0, !image.extent.isInfinite else { return image }
        let e = image.extent
        let rect = CGRect(x: e.minX + e.width * CGFloat(t.cropLeft), y: e.minY + e.height * CGFloat(t.cropBottom),
                          width: e.width * CGFloat(max(0.001, 1 - t.cropLeft - t.cropRight)),
                          height: e.height * CGFloat(max(0.001, 1 - t.cropTop - t.cropBottom)))
        return image.cropped(to: rect)
    }

    /// Scale, flip, rotate about the anchor, then move — in frame fractions.
    static func placed(_ image: CIImage, _ t: EditTransform, canvas: CGRect) -> CIImage {
        let scaleX = CGFloat(t.scale * t.scaleX) * (t.flipHorizontal ? -1 : 1)
        let scaleY = CGFloat(t.scale * t.scaleY) * (t.flipVertical ? -1 : 1)
        let needsMove = t.x != 0 || t.y != 0
        guard scaleX != 1 || scaleY != 1 || t.rotation != 0 || needsMove, !image.extent.isInfinite else { return image }
        let e = image.extent
        let anchor = CGPoint(x: e.minX + e.width * CGFloat(t.anchorX), y: e.maxY - e.height * CGFloat(t.anchorY))
        var matrix = CGAffineTransform(translationX: -anchor.x, y: -anchor.y)
        matrix = matrix.concatenating(CGAffineTransform(scaleX: scaleX, y: scaleY))
        // Positive degrees turn clockwise on screen; Core Image's y axis points up.
        matrix = matrix.concatenating(CGAffineTransform(rotationAngle: -CGFloat(t.rotation) * .pi / 180))
        matrix = matrix.concatenating(CGAffineTransform(translationX: anchor.x + CGFloat(t.x) * canvas.width,
                                                        y: anchor.y - CGFloat(t.y) * canvas.height))
        let smooth = abs(scaleX) < 0.5 || abs(scaleY) < 0.5
        return image.transformed(by: matrix, highQualityDownsample: smooth)
    }
}

// MARK: - Transitions

public enum EditTransitionRenderer {
    static func smooth(_ t: Double) -> Double { t * t * (3 - 2 * t) }

    public static func render(_ transition: EditTransition, from: CIImage, to: CIImage, progress p: Double,
                              canvas: CGRect, resources: EditRenderResources) -> CIImage {
        let w = canvas.width, h = canvas.height
        func softness() -> CGFloat { CGFloat(transition.params["softness"]?.doubleValue ?? 0.05) }
        func through(_ color: CIImage) -> CIImage {
            p < 0.5 ? EditEffectRenderer.mix(from, color.composited(over: from), p * 2)
                    : EditEffectRenderer.mix(color.composited(over: to), to, (p - 0.5) * 2)
        }
        /// Reveals `to` behind an edge moving along a direction.
        func wipe(dx: CGFloat, dy: CGFloat) -> CIImage {
            let soft = max(1, softness() * (dx != 0 ? w : h))
            let travel = (dx != 0 ? w : h) + soft
            let edge = CGFloat(p) * travel
            let gradient = CIFilter.linearGradient()
            // White where the new picture shows.
            switch (dx, dy) {
            case (-1, _): gradient.point0 = CGPoint(x: w - edge, y: 0); gradient.point1 = CGPoint(x: w - edge + soft, y: 0)
                          gradient.color0 = .black; gradient.color1 = .white
            case (1, _): gradient.point0 = CGPoint(x: edge - soft, y: 0); gradient.point1 = CGPoint(x: edge, y: 0)
                         gradient.color0 = .white; gradient.color1 = .black
            case (_, 1): gradient.point0 = CGPoint(x: 0, y: edge - soft); gradient.point1 = CGPoint(x: 0, y: edge)
                         gradient.color0 = .white; gradient.color1 = .black
            default: gradient.point0 = CGPoint(x: 0, y: h - edge); gradient.point1 = CGPoint(x: 0, y: h - edge + soft)
                     gradient.color0 = .black; gradient.color1 = .white
            }
            guard let mask = gradient.outputImage?.cropped(to: canvas) else { return EditEffectRenderer.mix(from, to, p) }
            return to.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: from, kCIInputMaskImageKey: mask])
        }
        func push(dx: CGFloat, dy: CGFloat, slideOver: Bool = false) -> CIImage {
            let e = CGFloat(smooth(p))
            let incoming = to.transformed(by: CGAffineTransform(translationX: -dx * w * (1 - e), y: -dy * h * (1 - e)))
            let outgoing = slideOver ? from : from.transformed(by: CGAffineTransform(translationX: dx * w * e, y: dy * h * e))
            return incoming.composited(over: outgoing).cropped(to: canvas)
        }
        func scaled(_ image: CIImage, _ scale: CGFloat) -> CIImage {
            image.transformed(by: CGAffineTransform(translationX: -canvas.midX, y: -canvas.midY)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: canvas.midX, y: canvas.midY)))
        }

        switch transition.type {
        case "dissolve", "crossfade": return EditEffectRenderer.mix(from, to, p)
        case "dipToBlack": return through(CIImage(color: .black).cropped(to: canvas))
        case "dipToWhite": return through(CIImage(color: .white).cropped(to: canvas))
        case "dipToColor": return through(EditColor.image(transition.params["color"]?.stringValue ?? "#000000", extent: canvas))
        case "wipeLeft": return wipe(dx: -1, dy: 0)
        case "wipeRight": return wipe(dx: 1, dy: 0)
        case "wipeUp": return wipe(dx: 0, dy: 1)
        case "wipeDown": return wipe(dx: 0, dy: -1)
        case "pushLeft": return push(dx: -1, dy: 0)
        case "pushRight": return push(dx: 1, dy: 0)
        case "pushUp": return push(dx: 0, dy: 1)
        case "pushDown": return push(dx: 0, dy: -1)
        case "slideLeft": return push(dx: -1, dy: 0, slideOver: true)
        case "zoom":
            let e = CGFloat(smooth(p))
            return EditEffectRenderer.mix(scaled(from, 1 + e * 0.8).cropped(to: canvas), scaled(to, 1.8 - e * 0.8).cropped(to: canvas), smooth(p))
        case "blur":
            let peak = 0.06 * h
            let a = from.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: ["inputRadius": max(0.01, peak * CGFloat(p))]).cropped(to: canvas)
            let b = to.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: ["inputRadius": max(0.01, peak * CGFloat(1 - p))]).cropped(to: canvas)
            return EditEffectRenderer.mix(a, b, smooth(p))
        case "iris":
            let reach = hypot(w, h) / 2 * (1 + softness())
            let radius = CGFloat(p) * reach
            let gradient = CIFilter.radialGradient()
            gradient.center = CGPoint(x: canvas.midX, y: canvas.midY)
            gradient.radius0 = Float(max(0, radius - softness() * reach))
            gradient.radius1 = Float(max(0.01, radius))
            gradient.color0 = .white
            gradient.color1 = .black
            guard let mask = gradient.outputImage?.cropped(to: canvas) else { return EditEffectRenderer.mix(from, to, p) }
            return to.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: from, kCIInputMaskImageKey: mask])
        case "flash":
            let base = EditEffectRenderer.mix(from, to, p)
            let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: CGFloat(1 - abs(2 * p - 1)))).cropped(to: canvas)
            return white.composited(over: base)
        default:
            if let custom = resources.pluginTransition?(transition.type, from, to, p, transition.params, canvas) { return custom }
            return EditEffectRenderer.mix(from, to, p)
        }
    }
}

// MARK: - Titles

public enum EditTitleRenderer {
    static func font(_ title: EditTitle, size: CGFloat) -> CTFont {
        var traits: CTFontSymbolicTraits = []
        if title.bold { traits.insert(.traitBold) }
        if title.italic { traits.insert(.traitItalic) }
        let base = CTFontCreateWithName(title.fontName as CFString, size, nil)
        if traits.isEmpty { return base }
        return CTFontCreateCopyWithSymbolicTraits(base, size, nil, traits, [.traitBold, .traitItalic]) ?? base
    }

    static func cgColor(_ hex: String) -> CGColor {
        let color = EditColor.ci(hex)
        return CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
    }

    /// Draws the text block tightly; the caller positions it on the frame.
    public static func render(_ title: EditTitle, canvas: CGSize) -> CIImage? {
        let fontSize = max(4, CGFloat(title.fontSize) * canvas.height)
        let text = title.uppercase ? title.text.uppercased() : title.text
        guard !text.isEmpty else { return nil }
        let paragraph = NSMutableParagraphStyle()
        switch title.alignment {
        case "left": paragraph.alignment = .left
        case "right": paragraph.alignment = .right
        default: paragraph.alignment = .center
        }
        paragraph.lineHeightMultiple = CGFloat(max(0.6, title.lineSpacing))
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font(title, size: fontSize),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): cgColor(title.color),
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
            NSAttributedString.Key(kCTKernAttributeName as String): CGFloat(title.tracking) * fontSize
        ]
        if title.strokeWidth > 0 {
            // Negative width = stroke and fill.
            attributes[NSAttributedString.Key(kCTStrokeWidthAttributeName as String)] = -CGFloat(title.strokeWidth) * 100
            attributes[NSAttributedString.Key(kCTStrokeColorAttributeName as String)] = cgColor(title.strokeColor)
        }
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        let maxWidth = max(20, CGFloat(title.maxWidth) * canvas.width)
        let fitted = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(location: 0, length: 0), nil,
                                                                  CGSize(width: maxWidth, height: .greatestFiniteMagnitude), nil)
        let hasBox = !title.backgroundColor.isEmpty
        let padding = hasBox ? CGFloat(title.backgroundPadding) * canvas.height : 0
        let shadowRoom = title.shadowOpacity > 0 ? (CGFloat(title.shadowBlur) * 3 + abs(CGFloat(title.shadowOffsetY))) * canvas.height : 0
        let margin = ceil(padding + shadowRoom + fontSize * 0.15)
        let textSize = CGSize(width: ceil(fitted.width) + 2, height: ceil(fitted.height) + 2)
        let size = CGSize(width: textSize.width + margin * 2, height: textSize.height + margin * 2)
        guard size.width < 16_384, size.height < 16_384,
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        if hasBox {
            let box = CGRect(x: margin - padding, y: margin - padding, width: textSize.width + padding * 2, height: textSize.height + padding * 2)
            let radius = min(CGFloat(title.backgroundCornerRadius) * canvas.height, min(box.width, box.height) / 2)
            context.addPath(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.setFillColor(cgColor(title.backgroundColor))
            context.fillPath()
        }
        if title.shadowOpacity > 0 {
            context.setShadow(offset: CGSize(width: 0, height: -CGFloat(title.shadowOffsetY) * canvas.height),
                              blur: CGFloat(title.shadowBlur) * canvas.height,
                              color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: CGFloat(title.shadowOpacity)))
        }
        let path = CGPath(rect: CGRect(x: margin, y: margin, width: textSize.width, height: textSize.height), transform: nil)
        CTFrameDraw(CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil), context)
        guard let image = context.makeImage() else { return nil }
        return CIImage(cgImage: image)
    }
}
