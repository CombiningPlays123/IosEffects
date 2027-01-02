import Metal
import simd

extension Renderer {
    /// Longest side of an effect canvas in texture pixels.
    private static let maxCanvasSide = 4096.0

    /// Applies a layer's masks and effects to its source. The result covers the layer plus any border effects asked for.
    func applyEffects(to item: DrawItem, in scope: RenderScope) -> DrawItem? {
        let layerSize = CGSize(width: item.layerSize.x, height: item.layerSize.y)
        let geometry = scope.geometry
        var padding = item.layer.effects.reduce(0.0) { sum, effect in
            guard effect.isEnabled, let definition = effect.definition else { return sum }
            return sum + max(definition.padding(EffectValues(effect, layer: item.layer,
                                                             layerSize: layerSize, geometry: geometry)), 0)
        }
        let far = item.origin + item.size - item.layerSize
        padding += max(-item.origin.x, -item.origin.y, far.x, far.y, overflow(of: item, geometry: geometry))
        // Enough for any border that could still be seen, without letting textures grow without limit.
        padding = min(padding.rounded(.up), max(geometry.size.x, geometry.size.y) / 2)
        let longest = max(item.layerSize.x, item.layerSize.y) + 2 * padding
        let canvas = EffectCanvas(layerSize: item.layerSize, padding: padding,
                                  scale: min(scope.scale * magnification(of: item, geometry: geometry),
                                             Self.maxCanvasSide / longest))
        guard let image = drawSource(item, on: canvas, in: scope).flatMap({
            runStack(of: item.layer, from: applyMasks(of: item.layer, to: $0, canvas: canvas, in: scope), count: item.layer.effects.count, canvas: canvas, in: scope)
        }) else { return nil }
        var result = item
        result.texture = image
        result.color = nil
        result.characters = nil
        result.isPooled = true
        result.origin = SIMD2(repeating: -padding)
        result.size = canvas.size
        return result
    }

    /// Masks alone are cheap, so layers that are scaled up get enough pixels to stay sharp.
    private func magnification(of item: DrawItem, geometry: LayerGeometry) -> Double {
        guard !item.layer.hasActiveEffects, item.layer.content != .adjustment else { return 1 }
        let scale = geometry.value(item.layer.transform.scale, of: item.layer)
        return (max(abs(scale.x), abs(scale.y)) / 100).clamped(to: 1...8)
    }

    /// Runs an adjustment layer's effects on everything below it, then limits them to the layer's area.
    func applyAdjustment(_ item: DrawItem, to backdrop: MTLTexture, in scope: RenderScope) -> MTLTexture? {
        let canvas = EffectCanvas(layerSize: scope.geometry.size, padding: 0, scale: scope.scale)
        guard let copy = pool.take(width: backdrop.width, height: backdrop.height),
              var mask = pool.take(width: backdrop.width, height: backdrop.height),
              let mixed = pool.take(width: backdrop.width, height: backdrop.height) else { return nil }
        copyTexture(backdrop, to: copy, using: scope.buffer)
        guard var adjusted = runStack(of: item.layer, from: copy, count: item.layer.effects.count,
                                      canvas: canvas, in: scope) else { return nil }
        if item.layer.blendMode != .normal, let blended = pool.take(width: backdrop.width, height: backdrop.height) {
            blend(adjusted, over: backdrop, mode: item.layer.blendMode, to: blended, using: scope.buffer)
            pool.give(adjusted)
            adjusted = blended
        }
        var cover = item
        cover.color = .white
        cover.layer.hasMotionBlur = false
        if cover.layer.hasActiveMasks {
            cover.layer.effects = []
            cover = applyEffects(to: cover, in: scope) ?? cover
        }
        drawIsolated(cover, on: mask, in: scope)
        if cover.isPooled, let texture = cover.texture { pool.give(texture) }
        mask = applyMatte(of: item.layer, to: mask, in: scope)
        drawScreen(adjustmentPipeline, [backdrop, adjusted, mask], to: mixed, using: scope.buffer)
        pool.give(adjusted)
        pool.give(mask)
        return mixed
    }

    /// Runs the first `count` effects. Takes ownership of `source`.
    private func runStack(of layer: Layer, from source: MTLTexture, count: Int, canvas: EffectCanvas,
                          in scope: RenderScope) -> MTLTexture? {
        var image = source
        let layerSize = CGSize(width: canvas.layerSize.x, height: canvas.layerSize.y)
        for (index, effect) in layer.effects.prefix(count).enumerated() {
            guard effect.isEnabled, let definition = effect.definition else { continue }
            let seed = withUnsafeBytes(of: effect.id.uuid) { $0.loadUnaligned(as: UInt64.self) }
            let context = EffectContext(
                input: image,
                values: EffectValues(effect, layer: layer, layerSize: layerSize,
                                     geometry: scope.geometry),
                canvas: canvas, time: layer.layerTime(at: scope.time),
                frameRate: scope.composition.settings.frameRate, seed: seed, renderer: self, buffer: scope.buffer,
                imageAtOffset: { [unowned self] offset in
                    self.image(of: layer, effects: index, canvas: canvas, in: scope.moved(by: offset))
                },
                imageOfLayer: { [unowned self] id in self.sourceImage(ofLayer: id, on: canvas, in: scope) },
                person: { [unowned self] quality in
                    guard let footage = layer.footage else { return nil }
                    return self.footage.person(in: footage, at: layer.sourceTime(at: scope.time, geometry: scope.geometry),
                                               layerID: layer.id, scale: scope.scale, quality: quality)
                })
            let output = definition.render(context)
            context.finish(keeping: output)
            if output !== image { pool.give(image) }
            image = output
        }
        return image
    }

    /// The layer with its first `effects` effects at the scope's time. Echo and similar effects use this.
    private func image(of layer: Layer, effects count: Int, canvas: EffectCanvas,
                       in scope: RenderScope) -> MTLTexture? {
        guard scope.nesting < Self.maxNesting else { return nil }
        let source: MTLTexture?
        if layer.content == .adjustment {
            source = renderStack(in: scope, below: layer.id)
        } else {
            source = makeSource(for: layer, in: scope).flatMap { drawSource($0, on: canvas, in: scope) }.map {
                applyMasks(of: layer, to: $0, canvas: canvas, in: scope)
            }
        }
        return source.flatMap { runStack(of: layer, from: $0, count: count, canvas: canvas, in: scope) }
    }

    /// Another layer's source without its own effects, stretched over the canvas's layer area.
    private func sourceImage(ofLayer id: UUID, on canvas: EffectCanvas, in scope: RenderScope) -> MTLTexture? {
        guard let layer = scope.composition.layer(id), var item = makeSource(for: layer, in: scope) else { return nil }
        let stretch = canvas.layerSize / item.layerSize
        item.size *= stretch
        item.origin *= stretch
        item.stretch = stretch
        item.layerSize = canvas.layerSize
        return drawSource(item, on: canvas, in: scope)
    }

    /// Draws a source at its place on an effect canvas and hands pooled textures back.
    private func drawSource(_ item: DrawItem, on canvas: EffectCanvas, in scope: RenderScope) -> MTLTexture? {
        defer { if item.isPooled, let texture = item.texture { pool.give(texture) } }
        guard let target = pool.take(width: canvas.width, height: canvas.height),
              let encoder = makeEncoder(target, load: .clear, using: scope.buffer) else { return nil }
        let matrix = Self.toClip(canvas.size) * .translation(SIMD3(canvas.padding, canvas.padding, 0))
        if item.characters != nil {
            var original = item
            original.layerSize /= item.stretch
            drawCharacters(of: item, geometry: scope.geometry,
                           matrix: matrix * .scale(SIMD3(item.stretch.x, item.stretch.y, 1))
                               * flatMatrix(for: original, geometry: scope.geometry), with: encoder)
            encoder.endEncoding()
            return target
        }
        encoder.setRenderPipelineState(quadPipeline)
        drawQuad(item, matrix: matrix, padding: SIMD2(repeating: 2 / canvas.scale), opacity: 1, with: encoder)
        encoder.endEncoding()
        return target
    }

    // MARK: Passes

    func runEffect(_ shader: String, textures: [MTLTexture], info: inout EffectInfo, parameters: [SIMD4<Float>],
                   to target: MTLTexture, using buffer: MTLCommandBuffer) {
        guard let pipeline = effectPipeline(shader),
              let encoder = makeEncoder(target, load: .dontCare, using: buffer) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&info, length: MemoryLayout<EffectInfo>.stride, index: 0)
        let parameters = parameters.isEmpty ? [.zero] : parameters
        encoder.setFragmentBytes(parameters, length: MemoryLayout<SIMD4<Float>>.stride * parameters.count, index: 1)
        // Shaders declare three textures whether or not they use them.
        for index in 0..<3 {
            encoder.setFragmentTexture(textures.indices.contains(index) ? textures[index] : textures.first, index: index)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    func copyTexture(_ source: MTLTexture, to target: MTLTexture, using buffer: MTLCommandBuffer) {
        guard let encoder = buffer.makeBlitCommandEncoder() else { return }
        encoder.copy(from: source, to: target)
        encoder.endEncoding()
    }

    /// Up to four channels of 256 values between 0 and 1.
    func makeLookupTable(_ channels: [[Double]]) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Unorm, width: 256, height: 1, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        let bytes = (0..<256).flatMap { index in
            (0..<4).map { channel -> UInt16 in
                let value = channels.indices.contains(channel) ? channels[channel][index] : 1
                return UInt16((value.clamped(to: 0...1) * 65535).rounded())
            }
        }
        texture.replace(region: MTLRegionMake2D(0, 0, 256, 1), mipmapLevel: 0, withBytes: bytes, bytesPerRow: 256 * 8)
        return texture
    }
}
