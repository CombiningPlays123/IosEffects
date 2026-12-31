extension EffectDefinition {
    static let lightRays = EffectDefinition("lightRays", "Light Rays", .generate, [
        .point("center", "Source Point", 0.5, 0.3),
        .percent("length", "Ray Length", 60, 0...100),
        .number("intensity", "Intensity", 0.7, 0...20, step: 0.02),
        .percent("threshold", "Threshold", 40),
        .percent("shimmer", "Shimmer", 30),
        .angle("phase", "Shimmer Phase"),
        .toggle("usesColor", "Use Custom Color"),
        .color("color", "Color", 0xFFE3A3)
    ], padding: { $0.number("length") * 4 }) { c in
        let bright = c.run("brightPassEffect", [c.input], c.number("threshold") / 100)
        // A second, shorter sweep fills the gaps the first one leaves between its samples.
        let long = c.run("raySweepEffect", [bright], [c.values.packed[0], SIMD4(Float(c.number("length") / 100), 0, 0, 0)])
        let smooth = c.run("raySweepEffect", [long],
                           [c.values.packed[0], SIMD4(Float(c.number("length") / 100 / 48), 0, 0, 0)])
        return c.run("lightRaysEffect", [c.input, smooth], c.values.packed)
    }
}
