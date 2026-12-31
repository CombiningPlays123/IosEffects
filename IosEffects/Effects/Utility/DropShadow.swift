extension EffectDefinition {
    static let dropShadow = EffectDefinition("dropShadow", "Drop Shadow", .utility, [
        .color("color", "Shadow Color", 0x000000),
        .percent("opacity", "Opacity", 60),
        .angle("direction", "Direction", 135),
        .number("distance", "Distance", 15, 0...2000, unit: "px"),
        .number("softness", "Softness", 20, 0...500, unit: "px"),
        .toggle("only", "Shadow Only")
    ], padding: { $0.number("distance") + $0.number("softness") * 1.5 }) { c in
        c.run("dropShadowEffect", [c.input, c.blur(c.input, radius: c.number("softness"))], c.values.packed)
    }
}
