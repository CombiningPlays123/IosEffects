extension EffectDefinition {
    static let bevel = EffectDefinition("bevel", "Bevel", .utility, [
        .number("thickness", "Edge Thickness", 10, 0...300, unit: "px", step: 0.2),
        .angle("angle", "Light Angle", -45),
        .color("color", "Light Color", 0xFFFFFF),
        .percent("intensity", "Light Intensity", 50, 0...200),
        .toggle("rounded", "Rounded", true)
    ], padding: { _ in 2 }) { c in
        guard c.number("thickness") > 0 else { return c.input }
        let field = c.distanceField(c.input, limit: c.number("thickness") + 2)
        // Rounding off corners in the outline keeps the light from flickering along them.
        return c.run("bevelEffect", [c.input, c.blur(field, radius: min(c.number("thickness") / 6, 3))], c.values.packed)
    }
}
