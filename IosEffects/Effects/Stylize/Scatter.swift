extension EffectDefinition {
    static let scatter = EffectDefinition("scatter", "Scatter", .stylize, [
        .number("amount", "Scatter Amount", 20, 0...1000, unit: "px"),
        .choice("grain", "Grain", ["Both", "Horizontal", "Vertical"]),
        .toggle("animated", "Randomize Every Frame", true)
    ], padding: { $0.number("amount") }) { c in
        let frame = c.values.isOn("animated") ? (c.time * c.frameRate).rounded().truncatingRemainder(dividingBy: 1000) : 0
        return c.run("scatterEffect", [c.input], c.number("amount"), Double(c.values.choice("grain")), frame)
    }
}
