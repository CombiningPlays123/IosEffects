import Metal

extension EffectDefinition {
    /// Works out how the picture moves between frames, then smears it along the way.
    static let pixelMotionBlur = EffectDefinition("pixelMotionBlur", "Pixel Motion Blur", .motion, [
        .number("shutter", "Shutter Angle", 180, 0...720, unit: "°", step: 1),
        .number("samples", "Samples", 16, 2...64, step: 0.1)
    ], note: innerMotionNote) { c in
        guard c.number("shutter") > 0, let next = c.image(atOffset: 1 / c.frameRate) else { return c.input }
        var flow: MTLTexture?
        // Large movements first on tiny pictures, then finer ones on bigger pictures.
        for shrink in [32, 16, 8, 4] {
            let size = (max(c.input.width / shrink, 2), max(c.input.height / shrink, 2))
            let now = c.run("shrinkEffect", [c.input], [SIMD4(Float(shrink), 0, 0, 0)], size: size)
            let later = c.run("shrinkEffect", [next], [SIMD4(Float(shrink), 0, 0, 0)], size: size)
            let start = flow ?? c.run("scaleLightEffect", [now], [.zero], size: size)
            flow = c.run("flowEffect", [now, later, start], [], size: size)
        }
        guard let flow else { return c.input }
        let smooth = c.blur(flow, radius: 8)
        return c.run("flowBlurEffect", [c.input, smooth], c.number("shutter") / 360, c.number("samples"))
    }
}
