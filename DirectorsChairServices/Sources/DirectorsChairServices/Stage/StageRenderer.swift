import Foundation
import CoreGraphics
import Metal
import MetalKit
import simd

/// Draws a `StageGeometry` with Metal: in the Stage view, and into pictures for the shelf and for agents.
///
/// One renderer holds one model. The view and every picture are drawn by the same code from
/// the same camera values, so what an agent is shown is what the person sees.
public final class StageRenderer {
    public static let colourFormat: MTLPixelFormat = .bgra8Unorm_srgb
    public static let depthFormat: MTLPixelFormat = .depth32Float
    public static let sampleCount = 4

    /// The background of the view, #141414.
    public static let background = StageMath.linear(0x141414)
    /// The background of the small plan in the corner, #101010.
    static let insetBackground = StageMath.linear(0x101010)
    static let accent = StageMath.linear(0x2dd4bf)

    public let device: MTLDevice
    private let kit: Kit
    private var scene: Scene?
    private var edges: (buffer: MTLBuffer, count: Int)?
    private var edgesAsked = false
    private var grid: Grid?

    /// The model being drawn, as it was loaded.
    public private(set) var geometry = StageGeometry()
    /// The box around the model, or a small empty room when there is none.
    public private(set) var bounds = StageCamera.emptySubject

    public var look: StageLook = .clay { didSet { if look != oldValue { changed() } } }
    public var camera = StageCamera.framing(StageCamera.emptySubject) { didSet { if camera != oldValue { changed() } } }
    /// The index of the part drawn as selected.
    public var selectedPart: Int? { didSet { if selectedPart != oldValue { changed() } } }
    /// The floor grid, the shadow on the floor and the selection box.
    public var showsHelpers = true { didSet { if showsHelpers != oldValue { changed() } } }
    /// The small plan in the bottom left corner of the view.
    public var showsPlanInset = true { didSet { if showsPlanInset != oldValue { changed() } } }
    /// Called on the main thread whenever the next frame would differ from the last.
    public var onChange: (() -> Void)?

    /// Nil on a Mac with no Metal device, or when the shaders will not compile.
    public init?(device: MTLDevice? = nil) {
        guard let device = device ?? MTLCreateSystemDefaultDevice(), let kit = Kit.shared(for: device) else { return nil }
        self.device = device
        self.kit = kit
    }

    private func changed() {
        if Thread.isMainThread {
            onChange?()
        } else {
            DispatchQueue.main.async { [weak self] in self?.onChange?() }
        }
    }

    // MARK: The model

    /// Shows this model. `keepingCamera` leaves the view where it is, for a model that was only changed.
    public func load(_ geometry: StageGeometry, keepingCamera: Bool = false) {
        self.geometry = geometry
        bounds = geometry.bounds ?? StageCamera.emptySubject
        scene = Scene(geometry: geometry, device: device)
        edges = nil
        edgesAsked = false
        grid = Grid(bounds: bounds, device: device)
        if selectedPart.map({ $0 >= geometry.parts.count }) ?? false { selectedPart = nil }
        if keepingCamera {
            camera.subject = bounds
        } else {
            camera = StageCamera.framing(bounds, view: camera.view)
        }
        changed()
    }

    /// Works out the Outline look's lines now, on the calling thread. The view does this in the background by itself.
    public func prepareEdges() {
        guard edges == nil else { return }
        edgesAsked = true
        let lines = StageEdges.lines(for: geometry)
        install(lines: lines, for: geometry)
    }

    private func install(lines: [SIMD3<Float>], for source: StageGeometry) {
        guard source == geometry || source.triangles == geometry.triangles else { return }
        guard !lines.isEmpty else {
            edges = nil
            return
        }
        var packed = [Float](repeating: 0, count: lines.count * 3)
        for (index, point) in lines.enumerated() {
            packed[index * 3] = point.x
            packed[index * 3 + 1] = point.y
            packed[index * 3 + 2] = point.z
        }
        guard let buffer = device.makeBuffer(bytes: packed, length: packed.count * MemoryLayout<Float>.stride,
                                             options: .storageModeShared) else { return }
        edges = (buffer, lines.count)
    }

    private func askForEdges() {
        guard edges == nil, !edgesAsked, !geometry.isEmpty else { return }
        edgesAsked = true
        let source = geometry
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let lines = StageEdges.lines(for: source)
            DispatchQueue.main.async {
                guard let self else { return }
                self.install(lines: lines, for: source)
                self.changed()
            }
        }
    }

    // MARK: Drawing

    /// Where the small plan sits in a view of this size, measured from the top left in the same units.
    public static func planInset(in size: CGSize) -> CGRect {
        let width = min(size.width * 0.24, 220)
        let height = width * 3 / 4
        return CGRect(x: 12, y: size.height - 12 - height, width: width, height: height)
    }

    /// The side of one square of the floor grid, in metres: half a metre for a prop or a room, coarser for a street.
    public static func gridSquare(for bounds: StageBounds) -> Float {
        let radius = max(bounds.radius, 0.5)
        return radius < 12 ? 0.5 : radius < 60 ? 1 : radius < 300 ? 5 : 50
    }

    /// Draws one frame into a Metal view.
    public func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let commands = kit.queue.makeCommandBuffer() else { return }
        let size = view.drawableSize
        guard size.width >= 1, size.height >= 1 else { return }
        if look == .outline { askForEdges() }
        pass.colorAttachments[0].clearColor = clear(for: look, inset: false)
        let scale = view.bounds.width > 0 ? size.width / view.bounds.width : 1
        let inset: CGRect? = {
            guard showsPlanInset, camera.view != .plan, !geometry.isEmpty, view.bounds.width >= 420 else { return nil }
            let rect = StageRenderer.planInset(in: view.bounds.size)
            return CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
        }()
        encode(commands: commands, pass: pass, width: Int(size.width), height: Int(size.height), inset: inset)
        commands.present(drawable)
        commands.commit()
    }

    /// Draws the model into a picture of this many pixels. Nil when Metal cannot make the picture.
    public func picture(width: Int, height: Int) -> CGImage? {
        let width = max(16, min(width, 8192)), height = max(16, min(height, 8192))
        if look == .outline { prepareEdges() }
        let colour = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: StageRenderer.colourFormat, width: width,
                                                               height: height, mipmapped: false)
        colour.textureType = .type2DMultisample
        colour.sampleCount = StageRenderer.sampleCount
        colour.usage = .renderTarget
        colour.storageMode = .private
        let resolve = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: StageRenderer.colourFormat, width: width,
                                                                height: height, mipmapped: false)
        resolve.usage = [.renderTarget, .shaderRead]
        resolve.storageMode = .shared
        let depth = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: StageRenderer.depthFormat, width: width,
                                                              height: height, mipmapped: false)
        depth.textureType = .type2DMultisample
        depth.sampleCount = StageRenderer.sampleCount
        depth.usage = .renderTarget
        depth.storageMode = .private
        guard let colourTexture = device.makeTexture(descriptor: colour),
              let resolveTexture = device.makeTexture(descriptor: resolve),
              let depthTexture = device.makeTexture(descriptor: depth),
              let commands = kit.queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = colourTexture
        pass.colorAttachments[0].resolveTexture = resolveTexture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.colorAttachments[0].clearColor = clear(for: look, inset: false)
        pass.depthAttachment.texture = depthTexture
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        encode(commands: commands, pass: pass, width: width, height: height, inset: nil)
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return nil }

        let rowBytes = width * 4
        var pixels = [UInt8](repeating: 0, count: rowBytes * height)
        resolveTexture.getBytes(&pixels, bytesPerRow: rowBytes, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
                       space: space, bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: true,
                       intent: .defaultIntent)
    }

    private func clear(for look: StageLook, inset: Bool) -> MTLClearColor {
        if look == .depth { return MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1) }
        let colour = inset ? StageRenderer.insetBackground : StageRenderer.background
        return MTLClearColor(red: Double(colour.x), green: Double(colour.y), blue: Double(colour.z), alpha: 1)
    }

    private var drawsShadows: Bool { (look == .clay || look == .colour) && scene != nil }

    /// The key light's direction (towards the light) and its picture of the model.
    private var keyLight: (direction: SIMD3<Float>, matrix: simd_float4x4) {
        let direction = simd_normalize(SIMD3<Float>(-3.5, 6, 4.5))
        let radius = max(bounds.radius, 0.05) * 1.05
        let eye = bounds.centre + direction * (radius * 2 + 1)
        let view = StageMath.lookAt(eye: eye, target: bounds.centre, up: SIMD3(0, 1, 0))
        let projection = StageMath.orthographic(left: -radius, right: radius, bottom: -radius, top: radius,
                                                near: 0.05, far: radius * 4 + 2)
        return (direction, projection * view)
    }

    private func frame(for lens: StageCamera.Lens) -> StageShaders.Frame {
        let light = keyLight
        // The depth look runs from the nearest to the farthest corner of the model.
        var near = Float.infinity, far = -Float.infinity
        for corner in 0..<8 {
            let point = SIMD3<Float>(corner & 1 == 0 ? bounds.low.x : bounds.high.x,
                                     corner & 2 == 0 ? bounds.low.y : bounds.high.y,
                                     corner & 4 == 0 ? bounds.low.z : bounds.high.z)
            let distance = simd_dot(point - lens.eye, lens.forward)
            near = min(near, distance)
            far = max(far, distance)
        }
        near = max(near, lens.near)
        if far <= near { far = near + 0.01 }
        let lookValue: Float
        switch look {
        case .clay: lookValue = 0
        case .colour: lookValue = 1
        case .outline: lookValue = 2
        case .depth: lookValue = 3
        }
        return StageShaders.Frame(viewProjection: lens.viewProjection, shadow: light.matrix,
                                  eye: SIMD4(lens.eye.x, lens.eye.y, lens.eye.z, 1),
                                  forward: SIMD4(lens.forward.x, lens.forward.y, lens.forward.z, lens.isFlat ? 1 : 0),
                                  key: SIMD4(light.direction.x, light.direction.y, light.direction.z, drawsShadows ? 1 : 0),
                                  params: SIMD4(lookValue, near, far, 0))
    }

    private func encode(commands: MTLCommandBuffer, pass: MTLRenderPassDescriptor, width: Int, height: Int, inset: CGRect?) {
        if drawsShadows, let scene, let shadowPass = kit.shadowPass(),
           let encoder = commands.makeRenderCommandEncoder(descriptor: shadowPass) {
            var frame = frame(for: camera.lens(aspect: 1))
            encoder.setRenderPipelineState(kit.shadowPipeline)
            encoder.setDepthStencilState(kit.depthWrite)
            encoder.setCullMode(.none)
            encoder.setDepthBias(0.002, slopeScale: 2.5, clamp: 0.02)
            encoder.setVertexBuffer(scene.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&frame, length: MemoryLayout<StageShaders.Frame>.stride, index: 1)
            for piece in scene.pieces {
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: piece.indexCount, indexType: .uint32,
                                              indexBuffer: scene.indices, indexBufferOffset: piece.indexOffset * 4,
                                              instanceCount: 1, baseVertex: piece.baseVertex, baseInstance: 0)
            }
            encoder.endEncoding()
        }

        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let whole = MTLViewport(originX: 0, originY: 0, width: Double(width), height: Double(height), znear: 0, zfar: 1)
        encoder.setViewport(whole)
        encoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: width, height: height))
        drawScene(encoder, lens: camera.lens(aspect: Float(width) / Float(max(height, 1))), helpers: showsHelpers)

        if let inset {
            let x = max(0, Int(inset.minX)), y = max(0, Int(inset.minY))
            let w = min(Int(inset.width), width - x), h = min(Int(inset.height), height - y)
            if w > 8, h > 8 {
                encoder.setViewport(MTLViewport(originX: Double(x), originY: Double(y), width: Double(w), height: Double(h),
                                                znear: 0, zfar: 1))
                encoder.setScissorRect(MTLScissorRect(x: x, y: y, width: w, height: h))
                var fill = StageShaders.Draw(colour: look == .depth ? SIMD4(0, 0, 0, 1) : StageRenderer.insetBackground,
                                             surface: .zero)
                encoder.setRenderPipelineState(kit.fillPipeline)
                encoder.setDepthStencilState(kit.depthAlways)
                encoder.setFragmentBytes(&fill, length: MemoryLayout<StageShaders.Draw>.stride, index: 2)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                var plan = StageCamera.framing(bounds, view: .plan)
                plan.zoom = 1.12
                drawScene(encoder, lens: plan.lens(aspect: Float(w) / Float(h)), helpers: showsHelpers)
            }
        }
        encoder.endEncoding()
    }

    private func drawScene(_ encoder: MTLRenderCommandEncoder, lens: StageCamera.Lens, helpers: Bool) {
        var frame = frame(for: lens)
        let frameLength = MemoryLayout<StageShaders.Frame>.stride
        let drawLength = MemoryLayout<StageShaders.Draw>.stride
        encoder.setVertexBytes(&frame, length: frameLength, index: 1)
        encoder.setFragmentBytes(&frame, length: frameLength, index: 1)
        encoder.setFragmentTexture(kit.shadowMap, index: 1)
        encoder.setFragmentSamplerState(kit.pictureSampler, index: 0)
        encoder.setFragmentSamplerState(kit.shadowSampler, index: 1)
        encoder.setCullMode(.none)
        encoder.setFrontFacing(.counterClockwise)

        if let scene {
            encoder.setVertexBuffer(scene.vertices, offset: 0, index: 0)
            // In the Outline look the shapes step back a little so that their own lines win.
            encoder.setDepthBias(look == .outline ? 2 : 0, slopeScale: look == .outline ? 2 : 0, clamp: 0)
            let seeThrough = look == .colour
            for blended in [false, true] {
                if blended && !seeThrough { break }
                encoder.setRenderPipelineState(blended ? kit.blendedMeshPipeline : kit.meshPipeline)
                encoder.setDepthStencilState(blended ? kit.depthTest : kit.depthWrite)
                for piece in scene.pieces where (seeThrough && piece.isSeeThrough) == blended {
                    let material = piece.material.flatMap { scene.materials.indices.contains($0) ? scene.materials[$0] : nil }
                    var draw = StageShaders.Draw(
                        colour: material?.colour ?? SIMD4(0.8, 0.8, 0.8, 1),
                        surface: SIMD4(material?.roughness ?? 0.8, material?.metallic ?? 0,
                                       material?.picture == nil ? 0 : 1, piece.part == selectedPart && helpers ? 1 : 0))
                    encoder.setFragmentBytes(&draw, length: drawLength, index: 2)
                    encoder.setFragmentTexture(material?.picture ?? kit.white, index: 0)
                    encoder.drawIndexedPrimitives(type: .triangle, indexCount: piece.indexCount, indexType: .uint32,
                                                  indexBuffer: scene.indices, indexBufferOffset: piece.indexOffset * 4,
                                                  instanceCount: 1, baseVertex: piece.baseVertex, baseInstance: 0)
                }
            }
            encoder.setDepthBias(0, slopeScale: 0, clamp: 0)
        }

        let lit = look == .clay || look == .colour
        if helpers, lit, let grid, scene != nil, lens.eye.y > grid.floor + 0.01 {
            var draw = StageShaders.Draw(colour: SIMD4(bounds.centre.x, 0, bounds.centre.z, grid.reach), surface: .zero)
            encoder.setRenderPipelineState(kit.groundPipeline)
            encoder.setDepthStencilState(kit.depthTest)
            encoder.setVertexBuffer(grid.ground, offset: 0, index: 0)
            encoder.setFragmentBytes(&draw, length: drawLength, index: 2)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        }

        encoder.setRenderPipelineState(kit.linePipeline)
        encoder.setDepthStencilState(kit.depthTest)
        if helpers, look != .depth, let grid {
            encoder.setVertexBuffer(grid.lines, offset: 0, index: 0)
            var minor = StageShaders.Draw(colour: StageMath.linear(0x262626), surface: .zero)
            encoder.setFragmentBytes(&minor, length: drawLength, index: 2)
            encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: grid.minorCount)
            var major = StageShaders.Draw(colour: StageMath.linear(0x3a3a3a), surface: .zero)
            encoder.setFragmentBytes(&major, length: drawLength, index: 2)
            encoder.drawPrimitives(type: .line, vertexStart: grid.minorCount, vertexCount: grid.majorCount)
        }
        if look == .outline, let edges {
            var draw = StageShaders.Draw(colour: StageMath.linear(0xd8dde3), surface: .zero)
            encoder.setVertexBuffer(edges.buffer, offset: 0, index: 0)
            encoder.setFragmentBytes(&draw, length: drawLength, index: 2)
            encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: edges.count)
        }
        if helpers, let selectedPart, geometry.parts.indices.contains(selectedPart),
           let box = geometry.parts[selectedPart].bounds, let buffer = boxLines(box) {
            var draw = StageShaders.Draw(colour: look == .depth ? SIMD4(1, 1, 1, 1) : StageRenderer.accent, surface: .zero)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.setFragmentBytes(&draw, length: drawLength, index: 2)
            encoder.setDepthStencilState(kit.depthNone)
            encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: 24)
        }
    }

    private func boxLines(_ box: StageBounds) -> MTLBuffer? {
        let grow = max(box.radius * 0.015, 0.003)
        let low = box.low - SIMD3(repeating: grow), high = box.high + SIMD3(repeating: grow)
        func corner(_ index: Int) -> SIMD3<Float> {
            SIMD3(index & 1 == 0 ? low.x : high.x, index & 2 == 0 ? low.y : high.y, index & 4 == 0 ? low.z : high.z)
        }
        let pairs = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]
        var packed: [Float] = []
        packed.reserveCapacity(72)
        for (a, b) in pairs {
            for point in [corner(a), corner(b)] {
                packed.append(contentsOf: [point.x, point.y, point.z])
            }
        }
        return device.makeBuffer(bytes: packed, length: packed.count * MemoryLayout<Float>.stride, options: .storageModeShared)
    }
}

// MARK: - What the GPU holds for one model

private struct Scene {
    struct Piece {
        var indexOffset: Int
        var indexCount: Int
        var baseVertex: Int
        var material: Int?
        var part: Int
        var isSeeThrough: Bool
    }

    struct Material {
        var colour: SIMD4<Float>
        var roughness: Float
        var metallic: Float
        var picture: MTLTexture?
    }

    let vertices: MTLBuffer
    let indices: MTLBuffer
    let pieces: [Piece]
    let materials: [Material]

    init?(geometry: StageGeometry, device: MTLDevice) {
        var vertexCount = 0, indexCount = 0
        for part in geometry.parts {
            for piece in part.pieces {
                vertexCount += piece.positions.count
                indexCount += piece.indices.count
            }
        }
        guard vertexCount > 0, indexCount > 0,
              let vertices = device.makeBuffer(length: vertexCount * 32, options: .storageModeShared),
              let indices = device.makeBuffer(length: indexCount * 4, options: .storageModeShared) else { return nil }
        let floats = vertices.contents().bindMemory(to: Float.self, capacity: vertexCount * 8)
        let numbers = indices.contents().bindMemory(to: UInt32.self, capacity: indexCount)
        var pieces: [Piece] = []
        var vertexAt = 0, indexAt = 0
        for (partIndex, part) in geometry.parts.enumerated() {
            for piece in part.pieces where !piece.indices.isEmpty && !piece.positions.isEmpty {
                let count = piece.positions.count
                let hasNormals = piece.normals.count == count
                let hasUVs = piece.uvs.count == count
                for index in 0..<count {
                    let at = (vertexAt + index) * 8
                    let position = piece.positions[index]
                    let normal = hasNormals ? piece.normals[index] : SIMD3<Float>(0, 1, 0)
                    floats[at] = position.x
                    floats[at + 1] = position.y
                    floats[at + 2] = position.z
                    floats[at + 3] = normal.x
                    floats[at + 4] = normal.y
                    floats[at + 5] = normal.z
                    floats[at + 6] = hasUVs ? piece.uvs[index].x : 0
                    floats[at + 7] = hasUVs ? piece.uvs[index].y : 0
                }
                // A number that points past the piece's own points would read another piece's.
                let limit = UInt32(count)
                for (offset, value) in piece.indices.enumerated() {
                    numbers[indexAt + offset] = value < limit ? value : 0
                }
                let usable = piece.indices.count - piece.indices.count % 3
                let alpha = piece.material.flatMap { geometry.materials.indices.contains($0) ? geometry.materials[$0].colour.w : nil } ?? 1
                pieces.append(Piece(indexOffset: indexAt, indexCount: usable, baseVertex: vertexAt,
                                    material: piece.material, part: partIndex, isSeeThrough: alpha < 0.98))
                vertexAt += count
                indexAt += piece.indices.count
            }
        }
        guard !pieces.isEmpty else { return nil }
        self.vertices = vertices
        self.indices = indices
        self.pieces = pieces
        let loader = MTKTextureLoader(device: device)
        self.materials = geometry.materials.map { material in
            var picture: MTLTexture?
            if let data = material.picture {
                picture = try? loader.newTexture(data: data, options: [
                    .SRGB: true,
                    .generateMipmaps: true,
                    .origin: MTKTextureLoader.Origin.topLeft,
                    .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue)
                ])
            }
            return Material(colour: material.colour, roughness: material.roughness, metallic: material.metallic, picture: picture)
        }
    }
}

/// The floor grid and the square the model's shadow falls on.
private struct Grid {
    let lines: MTLBuffer
    let minorCount: Int
    let majorCount: Int
    let ground: MTLBuffer
    /// The height of the floor, which is always 0: a model that floats or sinks is seen to.
    let floor: Float = 0
    /// How far from the model's middle the shadow on the floor reaches.
    let reach: Float

    init?(bounds: StageBounds, device: MTLDevice) {
        let radius = max(bounds.radius, 0.5)
        let cell = StageRenderer.gridSquare(for: bounds)
        let cells = min(Int((radius * 1.6 / cell).rounded(.up)) + 2, 200)
        let centreX = (bounds.centre.x / cell).rounded() * cell
        let centreZ = (bounds.centre.z / cell).rounded() * cell
        let extent = Float(cells) * cell
        let y: Float = -0.002
        var minor: [Float] = [], major: [Float] = []
        for step in -cells...cells {
            let offset = Float(step) * cell
            let x = centreX + offset, z = centreZ + offset
            // Every other line is a whole number of the larger square.
            let isMajorX = abs((x / (cell * 2)).rounded() * cell * 2 - x) < cell * 0.01
            let isMajorZ = abs((z / (cell * 2)).rounded() * cell * 2 - z) < cell * 0.01
            let alongZ: [Float] = [x, y, centreZ - extent, x, y, centreZ + extent]
            let alongX: [Float] = [centreX - extent, y, z, centreX + extent, y, z]
            if isMajorX { major.append(contentsOf: alongZ) } else { minor.append(contentsOf: alongZ) }
            if isMajorZ { major.append(contentsOf: alongX) } else { minor.append(contentsOf: alongX) }
        }
        let packed = minor + major
        reach = radius * 3.2
        let r = reach
        let cx = bounds.centre.x, cz = bounds.centre.z, gy: Float = 0.001
        let quad: [Float] = [cx - r, gy, cz - r, cx + r, gy, cz - r, cx + r, gy, cz + r,
                             cx - r, gy, cz - r, cx + r, gy, cz + r, cx - r, gy, cz + r]
        guard let lines = device.makeBuffer(bytes: packed, length: packed.count * 4, options: .storageModeShared),
              let ground = device.makeBuffer(bytes: quad, length: quad.count * 4, options: .storageModeShared) else { return nil }
        self.lines = lines
        self.ground = ground
        minorCount = minor.count / 3
        majorCount = major.count / 3
    }
}

// MARK: - What is made once for a Metal device

private final class Kit {
    let queue: MTLCommandQueue
    let meshPipeline: MTLRenderPipelineState
    let blendedMeshPipeline: MTLRenderPipelineState
    let linePipeline: MTLRenderPipelineState
    let groundPipeline: MTLRenderPipelineState
    let fillPipeline: MTLRenderPipelineState
    let shadowPipeline: MTLRenderPipelineState
    let depthWrite: MTLDepthStencilState
    let depthTest: MTLDepthStencilState
    let depthAlways: MTLDepthStencilState
    let depthNone: MTLDepthStencilState
    let pictureSampler: MTLSamplerState
    let shadowSampler: MTLSamplerState
    let white: MTLTexture
    let shadowMap: MTLTexture

    private static var made: [ObjectIdentifier: Kit] = [:]
    private static let lock = NSLock()

    static func shared(for device: MTLDevice) -> Kit? {
        lock.lock()
        defer { lock.unlock() }
        let key = ObjectIdentifier(device)
        if let kit = made[key] { return kit }
        guard let kit = try? Kit(device: device) else { return nil }
        made[key] = kit
        return kit
    }

    struct Failure: Error {}

    func shadowPass() -> MTLRenderPassDescriptor? {
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = shadowMap
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .store
        pass.depthAttachment.clearDepth = 1
        return pass
    }

    private init(device: MTLDevice) throws {
        guard let queue = device.makeCommandQueue() else { throw Failure() }
        self.queue = queue
        let library = try device.makeLibrary(source: StageShaders.source, options: nil)

        let mesh = MTLVertexDescriptor()
        mesh.attributes[0].format = .float3
        mesh.attributes[0].offset = 0
        mesh.attributes[0].bufferIndex = 0
        mesh.attributes[1].format = .float3
        mesh.attributes[1].offset = 12
        mesh.attributes[1].bufferIndex = 0
        mesh.attributes[2].format = .float2
        mesh.attributes[2].offset = 24
        mesh.attributes[2].bufferIndex = 0
        mesh.layouts[0].stride = 32

        func pipeline(vertex: String, fragment: String?, layout: MTLVertexDescriptor?, blended: Bool,
                      colour: Bool = true, samples: Int = StageRenderer.sampleCount) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = fragment.flatMap { library.makeFunction(name: $0) }
            guard descriptor.vertexFunction != nil, fragment == nil || descriptor.fragmentFunction != nil else { throw Failure() }
            descriptor.vertexDescriptor = layout
            descriptor.rasterSampleCount = samples
            descriptor.depthAttachmentPixelFormat = StageRenderer.depthFormat
            if colour {
                let attachment = descriptor.colorAttachments[0]!
                attachment.pixelFormat = StageRenderer.colourFormat
                if blended {
                    attachment.isBlendingEnabled = true
                    attachment.rgbBlendOperation = .add
                    attachment.sourceRGBBlendFactor = .sourceAlpha
                    attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
                    // The picture itself stays solid.
                    attachment.alphaBlendOperation = .add
                    attachment.sourceAlphaBlendFactor = .zero
                    attachment.destinationAlphaBlendFactor = .one
                }
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        meshPipeline = try pipeline(vertex: "stage_mesh_vertex", fragment: "stage_mesh_fragment", layout: mesh, blended: false)
        blendedMeshPipeline = try pipeline(vertex: "stage_mesh_vertex", fragment: "stage_mesh_fragment", layout: mesh, blended: true)
        linePipeline = try pipeline(vertex: "stage_plain_vertex", fragment: "stage_line_fragment", layout: nil, blended: false)
        groundPipeline = try pipeline(vertex: "stage_plain_vertex", fragment: "stage_ground_fragment", layout: nil, blended: true)
        fillPipeline = try pipeline(vertex: "stage_fill_vertex", fragment: "stage_fill_fragment", layout: nil, blended: false)
        shadowPipeline = try pipeline(vertex: "stage_shadow_vertex", fragment: nil, layout: mesh, blended: false,
                                      colour: false, samples: 1)

        func depth(_ compare: MTLCompareFunction, write: Bool) throws -> MTLDepthStencilState {
            let descriptor = MTLDepthStencilDescriptor()
            descriptor.depthCompareFunction = compare
            descriptor.isDepthWriteEnabled = write
            guard let state = device.makeDepthStencilState(descriptor: descriptor) else { throw Failure() }
            return state
        }
        depthWrite = try depth(.less, write: true)
        depthTest = try depth(.lessEqual, write: false)
        depthAlways = try depth(.always, write: true)
        depthNone = try depth(.always, write: false)

        let picture = MTLSamplerDescriptor()
        picture.minFilter = .linear
        picture.magFilter = .linear
        picture.mipFilter = .linear
        picture.sAddressMode = .repeat
        picture.tAddressMode = .repeat
        picture.maxAnisotropy = 4
        let shadow = MTLSamplerDescriptor()
        shadow.minFilter = .linear
        shadow.magFilter = .linear
        shadow.compareFunction = .lessEqual
        shadow.sAddressMode = .clampToEdge
        shadow.tAddressMode = .clampToEdge
        guard let pictureSampler = device.makeSamplerState(descriptor: picture),
              let shadowSampler = device.makeSamplerState(descriptor: shadow) else { throw Failure() }
        self.pictureSampler = pictureSampler
        self.shadowSampler = shadowSampler

        let whiteDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        whiteDescriptor.usage = .shaderRead
        let mapDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 2048, height: 2048,
                                                                     mipmapped: false)
        mapDescriptor.usage = [.renderTarget, .shaderRead]
        mapDescriptor.storageMode = .private
        guard let white = device.makeTexture(descriptor: whiteDescriptor),
              let shadowMap = device.makeTexture(descriptor: mapDescriptor) else { throw Failure() }
        var pixel: [UInt8] = [255, 255, 255, 255]
        white.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &pixel, bytesPerRow: 4)
        self.white = white
        self.shadowMap = shadowMap
    }
}
