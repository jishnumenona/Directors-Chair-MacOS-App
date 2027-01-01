import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
import simd

/// Pictures of a model for a purpose: for the shelf, and for an agent that asks to look.
///
/// A picture for an agent carries the names of the parts on it and comes with a legend in
/// words, so the agent can use what it reads in its next call.
public enum StagePictures {
    public enum Purpose: String, CaseIterable, Sendable {
        /// The whole model from a raised front corner.
        case threeQuarter = "three_quarter"
        /// From straight above.
        case plan
        /// From the front, flat.
        case front
        /// From the right side, flat.
        case side
        /// Four views in one picture: three-quarter, plan, front and side.
        case sheet

        public var title: String {
            switch self {
            case .threeQuarter: return "Three-quarter"
            case .plan: return "Plan"
            case .front: return "Front"
            case .side: return "Side"
            case .sheet: return "Sheet"
            }
        }

        var view: StageCamera.View {
            switch self {
            case .plan: return .plan
            case .front: return .front
            case .side: return .side
            default: return .free
            }
        }
    }

    public struct Made {
        public var image: CGImage
        /// What the picture shows, in words.
        public var legend: String
    }

    /// The most names written on one view. More than this and they cover the model.
    static let mostLabels = 12

    /// A picture of the model, with its parts named on it.
    ///
    /// - Parameters:
    ///   - part: the name of one part to come close on; the rest of the model stays in the picture.
    ///   - width: the long edge of the picture in pixels, 256 to 2048.
    public static func look(at geometry: StageGeometry, name: String, kind: StageKind? = nil,
                            purpose: Purpose = .threeQuarter, look: StageLook = .clay, part: String? = nil,
                            width: Int = 1024, labels: Bool = true) -> Made? {
        guard let renderer = StageRenderer(), !geometry.isEmpty else { return nil }
        renderer.load(geometry)
        renderer.look = look
        renderer.showsPlanInset = false
        // A depth or outline picture may go straight to a picture model, so it carries no helpers.
        renderer.showsHelpers = look == .clay || look == .colour
        let width = max(256, min(width, 2048))
        let height = width * 3 / 4

        var closeOn: (index: Int, bounds: StageBounds)?
        if let part {
            guard let index = partIndex(named: part, in: geometry), let bounds = geometry.parts[index].bounds else { return nil }
            closeOn = (index, bounds)
            renderer.selectedPart = index
            renderer.showsHelpers = true
        }

        func camera(for view: StageCamera.View) -> StageCamera {
            var camera = StageCamera.framing(renderer.bounds, view: view)
            if let closeOn {
                // Close, with a little of the neighbours in view.
                let size = closeOn.bounds.size
                let grow = max(size.x, size.y, size.z) * 0.22
                camera.subject = StageBounds(low: closeOn.bounds.low - SIMD3(repeating: grow),
                                             high: closeOn.bounds.high + SIMD3(repeating: grow))
                camera.target = closeOn.bounds.centre
            }
            return camera
        }

        let views: [Purpose] = purpose == .sheet ? [.threeQuarter, .plan, .front, .side] : [purpose]
        let tileWidth = purpose == .sheet ? width / 2 : width
        let tileHeight = purpose == .sheet ? height / 2 : height
        var tiles: [CGImage] = []
        var labelled: [Int] = []
        for view in views {
            let lensCamera = camera(for: view.view)
            renderer.camera = lensCamera
            guard let drawn = renderer.picture(width: tileWidth, height: tileHeight) else { return nil }
            var marks: [Mark] = []
            if labels {
                marks = StagePictures.marks(for: geometry, camera: lensCamera, width: tileWidth, height: tileHeight,
                                            only: closeOn?.index)
                for mark in marks where !labelled.contains(mark.part) { labelled.append(mark.part) }
            }
            let scaleBar: (metres: Float, pixels: CGFloat)? = {
                guard view.view.isFlat, labels else { return nil }
                let span = lensCamera.lens(aspect: Float(tileWidth) / Float(tileHeight)).span
                let perMetre = Float(tileHeight) / span
                let wanted = Float(tileWidth) * 0.22 / perMetre
                let steps: [Float] = [0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 50, 100, 200, 500]
                let metres = steps.last { $0 <= wanted } ?? steps[0]
                return (metres, CGFloat(metres * perMetre))
            }()
            let title = purpose == .sheet ? view.title : nil
            guard let finished = annotate(drawn, marks: marks, title: title, scaleBar: scaleBar,
                                          lightText: true) else { return nil }
            tiles.append(finished)
        }

        let image: CGImage
        if purpose == .sheet {
            guard let sheet = join(tiles, width: tileWidth * 2, height: tileHeight * 2) else { return nil }
            image = sheet
        } else {
            image = tiles[0]
        }
        let legend = legend(for: geometry, name: name, kind: kind, purpose: purpose, look: look,
                            width: image.width, height: image.height, labelled: labelled, closeOn: closeOn?.index,
                            labels: labels)
        return Made(image: image, legend: legend)
    }

    /// The small picture for the shelf: the model in its own colours from a raised corner, with nothing written on it.
    public static func thumb(of geometry: StageGeometry, width: Int = 320) -> CGImage? {
        guard let renderer = StageRenderer(), !geometry.isEmpty else { return nil }
        renderer.load(geometry)
        renderer.look = .colour
        renderer.showsPlanInset = false
        renderer.showsHelpers = false
        return renderer.picture(width: width, height: width * 3 / 4)
    }

    /// JPEG bytes of a picture.
    public static func jpeg(_ image: CGImage, quality: Double = 0.85) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// The part an agent or a person means by a name, without regard to case.
    public static func partIndex(named name: String, in geometry: StageGeometry) -> Int? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return geometry.parts.firstIndex { $0.name.compare(wanted, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    // MARK: Names on the picture

    struct Mark {
        var part: Int
        var name: String
        /// In pixels from the top left.
        var place: CGPoint
    }

    /// Where each of the largest parts' names goes: at the middle of the part as the camera sees it.
    static func marks(for geometry: StageGeometry, camera: StageCamera, width: Int, height: Int, only: Int? = nil) -> [Mark] {
        let aspect = Float(width) / Float(height)
        var candidates: [(index: Int, size: Float, bounds: StageBounds)] = []
        for (index, part) in geometry.parts.enumerated() {
            guard let bounds = part.bounds else { continue }
            if let only, only != index { continue }
            candidates.append((index, bounds.radius, bounds))
        }
        candidates.sort { $0.size > $1.size }
        var marks: [Mark] = []
        for candidate in candidates.prefix(mostLabels) {
            guard let place = camera.project(candidate.bounds.centre, aspect: aspect),
                  place.x > 0.02, place.x < 0.98, place.y > 0.03, place.y < 0.97 else { continue }
            marks.append(Mark(part: candidate.index, name: geometry.parts[candidate.index].name,
                              place: CGPoint(x: CGFloat(place.x) * CGFloat(width), y: CGFloat(place.y) * CGFloat(height))))
        }
        return marks
    }

    private static func context(width: Int, height: Int) -> CGContext? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                         bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    private static func line(_ text: String, size: CGFloat, weight: CGFloat = 0.3, white: CGFloat = 0.95) -> CTLine {
        let font = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let traits: [CFString: Any] = [kCTFontWeightTrait: weight]
        let heavier = CTFontCreateCopyWithAttributes(font, size, nil,
                                                     CTFontDescriptorCreateWithAttributes([kCTFontTraitsAttribute: traits] as CFDictionary))
        let colour = CGColor(gray: white, alpha: 1)
        let attributes: [CFString: Any] = [kCTFontAttributeName: heavier, kCTForegroundColorAttributeName: colour]
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)!)
    }

    /// Writes the names, a title and a scale bar over a drawn picture.
    static func annotate(_ image: CGImage, marks: [Mark], title: String?, scaleBar: (metres: Float, pixels: CGFloat)?,
                         lightText: Bool) -> CGImage? {
        if marks.isEmpty, title == nil, scaleBar == nil { return image }
        let width = image.width, height = image.height
        guard let context = context(width: width, height: height) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let size = max(11, CGFloat(width) / 64)
        let pad = size * 0.45

        // Core Graphics counts up from the bottom; the marks count down from the top.
        var used: [CGRect] = []
        for mark in marks {
            let text = line(mark.name, size: size)
            let bounds = CTLineGetBoundsWithOptions(text, .useOpticalBounds)
            var box = CGRect(x: mark.place.x + size * 0.7, y: CGFloat(height) - mark.place.y - bounds.height / 2 - pad,
                             width: bounds.width + pad * 2, height: bounds.height + pad * 2)
            if box.maxX > CGFloat(width) - 4 { box.origin.x = mark.place.x - size * 0.7 - box.width }
            box.origin.x = max(4, box.origin.x)
            // Step down past a name that is already there.
            var tries = 0
            while used.contains(where: { $0.intersects(box) }), tries < 8 {
                box.origin.y -= box.height + 2
                tries += 1
            }
            guard box.minY > 2, !used.contains(where: { $0.intersects(box) }) else { continue }
            used.append(box)
            context.setFillColor(CGColor(gray: 0.05, alpha: 0.78))
            context.addPath(CGPath(roundedRect: box, cornerWidth: pad, cornerHeight: pad, transform: nil))
            context.fillPath()
            context.setFillColor(CGColor(srgbRed: 0.176, green: 0.831, blue: 0.749, alpha: 1))
            let dot = size * 0.28
            context.fillEllipse(in: CGRect(x: mark.place.x - dot, y: CGFloat(height) - mark.place.y - dot, width: dot * 2, height: dot * 2))
            context.textPosition = CGPoint(x: box.minX + pad - bounds.minX, y: box.minY + pad - bounds.minY)
            CTLineDraw(text, context)
        }

        if let title {
            let text = line(title.uppercased(), size: size * 0.9, weight: 0.5, white: 0.75)
            let bounds = CTLineGetBoundsWithOptions(text, .useOpticalBounds)
            context.textPosition = CGPoint(x: size * 0.8 - bounds.minX, y: CGFloat(height) - size * 0.8 - bounds.height - bounds.minY)
            CTLineDraw(text, context)
        }

        if let scaleBar, scaleBar.pixels > 8 {
            let x = size * 0.9, y = size * 1.1
            context.setStrokeColor(CGColor(gray: 0.92, alpha: 1))
            context.setLineWidth(max(1.5, size * 0.12))
            context.move(to: CGPoint(x: x, y: y + size * 0.35))
            context.addLine(to: CGPoint(x: x, y: y))
            context.addLine(to: CGPoint(x: x + scaleBar.pixels, y: y))
            context.addLine(to: CGPoint(x: x + scaleBar.pixels, y: y + size * 0.35))
            context.strokePath()
            let text = line(StageWords.metres(scaleBar.metres), size: size * 0.9)
            let bounds = CTLineGetBoundsWithOptions(text, .useOpticalBounds)
            context.textPosition = CGPoint(x: x + scaleBar.pixels + size * 0.5 - bounds.minX, y: y - bounds.height / 2 - bounds.minY + size * 0.1)
            CTLineDraw(text, context)
        }
        return context.makeImage()
    }

    /// Four pictures as two rows of two.
    private static func join(_ tiles: [CGImage], width: Int, height: Int) -> CGImage? {
        guard tiles.count == 4, let context = context(width: width, height: height) else { return nil }
        let w = width / 2, h = height / 2
        context.setFillColor(CGColor(gray: 0.08, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (index, tile) in tiles.enumerated() {
            let column = index % 2, row = index / 2
            context.draw(tile, in: CGRect(x: column * w, y: height - (row + 1) * h, width: w, height: h))
        }
        context.setStrokeColor(CGColor(gray: 0.23, alpha: 1))
        context.setLineWidth(1)
        context.move(to: CGPoint(x: w, y: 0))
        context.addLine(to: CGPoint(x: w, y: height))
        context.move(to: CGPoint(x: 0, y: h))
        context.addLine(to: CGPoint(x: width, y: h))
        context.strokePath()
        return context.makeImage()
    }

    // MARK: The legend

    static func legend(for geometry: StageGeometry, name: String, kind: StageKind?, purpose: Purpose, look: StageLook,
                       width: Int, height: Int, labelled: [Int], closeOn: Int?, labels: Bool) -> String {
        var lines: [String] = []
        let what = kind.map { "\(name) (\($0.title.lowercased()))" } ?? name
        lines.append("\(what). \(purpose.title) view, \(look.title.lowercased()) look, \(width) × \(height) pixels.")
        if let bounds = geometry.bounds {
            let size = bounds.size
            lines.append("Whole model: \(StageWords.metres(size.x)) wide (X), \(StageWords.metres(size.z)) deep (Z), \(StageWords.metres(size.y)) tall (Y). Lowest point at height \(StageWords.metres(bounds.low.y)); the floor is height 0.")
        }
        switch purpose {
        case .threeQuarter:
            lines.append("Seen from the front right, raised. The model's front is +Z and its right is +X.")
        case .plan:
            lines.append("Seen from straight above. Up the picture is −Z (the back); right is +X.")
        case .front:
            lines.append("Seen from the front (+Z), flat. Right in the picture is +X; up is +Y.")
        case .side:
            lines.append("Seen from the right side (+X), flat. The front (+Z) is on the left of the picture; up is +Y.")
        case .sheet:
            lines.append("Four views. Top left: three-quarter from the front right. Top right: plan from above, −Z up the picture. Bottom left: front, flat. Bottom right: right side, flat, with the front on the left.")
        }
        switch look {
        case .clay: lines.append("Clay: every surface is the same matt grey, so only the shape shows.")
        case .colour: lines.append("Colour: the model's own colours and pictures.")
        case .outline: lines.append("Outline: dark shapes with light lines on rims and creases.")
        case .depth: lines.append("Depth: white is nearest the camera and black is farthest.")
        }
        if look == .clay || look == .colour, closeOn == nil {
            let square = geometry.bounds.map { StageRenderer.gridSquare(for: $0) } ?? 0.5
            lines.append("The floor grid's squares are \(StageWords.metres(square)) on a side. The light is above the front left, so shadows fall to the back right.")
        }
        if let closeOn, geometry.parts.indices.contains(closeOn) {
            let part = geometry.parts[closeOn]
            if let size = part.bounds?.size {
                lines.append("Close on \(part.name): \(StageWords.size(size)) (width × depth × height), boxed in teal.")
            }
        }
        if labels {
            let named = labelled.compactMap { index -> String? in
                guard geometry.parts.indices.contains(index), let size = geometry.parts[index].bounds?.size else { return nil }
                return "\(geometry.parts[index].name) (\(StageWords.size(size)))"
            }
            if !named.isEmpty {
                lines.append("Named on the picture, with width × depth × height: " + named.joined(separator: "; ") + ".")
            }
            let left = geometry.parts.count - labelled.count
            if left > 0, closeOn == nil {
                lines.append("\(left) more part\(left == 1 ? " is" : "s are") in the model but not named on the picture: too small, out of frame, or more than fit. stage_read lists every part.")
            }
        }
        return lines.joined(separator: "\n")
    }
}
