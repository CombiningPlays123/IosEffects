import Metal
import simd

extension Renderer {
    /// Cuts a layer's picture down to its masks. Takes ownership of `image`.
    func applyMasks(of layer: Layer, to image: MTLTexture, canvas: EffectCanvas, in scope: RenderScope) -> MTLTexture {
        let masks = layer.masks.filter(\.isActive)
        guard !masks.isEmpty else { return image }
        var total: MTLTexture?
        for mask in masks {
            let context = EffectContext(
                input: image, values: EffectValues(mask, layer: layer, geometry: scope.geometry), canvas: canvas,
                time: 0, frameRate: scope.composition.settings.frameRate, seed: 0, renderer: self,
                buffer: scope.buffer, imageAtOffset: { _ in nil }, imageOfLayer: { _ in nil })
            let path = context.values.path("path")
            guard path.hasArea, var coverage = maskRasterizer.coverage(
                of: path, expansion: context.number("expansion"), on: canvas) else { continue }
            // Half of the feather falls on each side of the outline.
            let feather = context.values.point("feather") / 2
            coverage = context.blur(coverage, radius: max(feather.x, 0), vertical: false)
            coverage = context.blur(coverage, radius: max(feather.y, 0), horizontal: false)
            let start = total == nil ? (mask.mode.startsFull ? 1.0 : 0) : -1
            let combined = context.run("maskCombineEffect", [total ?? coverage, coverage],
                                       Double(mask.mode.shaderIndex), context.number("opacity") / 100,
                                       mask.isInverted ? 1 : 0, start)
            context.finish(keeping: combined)
            if let total { pool.give(total) }
            total = combined
        }
        guard let total, let result = pool.take(width: image.width, height: image.height) else { return image }
        runScreen("maskApplyEffect", [image, total], [], to: result, using: scope.buffer)
        pool.give(total)
        pool.give(image)
        return result
    }

    /// Multiplies `image`, a picture of the whole frame, by the layer's track matte. Takes ownership of `image`.
    func applyMatte(of layer: Layer, to image: MTLTexture, in scope: RenderScope) -> MTLTexture {
        // The limit stops two layers that are each other's matte.
        guard let matte = layer.matte, let other = scope.composition.layer(matte.layerID),
              other.content.isDrawable, scope.nesting < Self.maxNesting,
              var cover = pool.take(width: image.width, height: image.height),
              let result = pool.take(width: image.width, height: image.height) else { return image }
        if other.isActive(at: scope.time), let item = makeItem(for: other, in: scope) {
            drawIsolated(item, on: cover, in: scope)
            if item.isPooled, let texture = item.texture { pool.give(texture) }
            var inner = scope
            inner.nesting += 1
            cover = applyMatte(of: other, to: cover, in: inner)
        } else {
            makeEncoder(cover, load: .clear, using: scope.buffer)?.endEncoding()
        }
        runScreen("matteEffect", [image, cover], [SIMD4(Float(matte.kind.shaderIndex), 0, 0, 0)], to: result,
                  using: scope.buffer)
        pool.give(cover)
        pool.give(image)
        return result
    }

    /// An effect shader that needs to know nothing about a layer.
    private func runScreen(_ shader: String, _ textures: [MTLTexture], _ parameters: [SIMD4<Float>],
                           to target: MTLTexture, using buffer: MTLCommandBuffer) {
        var info = EffectInfo(origin: .zero, canvas: SIMD2(repeating: 1), layer: SIMD2(repeating: 1), scale: 1, time: 0)
        runEffect(shader, textures: textures, info: &info, parameters: parameters, to: target, using: buffer)
    }
}
