extension EffectDefinition {
    static let turbulentDisplace = EffectDefinition("turbulentDisplace", "Turbulent Displace", .distort, [
        .choice("type", "Displacement", ["Turbulent", "Bulge", "Twist", "Horizontal", "Vertical"]),
        .number("amount", "Amount", 50, -500...500, unit: "px"),
        .number("size", "Size", 100, 2...2000, unit: "px"),
        .point("offset", "Offset"),
        .number("complexity", "Complexity", 1, 1...10, step: 0.02),
        .angle("evolution", "Evolution")
    ], padding: { abs($0.number("amount")) }, shader: "turbulentDisplaceEffect")
}
