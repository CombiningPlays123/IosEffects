extension EffectDefinition {
    static let glow = EffectDefinition("glow", "Glow", .stylize, [
        .percent("threshold", "Threshold", 60),
        .number("radius", "Radius", 40, 0...500, unit: "px"),
        .number("intensity", "Intensity", 1, 0...10, step: 0.02),
        .toggle("usesColor", "Use Custom Color"),
        .color("color", "Color", 0x4CC9F0)
    ], padding: { $0.number("radius") * 1.5 }) { c in
        let bright = c.run("brightPassEffect", [c.input], c.number("threshold") / 100)
        let blurred = c.blur(bright, radius: c.number("radius"))
        return c.run("glowEffect", [c.input, blurred], [
            SIMD4(Float(c.number("intensity")), c.values.isOn("usesColor") ? 1 : 0, 0, 0), c.values.color("color")
        ])
    }
}
