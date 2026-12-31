extension EffectDefinition {
    static let simpleChoker = EffectDefinition("simpleChoker", "Simple Choker", .keying, [
        .number("choke", "Choke Matte", 3, -200...200, unit: "px", step: 0.1),
        .toggle("matte", "View Matte")
    ], padding: { max(-$0.number("choke"), 0) + 2 }) { c in
        let field = c.distanceField(c.input, limit: abs(c.number("choke")) + 2)
        return c.run("simpleChokerEffect", [c.input, field], c.values.packed)
    }
}
