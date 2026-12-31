extension EffectDefinition {
    static let shake = EffectDefinition("shake", "Shake", .motion, [
        .number("amplitudeX", "Horizontal Amount", 30, 0...1000, unit: "px", step: 0.5),
        .number("amplitudeY", "Vertical Amount", 30, 0...1000, unit: "px", step: 0.5),
        .number("rotation", "Tilt Amount", 1, 0...180, unit: "°", step: 0.05),
        .percent("zoom", "Zoom Amount", 0),
        .number("frequency", "Shakes per Second", 8, 0...60, step: 0.05),
        .percent("blur", "Motion Blur", 50, 0...200),
        .choice("edges", "Edges", ["Transparent", "Mirror"]),
        .toggle("scales", "Scale to Hide Edges"),
        .number("seed", "Random Seed", 0, 0...1000, step: 0.1)
    ], padding: { v in
        v.choice("edges") == 0 ? (v.number("amplitudeX") + v.number("amplitudeY")) * 1.2 + v.number("rotation") * 20 : 0
    }) { c in
        let v = c.values, effectSeed = c.seed
        /// Horizontal, vertical, tilt in radians, and zoom.
        func pose(at time: Double) -> SIMD4<Float> {
            let place = time * v.number("frequency")
            func noise(_ channel: UInt64) -> Double {
                let seed = SmoothNoise.mix(effectSeed ^ UInt64(v.number("seed")) &* 7919 &+ channel)
                return SmoothNoise.value(at: place, seed: seed) * 0.8 + SmoothNoise.value(at: place * 2.3, seed: ~seed) * 0.2
            }
            return SIMD4(Float(noise(1) * v.number("amplitudeX")), Float(noise(2) * v.number("amplitudeY")),
                         Float(noise(3) * v.number("rotation") * .pi / 180), Float(1 + noise(4) * v.number("zoom") / 100))
        }
        let shutter = v.number("blur") / 100 / c.frameRate
        let tilt = v.number("rotation") * .pi / 180
        let size = c.canvas.layerSize
        let cover = 1 + 2 * max(v.number("amplitudeX") / size.x, v.number("amplitudeY") / size.y)
            + tilt * max(size.x / size.y, size.y / size.x) + v.number("zoom") / 100
        return c.run("shakeEffect", [c.input], [
            pose(at: c.time - shutter / 2), pose(at: c.time + shutter / 2),
            SIMD4(Float(c.values.choice("edges")), Float(c.values.isOn("scales") ? cover : 1), shutter > 0 ? 12 : 1, 0)
        ])
    }
}
