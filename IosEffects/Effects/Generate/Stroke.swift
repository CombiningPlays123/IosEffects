extension EffectDefinition {
    /// Outlines the layer's own shape.
    static let stroke = EffectDefinition("stroke", "Stroke", .generate, [
        .color("color", "Color", 0xFFFFFF),
        .number("size", "Brush Size", 8, 0...300, unit: "px", step: 0.2),
        .percent("softness", "Softness", 0),
        .percent("opacity", "Opacity", 100),
        .choice("position", "Position", ["Outside", "Center", "Inside"]),
        .toggle("only", "Stroke Only")
    ], padding: { $0.number("size") + 2 }) { c in
        guard c.number("size") > 0 else { return c.values.isOn("only") ? c.run("scaleLightEffect", [c.input], 0) : c.input }
        return c.run("strokeEffect", [c.input, c.distanceField(c.input, limit: c.number("size") + 2)], c.values.packed)
    }
}
