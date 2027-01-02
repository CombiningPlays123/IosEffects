import Metal
import simd

/// The area an effect stack draws on: the layer plus a border.
struct EffectCanvas {
    var layerSize: SIMD2<Double>
    /// Layer pixels on every side.
    var padding: Double
    /// Texture pixels per layer pixel.
    var scale: Double

    var size: SIMD2<Double> { layerSize + 2 * padding }
    var width: Int { max(Int((size.x * scale).rounded()), 1) }
    var height: Int { max(Int((size.y * scale).rounded()), 1) }
}

/// Mirrors `EffectInfo` in `EffectCommon.h`.
struct EffectInfo {
    var origin: SIMD2<Float>
    var canvas: SIMD2<Float>
    var layer: SIMD2<Float>
    var scale: Float
    var time: Float
}

/// Everything an effect needs to draw one frame.
@MainActor
final class EffectContext {
    let input: MTLTexture
    let values: EffectValues
    let canvas: EffectCanvas
    /// Layer seconds.
    let time: Double
    let frameRate: Double
    /// Differs between effects, so two of a kind don't move in step.
    let seed: UInt64

    private let renderer: Renderer
    private let buffer: MTLCommandBuffer
    private let imageAtOffset: (Double) -> MTLTexture?
    private let imageOfLayer: (UUID) -> MTLTexture?
    private let person: (FootageStore.PersonQuality) -> MTLTexture?
    private var temporaries: [MTLTexture] = []

    init(input: MTLTexture, values: EffectValues, canvas: EffectCanvas, time: Double, frameRate: Double, seed: UInt64,
         renderer: Renderer, buffer: MTLCommandBuffer, imageAtOffset: @escaping (Double) -> MTLTexture?,
         imageOfLayer: @escaping (UUID) -> MTLTexture?,
         person: @escaping (FootageStore.PersonQuality) -> MTLTexture? = { _ in nil }) {
        self.input = input
        self.values = values
        self.canvas = canvas
        self.time = time
        self.frameRate = frameRate
        self.seed = seed
        self.renderer = renderer
        self.buffer = buffer
        self.imageAtOffset = imageAtOffset
        self.imageOfLayer = imageOfLayer
        self.person = person
    }

    func number(_ id: String) -> Double { values.number(id) }

    /// Draws one full-canvas pass. `size` defaults to the input's; the result lasts until the effect finishes.
    func run(_ shader: String, _ textures: [MTLTexture], _ parameters: [SIMD4<Float>] = [],
             size: (width: Int, height: Int)? = nil) -> MTLTexture {
        let size = size ?? (input.width, input.height)
        guard let target = renderer.pool.take(width: size.width, height: size.height) else { return input }
        temporaries.append(target)
        var info = EffectInfo(origin: SIMD2(repeating: Float(-canvas.padding)), canvas: SIMD2<Float>(canvas.size),
                              layer: SIMD2<Float>(canvas.layerSize), scale: Float(canvas.scale), time: Float(time))
        renderer.runEffect(shader, textures: textures, info: &info, parameters: parameters, to: target, using: buffer)
        return target
    }

    func run(_ shader: String, _ textures: [MTLTexture], _ numbers: Double...) -> MTLTexture {
        run(shader, textures, numbers.map { SIMD4(Float($0), 0, 0, 0) })
    }

    /// The layer as it looks to this effect at another time.
    func image(atOffset seconds: Double) -> MTLTexture? {
        let image = imageAtOffset(seconds)
        if let image { temporaries.append(image) }
        return image
    }

    /// Another layer's picture, stretched over this one. `nil` when no layer is chosen.
    func layerImage(_ id: String) -> MTLTexture? {
        guard let layer = values.layer(id), let image = imageOfLayer(layer) else { return nil }
        temporaries.append(image)
        return image
    }

    /// Where people are in the layer's footage, covering the layer's own area. `nil` for other layers.
    func personImage(_ quality: FootageStore.PersonQuality) -> MTLTexture? { person(quality) }

    /// Gaussian blur. `radius` is in layer pixels and about twice the standard deviation.
    func blur(_ texture: MTLTexture, radius: Double, horizontal: Bool = true, vertical: Bool = true) -> MTLTexture {
        var sigma = radius * canvas.scale / 2
        guard sigma > 0.05, horizontal || vertical else { return texture }
        // Wide blurs run on a smaller copy, which looks the same and costs far less.
        var small = texture
        while sigma > 8, min(small.width, small.height) > 8 {
            let width = horizontal ? max(small.width / 2, 1) : small.width
            let height = vertical ? max(small.height / 2, 1) : small.height
            small = run("copyEffect", [small], [], size: (width, height))
            sigma /= 2
        }
        let size = (small.width, small.height)
        if horizontal { small = run("blurEffect", [small], [SIMD4(1, 0, Float(sigma), 0)], size: size) }
        if vertical { small = run("blurEffect", [small], [SIMD4(0, 1, Float(sigma), 0)], size: size) }
        if small.width == texture.width, small.height == texture.height { return small }
        return run("copyEffect", [small], [], size: (texture.width, texture.height))
    }

    /// A 256-step lookup table with one curve per channel.
    func lookupTable(_ channels: [[Double]]) -> MTLTexture? { renderer.makeLookupTable(channels) }

    /// Hands a texture made here back early. Worth it in loops, where frames pile up.
    func release(_ texture: MTLTexture) {
        guard let index = temporaries.firstIndex(where: { $0 === texture }) else { return }
        renderer.pool.give(temporaries.remove(at: index))
    }

    /// Returns scratch textures to the pool, apart from the effect's result.
    func finish(keeping output: MTLTexture) {
        for texture in temporaries where texture !== output { renderer.pool.give(texture) }
        temporaries.removeAll()
    }
}
