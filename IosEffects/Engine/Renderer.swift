import Metal
import simd

/// Renders compositions with Metal, bottom layer to top.
@MainActor
final class Renderer {
    static let workingFormat = MTLPixelFormat.rgba16Float
    static let outputFormat = MTLPixelFormat.bgra8Unorm
    /// Precomps nested deeper than this are skipped, which also stops a comp that contains itself.
    static let maxNesting = 16
    private static let motionBlurSamples = 16
    /// Fraction of a frame the shutter stays open: 180 degrees.
    private static let shutter = 0.5

    let device: MTLDevice
    let queue: MTLCommandQueue
    let pool: TexturePool
    private let rasterizer: SourceRasterizer
    let glyphs: GlyphCache
    let maskRasterizer: MaskRasterizer
    let footage: FootageStore
    let glyphPipeline: MTLRenderPipelineState
    let quadPipeline: MTLRenderPipelineState
    let adjustmentPipeline: MTLRenderPipelineState
    private let library: MTLLibrary
    /// Built the first time an effect needs them. `nil` records a shader that failed to load.
    private var effectPipelines: [String: MTLRenderPipelineState?] = [:]
    let accumulatePipeline: MTLRenderPipelineState
    private let blendPipeline: MTLRenderPipelineState
    private let resolvePipeline: MTLRenderPipelineState

    /// `nil` when the device has no usable GPU.
    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { return nil }

        func pipeline(_ vertex: String, _ fragment: String, format: MTLPixelFormat,
                      blending: MTLBlendFactor?) -> MTLRenderPipelineState? {
            Self.makePipeline(library, vertex, fragment, format: format, blending: blending)
        }

        guard let quad = pipeline("quadVertex", "quadFragment", format: Self.workingFormat,
                                  blending: .oneMinusSourceAlpha),
              let glyph = pipeline("glyphVertex", "glyphFragment", format: Self.workingFormat,
                                   blending: .oneMinusSourceAlpha),
              let accumulate = pipeline("quadVertex", "quadFragment", format: Self.workingFormat, blending: .one),
              let blend = pipeline("screenVertex", "blendFragment", format: Self.workingFormat, blending: nil),
              let adjustment = pipeline("screenVertex", "adjustmentFragment", format: Self.workingFormat,
                                        blending: nil),
              let resolve = pipeline("screenVertex", "resolveFragment", format: Self.outputFormat, blending: nil)
        else { return nil }

        self.device = device
        self.queue = queue
        pool = TexturePool(device: device)
        rasterizer = SourceRasterizer(device: device, queue: queue)
        glyphs = GlyphCache(rasterizer: rasterizer)
        maskRasterizer = MaskRasterizer(device: device)
        footage = FootageStore(device: device, queue: queue)
        glyphPipeline = glyph
        self.library = library
        quadPipeline = quad
        adjustmentPipeline = adjustment
        accumulatePipeline = accumulate
        blendPipeline = blend
        resolvePipeline = resolve
    }

    private static func makePipeline(_ library: MTLLibrary, _ vertex: String, _ fragment: String,
                                     format: MTLPixelFormat, blending: MTLBlendFactor?) -> MTLRenderPipelineState? {
        guard let vertexFunction = library.makeFunction(name: vertex),
              let fragmentFunction = library.makeFunction(name: fragment) else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = format
        if let destination = blending {
            attachment.isBlendingEnabled = true
            attachment.sourceRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationRGBBlendFactor = destination
            attachment.destinationAlphaBlendFactor = destination
        }
        return try? library.device.makeRenderPipelineState(descriptor: descriptor)
    }

    func effectPipeline(_ shader: String) -> MTLRenderPipelineState? {
        if let known = effectPipelines[shader] { return known }
        let pipeline = Self.makePipeline(library, "screenVertex", shader, format: Self.workingFormat, blending: nil)
        assert(pipeline != nil, "Missing shader \(shader)")
        effectPipelines[shader] = .some(pipeline)
        return pipeline
    }

    /// Encodes one finished frame. The caller commits the buffer and owns the texture.
    func renderFrame(of compositionID: UUID, in project: Project, at time: Double, scale: Double,
                     showsBackground: Bool, using buffer: MTLCommandBuffer) -> MTLTexture? {
        guard let composition = project.composition(compositionID),
              let frame = renderStack(in: RenderScope(project: project, composition: composition, time: time,
                                                      scale: scale, nesting: 0, buffer: buffer))
        else { return nil }
        defer { pool.give(frame) }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.outputFormat, width: frame.width, height: frame.height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let output = device.makeTexture(descriptor: descriptor) else { return nil }
        let color = composition.settings.background
        let background = showsBackground
            ? SIMD4(Float(color.r), Float(color.g), Float(color.b), 1) : SIMD4<Float>.zero
        resolve(frame, to: output, background: background, using: buffer)
        return output
    }

    /// Stretches `source` across `target`.
    func resolve(_ source: MTLTexture, to target: MTLTexture, background: SIMD4<Float> = .zero,
                 using buffer: MTLCommandBuffer) {
        guard let encoder = makeEncoder(target, load: .dontCare, using: buffer) else { return }
        var background = background
        encoder.setRenderPipelineState(resolvePipeline)
        encoder.setFragmentBytes(&background, length: MemoryLayout.size(ofValue: background), index: 0)
        encoder.setFragmentTexture(source, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    // MARK: Layer tree

    /// One composition being drawn at one moment.
    struct RenderScope {
        var project: Project
        var composition: Composition
        var time: Double
        var scale: Double
        var nesting: Int
        var buffer: MTLCommandBuffer

        var geometry: LayerGeometry { LayerGeometry(composition: composition, time: time) }

        /// The same composition at another time. Counts as nested so that chains of time effects end.
        func moved(by seconds: Double) -> RenderScope {
            var copy = self
            copy.time += seconds
            copy.nesting += 1
            return copy
        }
    }

    struct DrawItem {
        var layer: Layer
        /// The layer's own box.
        var layerSize: SIMD2<Double>
        /// Size of the picture. Text and effects can reach past the layer's box.
        var size: SIMD2<Double>
        /// Layer position of the picture's top left corner.
        var origin = SIMD2<Double>.zero
        var color: RGBA?
        var texture: MTLTexture?
        /// Set for animated text, which is drawn one character at a time instead of from a picture.
        var characters: TextLayout?
        /// Scales animated text that stands in for another layer's picture.
        var stretch = SIMD2<Double>(repeating: 1)
        /// Pooled textures go back after compositing.
        var isPooled = false
    }

    /// Draws a composition's layers, or only those below `limit`.
    func renderStack(in scope: RenderScope, below limit: UUID? = nil) -> MTLTexture? {
        guard scope.nesting < Self.maxNesting else { return nil }
        let settings = scope.composition.settings
        let width = max(Int((Double(settings.width) * scope.scale).rounded()), 1)
        let height = max(Int((Double(settings.height) * scope.scale).rounded()), 1)
        let geometry = scope.geometry
        let buffer = scope.buffer

        // Sources need render passes of their own, so prepare every one before compositing.
        let items = drawOrder(of: scope.composition, geometry: geometry, below: limit).compactMap {
            makeItem(for: $0, in: scope)
        }
        guard var canvas = pool.take(width: width, height: height),
              var encoder = makeEncoder(canvas, load: .clear, using: buffer) else { return nil }

        for item in items {
            defer { if item.isPooled, let texture = item.texture { pool.give(texture) } }
            let layer = item.layer
            let isAdjustment = layer.content == .adjustment
            let isFaded = item.characters != nil && geometry.value(layer.transform.opacity, of: layer) < 100
            if layer.blendMode == .normal && !layer.hasMotionBlur && !isAdjustment && !isFaded
                && layer.matte == nil {
                encoder.setRenderPipelineState(quadPipeline)
                draw(item, geometry: geometry, weight: 1, scale: scope.scale, with: encoder)
                continue
            }

            // Everything else is drawn alone first, then combined with what's below it.
            encoder.endEncoding()
            if isAdjustment {
                if let adjusted = applyAdjustment(item, to: canvas, in: scope) {
                    pool.give(canvas)
                    canvas = adjusted
                }
            } else if var isolated = pool.take(width: width, height: height),
                      let blended = pool.take(width: width, height: height) {
                drawIsolated(item, on: isolated, in: scope)
                isolated = applyMatte(of: layer, to: isolated, in: scope)
                blend(isolated, over: canvas, mode: layer.blendMode, to: blended, using: buffer)
                pool.give(isolated)
                pool.give(canvas)
                canvas = blended
            }
            guard let next = makeEncoder(canvas, load: .load, using: buffer) else { return canvas }
            encoder = next
        }
        encoder.endEncoding()
        return canvas
    }

    /// Bottom to top. Runs of neighboring 3D layers are sorted far to near.
    private func drawOrder(of composition: Composition, geometry: LayerGeometry, below limit: UUID?) -> [Layer] {
        let hasSolo = composition.layers.contains { $0.isSolo }
        let first = composition.layers.firstIndex { $0.id == limit }.map { $0 + 1 } ?? 0
        let visible = composition.layers[first...].reversed().filter {
            ($0.content.isDrawable || ($0.content == .adjustment && $0.hasActiveEffects))
                && $0.isVisible && $0.isActive(at: geometry.time) && (!hasSolo || $0.isSolo)
        }
        var result: [Layer] = []
        var run: [(offset: Int, depth: Double, layer: Layer)] = []
        func flush() {
            run.sort { $0.depth == $1.depth ? $0.offset < $1.offset : $0.depth > $1.depth }
            result += run.map(\.layer)
            run.removeAll()
        }
        for (offset, layer) in visible.enumerated() {
            if layer.transform.is3D && layer.content != .adjustment {
                run.append((offset, geometry.depth(of: layer), layer))
            } else {
                flush()
                result.append(layer)
            }
        }
        flush()
        return result
    }

    /// The layer's picture with its masks and effects.
    func makeItem(for layer: Layer, in scope: RenderScope) -> DrawItem? {
        guard let source = makeSource(for: layer, in: scope) else { return nil }
        let isChanged = (layer.hasActiveEffects || layer.hasActiveMasks) && layer.content != .adjustment
        return isChanged ? applyEffects(to: source, in: scope) : source
    }

    /// The layer's own picture, before effects.
    func makeSource(for layer: Layer, in scope: RenderScope) -> DrawItem? {
        guard let size = scope.project.size(of: layer, in: scope.composition) else { return nil }
        let layerSize = SIMD2(Double(size.width), Double(size.height))
        var item = DrawItem(layer: layer, layerSize: layerSize, size: layerSize)
        switch layer.content {
        case .adjustment, .null, .camera:
            break
        case .solid(let color, _, _):
            item.color = color
        case .precomp(let id):
            guard let nested = scope.project.composition(id) else { return nil }
            var inner = scope
            inner.composition = nested
            inner.nesting += 1
            inner.time = layer.layerTime(at: scope.time)
            if let remap = layer.timeRemap {
                inner.time = scope.geometry.value(remap, of: layer)
                    .clamped(to: 0...max(nested.settings.duration - 1 / nested.settings.frameRate, 0))
            }
            guard let texture = renderStack(in: inner) else { return nil }
            item.texture = texture
            item.isPooled = true
        case .footage(let content):
            guard let texture = footage.texture(
                for: content, at: layer.sourceTime(at: scope.time, geometry: scope.geometry), layerID: layer.id,
                scale: scope.scale) else { return nil }
            item.texture = texture
        case .text(let text) where layer.textAnimation.isActive:
            item.characters = TextLayout.layout(for: text)
        case .shape where layer.shapes != nil:
            guard let drawing = scope.geometry.drawing(of: layer),
                  let picture = rasterizer.picture(for: drawing, size: layerSize, resolution: resolution(for: layer, in: scope))
            else { return nil }
            item.texture = picture.texture
            item.size = SIMD2(picture.frame.width, picture.frame.height)
            item.origin = SIMD2(picture.frame.minX, picture.frame.minY)
        default:
            guard let picture = rasterizer.picture(for: layer.content) else { return nil }
            item.texture = picture.texture
            item.size = SIMD2(picture.frame.width, picture.frame.height)
            item.origin = SIMD2(picture.frame.minX, picture.frame.minY)
        }
        return item
    }

    /// Texture pixels per layer pixel that keep a shape sharp at its current size. Rounded up to a power of two,
    /// so a layer that grows doesn't need a new picture every frame.
    private func resolution(for layer: Layer, in scope: RenderScope) -> Double {
        let screen = scope.geometry.screenMatrix(for: layer)
        let perspective = max(abs(screen[3].w), 1e-6)
        let largest = max(length(SIMD2(screen[0].x, screen[0].y)), length(SIMD2(screen[1].x, screen[1].y)))
        // Effects work at the frame's own resolution, however small the layer is shown.
        let needed = max(largest / perspective, layer.hasActiveEffects ? 1 : 0) * scope.scale
        return pow(2, log2(needed.clamped(to: 0.125...8)).rounded(.up))
    }

    func drawIsolated(_ item: DrawItem, on target: MTLTexture, in scope: RenderScope) {
        let samples = item.layer.hasMotionBlur ? Self.motionBlurSamples : 1
        let times = (0..<samples).map { index -> Double in
            // Spread across the open shutter, centered on the frame.
            let offset = samples > 1 ? (Double(index) + 0.5) / Double(samples) - 0.5 : 0
            return scope.time + offset * Self.shutter / scope.composition.settings.frameRate
        }
        if item.characters != nil { return drawIsolatedCharacters(item, on: target, times: times, in: scope) }
        guard let encoder = makeEncoder(target, load: .clear, using: scope.buffer) else { return }
        encoder.setRenderPipelineState(samples > 1 ? accumulatePipeline : quadPipeline)
        for time in times {
            draw(item, geometry: LayerGeometry(composition: scope.composition, time: time),
                 weight: 1 / Double(samples), scale: scope.scale, with: encoder)
        }
        encoder.endEncoding()
    }

    /// Mirrors `QuadUniforms` in `Shaders.metal`.
    private struct QuadUniforms {
        var matrix: float4x4
        var color: SIMD4<Float>
        var size: SIMD2<Float>
        var padding: SIMD2<Float>
        var origin: SIMD2<Float>
        var opacity: Float
        var isTextured: UInt32
    }

    private func draw(_ item: DrawItem, geometry: LayerGeometry, weight: Double, scale: Double,
                      with encoder: MTLRenderCommandEncoder) {
        let layer = item.layer
        let screen = geometry.screenMatrix(for: layer)
        if item.characters != nil {
            drawCharacters(of: item, geometry: geometry, matrix: Self.toClip(geometry.size) * screen, with: encoder)
            return
        }
        // Two output pixels, measured in layer pixels.
        func padding(_ column: SIMD4<Double>) -> Double {
            let perspective = max(abs(screen[3].w), 1e-6)
            let magnification = length(SIMD2(column.x, column.y)) / perspective * scale
            return min(2 / max(magnification, 1e-4), 10_000)
        }
        let opacity = geometry.value(layer.transform.opacity, of: layer) / 100
        drawQuad(item, matrix: Self.toClip(geometry.size) * screen, padding: SIMD2(padding(screen[0]), padding(screen[1])),
                 opacity: opacity.clamped(to: 0...1) * weight, with: encoder)
    }

    /// Pixels with the origin at the top left to Metal's clip space.
    static func toClip(_ size: SIMD2<Double>) -> double4x4 {
        double4x4(rows: [
            SIMD4(2 / size.x, 0, 0, -1),
            SIMD4(0, -2 / size.y, 0, 1),
            SIMD4(0, 0, 1, 0),
            SIMD4(0, 0, 0, 1)
        ])
    }

    func drawQuad(_ item: DrawItem, matrix: double4x4, padding: SIMD2<Double>, opacity: Double,
                  with encoder: MTLRenderCommandEncoder) {
        let color = item.color ?? .white
        var uniforms = QuadUniforms(
            matrix: float4x4(SIMD4<Float>(matrix[0]), SIMD4<Float>(matrix[1]),
                             SIMD4<Float>(matrix[2]), SIMD4<Float>(matrix[3])),
            color: SIMD4(Float(color.r), Float(color.g), Float(color.b), Float(color.a)),
            size: SIMD2<Float>(item.size), padding: SIMD2<Float>(padding), origin: SIMD2<Float>(item.origin),
            opacity: Float(opacity), isTextured: item.texture == nil ? 0 : 1)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<QuadUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<QuadUniforms>.stride, index: 0)
        // Solids don't sample a texture, but the shader still needs one bound.
        encoder.setFragmentTexture(item.texture ?? placeholder, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    /// A full-frame pass with no parameters.
    func drawScreen(_ pipeline: MTLRenderPipelineState, _ textures: [MTLTexture], to target: MTLTexture,
                    using buffer: MTLCommandBuffer) {
        guard let encoder = makeEncoder(target, load: .dontCare, using: buffer) else { return }
        encoder.setRenderPipelineState(pipeline)
        for (index, texture) in textures.enumerated() { encoder.setFragmentTexture(texture, index: index) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private lazy var placeholder: MTLTexture? = device.makeTexture(descriptor: .texture2DDescriptor(
        pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false))

    func blend(_ source: MTLTexture, over backdrop: MTLTexture, mode: BlendMode, to target: MTLTexture,
                       using buffer: MTLCommandBuffer) {
        guard let encoder = makeEncoder(target, load: .dontCare, using: buffer) else { return }
        var mode = mode.shaderIndex
        encoder.setRenderPipelineState(blendPipeline)
        encoder.setFragmentBytes(&mode, length: MemoryLayout.size(ofValue: mode), index: 0)
        encoder.setFragmentTexture(backdrop, index: 0)
        encoder.setFragmentTexture(source, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    func makeEncoder(_ target: MTLTexture, load: MTLLoadAction,
                             using buffer: MTLCommandBuffer) -> MTLRenderCommandEncoder? {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = load
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return buffer.makeRenderCommandEncoder(descriptor: pass)
    }
}
