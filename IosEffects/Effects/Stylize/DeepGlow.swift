import Foundation

extension EffectDefinition {
    /// Several blurs of growing size, so the light is hot in the middle and reaches far out.
    static let deepGlow = EffectDefinition("deepGlow", "Deep Glow", .stylize, [
        .number("radius", "Radius", 200, 0...1000, unit: "px"),
        .number("exposure", "Exposure", 0.6, 0...5, step: 0.01),
        .percent("threshold", "Threshold", 40),
        .percent("falloff", "Falloff", 50),
        .toggle("usesColor", "Tint"),
        .color("color", "Tint Color", 0xFF4D9D)
    ], padding: { $0.number("radius") }) { c in
        let bright = c.run("brightPassEffect", [c.input], c.number("threshold") / 100)
        let falloff = 0.4 + 0.5 * (1 - c.number("falloff") / 100)
        var light = c.run("scaleLightEffect", [bright], 0)
        var weight = 1.0
        for level in (0..<5).reversed() {
            let blurred = c.blur(bright, radius: c.number("radius") / pow(2, Double(level)))
            light = c.run("addLightEffect", [light, blurred], weight)
            weight *= falloff
        }
        return c.run("glowEffect", [c.input, light], [
            SIMD4(Float(c.number("exposure")), c.values.isOn("usesColor") ? 1 : 0, 0, 0), c.values.color("color")
        ])
    }
}
