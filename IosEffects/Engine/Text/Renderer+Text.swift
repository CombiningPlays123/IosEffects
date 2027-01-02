import Metal
import simd

extension Renderer {
    /// Mirrors `GlyphUniforms` in `Glyph.metal`.
    private struct GlyphUniforms {
        var matrix: float4x4
        var color: SIMD4<Float>
        var origin: SIMD2<Float>
        var size: SIMD2<Float>
        var padding: SIMD2<Float>
        var blur: SIMD2<Float>
    }

    /// Draws animated text one character at a time. `matrix` takes layer space to clip space.
    func drawCharacters(of item: DrawItem, geometry: LayerGeometry, matrix: double4x4,
                        with encoder: MTLRenderCommandEncoder) {
        guard let layout = item.characters, case .text(let content) = item.layer.content else { return }
        var poses = item.layer.textAnimation.poses(of: layout, content: content, layer: item.layer, geometry: geometry)
        encoder.setRenderPipelineState(glyphPipeline)
        let paints = content.paints
        if item.layer.isPerCharacter3D {
            // Far to near. In clip space, w is the distance from the camera.
            var depths: [Int: Double] = [:]
            for pose in poses {
                let place: SIMD4<Double> = pose.matrix * SIMD4<Double>(pose.pivot, 1)
                depths[pose.index] = (matrix * place).w
            }
            poses.sort { a, b in
                let first = depths[a.index] ?? 0, second = depths[b.index] ?? 0
                return first == second ? a.index < b.index : first > second
            }
            for pose in poses {
                for paint in paints { draw(pose, paint, layout, content, matrix: matrix, with: encoder) }
            }
        } else {
            for paint in paints {
                for pose in poses { draw(pose, paint, layout, content, matrix: matrix, with: encoder) }
            }
        }
    }

    private func draw(_ pose: CharacterPose, _ paint: TextContent.Paint, _ layout: TextLayout, _ content: TextContent,
                      matrix: double4x4, with encoder: MTLRenderCommandEncoder) {
        let transform = matrix * pose.matrix
        for glyph in layout.characters[pose.index].glyphs {
            guard let picture = glyphs.picture(of: glyph, paint, strokeWidth: content.strokeWidth) else { continue }
            var color = paint == .fill ? pose.fill : pose.stroke
            if paint == .fill, GlyphPainter.hasColor(glyph.font) { color = RGBA(r: 1, g: 1, b: 1, a: color.a) }
            let alpha = color.a * pose.opacity
            let size = SIMD2<Double>(Double(picture.frame.width), Double(picture.frame.height))
            let corner = SIMD2<Double>(Double(picture.frame.minX), Double(picture.frame.minY))
            let tint = SIMD4<Double>(color.r * alpha, color.g * alpha, color.b * alpha, alpha)
            var uniforms = GlyphUniforms(
                matrix: float4x4(SIMD4<Float>(transform[0]), SIMD4<Float>(transform[1]),
                                 SIMD4<Float>(transform[2]), SIMD4<Float>(transform[3])),
                color: SIMD4<Float>(tint),
                origin: SIMD2<Float>(glyph.origin + corner),
                size: SIMD2<Float>(size), padding: SIMD2(repeating: Float(pose.blur)),
                blur: SIMD2<Float>(pose.blur / size))
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<GlyphUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<GlyphUniforms>.stride, index: 0)
            encoder.setFragmentTexture(picture.texture, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
    }

    /// Draws animated text alone. Each moment of a motion blur is finished before it's added, and the layer's
    /// opacity applies to the whole, so overlapping letters don't show through each other.
    func drawIsolatedCharacters(_ item: DrawItem, on target: MTLTexture, times: [Double], in scope: RenderScope) {
        guard let moment = pool.take(width: target.width, height: target.height) else { return }
        defer { pool.give(moment) }
        for (index, time) in times.enumerated() {
            let geometry = LayerGeometry(composition: scope.composition, time: time)
            guard let encoder = makeEncoder(moment, load: .clear, using: scope.buffer) else { return }
            drawCharacters(of: item, geometry: geometry,
                           matrix: Self.toClip(geometry.size) * geometry.screenMatrix(for: item.layer), with: encoder)
            encoder.endEncoding()

            guard let sum = makeEncoder(target, load: index == 0 ? .clear : .load, using: scope.buffer) else { return }
            let opacity = geometry.value(item.layer.transform.opacity, of: item.layer) / 100
            var whole = item
            whole.characters = nil
            whole.texture = moment
            whole.size = geometry.size
            whole.origin = .zero
            sum.setRenderPipelineState(accumulatePipeline)
            drawQuad(whole, matrix: Self.toClip(geometry.size), padding: .zero,
                     opacity: opacity.clamped(to: 0...1) / Double(times.count), with: sum)
            sum.endEncoding()
        }
    }

    /// Takes layer space to an effect canvas's layer area. Characters with depth get a camera of their own,
    /// straight in front of the text.
    func flatMatrix(for item: DrawItem, geometry: LayerGeometry) -> double4x4 {
        guard item.layer.isPerCharacter3D else { return matrix_identity_double4x4 }
        let zoom = LayerGeometry.defaultZoom(width: geometry.composition.settings.width)
        return LayerGeometry.frontView(center: item.layerSize / 2, zoom: zoom)
    }

    /// How far animated characters reach past the layer's box, in layer pixels.
    func overflow(of item: DrawItem, geometry: LayerGeometry) -> Double {
        guard let layout = item.characters, case .text(let content) = item.layer.content else { return 0 }
        let flat = flatMatrix(for: item, geometry: geometry)
        var reach = 0.0
        for pose in item.layer.textAnimation.poses(of: layout, content: content, layer: item.layer, geometry: geometry) {
            let transform: double4x4 = flat * pose.matrix
            for glyph in layout.characters[pose.index].glyphs {
                guard let box = TextLayout.inkBounds(of: glyph, strokeWidth: content.strokeWidth)?
                    .insetBy(dx: -pose.blur, dy: -pose.blur) else { continue }
                let corners = [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
                               CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY)]
                for corner in corners {
                    let point: SIMD4<Double> = transform * SIMD4<Double>(Double(corner.x), Double(corner.y), 0, 1)
                    guard point.w > 1 || !item.layer.isPerCharacter3D else { continue }
                    let place = SIMD2<Double>(point.x, point.y) / point.w
                    let far = place - item.layerSize
                    reach = max(reach, -place.x, -place.y, max(far.x, far.y))
                }
            }
        }
        return reach
    }
}
