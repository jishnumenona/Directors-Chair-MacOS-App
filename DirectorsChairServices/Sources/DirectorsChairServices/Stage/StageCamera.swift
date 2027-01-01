import Foundation
import simd

/// How the Stage view draws a model.
public enum StageLook: String, CaseIterable, Sendable, Codable {
    /// Every surface the same matt clay, so the shape reads without colour.
    case clay
    /// The model's own colours and pictures.
    case colour
    /// Dark shapes with their edges drawn in light lines.
    case outline
    /// Near is white and far is black.
    case depth

    public var title: String {
        switch self {
        case .clay: return "Clay"
        case .colour: return "Colour"
        case .outline: return "Outline"
        case .depth: return "Depth"
        }
    }
}

/// Where the Stage view looks from.
public struct StageCamera: Equatable, Sendable {
    public enum View: String, CaseIterable, Sendable, Codable {
        /// Turned freely around the model, with perspective.
        case free
        /// From straight above, flat. North (−Z) is up the picture.
        case plan
        /// From the front (+Z), flat.
        case front
        /// From the right side (+X), flat.
        case side

        public var title: String {
            switch self {
            case .free: return "Free"
            case .plan: return "Plan"
            case .front: return "Front"
            case .side: return "Side"
            }
        }

        public var isFlat: Bool { self != .free }
    }

    public var view: View
    /// The turn about the vertical axis in radians. 0 looks at the model from its front (+Z).
    public var azimuth: Float
    /// The height of the eye as an angle above the floor, in radians.
    public var elevation: Float
    /// 1 frames the whole subject. Smaller is closer.
    public var zoom: Float
    /// The point the view turns about.
    public var target: SIMD3<Float>
    /// What a zoom of 1 frames.
    public var subject: StageBounds

    /// The vertical angle of the free view, in radians (38 degrees, as in the design).
    public static let fieldOfView: Float = 38 * .pi / 180
    public static let zoomRange: ClosedRange<Float> = 0.02...6
    public static let elevationRange: ClosedRange<Float> = -1.45...1.5

    public init(view: View = .free, azimuth: Float = 0.62, elevation: Float = 0.42, zoom: Float = 1,
                target: SIMD3<Float>, subject: StageBounds) {
        self.view = view
        self.azimuth = azimuth
        self.elevation = elevation
        self.zoom = zoom
        self.target = target
        self.subject = subject
    }

    /// The view that frames these bounds from a raised front corner.
    public static func framing(_ bounds: StageBounds, view: View = .free) -> StageCamera {
        StageCamera(view: view, target: bounds.centre, subject: bounds)
    }

    /// A box to frame when there is no model: two metres on each side, standing on the floor.
    public static let emptySubject = StageBounds(low: SIMD3(-1, 0, -1), high: SIMD3(1, 2, 1))

    /// Everything needed to draw through this camera into a picture of one shape.
    public struct Lens: Sendable {
        public var view: simd_float4x4
        public var projection: simd_float4x4
        public var eye: SIMD3<Float>
        /// The direction the camera looks in.
        public var forward: SIMD3<Float>
        public var right: SIMD3<Float>
        public var up: SIMD3<Float>
        public var isFlat: Bool
        /// Metres shown top to bottom, in a flat view.
        public var span: Float
        public var near: Float
        public var far: Float
        public var aspect: Float

        public var viewProjection: simd_float4x4 { projection * view }
    }

    /// The direction from the target towards the eye.
    private var back: SIMD3<Float> {
        switch view {
        case .free:
            return SIMD3(cos(elevation) * sin(azimuth), sin(elevation), cos(elevation) * cos(azimuth))
        case .plan: return SIMD3(0, 1, 0)
        case .front: return SIMD3(0, 0, 1)
        case .side: return SIMD3(1, 0, 0)
        }
    }

    private var upHint: SIMD3<Float> {
        view == .plan ? SIMD3(0, 0, -1) : SIMD3(0, 1, 0)
    }

    /// The width and height, in metres, that the subject shows in a flat view.
    private var flatExtent: SIMD2<Float> {
        let size = subject.size
        switch view {
        case .plan: return SIMD2(size.x, size.z)
        case .side: return SIMD2(size.z, size.y)
        default: return SIMD2(size.x, size.y)
        }
    }

    /// `aspect` is the picture's width over its height.
    public func lens(aspect: Float) -> Lens {
        let aspect = max(aspect, 0.05)
        let radius = max(subject.radius, 0.05)
        let back = simd_normalize(self.back)
        if view.isFlat {
            let extent = flatExtent
            let fit = max(extent.y, extent.x / aspect, 0.1) * 1.18
            let span = fit * zoom
            let away = radius * 4 + 10
            let eye = target + back * away
            let look = StageMath.lookAt(eye: eye, target: target, up: upHint)
            let half = span / 2
            let far = away + radius * 4 + 60
            let projection = StageMath.orthographic(left: -half * aspect, right: half * aspect, bottom: -half, top: half,
                                                    near: 0.05, far: far)
            return Lens(view: look, projection: projection, eye: eye, forward: -back,
                        right: StageMath.row(look, 0), up: StageMath.row(look, 1), isFlat: true, span: span,
                        near: 0.05, far: far, aspect: aspect)
        }
        // The narrower of the two angles decides how far back the eye stands.
        let vertical = StageCamera.fieldOfView
        let horizontal = 2 * atan(tan(vertical / 2) * aspect)
        let fitDistance = radius / sin(min(vertical, horizontal) / 2) * 1.08
        let distance = fitDistance * zoom
        let eye = target + back * distance
        let look = StageMath.lookAt(eye: eye, target: target, up: upHint)
        let toCentre = simd_length(subject.centre - eye)
        let near = max(0.02, min(distance * 0.2, (toCentre - radius) * 0.5))
        let far = toCentre + radius * 4 + 80
        let projection = StageMath.perspective(fieldOfView: vertical, aspect: aspect, near: near, far: far)
        return Lens(view: look, projection: projection, eye: eye, forward: -back,
                    right: StageMath.row(look, 0), up: StageMath.row(look, 1), isFlat: false,
                    span: 2 * distance * tan(vertical / 2), near: near, far: far, aspect: aspect)
    }

    // MARK: Moving

    /// Turns the free view. A drag to the right turns the model to the right.
    public mutating func orbit(byPoints dx: Float, _ dy: Float) {
        guard view == .free else { return }
        azimuth -= dx * 0.006
        elevation = min(max(elevation + dy * 0.005, StageCamera.elevationRange.lowerBound),
                        StageCamera.elevationRange.upperBound)
    }

    /// `factor` above 1 moves away, below 1 moves closer.
    public mutating func zoom(by factor: Float) {
        guard factor.isFinite, factor > 0 else { return }
        zoom = min(max(zoom * factor, StageCamera.zoomRange.lowerBound), StageCamera.zoomRange.upperBound)
    }

    /// Slides the view. `dx` and `dy` are in points, `height` is the view's height in points.
    public mutating func pan(byPoints dx: Float, _ dy: Float, viewHeight height: Float, aspect: Float) {
        guard height > 0 else { return }
        let lens = lens(aspect: aspect)
        let metresPerPoint = lens.span / height
        target -= lens.right * (dx * metresPerPoint)
        target += lens.up * (dy * metresPerPoint)
    }

    /// Back to the whole subject, keeping the kind of view.
    public mutating func reframe() {
        zoom = 1
        target = subject.centre
        if view == .free {
            azimuth = 0.62
            elevation = 0.42
        }
    }

    // MARK: Between the picture and the model

    /// Where a point of the model falls in the picture: (0, 0) is the top left and (1, 1) the bottom right.
    /// Nil when the point is behind the eye.
    public func project(_ point: SIMD3<Float>, aspect: Float) -> SIMD2<Float>? {
        let lens = lens(aspect: aspect)
        let clip = lens.viewProjection * SIMD4(point.x, point.y, point.z, 1)
        guard clip.w > 1e-5 else { return nil }
        let x = clip.x / clip.w, y = clip.y / clip.w
        return SIMD2((x + 1) / 2, (1 - y) / 2)
    }

    /// The line of sight through a place in the picture, given as in `project`.
    public func ray(through place: SIMD2<Float>, aspect: Float) -> (origin: SIMD3<Float>, direction: SIMD3<Float>) {
        let lens = lens(aspect: aspect)
        let x = place.x * 2 - 1, y = 1 - place.y * 2
        if lens.isFlat {
            let half = lens.span / 2
            let origin = lens.eye + lens.right * (x * half * lens.aspect) + lens.up * (y * half)
            return (origin, lens.forward)
        }
        let tangent = tan(StageCamera.fieldOfView / 2)
        let direction = simd_normalize(lens.forward + lens.right * (x * tangent * lens.aspect) + lens.up * (y * tangent))
        return (lens.eye, direction)
    }
}

/// The few matrices the Stage view needs. Right-handed, looking down −Z, depth from 0 to 1 as Metal wants.
public enum StageMath {
    public static func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let f = simd_normalize(target - eye)
        var s = simd_cross(f, up)
        if simd_length_squared(s) < 1e-10 { s = simd_cross(f, SIMD3(0, 0, -1)) }
        if simd_length_squared(s) < 1e-10 { s = SIMD3(1, 0, 0) }
        s = simd_normalize(s)
        let u = simd_cross(s, f)
        return simd_float4x4(columns: (
            SIMD4(s.x, u.x, -f.x, 0),
            SIMD4(s.y, u.y, -f.y, 0),
            SIMD4(s.z, u.z, -f.z, 0),
            SIMD4(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)))
    }

    public static func perspective(fieldOfView: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let y = 1 / tan(fieldOfView / 2)
        let x = y / aspect
        let z = far / (near - far)
        return simd_float4x4(columns: (
            SIMD4(x, 0, 0, 0),
            SIMD4(0, y, 0, 0),
            SIMD4(0, 0, z, -1),
            SIMD4(0, 0, z * near, 0)))
    }

    public static func orthographic(left: Float, right: Float, bottom: Float, top: Float,
                                    near: Float, far: Float) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(2 / (right - left), 0, 0, 0),
            SIMD4(0, 2 / (top - bottom), 0, 0),
            SIMD4(0, 0, 1 / (near - far), 0),
            SIMD4((left + right) / (left - right), (top + bottom) / (bottom - top), near / (near - far), 1)))
    }

    /// One of the first three rows of a view matrix, as a direction in the model's space.
    static func row(_ matrix: simd_float4x4, _ index: Int) -> SIMD3<Float> {
        SIMD3(matrix.columns.0[index], matrix.columns.1[index], matrix.columns.2[index])
    }

    /// An sRGB colour written as 0xRRGGBB, as the linear values the shaders work in.
    public static func linear(_ hex: UInt32, alpha: Float = 1) -> SIMD4<Float> {
        func channel(_ value: UInt32) -> Float {
            let c = Float(value & 0xff) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return SIMD4(channel(hex >> 16), channel(hex >> 8), channel(hex), alpha)
    }
}
