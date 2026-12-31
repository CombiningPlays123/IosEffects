extension EffectDefinition {
    static let gaussianBlur = EffectDefinition("gaussianBlur", "Gaussian Blur", .blur, [
        .number("radius", "Blurriness", 20, 0...500, unit: "px"),
        .choice("axes", "Direction", ["Both", "Horizontal", "Vertical"])
    ], padding: { $0.number("radius") * 1.5 }) { c in
        let axes = c.values.choice("axes")
        return c.blur(c.input, radius: c.number("radius"), horizontal: axes != 2, vertical: axes != 1)
    }
}
