// DirectorsChairViews/Stage/StageViewport.swift
//
// DC-0180: the 3D view of the Stage screen. A Metal view that the renderer
// draws into, and the pointer, the trackpad and the wheel turned into
// moves of the renderer's camera. It draws only when something changed.

import AppKit
import DirectorsChairServices
import MetalKit
import SwiftUI
import simd

/// What the pointer, the trackpad and the wheel mean in the 3D view, as plain
/// arithmetic, so it is tested without a window.
public enum StageInput {
    public enum Drag: Equatable, Sendable {
        /// Turn the view about the model.
        case orbit
        /// Slide the view.
        case pan
    }

    public enum Button: Equatable, Sendable {
        case left, right, other
    }

    /// What a drag does: the left button turns the Free view and slides a flat one;
    /// Option, the right button and the middle button slide every view.
    public static func drag(in view: StageCamera.View, button: Button, option: Bool) -> Drag {
        if button != .left || option { return .pan }
        return view == .free ? .orbit : .pan
    }

    /// A press and a release this close together are a click, not a drag.
    public static let clickSlop: CGFloat = 3

    public static func isClick(from start: CGPoint, to end: CGPoint) -> Bool {
        hypot(end.x - start.x, end.y - start.y) < clickSlop
    }

    /// A point of an AppKit view, which counts up from the bottom left, as a place in the
    /// picture: (0, 0) is the top left and (1, 1) the bottom right. Nil in a view with no size.
    public static func place(of point: CGPoint, in size: CGSize) -> SIMD2<Float>? {
        guard size.width > 0, size.height > 0 else { return nil }
        let x = min(max(point.x / size.width, 0), 1)
        let y = min(max(1 - point.y / size.height, 0), 1)
        return SIMD2(Float(x), Float(y))
    }

    public static func aspect(of size: CGSize) -> Float {
        size.height > 0 ? Float(size.width / size.height) : 1
    }

    public enum Scroll: Equatable, Sendable {
        case orbit(Float, Float)
        case pan(Float, Float)
        /// Above 1 moves away, below 1 moves closer.
        case zoom(Float)
        case nothing
    }

    /// The most one scroll or pinch event may change the distance by.
    public static let zoomStep: ClosedRange<Float> = 0.7...1.4

    /// What a scroll does.
    ///
    /// Two fingers on a trackpad (precise deltas) turn the Free view and slide a flat one.
    /// Shift slides; Option or Command moves closer and away. A mouse wheel, which has no
    /// precise deltas, moves closer and away: wheel up is closer.
    public static func scroll(in view: StageCamera.View, deltaX: CGFloat, deltaY: CGFloat, precise: Bool,
                              shift: Bool, option: Bool, command: Bool) -> Scroll {
        guard deltaX != 0 || deltaY != 0 else { return .nothing }
        if !precise {
            // With Shift held, AppKit hands a wheel's turn over as a sideways scroll.
            let turn = deltaY != 0 ? deltaY : deltaX
            return .zoom(zoomFactor(turn, rate: 0.045))
        }
        if option || command {
            return .zoom(zoomFactor(deltaY, rate: 0.006))
        }
        if shift || view.isFlat {
            return .pan(Float(deltaX), Float(deltaY))
        }
        return .orbit(Float(deltaX), Float(deltaY))
    }

    static func zoomFactor(_ delta: CGFloat, rate: Double) -> Float {
        let factor = Float(exp(-Double(delta) * rate))
        return min(max(factor, zoomStep.lowerBound), zoomStep.upperBound)
    }

    /// What a pinch does: spreading the fingers (a positive magnification) moves closer.
    public static func pinch(_ magnification: CGFloat) -> Float {
        min(max(Float(1 - magnification), zoomStep.lowerBound), zoomStep.upperBound)
    }

    /// Moves a camera by a drag of `dx`, `dy` points (down is positive) in a view of this size.
    public static func apply(_ drag: Drag, dx: CGFloat, dy: CGFloat, to camera: inout StageCamera, viewSize: CGSize) {
        switch drag {
        case .orbit:
            camera.orbit(byPoints: Float(dx), Float(dy))
        case .pan:
            camera.pan(byPoints: Float(dx), Float(dy), viewHeight: Float(viewSize.height), aspect: aspect(of: viewSize))
        }
    }

    public static func apply(_ scroll: Scroll, to camera: inout StageCamera, viewSize: CGSize) {
        switch scroll {
        case .orbit(let dx, let dy):
            camera.orbit(byPoints: dx, dy)
        case .pan(let dx, let dy):
            camera.pan(byPoints: dx, dy, viewHeight: Float(viewSize.height), aspect: aspect(of: viewSize))
        case .zoom(let factor):
            camera.zoom(by: factor)
        case .nothing:
            break
        }
    }
}

/// The Metal view of the Stage screen.
///
/// Drag turns the view (or slides a flat one), Option-drag and the right button slide it,
/// a click selects what is under the pointer, and a double-click shows the whole model.
public struct StageViewport: NSViewRepresentable {
    private let renderer: StageRenderer
    private let onPick: (SIMD2<Float>, Float) -> Void

    /// - Parameter onPick: a click's place in the view (0…1 from the top left) and the view's width over its height.
    public init(renderer: StageRenderer, onPick: @escaping (SIMD2<Float>, Float) -> Void) {
        self.renderer = renderer
        self.onPick = onPick
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeNSView(context: Context) -> StageMetalView {
        let view = StageMetalView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = StageRenderer.colourFormat
        view.depthStencilPixelFormat = StageRenderer.depthFormat
        view.sampleCount = StageRenderer.sampleCount
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        let back = StageRenderer.background
        view.clearColor = MTLClearColor(red: Double(back.x), green: Double(back.y), blue: Double(back.z), alpha: 1)
        view.delegate = context.coordinator
        view.setAccessibilityIdentifier("stage-viewport")
        attach(view, context: context)
        return view
    }

    public func updateNSView(_ view: StageMetalView, context: Context) {
        attach(view, context: context)
        view.needsDisplay = true
    }

    private func attach(_ view: StageMetalView, context: Context) {
        context.coordinator.renderer = renderer
        view.renderer = renderer
        view.onPick = onPick
        renderer.onChange = { [weak view] in view?.needsDisplay = true }
        StageViewport.owners.setObject(view, forKey: renderer)
    }

    public static func dismantleNSView(_ view: StageMetalView, coordinator: Coordinator) {
        // Another view may have taken the renderer over since; leave its hook alone then.
        if let renderer = view.renderer, StageViewport.owners.object(forKey: renderer) === view {
            renderer.onChange = nil
            StageViewport.owners.removeObject(forKey: renderer)
        }
        view.delegate = nil
        view.renderer = nil
    }

    /// Which view each renderer last told to redraw.
    private static let owners = NSMapTable<StageRenderer, StageMetalView>.weakToWeakObjects()

    public final class Coordinator: NSObject, MTKViewDelegate {
        var renderer: StageRenderer?

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            view.needsDisplay = true
        }

        public func draw(in view: MTKView) {
            renderer?.draw(in: view)
        }
    }
}

/// The Metal view itself: it turns events into moves of the renderer's camera.
public final class StageMetalView: MTKView {
    var renderer: StageRenderer?
    var onPick: ((SIMD2<Float>, Float) -> Void)?
    private var pressedAt: CGPoint?
    private var movedFar = false

    public override var acceptsFirstResponder: Bool { true }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func change(_ edit: (inout StageCamera) -> Void) {
        guard let renderer else { return }
        var camera = renderer.camera
        edit(&camera)
        renderer.camera = camera
        needsDisplay = true
    }

    // MARK: Pointer

    public override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        pressedAt = convert(event.locationInWindow, from: nil)
        movedFar = false
    }

    public override func mouseDragged(with event: NSEvent) {
        dragged(event, button: .left)
    }

    public override func mouseUp(with event: NSEvent) {
        defer { pressedAt = nil }
        let here = convert(event.locationInWindow, from: nil)
        guard let pressedAt, !movedFar, StageInput.isClick(from: pressedAt, to: here) else { return }
        if event.clickCount >= 2 {
            change { $0.reframe() }
        } else if let place = StageInput.place(of: here, in: bounds.size) {
            onPick?(place, StageInput.aspect(of: bounds.size))
        }
    }

    public override func rightMouseDown(with event: NSEvent) {
        pressedAt = convert(event.locationInWindow, from: nil)
        movedFar = false
    }

    public override func rightMouseDragged(with event: NSEvent) {
        dragged(event, button: .right)
    }

    public override func otherMouseDown(with event: NSEvent) {
        pressedAt = convert(event.locationInWindow, from: nil)
        movedFar = false
    }

    public override func otherMouseDragged(with event: NSEvent) {
        dragged(event, button: .other)
    }

    private func dragged(_ event: NSEvent, button: StageInput.Button) {
        guard let renderer else { return }
        if let pressedAt, !StageInput.isClick(from: pressedAt, to: convert(event.locationInWindow, from: nil)) {
            movedFar = true
        }
        let drag = StageInput.drag(in: renderer.camera.view, button: button, option: event.modifierFlags.contains(.option))
        let size = bounds.size
        change { StageInput.apply(drag, dx: event.deltaX, dy: event.deltaY, to: &$0, viewSize: size) }
    }

    // MARK: Trackpad and wheel

    public override func scrollWheel(with event: NSEvent) {
        guard let renderer else { return super.scrollWheel(with: event) }
        let flags = event.modifierFlags
        let scroll = StageInput.scroll(in: renderer.camera.view, deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY,
                                       precise: event.hasPreciseScrollingDeltas, shift: flags.contains(.shift),
                                       option: flags.contains(.option), command: flags.contains(.command))
        guard scroll != .nothing else { return }
        let size = bounds.size
        change { StageInput.apply(scroll, to: &$0, viewSize: size) }
    }

    public override func magnify(with event: NSEvent) {
        let factor = StageInput.pinch(event.magnification)
        change { $0.zoom(by: factor) }
    }

    public override func smartMagnify(with event: NSEvent) {
        change { $0.reframe() }
    }
}
