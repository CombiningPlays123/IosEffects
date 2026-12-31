import Metal
import simd

/// Renders compositions with Metal, bottom layer to top.
@MainActor
final class Renderer {
    static let workingFormat = MTLPixelFormat.rgba16Float
    static let outputFormat = MTLPixelFormat.bgra8Unorm
    /// Precomps nested deeper than this are skipped, which also stops a comp that contains itself.
    private static let maxNesting = 16
    private static let motionBlurSamples = 16
    /// Fraction of a frame the shutter stays open: 180 degrees.
    private static let shutter = 0.5

    let device: MTLDevice
    let queue: MTLCommandQueue
    private let pool: TexturePool
    private let rasterizer: SourceRasterizer
    private let quadPipeline: MTLRenderPipelineState
    private let accumulatePipeline: MTLRenderPipelineState
    private let blendPipeline: MTLRenderPipelineState
    private let resolvePipeline: MTLRenderPipelineState

    /// `nil` when the device has no usable GPU.
    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { return nil }

        func pipeline(_ vertex: String, _ fragment: String, format: MTLPixelFormat,
                      blending: MTLBlendFactor?) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            let attachment = descriptor.colorAttachments[0]!
            attachment.pixelFormat = format
            if let destination = blending {
                attachment.isBlendingEnabled = true
                attachment.sourceRGBBlendFactor = .one
                attachment.sourceAlphaBlendFactor = .one
                attachment.destinationRGBBlendFactor = destination
                attachment.destinationAlphaBlendFactor = destination
            }
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }

        guard let quad = pipeline("quadVertex", "quadFragment", format: Self.workingFormat,
                                  blending: .oneMinusSourceAlpha),
              let accumulate = pipeline("quadVertex", "quadFragment", format: Self.workingFormat, blending: .one),
              let blend = pipeline("screenVertex", "blendFragment", format: Self.workingFormat, blending: nil),
              let resolve = pipeline("screenVertex", "resolveFragment", format: Self.outputFormat, blending: nil)
        else { return nil }

        self.device = device
        self.queue = queue
        pool = TexturePool(device: device)
        rasterizer = SourceRasterizer(device: device, queue: queue)
        quadPipeline = quad
        accumulatePipeline = accumulate
        blendPipeline = blend
        resolvePipeline = resolve
    }

    /// Encodes one finished frame. The caller commits the buffer and owns the texture.
    func renderFrame(of compositionID: UUID, in project: Project, at time: Double, scale: Double,
                     showsBackground: Bool, using buffer: MTLCommandBuffer) -> MTLTexture? {
        guard let composition = project.composition(compositionID),
              let frame = render(composition, in: project, at: time, scale: scale, nesting: 0, using: buffer)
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

    private struct DrawItem {
        var layer: Layer
        var size: SIMD2<Double>
        var color: RGBA?
        var texture: MTLTexture?
        /// Precomp frames go back to the pool after compositing.
        var isPooled = false
    }

    private func render(_ composition: Composition, in project: Project, at time: Double, scale: Double,
                        nesting: Int, using buffer: MTLCommandBuffer) -> MTLTexture? {
        guard nesting < Self.maxNesting else { return nil }
        let width = max(Int((Double(composition.settings.width) * scale).rounded()), 1)
        let height = max(Int((Double(composition.settings.height) * scale).rounded()), 1)
        let geometry = LayerGeometry(composition: composition, time: time)

        // Nested compositions need render passes of their own, so prepare every source before compositing.
        let items = drawOrder(of: composition, geometry: geometry).compactMap {
            makeItem(for: $0, in: project, composition: composition, at: time, scale: scale,
                     nesting: nesting, using: buffer)
        }
        guard var canvas = pool.take(width: width, height: height),
              var encoder = makeEncoder(canvas, load: .clear, using: buffer) else { return nil }

        for item in items {
            defer { if item.isPooled, let texture = item.texture { pool.give(texture) } }
            let layer = item.layer
            if layer.blendMode == .normal && !layer.hasMotionBlur {
                encoder.setRenderPipelineState(quadPipeline)
                draw(item, geometry: geometry, weight: 1, scale: scale, with: encoder)
                continue
            }

            // Everything else is drawn alone first, then blended with what's below it.
            encoder.endEncoding()
            if let isolated = pool.take(width: width, height: height),
               let blended = pool.take(width: width, height: height) {
                drawIsolated(item, on: isolated, composition: composition, time: time, scale: scale, using: buffer)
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
    private func drawOrder(of composition: Composition, geometry: LayerGeometry) -> [Layer] {
        let hasSolo = composition.layers.contains { $0.isSolo }
        let visible = composition.layers.reversed().filter {
            $0.content.isDrawable && $0.isVisible && $0.isActive(at: geometry.time) && (!hasSolo || $0.isSolo)
        }
        var result: [Layer] = []
        var run: [(offset: Int, depth: Double, layer: Layer)] = []
        func flush() {
            run.sort { $0.depth == $1.depth ? $0.offset < $1.offset : $0.depth > $1.depth }
            result += run.map(\.layer)
            run.removeAll()
        }
        for (offset, layer) in visible.enumerated() {
            if layer.transform.is3D {
                run.append((offset, geometry.depth(of: layer), layer))
            } else {
                flush()
                result.append(layer)
            }
        }
        flush()
        return result
    }

    private func makeItem(for layer: Layer, in project: Project, composition: Composition, at time: Double,
                          scale: Double, nesting: Int, using buffer: MTLCommandBuffer) -> DrawItem? {
        guard let size = project.size(of: layer, in: composition) else { return nil }
        var item = DrawItem(layer: layer, size: SIMD2(Double(size.width), Double(size.height)))
        switch layer.content {
        case .solid(let color, _, _):
            item.color = color
        case .precomp(let id):
            guard let nested = project.composition(id),
                  let texture = render(nested, in: project, at: layer.layerTime(at: time), scale: scale,
                                       nesting: nesting + 1, using: buffer) else { return nil }
            item.texture = texture
            item.isPooled = true
        default:
            guard let texture = rasterizer.texture(for: layer.content) else { return nil }
            item.texture = texture
        }
        return item
    }

    private func drawIsolated(_ item: DrawItem, on target: MTLTexture, composition: Composition, time: Double,
                              scale: Double, using buffer: MTLCommandBuffer) {
        guard let encoder = makeEncoder(target, load: .clear, using: buffer) else { return }
        let samples = item.layer.hasMotionBlur ? Self.motionBlurSamples : 1
        encoder.setRenderPipelineState(samples > 1 ? accumulatePipeline : quadPipeline)
        for index in 0..<samples {
            // Spread across the open shutter, centered on the frame.
            let offset = samples > 1 ? (Double(index) + 0.5) / Double(samples) - 0.5 : 0
            let sampleTime = time + offset * Self.shutter / composition.settings.frameRate
            draw(item, geometry: LayerGeometry(composition: composition, time: sampleTime),
                 weight: 1 / Double(samples), scale: scale, with: encoder)
        }
        encoder.endEncoding()
    }

    /// Mirrors `QuadUniforms` in `Shaders.metal`.
    private struct QuadUniforms {
        var matrix: float4x4
        var color: SIMD4<Float>
        var size: SIMD2<Float>
        var padding: SIMD2<Float>
        var opacity: Float
        var isTextured: UInt32
    }

    private func draw(_ item: DrawItem, geometry: LayerGeometry, weight: Double, scale: Double,
                      with encoder: MTLRenderCommandEncoder) {
        let layer = item.layer
        let screen = geometry.screenMatrix(for: layer)
        let toClip = double4x4(rows: [
            SIMD4(2 / geometry.size.x, 0, 0, -1),
            SIMD4(0, -2 / geometry.size.y, 0, 1),
            SIMD4(0, 0, 1, 0),
            SIMD4(0, 0, 0, 1)
        ])
        let matrix = toClip * screen
        // Two output pixels, measured in layer pixels.
        func padding(_ column: SIMD4<Double>) -> Float {
            let perspective = max(abs(screen[3].w), 1e-6)
            let magnification = length(SIMD2(column.x, column.y)) / perspective * scale
            return Float(min(2 / max(magnification, 1e-4), 10_000))
        }
        let color = item.color ?? .white
        let opacity = layer.transform.opacity.value(at: layer.layerTime(at: geometry.time)) / 100
        var uniforms = QuadUniforms(
            matrix: float4x4(SIMD4<Float>(matrix[0]), SIMD4<Float>(matrix[1]),
                             SIMD4<Float>(matrix[2]), SIMD4<Float>(matrix[3])),
            color: SIMD4(Float(color.r), Float(color.g), Float(color.b), Float(color.a)),
            size: SIMD2<Float>(item.size),
            padding: SIMD2(padding(screen[0]), padding(screen[1])),
            opacity: Float(opacity.clamped(to: 0...1) * weight),
            isTextured: item.texture == nil ? 0 : 1)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<QuadUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<QuadUniforms>.stride, index: 0)
        // Solids don't sample a texture, but the shader still needs one bound.
        encoder.setFragmentTexture(item.texture ?? placeholder, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    private lazy var placeholder: MTLTexture? = device.makeTexture(descriptor: .texture2DDescriptor(
        pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false))

    private func blend(_ source: MTLTexture, over backdrop: MTLTexture, mode: BlendMode, to target: MTLTexture,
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

    private func makeEncoder(_ target: MTLTexture, load: MTLLoadAction,
                             using buffer: MTLCommandBuffer) -> MTLRenderCommandEncoder? {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = load
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return buffer.makeRenderCommandEncoder(descriptor: pass)
    }
}
