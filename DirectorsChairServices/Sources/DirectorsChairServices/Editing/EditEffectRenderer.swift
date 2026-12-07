// DirectorsChairServices/Editing/EditEffectRenderer.swift
//
// DC-0137 Editor: what each effect in EditCatalog does to a picture. Every
// effect is a pure function CIImage → CIImage on Core Image (Metal-backed),
// so the frame the user watches, the still the agent inspects and the
// exported file run the same code. Sizes are fractions of the frame height,
// which keeps a look identical at preview and delivery resolution.

import CoreImage
import CoreImage.CIFilterBuiltins
import DirectorsChairCore
import Foundation

public enum EditColor {
    /// "#RRGGBB" or "#RRGGBBAA" → CIColor. Unparseable text is opaque black.
    public static func ci(_ hex: String, alpha: Double = 1) -> CIColor {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6 || text.count == 8, let value = UInt64(text, radix: 16) else {
            return CIColor(red: 0, green: 0, blue: 0, alpha: alpha)
        }
        let hasAlpha = text.count == 8
        let r = Double((value >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let g = Double((value >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let b = Double((value >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let a = hasAlpha ? Double(value & 0xFF) / 255 : 1
        return CIColor(red: r, green: g, blue: b, alpha: a * alpha, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) ?? CIColor(red: r, green: g, blue: b, alpha: a * alpha)
    }

    public static func image(_ hex: String, alpha: Double = 1, extent: CGRect) -> CIImage {
        CIImage(color: ci(hex, alpha: alpha)).cropped(to: extent)
    }
}

/// Runtime-compiled Core Image kernels (Metal Shading Language). Built once;
/// an effect whose kernel fails to compile passes the picture through.
enum EditKernels {
    static let source = """
    #include <CoreImage/CoreImage.h>
    using namespace metal;

    [[ stitchable ]] float4 dcCDL(coreimage::sample_t s, float3 slope, float3 offset, float3 power, float saturation) {
        float a = max(s.a, 0.00001);
        float3 c = s.rgb / a;
        c = pow(max(c * slope + offset, float3(0.0)), power);
        float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
        c = max(luma + saturation * (c - luma), float3(0.0));
        return float4(c * s.a, s.a);
    }

    [[ stitchable ]] float4 dcLiftGammaGain(coreimage::sample_t s, float3 lift, float3 gamma, float3 gain) {
        float a = max(s.a, 0.00001);
        float3 c = s.rgb / a;
        c = c * gain + lift * (float3(1.0) - c);
        c = pow(max(c, float3(0.0)), float3(1.0) / max(gamma, float3(0.01)));
        return float4(c * s.a, s.a);
    }

    [[ stitchable ]] float4 dcChromaKey(coreimage::sample_t s, float3 key, float tolerance, float softness, float spill) {
        float a = max(s.a, 0.00001);
        float3 c = s.rgb / a;
        // Distance in the chroma plane, so brightness changes on the screen do not matter.
        float2 cc = float2(dot(c, float3(-0.1146, -0.3854, 0.5)), dot(c, float3(0.5, -0.4542, -0.0458)));
        float2 kc = float2(dot(key, float3(-0.1146, -0.3854, 0.5)), dot(key, float3(0.5, -0.4542, -0.0458)));
        float d = distance(cc, kc);
        float matte = smoothstep(tolerance, tolerance + max(softness, 0.0001), d);
        // Pull the key colour out of what remains.
        float3 k = normalize(max(key, float3(0.0001)));
        float excess = max(dot(c, k) - max(max(c.r * (1.0 - k.r), c.g * (1.0 - k.g)), c.b * (1.0 - k.b)), 0.0);
        c = c - k * excess * spill * (1.0 - matte * 0.5);
        float alpha = s.a * matte;
        return float4(max(c, float3(0.0)) * alpha, alpha);
    }

    [[ stitchable ]] float4 dcLumaKey(coreimage::sample_t s, float threshold, float softness, float invert) {
        float a = max(s.a, 0.00001);
        float3 c = s.rgb / a;
        float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
        float matte = smoothstep(threshold, threshold + max(softness, 0.0001), luma);
        matte = mix(matte, 1.0 - matte, invert);
        float alpha = s.a * matte;
        return float4(c * alpha, alpha);
    }

    [[ stitchable ]] float4 dcMix(coreimage::sample_t a, coreimage::sample_t b, float amount) {
        return mix(a, b, amount);
    }

    [[ stitchable ]] float4 dcOpacity(coreimage::sample_t s, float amount) {
        return s * amount;
    }
    """

    static let all: [String: CIKernel] = {
        guard let kernels = try? CIKernel.kernels(withMetalString: source) else { return [:] }
        return Dictionary(kernels.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    }()

    static func color(_ name: String) -> CIColorKernel? { all[name] as? CIColorKernel }

    static var available: Bool { !all.isEmpty }
}

public struct EditEffectContext {
    /// Frame height in pixels — the unit relative sizes multiply.
    public var canvasHeight: CGFloat
    public var canvas: CGRect
    /// Seconds on the timeline, for effects that move (grain).
    public var time: Double
    /// Resolves a LUT name or path to parsed cube data.
    public var lut: (String) -> EditLUT?
    /// Applies an installed plug-in's shader; nil when the type is not a plug-in.
    public var plugin: (String, CIImage, [String: EditValue], EditEffectContext) -> CIImage?

    public init(canvas: CGRect, time: Double, lut: @escaping (String) -> EditLUT? = { _ in nil },
                plugin: @escaping (String, CIImage, [String: EditValue], EditEffectContext) -> CIImage? = { _, _, _, _ in nil }) {
        self.canvas = canvas
        self.canvasHeight = canvas.height
        self.time = time
        self.lut = lut
        self.plugin = plugin
    }
}

public enum EditEffectRenderer {
    /// Multiplies every channel by an amount (premultiplied fade).
    public static func opacity(_ image: CIImage, _ amount: Double) -> CIImage {
        if amount >= 0.9999 { return image }
        if let kernel = EditKernels.color("dcOpacity"), let out = kernel.apply(extent: image.extent, arguments: [image, amount]) {
            return out
        }
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: amount, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: amount, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: amount, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: amount)
        ])
    }

    /// Cross-mix of two pictures; 0 = all `a`, 1 = all `b`.
    public static func mix(_ a: CIImage, _ b: CIImage, _ amount: Double) -> CIImage {
        if amount <= 0 { return a }
        if amount >= 1 { return b }
        let extent = a.extent.union(b.extent)
        if let kernel = EditKernels.color("dcMix"), !extent.isInfinite,
           let out = kernel.apply(extent: extent, arguments: [a, b, amount]) {
            return out
        }
        return a.applyingFilter("CIDissolveTransition", parameters: ["inputTargetImage": b, "inputTime": amount])
    }

    private static func number(_ params: [String: EditValue], _ key: String, _ fallback: Double) -> Double {
        params[key]?.doubleValue ?? fallback
    }

    /// Applies one effect. Unknown types and failed kernels return the input.
    public static func apply(_ type: String, params p: [String: EditValue], to image: CIImage, context: EditEffectContext) -> CIImage {
        let extent = image.extent
        guard !extent.isEmpty else { return image }
        let h = context.canvasHeight
        func n(_ key: String, _ fallback: Double) -> Double { number(p, key, fallback) }
        func clampedBlur(_ filter: String, _ parameters: [String: Any]) -> CIImage {
            extent.isInfinite ? image.applyingFilter(filter, parameters: parameters)
                              : image.clampedToExtent().applyingFilter(filter, parameters: parameters).cropped(to: extent)
        }

        switch type {
        // ---- Colour ---------------------------------------------------
        case "color.grade":
            var out = image
            let exposure = n("exposure", 0)
            if exposure != 0 { out = out.applyingFilter("CIExposureAdjust", parameters: ["inputEV": exposure]) }
            let temperature = n("temperature", 0), tint = n("tint", 0)
            if temperature != 0 || tint != 0 {
                // A lower target white point than the scene's makes the picture warmer.
                out = out.applyingFilter("CITemperatureAndTint", parameters: [
                    "inputNeutral": CIVector(x: 6500 + temperature * 30, y: -tint),
                    "inputTargetNeutral": CIVector(x: 6500, y: 0)
                ])
            }
            let contrast = n("contrast", 1), saturation = n("saturation", 1), brightness = n("brightness", 0)
            if contrast != 1 || saturation != 1 || brightness != 0 {
                out = out.applyingFilter("CIColorControls", parameters: [
                    "inputContrast": contrast, "inputSaturation": saturation, "inputBrightness": brightness
                ])
            }
            let highlights = n("highlights", 0), shadows = n("shadows", 0)
            if highlights != 0 || shadows != 0 {
                out = out.applyingFilter("CIHighlightShadowAdjust", parameters: [
                    "inputHighlightAmount": min(1, max(0, 1 + min(0, highlights))), "inputShadowAmount": shadows
                ])
                if highlights > 0 {
                    out = out.applyingFilter("CIToneCurve", parameters: [
                        "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 0.25, y: 0.25),
                        "inputPoint2": CIVector(x: 0.5, y: 0.5 + highlights * 0.04),
                        "inputPoint3": CIVector(x: 0.75, y: min(1, 0.75 + highlights * 0.15)), "inputPoint4": CIVector(x: 1, y: 1)
                    ])
                }
            }
            let vibrance = n("vibrance", 0)
            if vibrance != 0 { out = out.applyingFilter("CIVibrance", parameters: ["inputAmount": vibrance]) }
            let gamma = n("gamma", 1)
            if gamma != 1 { out = out.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 1 / max(0.01, gamma)]) }
            let hue = n("hue", 0)
            if hue != 0 { out = out.applyingFilter("CIHueAdjust", parameters: ["inputAngle": hue * .pi / 180]) }
            return out.cropped(to: extent)

        case "color.cdl":
            guard let kernel = EditKernels.color("dcCDL") else { return image }
            return kernel.apply(extent: extent, arguments: [
                image, CIVector(x: n("slopeR", 1), y: n("slopeG", 1), z: n("slopeB", 1)),
                CIVector(x: n("offsetR", 0), y: n("offsetG", 0), z: n("offsetB", 0)),
                CIVector(x: n("powerR", 1), y: n("powerG", 1), z: n("powerB", 1)), n("saturation", 1)
            ]) ?? image

        case "color.liftGammaGain":
            guard let kernel = EditKernels.color("dcLiftGammaGain") else { return image }
            return kernel.apply(extent: extent, arguments: [
                image, CIVector(x: n("liftR", 0), y: n("liftG", 0), z: n("liftB", 0)),
                CIVector(x: n("gammaR", 1), y: n("gammaG", 1), z: n("gammaB", 1)),
                CIVector(x: n("gainR", 1), y: n("gainG", 1), z: n("gainB", 1))
            ]) ?? image

        case "color.curves":
            return image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0, y: n("p0", 0)), "inputPoint1": CIVector(x: 0.25, y: n("p1", 0.25)),
                "inputPoint2": CIVector(x: 0.5, y: n("p2", 0.5)), "inputPoint3": CIVector(x: 0.75, y: n("p3", 0.75)),
                "inputPoint4": CIVector(x: 1, y: n("p4", 1))
            ])

        case "color.lut":
            guard let name = p["lut"]?.stringValue, let lut = context.lut(name) else { return image }
            let graded = image.applyingFilter("CIColorCubeWithColorSpace", parameters: [
                "inputCubeDimension": lut.size, "inputCubeData": lut.data,
                "inputColorSpace": CGColorSpace(name: CGColorSpace.sRGB)!
            ])
            return mix(image, graded, n("intensity", 1))

        case "color.blackAndWhite":
            var out = image.applyingFilter("CIColorControls", parameters: ["inputSaturation": 1 - n("amount", 1)])
            if let tint = p["tint"]?.stringValue, !tint.isEmpty {
                out = out.applyingFilter("CIColorMonochrome", parameters: ["inputColor": EditColor.ci(tint), "inputIntensity": 1.0])
            }
            return out

        case "color.invert":
            return image.applyingFilter("CIColorInvert")

        case "color.tint":
            let toned = image.applyingFilter("CIColorMonochrome", parameters: [
                "inputColor": EditColor.ci(p["color"]?.stringValue ?? "#FF8800"), "inputIntensity": 1.0
            ])
            return mix(image, toned, n("amount", 0.3))

        case "color.duotone":
            return image.applyingFilter("CIFalseColor", parameters: [
                "inputColor0": EditColor.ci(p["shadowColor"]?.stringValue ?? "#0B1F3A"),
                "inputColor1": EditColor.ci(p["highlightColor"]?.stringValue ?? "#FFD9A0")
            ])

        case "color.posterize":
            return image.applyingFilter("CIColorPosterize", parameters: ["inputLevels": n("levels", 6)])

        // ---- Blur -----------------------------------------------------
        case "blur.gaussian":
            let radius = n("radius", 0.01) * h
            return radius < 0.05 ? image : clampedBlur("CIGaussianBlur", ["inputRadius": radius])
        case "blur.motion":
            let radius = n("radius", 0.02) * h
            return radius < 0.05 ? image : clampedBlur("CIMotionBlur", ["inputRadius": radius, "inputAngle": n("angle", 0) * .pi / 180])
        case "blur.zoom":
            let amount = n("amount", 0.02) * h
            guard amount >= 0.05 else { return image }
            let center = CIVector(x: extent.midX + n("centerX", 0) * extent.width, y: extent.midY - n("centerY", 0) * extent.height)
            return clampedBlur("CIZoomBlur", ["inputAmount": amount, "inputCenter": center])
        case "blur.sharpen":
            return image.applyingFilter("CIUnsharpMask", parameters: ["inputRadius": n("radius", 0.002) * h, "inputIntensity": n("amount", 0.4)]).cropped(to: extent)
        case "blur.noiseReduction":
            return image.applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": n("amount", 0.02), "inputSharpness": n("sharpness", 0.4)]).cropped(to: extent)

        // ---- Stylize --------------------------------------------------
        case "stylize.vignette":
            return image.applyingFilter("CIVignette", parameters: ["inputIntensity": n("intensity", 0.6), "inputRadius": n("radius", 1)])

        case "stylize.grain":
            guard !extent.isInfinite, let noise = CIFilter.randomGenerator().outputImage else { return image }
            let size = max(0.5, n("size", 1)) * max(1, h / 1080)
            // A new patch of noise every frame, so the grain moves.
            let frame = floor(context.time * 24)
            let offsetX = (frame * 127.1).truncatingRemainder(dividingBy: 997), offsetY = (frame * 311.7).truncatingRemainder(dividingBy: 991)
            let grain = noise
                .transformed(by: CGAffineTransform(translationX: -offsetX, y: -offsetY))
                .transformed(by: CGAffineTransform(scaleX: size, y: size))
                .applyingFilter("CIColorControls", parameters: ["inputSaturation": 0.0])
                .cropped(to: extent)
            let overlaid = grain.applyingFilter("CIOverlayBlendMode", parameters: [kCIInputBackgroundImageKey: image])
                .applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: image])
            return mix(image, overlaid, min(1, n("amount", 0.12)))

        case "stylize.glow":
            return clampedBlur("CIBloom", ["inputRadius": n("radius", 0.02) * h, "inputIntensity": n("intensity", 0.5)])

        case "stylize.letterbox":
            guard !extent.isInfinite else { return image }
            let visible = extent.width / CGFloat(max(0.1, n("aspect", 2.39)))
            guard visible < extent.height else { return image }
            let bar = (extent.height - visible) / 2
            let color = p["color"]?.stringValue ?? "#000000"
            let top = EditColor.image(color, extent: CGRect(x: extent.minX, y: extent.maxY - bar, width: extent.width, height: bar))
            let bottom = EditColor.image(color, extent: CGRect(x: extent.minX, y: extent.minY, width: extent.width, height: bar))
            return top.composited(over: bottom.composited(over: image))

        case "stylize.pixellate":
            return clampedBlur("CIPixellate", ["inputScale": max(1, n("size", 0.03) * h), "inputCenter": CIVector(x: extent.midX, y: extent.midY)])

        case "stylize.chromaticAberration":
            let shift = n("amount", 0.004) * h
            guard shift >= 0.05, !extent.isInfinite else { return image }
            func channel(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, dx: CGFloat) -> CIImage {
                image.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1 / 3)
                ]).transformed(by: CGAffineTransform(translationX: dx, y: 0))
            }
            let red = channel(1, 0, 0, dx: shift), green = channel(0, 1, 0, dx: 0), blue = channel(0, 0, 1, dx: -shift)
            let summed = red.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey:
                            green.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: blue])])
            // Restore the original coverage.
            return summed.cropped(to: extent).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: image])
                .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 3)])

        case "stylize.dropShadow":
            guard !extent.isInfinite else { return image }
            let shadow = image.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: n("opacity", 0.5))
            ]).applyingFilter("CIGaussianBlur", parameters: ["inputRadius": n("radius", 0.01) * h])
              .transformed(by: CGAffineTransform(translationX: n("offsetX", 0.005) * h, y: -n("offsetY", 0.005) * h))
            return image.composited(over: shadow)

        case "stylize.roundedCorners":
            guard !extent.isInfinite else { return image }
            let generator = CIFilter.roundedRectangleGenerator()
            generator.extent = extent
            generator.radius = Float(min(extent.width, extent.height) * CGFloat(min(0.5, max(0, n("radius", 0.05)))))
            generator.color = .white
            guard let mask = generator.outputImage else { return image }
            return image.applyingFilter("CIBlendWithAlphaMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: mask
            ]).cropped(to: extent)

        // ---- Keying ---------------------------------------------------
        case "key.chroma":
            guard let kernel = EditKernels.color("dcChromaKey") else { return image }
            let key = EditColor.ci(p["color"]?.stringValue ?? "#00FF00")
            return kernel.apply(extent: extent, arguments: [
                image, CIVector(x: key.red, y: key.green, z: key.blue), n("tolerance", 0.18), n("softness", 0.08), n("spill", 0.5)
            ]) ?? image

        case "key.luma":
            guard let kernel = EditKernels.color("dcLumaKey") else { return image }
            return kernel.apply(extent: extent, arguments: [image, n("threshold", 0.2), n("softness", 0.1), (p["invert"]?.boolValue ?? false) ? 1.0 : 0.0]) ?? image

        case "mask.shape":
            guard !extent.isInfinite else { return image }
            let width = extent.width * CGFloat(n("width", 0.6)), height = extent.height * CGFloat(n("height", 0.6))
            let center = CGPoint(x: extent.midX + extent.width * CGFloat(n("x", 0)), y: extent.midY - extent.height * CGFloat(n("y", 0)))
            let feather = CGFloat(n("feather", 0.05)) * min(extent.width, extent.height)
            var mask: CIImage
            if p["shape"]?.stringValue == "rectangle" {
                mask = CIImage(color: .white).cropped(to: CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height))
                if feather > 0.5 { mask = mask.applyingFilter("CIGaussianBlur", parameters: ["inputRadius": feather / 2]) }
            } else {
                // A unit circle with a soft rim, stretched into the ellipse.
                let radius: CGFloat = 256
                let soft = min(radius - 1, feather / max(1, min(width, height) / 2) * radius)
                let circle = CIFilter.radialGradient()
                circle.center = .zero
                circle.radius0 = Float(max(0, radius - soft))
                circle.radius1 = Float(radius)
                circle.color0 = .white
                circle.color1 = .clear
                guard let unit = circle.outputImage else { return image }
                mask = unit.transformed(by: CGAffineTransform(scaleX: width / 2 / radius, y: height / 2 / radius))
                    .transformed(by: CGAffineTransform(translationX: center.x, y: center.y))
            }
            mask = mask.cropped(to: extent)
            if p["invert"]?.boolValue ?? false {
                mask = mask.composited(over: CIImage(color: .clear).cropped(to: extent)).applyingFilter("CIColorInvert")
                    .applyingFilter("CIMaskToAlpha").cropped(to: extent)
            }
            return image.applyingFilter("CIBlendWithAlphaMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: mask
            ]).cropped(to: extent)

        default:
            return context.plugin(type, image, p, context) ?? image
        }
    }

    /// Composites `top` over `bottom` with a named blend mode.
    public static func blend(_ top: CIImage, over bottom: CIImage, mode: String) -> CIImage {
        let filter: String
        switch mode {
        case "multiply": filter = "CIMultiplyBlendMode"
        case "screen": filter = "CIScreenBlendMode"
        case "overlay": filter = "CIOverlayBlendMode"
        case "softLight": filter = "CISoftLightBlendMode"
        case "hardLight": filter = "CIHardLightBlendMode"
        case "darken": filter = "CIDarkenBlendMode"
        case "lighten": filter = "CILightenBlendMode"
        case "colorDodge": filter = "CIColorDodgeBlendMode"
        case "colorBurn": filter = "CIColorBurnBlendMode"
        case "difference": filter = "CIDifferenceBlendMode"
        case "exclusion": filter = "CIExclusionBlendMode"
        case "add": filter = "CIAdditionCompositing"
        case "hue": filter = "CIHueBlendMode"
        case "saturation": filter = "CISaturationBlendMode"
        case "color": filter = "CIColorBlendMode"
        case "luminosity": filter = "CILuminosityBlendMode"
        default: return top.composited(over: bottom)
        }
        return top.applyingFilter(filter, parameters: [kCIInputBackgroundImageKey: bottom])
    }
}

// MARK: - LUTs

/// A parsed .cube look-up table, ready for CIColorCubeWithColorSpace.
public struct EditLUT {
    public let size: Int
    /// size³ RGBA float32 values.
    public let data: Data
    public let title: String

    /// Parses the Adobe/Resolve .cube text format (3D tables).
    public static func parse(cube text: String) -> EditLUT? {
        var size = 0
        var title = ""
        var values: [Float] = []
        var domainMin: [Float] = [0, 0, 0], domainMax: [Float] = [1, 1, 1]
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard let first = parts.first else { continue }
            switch first {
            case "TITLE": title = line.dropFirst(5).trimmingCharacters(in: CharacterSet(charactersIn: " \""))
            case "LUT_3D_SIZE": size = Int(parts.last ?? "") ?? 0
            case "LUT_1D_SIZE": return nil
            case "DOMAIN_MIN": domainMin = parts.dropFirst().compactMap { Float($0) }
            case "DOMAIN_MAX": domainMax = parts.dropFirst().compactMap { Float($0) }
            default:
                let numbers = parts.compactMap { Float($0) }
                guard numbers.count == 3 else { continue }
                for channel in 0..<3 {
                    let low = domainMin.count == 3 ? domainMin[channel] : 0, high = domainMax.count == 3 ? domainMax[channel] : 1
                    values.append(high > low ? (numbers[channel] - low) / (high - low) : numbers[channel])
                }
                values.append(1)
            }
        }
        guard size >= 2, size <= 129, values.count == size * size * size * 4 else { return nil }
        return EditLUT(size: size, data: values.withUnsafeBufferPointer { Data(buffer: $0) }, title: title)
    }

    public static func load(_ url: URL) -> EditLUT? {
        guard let text = (try? String(contentsOf: url, encoding: .utf8)) ?? (try? String(contentsOf: url, encoding: .isoLatin1)) else { return nil }
        return parse(cube: text)
    }
}
